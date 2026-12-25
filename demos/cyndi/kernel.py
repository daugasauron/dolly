"""The workbench's Python: one namespace for a session, run a cell at a time.

python3 kernel.py FILE. The app writes requests to its standard input and
reads messages from its standard output, both frames: a header line
"KIND NUMBER SIZE [ARGUMENT...]" and SIZE bytes. The app's requests:

  run CELL SIZE LINE [WIDTH]   run the cell's source, which starts at line LINE of FILE;
                               a figure wider than WIDTH pixels is drawn that wide
  rows TABLE 0 OFFSET COUNT SORT
                               COUNT rows of a table from OFFSET, ordered by column
                               |SORT| (1 is the first of the index), descending when
                               SORT is negative, as they are when it is 0
  interrupt 0 0                KeyboardInterrupt in the running cell and in those sent that wait
  pip 0 SIZE                   pip install ARGUMENTS, amy install first for a name
                               amy's index has as a Python package
  forget 0 0                   let go of the tables shown so far
  csv TABLE SIZE               write a table as CSV to the path the bytes name
  png 0 SIZE WIDTH HEIGHT      write a figure's RGBA file as a PNG: the bytes are
                               "SOURCE\nDESTINATION"
  list 0 0                     the installed distributions
  files 0 0                    the files a download offers
  warm 0 0                     load what FILE imports, until a cell is to run

and the kernel's messages:

  missing 0 SIZE               the requirements of FILE's PEP 723 block that are
                               not installed, a line each
  out CELL SIZE, err CELL SIZE what the cell writes
  value CELL SIZE              a value's repr
  error CELL SIZE              a traceback
  figure CELL SIZE WIDTH HEIGHT
                               a figure, its RGBA pixels in the file the bytes name,
                               which is the app's to delete
  table CELL SIZE TABLE ROWS   a DataFrame or Series: its columns, the index's first,
                               "NAME KIND" a line (KIND is NumPy's dtype kind)
  rows TABLE SIZE OFFSET COUNT the rows asked for, a line each, its cells
                               separated by tabs
  done CELL 0 STATUS MILLISECONDS
                               the cell's end: 0 ran, 1 raised, 2 interrupted
  pip 0 SIZE                   what amy and pip print
  require 0 SIZE               the requirements an install added that FILE's block
                               lacks, a line each, as TOML strings
  pipdone 0 SIZE STATUS        pip's status, and a note for the user
  saved NUMBER SIZE STATUS     a csv's or png's end: the path written, else the error
  list 0 SIZE                  the installed distributions, "NAME VERSION" a line, by name
  files 0 SIZE                 the files under HOME and FILE's folder, a path a line
  loading 0 SIZE               the package that warm loads; none: it has ended, or Python is up

A cell's last expression is shown, unless the cell ends with ";", and so is
what show(value) is given. At a cell's end each open pyplot figure is shown
and closed; plt.show() shows them at once.
"""
import ast, builtins, dataclasses, importlib, importlib.metadata, importlib.util, json, linecache, os, queue, re, shlex
import signal, subprocess, sys, threading, time, tomllib, traceback, types, warnings

path = os.path.abspath(sys.argv[1])

# The app's pipes are the protocol's. The cells' standard input is empty, and
# what reaches their descriptors 1 and 2 (a C library, a program they run)
# comes back as their output.
requests = os.fdopen(os.dup(0), "rb")
messages = os.dup(1)
empty = os.open(os.devnull, os.O_RDONLY)
os.dup2(empty, 0)
os.close(empty)
written, writer = os.pipe()
os.dup2(writer, 1)
os.dup2(writer, 2)
os.close(writer)

outgoing = queue.Queue()
cell = 0  # The running cell's number, which its output carries.
width = 0  # The transcript's width in pixels, which no figure exceeds; 0 for none.
density = 1  # How many of the page's pixels are one of the window's: a figure has as many more.
interruptible = False  # Whether a cell runs: elsewhere an interrupt would cut a message, or leave a package half imported.
asked = stopped = 0  # The last cell sent, and the last one sent before an interrupt.


def send(kind, number, payload=b"", *arguments):
    """Queues a frame; one thread writes them all, so a KeyboardInterrupt never cuts one."""
    if isinstance(payload, str):
        payload = payload.encode("utf-8", "replace")
    header = " ".join(map(str, (kind, number, len(payload), *arguments)))
    outgoing.put(header.encode() + b"\n" + payload)


def write_frames():
    while True:
        frame = memoryview(outgoing.get())
        while frame:
            frame = frame[os.write(messages, frame):]


class Output:
    """sys.stdout or sys.stderr: text in frames, sent a line at a time."""

    def __init__(self, kind, descriptor):
        self.kind, self.descriptor, self.parts, self.lock = kind, descriptor, [], threading.Lock()
        self.encoding, self.errors = "utf-8", "replace"

    def write(self, text):
        with self.lock:
            self.parts.append(text)
            line = "\n" in text or len(self.parts) > 256
        if line:
            self.flush()
        return len(text)

    def flush(self):
        with self.lock:
            text, self.parts = "".join(self.parts), []
        if text:
            send(self.kind, cell, text)

    def writelines(self, lines):
        for line in lines:
            self.write(line)

    def fileno(self):
        return self.descriptor

    def isatty(self):
        return False

    def writable(self):
        return True


def forward():
    while data := os.read(written, 65536):
        send("out", cell, data)


def flush():
    sys.stdout.flush()
    sys.stderr.flush()


# Values.

tables = {}
shown_tables = 0


def show(*values):
    """Shows each value in the transcript, as a cell's last expression is."""
    for value in values:
        display(value)


def display(value):
    if value is None:
        return
    flush()
    pandas = sys.modules.get("pandas")
    figure = sys.modules.get("matplotlib.figure")
    if pandas and isinstance(value, (pandas.DataFrame, pandas.Series)):
        show_table(value)
    elif figure and isinstance(value, figure.Figure):
        show_figure(value)
    elif matplotlib_object(value) or isinstance(value, list) and value and all(map(matplotlib_object, value)):
        pass  # What a plotting call returns (axes, lines, bars): its figure is shown at the cell's end.
    else:
        text = repr(value)
        send("value", cell, text if len(text) <= 100_000 else text[:100_000] + "\n[the rest of a long repr is not shown]")


def matplotlib_object(value):
    return type(value).__module__.startswith("matplotlib.")


def show_figure(figure):
    from matplotlib.backends.backend_agg import FigureCanvasAgg
    canvas = figure.canvas if isinstance(figure.canvas, FigureCanvasAgg) else FigureCanvasAgg(figure)
    # Wider than the transcript, it is drawn as wide as the transcript, at a
    # lower DPI, so that the app shows Agg's pixels unscaled. Below 70 % of
    # its DPI its text is too small to read: there it gets fewer inches.
    dpi, size = figure.dpi, figure.get_size_inches()
    fits = min(dpi, width / size[0]) if width else dpi
    readable = max(fits, 0.7 * dpi)
    figure.set_size_inches(size * fits / readable, forward=False)
    figure.set_dpi(readable * density)
    for axes in figure.axes:
        legend_beside(axes)
    try:
        with warnings.catch_warnings():
            # What the style's layout cannot place stays where it is: the cell asked for no layout.
            warnings.filterwarnings("ignore", "(?i).*tight.layout")
            canvas.draw()
        pixels = canvas.buffer_rgba()
        # A file in the shared filesystem is faster than the pipe for a figure's
        # megabytes: 5 ms against 150 ms for 1.6 MB (measured in Chrome).
        name = f"/tmp/kernel-{os.getpid()}-{time.monotonic_ns()}.rgba"
        with open(name, "wb") as file:
            file.write(pixels)
    finally:
        figure.set_dpi(dpi)
        figure.set_size_inches(size, forward=False)
    send("figure", cell, name, pixels.shape[1], pixels.shape[0])
    pyplot = sys.modules.get("matplotlib.pyplot")
    if pyplot:
        pyplot.close(figure)


def legend_beside(axes):
    """A legend Matplotlib may place where it likes stands beside its plot, never on its lines."""
    legend = axes.get_legend()
    if legend and getattr(legend, "_loc", None) == 0:  # "best"
        legend.set_loc("upper left")
        legend.set_bbox_to_anchor((1.01, 1), axes.transAxes)
        legend.set_alignment("left")


def show_figures():
    """Each open pyplot figure with axes, then closes them all."""
    pyplot = sys.modules.get("matplotlib.pyplot")
    if not pyplot:
        return
    flush()
    for number in pyplot.get_fignums():
        figure = pyplot.figure(number)
        if figure.axes:
            show_figure(figure)
    pyplot.close("all")


class Table:
    def __init__(self, frame):
        self.frame, self.sort, self.order = frame, 0, None


def show_table(value):
    global shown_tables
    pandas = sys.modules["pandas"]
    frame = value.to_frame() if isinstance(value, pandas.Series) else value
    shown_tables += 1
    tables[shown_tables] = Table(frame)
    index = frame.index
    columns = [(name, index.get_level_values(level).dtype) for level, name in enumerate(index.names)]
    columns += list(zip(frame.columns, frame.dtypes))
    send("table", cell, "".join(f"{clean('' if name is None else name)} {kind.kind}\n"
                                for name, kind in columns), shown_tables, len(frame))


def clean(value):
    return str(value).replace("\t", " ").replace("\r", " ").replace("\n", " ")


def texts(values):
    """A page's column as pandas prints it: its decimals, dates and NaN."""
    try:
        from pandas.io.formats.format import format_array
        return [clean(text.strip()) for text in format_array(getattr(values, "_values", values), None)]
    except Exception:  # The formatter is pandas' own, not its API: then each value's text.
        return [clean(value) for value in values]


def column(frame, number):
    levels = frame.index.nlevels
    return frame.index.get_level_values(number) if number < levels else frame.iloc[:, number - levels]


def sorted_positions(frame, sort):
    pandas = sys.modules["pandas"]
    values = pandas.Series(column(frame, abs(sort) - 1)).reset_index(drop=True)
    try:
        ordered = values.sort_values(ascending=sort > 0, kind="stable", na_position="last")
    except TypeError:  # Values of several types: by their text.
        ordered = values.astype(str).sort_values(ascending=sort > 0, kind="stable")
    return ordered.index.to_numpy()


def rows(number, offset, count, sort):
    table = tables.get(number)
    if table is None:
        return send("rows", number, "", offset, 0)
    frame = table.frame
    if sort != table.sort:
        # One order kept a table: a frame's size does not matter for paging.
        table.order = sorted_positions(frame, sort) if sort else None
        table.sort = sort
    offset = max(0, min(offset, len(frame)))
    positions = table.order[offset:offset + count] if table.order is not None else range(offset, min(len(frame), offset + count))
    page = frame.iloc[positions]
    cells = [texts(column(page, index)) for index in range(page.index.nlevels + page.shape[1])]
    text = "".join("\t".join(row) + "\n" for row in zip(*cells))
    send("rows", number, text, offset, len(page))


def save(kind, number, arguments, payload):
    """A table as CSV, or a figure's pixels as a PNG, for the app to offer as a download."""
    try:
        if kind == b"csv":
            destination = payload
            tables[number].frame.to_csv(destination)
        else:
            source, destination = payload.split("\n")
            from PIL import Image
            with open(source, "rb") as file:
                Image.frombytes("RGBA", tuple(map(int, arguments)), file.read()).save(destination)
        send("saved", number, destination, 0)
    except Exception as error:
        send("saved", number, f"{type(error).__name__}: {error}", 1)


# pyplot: figures go to the transcript. Matplotlib's backend is set as it is
# imported: the module below, which only this process has.

backend = "kernel_figures"

# A figure's look: the window's, so that it stands in the results as the text does. The colours of
# its series are told apart on this ground with a colour vision deficiency too, in this order.
# plt.style.use("default") gives Matplotlib's own.
font = "/usr/share/fonts/IosevkaTerm-SemiBold.ttf"
ground, line, words, bright = "#262626", "#45453f", "#a8a397", "#faf6ec"
series = ["#be991a", "#4f8fdf", "#d95f4a", "#25a07f", "#9a78e0", "#cf6a2a", "#c65a96", "#6d9a35"]
# Not constrained_layout: kiwisolver ends Python in Dolly (its methods without arguments take one of the two that CPython passes).
style = {
    "figure.autolayout": True, "figure.facecolor": ground, "axes.facecolor": ground, "savefig.facecolor": ground,
    "axes.edgecolor": line, "axes.spines.top": False, "axes.spines.right": False, "axes.spines.left": False,
    "axes.grid": True, "axes.grid.axis": "y", "axes.axisbelow": True, "grid.color": "#3a3a36", "grid.linewidth": 1,
    "xtick.color": line, "ytick.color": line, "xtick.labelcolor": words, "ytick.labelcolor": words, "ytick.major.size": 0,
    "axes.labelcolor": words, "text.color": bright, "axes.titlecolor": bright, "axes.titlelocation": "left",
    "axes.titlesize": 12, "axes.titlepad": 14, "font.size": 10.5, "lines.linewidth": 2, "lines.solid_capstyle": "round",
    "legend.frameon": True, "legend.facecolor": ground, "legend.edgecolor": ground, "legend.framealpha": 0.9, "patch.edgecolor": ground, "axes.prop_cycle": "cycler('color', %r)" % series,
}


class Figures:
    def find_spec(self, name, search, target=None):
        if name == backend:
            return importlib.util.spec_from_loader(name, self)
        if name != "matplotlib":
            return None
        sys.meta_path.remove(self)
        spec = importlib.util.find_spec(name)
        sys.meta_path.insert(0, self)
        load = spec.loader.exec_module

        def exec_module(module):
            load(module)
            module.use("module://" + backend)
            module.rcParams.update(style)
            if os.path.exists(font):
                from matplotlib import font_manager
                fonts = font_manager.fontManager
                fonts.addfont(font)
                # Its one weight for a normal and a bold text, or each figure says it lacks them.
                entry = fonts.ttflist.pop()
                fonts.ttflist += [dataclasses.replace(entry, weight=weight) for weight in (400, 700)]
                module.rcParams["font.family"] = entry.name
        spec.loader.exec_module = exec_module
        return spec

    def create_module(self, spec):
        return None

    def exec_module(self, module):
        from matplotlib.backends.backend_agg import FigureCanvasAgg
        module.FigureCanvas = FigureCanvasAgg
        module.show = lambda *arguments, **keywords: show_figures()


# Cells.

def run(number, source, line, shown, thousandths):
    global cell, interruptible, width, density
    cell, width, density = number, shown, thousandths / 1000
    started, status = time.monotonic(), 0
    try:
        interruptible = True
        # A cell waits for the pip line's install: its imports would read the files amy and pip
        # are still writing and keep the modules they half loaded (SciPy's, failing on each retry).
        not_installing.wait()
        if number <= stopped:
            raise KeyboardInterrupt
        # Lines are FILE's, in tracebacks too, as it was saved for the run.
        source = "\n" * (line - 1) + source
        linecache.checkcache(path)
        tree = ast.parse(source, path)
        last = tree.body[-1] if tree.body and isinstance(tree.body[-1], ast.Expr) else None
        if last and not source.rstrip().endswith(";"):
            tree.body.pop()
        else:
            last = None
        exec(compile(tree, path, "exec"), namespace)
        if last:
            display(eval(compile(ast.Expression(last.value), path, "eval"), namespace))
        show_figures()
        interruptible = False
    except BaseException as error:
        interruptible = False
        status = 2 if isinstance(error, KeyboardInterrupt) else 1
        flush()
        trace = error.__traceback__
        while trace and trace.tb_frame.f_code.co_filename == __file__:
            trace = trace.tb_next
        last = trace
        while last and last.tb_next:
            if last.tb_next.tb_frame.f_code is interrupt.__code__:
                last.tb_next = None
            last = last.tb_next
        send("error", number, "".join(traceback.format_exception(type(error), error, trace)))
    finally:
        flush()
        send("done", number, b"", status, round((time.monotonic() - started) * 1000))


# Loading what FILE imports before a cell asks for it: pandas and Matplotlib take many seconds.

def imported():
    """The installed packages' modules FILE imports, as it names them."""
    try:
        with open(path, encoding="utf-8") as file:
            tree = ast.parse(file.read())
    except (OSError, SyntaxError, ValueError):
        return []
    found = {}
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            found.update((alias.name, None) for alias in node.names)
        elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
            found[node.module] = None
    # Not FILE's neighbours: they run when a cell says so.
    packages = importlib.metadata.packages_distributions()
    return [name for name in found if name.partition(".")[0] in packages]


def warm():
    names = imported()
    if "pandas" in names and "matplotlib.pyplot" in names:
        names.append("pandas.plotting._matplotlib")  # What a frame's plot() imports.
    for name in names:
        # What an install is still writing is not imported: run() says why.
        if not work.empty() or not not_installing.is_set():
            break
        send("loading", 0, name.partition(".")[0])
        try:
            importlib.import_module(name)
        except Exception:
            pass  # The cell that imports it says why.
    send("loading", 0)


def interrupt(*signalled):
    if interruptible:
        raise KeyboardInterrupt


def serve():
    signal.signal(signal.SIGINT, interrupt)
    send("loading", 0)
    while True:
        try:
            wanted = work.get()
            if wanted:
                run(*wanted)
            else:
                warm()
        except KeyboardInterrupt:
            pass  # Its cell's end is sent.


# pip.

not_installing = threading.Event()
not_installing.set()
# Options of pip install that take a value, which is no requirement.
valued = {"-r", "--requirement", "-c", "--constraint", "-e", "--editable", "-t", "--target", "--platform",
          "--python-version", "--implementation", "--abi", "--root", "--prefix", "--src", "--upgrade-strategy",
          "--progress-bar", "--root-user-action", "--report", "-i", "--index-url", "--extra-index-url", "-f",
          "--find-links", "-C", "--config-settings", "--no-binary", "--only-binary", "--log", "--proxy",
          "--retries", "--timeout", "--exists-action", "--trusted-host", "--cert", "--client-cert",
          "--cache-dir", "--python", "--keyring-provider", "--use-feature", "--use-deprecated", "--group"}
requirement_pattern = re.compile(r"([A-Za-z0-9][A-Za-z0-9._-]*)\s*(\[[^\]]*\])?\s*([<>=!~;].*)?")


def canonical(name):
    return re.sub(r"[-_.]+", "-", name).lower()


def requirement_name(text):
    match = requirement_pattern.fullmatch(text.strip())
    return canonical(match[1]) if match else None


def requirements(words):
    """The requirements among pip install's arguments: no option, option's value, file or URL."""
    found, skip = [], False
    for word in words:
        if skip:
            skip = False
        elif word.startswith("-"):
            skip = word in valued
        elif requirement_name(word):
            found.append(word)
    return found


def home_files():
    """The files under HOME and FILE's folder, hidden ones and caches aside, by path."""
    found = set()
    for top in {os.path.expanduser("~"), os.path.dirname(path)}:
        for folder, folders, names in os.walk(top):
            folders[:] = [name for name in folders if not name.startswith(".") and name != "__pycache__"]
            found.update(os.path.join(folder, name) for name in names if not name.startswith("."))
    return sorted(found)


def distributions():
    """Each installed distribution, its name as it gives it and its version, by name."""
    found = {}
    for distribution in importlib.metadata.distributions():
        if name := distribution.metadata["Name"]:
            found.setdefault(canonical(name), (name, distribution.version))
    return sorted(found.values(), key=lambda item: item[0].lower())


def installed():
    return {canonical(name): version for name, version in distributions()}


# pip's warnings that Python has no ssl module, which read as errors: HTTPS goes through the
# page's broker instead. The block says so once.
NO_SSL = (b"WARNING: Disabling truststore since ssl support is missing\n",
          b"WARNING: pip is configured with locations that require TLS/SSL, however the ssl module in Python is not available.\n")
SSL_NOTE = b"pip: this Python has no ssl module; its HTTPS goes through the page's broker\n"


def stream(command):
    """Runs a command, its output the pip block's; its status."""
    try:
        child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except OSError as error:
        send("pip", 0, f"{command[0]}: {error}\n")
        return 127
    noted = False
    while data := child.stdout.read1(65536):
        for warning in NO_SSL:
            if warning in data:
                data = data.replace(warning, b"" if noted else SSL_NOTE)
                noted = True
        send("pip", 0, data)
    return child.wait()


def refused(words):
    """Whether the page's HTTP policy refuses the index pip asked: pip says only that it found nothing."""
    if "--no-index" in words:
        return False
    index = "https://pypi.org/simple/"
    for option in ("-i", "--index-url"):
        if option in words[:-1]:
            index = words[words.index(option) + 1]
    import urllib.error, urllib.request
    try:
        urllib.request.urlopen(urllib.request.Request(index, method="HEAD"), timeout=30).close()
    except urllib.error.URLError as error:
        return isinstance(error.reason, PermissionError)
    except Exception:
        return False
    return False


def amy_python_package(name):
    """Whether amy's index has NAME as a Python package, one of demos/python's recipes."""
    try:
        answer = subprocess.run(["amy", "info", name], capture_output=True, text=True)
    except OSError:
        return False
    return answer.returncode == 0 and "\nINSTALL /demos/python/" in answer.stdout


def pip(arguments):
    try:
        words = shlex.split(arguments)
        wanted = requirements(words)
        before = installed()
        status = 0
        for name in dict.fromkeys(map(requirement_name, wanted)):
            if name not in before and amy_python_package(name):
                send("pip", 0, f"amy install {name}\n")
                status = stream(["amy", "install", name])
                if status:
                    break
        if status == 0:
            status = stream([sys.executable, "-m", "pip", "install", *words])
        importlib.invalidate_caches()
        after = installed()
        notes = []
        if status == 0:
            listed = {requirement_name(text) for text in script_dependencies()}
            added = [text for text in wanted if requirement_name(text) not in listed and requirement_name(text) in after]
            if added:
                send("require", 0, "".join(json.dumps(text) + "\n" for text in added))
            loaded = {canonical(name) for module, names in importlib.metadata.packages_distributions().items()
                      if module in sys.modules for name in names}
            changed = sorted(name for name in after if name in before and before[name] != after[name] and name in loaded)
            if changed:
                notes.append(f"Restart to use the new version of {', '.join(changed)}.")
        elif refused(words):
            notes.append("This page's HTTP policy does not admit pip's index.")
        send("pipdone", 0, " ".join(notes), status)
    except Exception as error:
        send("pipdone", 0, f"pip install: {error}", 1)
    finally:
        not_installing.set()


# PEP 723: the script block's dependencies.

block_pattern = re.compile(r"(?m)^# /// (?P<type>[a-zA-Z0-9-]+)$\s(?P<content>(^#(| .*)$\s)+)^# ///$")


def script_dependencies():
    try:
        with open(path, encoding="utf-8") as file:
            text = file.read()
    except OSError:
        return []
    for match in block_pattern.finditer(text):
        if match["type"] == "script":
            content = "".join(line[2:] if line.startswith("# ") else line[1:]
                              for line in match["content"].splitlines(keepends=True))
            try:
                return [str(text) for text in tomllib.loads(content).get("dependencies", [])]
            except tomllib.TOMLDecodeError:
                return []
    return []


def missing():
    versions = installed()
    absent = []
    for text in script_dependencies():
        name = requirement_name(text)
        if name and name not in versions:
            absent.append(text)
        elif name:
            try:
                from packaging.requirements import Requirement
                if not Requirement(text).specifier.contains(versions[name], prereleases=True):
                    absent.append(text)
            except Exception:
                pass
    return absent


# Requests.

def read_requests():
    global asked, stopped
    while header := requests.readline():
        kind, number, size, *arguments = header.split()
        number, payload = int(number), requests.read(int(size))
        if kind == b"run":
            asked = number
            work.put((number, payload.decode("utf-8", "replace"), int(arguments[0]), int(arguments[1]) if arguments[1:] else 0,
                      int(arguments[2]) if arguments[2:] else 1000))
        elif kind == b"rows":
            try:
                rows(number, *map(int, arguments))
            except Exception as error:
                send("rows", number, f"{type(error).__name__}: {error}\n", int(arguments[0]), 0)
        elif kind == b"interrupt":
            stopped = asked
            if interruptible:
                import _thread
                _thread.interrupt_main()
        elif kind == b"pip" and not_installing.is_set():
            not_installing.clear()
            threading.Thread(target=pip, args=(payload.decode(),), daemon=True).start()
        elif kind == b"warm":
            work.put(None)
        elif kind == b"forget":
            tables.clear()
        elif kind == b"files":
            send("files", 0, "".join(name + "\n" for name in home_files()))
        elif kind == b"list":
            # What any install since brought, the shell's and a cell's pip among them.
            importlib.invalidate_caches()
            send("list", 0, "".join(f"{name} {version}\n" for name, version in distributions()))
        elif kind in (b"csv", b"png"):
            save(kind, number, arguments, payload.decode())
    os._exit(0)


# The cells run in a module of their own, __main__, as a script's lines do,
# from FILE's directory, with show() beside the builtins.
main = types.ModuleType("__main__")
main.__file__ = path
main.__builtins__ = builtins
main.show = show
namespace = main.__dict__
sys.modules["__main__"] = main
sys.argv = [path]
sys.path[0] = os.path.dirname(path)
os.chdir(sys.path[0])
sys.meta_path.insert(0, Figures())
sys.stdout, sys.stderr = Output("out", 1), Output("err", 2)
work = queue.Queue()
for target in (write_frames, forward, read_requests):
    threading.Thread(target=target, daemon=True).start()
if absent := missing():
    send("missing", 0, "".join(text + "\n" for text in absent))
serve()
