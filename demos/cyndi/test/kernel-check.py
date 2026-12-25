"""kernel.py over its pipes, with no window: python3 kernel-check.py KERNEL.

Runs cells and checks each message the kernel sends: output, values, errors with
the file's lines, tables and their rows, figures, an interrupt that keeps the
variables, the PEP 723 block, the packages the file imports loaded ahead, whole through an interrupt, the files download offers, pip installing a wheel the check makes, which
a cell sent during the install waits for and imports with no restart, and pip refused PyPI:
run it on a page whose HTTP policy does not admit pypi.org (cyndi-browser.mjs's). Prints
KERNEL-CHECK-OK.
"""
import os, signal, subprocess, sys, time, zipfile

kernel = sys.argv[1]
directory = "/tmp/kernel-check"
os.makedirs(f"{directory}/wheels", exist_ok=True)
notebook = f"{directory}/explore.py"
with open(notebook, "w") as file:
    file.write("# /// script\n# dependencies = [\n#   \"numpy\",\n#   \"numpy>=99\",\n#   \"no-such-package-anywhere\",\n# ]\n# ///\nimport os, numpy.linalg\n")


def wheel(version, value):
    """A wheel of the package checkwheel, whose VALUE is value."""
    name = f"{directory}/wheels/checkwheel-{version}-py3-none-any.whl"
    info = f"checkwheel-{version}.dist-info"
    with zipfile.ZipFile(name, "w") as archive:
        archive.writestr("checkwheel/__init__.py", f"VALUE = {value}\n")
        archive.writestr(f"{info}/METADATA", f"Metadata-Version: 2.1\nName: checkwheel\nVersion: {version}\n")
        archive.writestr(f"{info}/WHEEL", "Wheel-Version: 1.0\nGenerator: check\nRoot-Is-Purelib: true\nTag: py3-none-any\n")
        archive.writestr(f"{info}/top_level.txt", "checkwheel\n")
        archive.writestr(f"{info}/RECORD", "")


wheel("1.0", 7)


def start(path=notebook):
    global child
    child = subprocess.Popen([sys.executable, kernel, path], stdin=subprocess.PIPE, stdout=subprocess.PIPE)


def request(kind, number=0, payload=b"", *arguments):
    if isinstance(payload, str):
        payload = payload.encode()
    child.stdin.write(" ".join(map(str, (kind, number, len(payload), *arguments))).encode() + b"\n" + payload)
    child.stdin.flush()


def message():
    kind, number, size, *arguments = child.stdout.readline().decode().split()
    return kind, int(number), arguments, child.stdout.read(int(size))


def expect(kind):
    got = message()
    assert got[0] == kind, (kind, got)
    return got


cells = 0


def run(source, line=1, width=0):
    """Runs a cell; its messages up to its end, and its status."""
    global cells
    cells += 1
    request("run", cells, source, line, width)
    seen = []
    while True:
        kind, number, arguments, payload = message()
        assert number == cells or kind not in ("out", "err", "value", "error", "done"), (kind, number)
        if kind == "done":
            return seen, int(arguments[0])
        seen.append((kind, arguments, payload))


def texts(seen, kind):
    return "".join(payload.decode() for got, _, payload in seen if got == kind)


# An interrupt stops the cells sent before it, those that wait too, also while Python starts; not the next one.
def stopped(sources, pause):
    global cells
    first = cells + 1
    for source in sources:
        cells += 1
        request("run", cells, source, 1)
    time.sleep(pause)
    request("interrupt")
    ends = {}
    while cells not in ends:
        kind, number, arguments, _ = message()
        if kind == "done":
            ends[number] = arguments[0]
    assert list(ends) == list(range(first, cells + 1)) and list(ends.values())[1:] == ["2"] * (len(sources) - 1), ends
    seen, status = run("1 + 1")
    assert status == 0 and texts(seen, "value") == "2", seen


# While a package loads, an interrupt waits for its end: broken off, pandas and Matplotlib stay half imported.
charts = f"{directory}/charts.py"
with open(charts, "w") as file:
    file.write("import pandas, matplotlib.pyplot\n")
for name, pause in ((b"pandas", 0), (b"pandas", 0.1), (b"matplotlib", 0), (b"matplotlib", 0.05)):
    cells = 1
    start(charts)
    request("warm")
    while (got := message())[0] != "loading" or got[3] != name:
        pass
    request("run", 1, "while True: pass", 1)
    time.sleep(pause)
    request("interrupt")
    child.send_signal(signal.SIGINT)
    while (got := message())[0] != "done":
        pass
    assert got[1:3] == (1, got[2]) and got[2][0] == "2", got
    seen, status = run("import pandas, matplotlib.pyplot\npandas.DataFrame({'a': [1, 2]}).plot();")
    assert status == 0 and [kind for kind, _, _ in seen] == ["figure"], (name, pause, seen)
    child.kill()
    child.wait()

cells = 0
start()
stopped(["x = 41", "while True: pass", "while True: pass"], 0)
stopped(["x = 41", "while True: pass", "while True: pass"], 1)
child.kill()
child.wait()

cells = 0
start()
timings = []
started = time.monotonic()
kind, _, _, payload = expect("missing")
assert payload.decode().splitlines() == ["numpy>=99", "no-such-package-anywhere"], payload
assert expect("loading")[3] == b""  # Python is up.
timings.append(f"start {time.monotonic() - started:.2f}")

request("warm")
assert [expect("loading")[3], expect("loading")[3]] == [b"numpy", b""]
seen, status = run('x = 41\nprint("hello")\nx + 1')
assert status == 0 and texts(seen, "out") == "hello\n" and texts(seen, "value") == "42", seen
seen, status = run("x + 1;")
assert status == 0 and not seen, seen
seen, status = run("x = 41\n\n1 / 0", 10)
error = texts(seen, "error")
assert status == 1 and f'File "{notebook}", line 12' in error and "ZeroDivisionError" in error and "kernel.py" not in error, error
seen, status = run("def (", 20)
assert status == 1 and "SyntaxError" in texts(seen, "error") and "line 20" in texts(seen, "error"), seen
seen, status = run('import os\nos.write(1, b"raw\\n")\nos.system("echo from-a-child")\nshow("shown")\nprint("after");')
assert status == 0 and texts(seen, "value") == "'shown'", seen
# Output that bypasses sys.stdout comes back as it is read: before the cell's end or after it.
raw = texts(seen, "out")
while "raw\n" not in raw or "from-a-child\n" not in raw:
    kind, number, _, payload = message()
    assert (kind, number) == ("out", cells), (kind, number)
    raw += payload.decode()
seen, status = run("input()")
assert status == 1 and "EOFError" in texts(seen, "error"), seen

started = time.monotonic()
seen, status = run('import pandas as pd\nframe = pd.DataFrame({"a": [3, 1, 2], "b": ["x", "y\\tz", None]})\nframe')
timings.append(f"pandas {time.monotonic() - started:.2f}")
(kind, (table, length), payload), = seen
assert status == 0 and kind == "table" and length == "3" and payload == b" i\na i\nb O\n", seen


def rows(table, offset, count, sort):
    request("rows", int(table), b"", offset, count, sort)
    return expect("rows")[3].decode()


# Cells as pandas prints them: a tab in one written \t, a missing string NaN.
assert (got := rows(table, 0, 10, 0)) == "0\t3\tx\n1\t1\ty\\tz\n2\t2\tNaN\n", got
assert (got := rows(table, 1, 10, 2)) == "2\t2\tNaN\n0\t3\tx\n", got
assert (got := rows(table, 0, 1, -2)) == "0\t3\tx\n", got

started = time.monotonic()
seen, status = run("import matplotlib.pyplot as plt\nplt.plot([1, 3, 2])\nplt.show()\nprint('after')\nplt.bar([1], [2])")
timings.append(f"pyplot {time.monotonic() - started:.2f}")
assert status == 0 and [kind for kind, _, _ in seen] == ["figure", "out", "figure"], seen
figures = [(payload.decode(), *arguments) for kind, arguments, payload in seen if kind == "figure"]
for name, width, height in figures:
    assert os.path.getsize(name) == int(width) * int(height) * 4 and (width, height) == ("640", "480"), figures
# Exports: a figure's pixels as a PNG, a table as CSV.
request("png", 0, f"{figures[0][0]}\n{directory}/figure.png", 640, 480)
assert (got := expect("saved"))[2] == ["0"] and got[3].decode() == f"{directory}/figure.png", got
with open(f"{directory}/figure.png", "rb") as file:
    assert file.read(8) == b"\x89PNG\r\n\x1a\n"
request("csv", int(table), f"{directory}/frame.csv")
assert (got := expect("saved"))[2] == ["0"], got
with open(f"{directory}/frame.csv") as file:
    assert file.read() == ",a,b\n0,3,x\n1,1,y\tz\n2,2,\n", got
seen, status = run("import matplotlib.pyplot as plt\nplt.get_backend()")
assert status == 0 and "kernel_figures" in texts(seen, "value"), seen
# A legend with no place of its own stands beside the plot; one with a place stays there.
run("beside, (one, two) = plt.subplots(1, 2)\nfor axes in one, two: axes.plot([1, 2], label='a')\none.legend(); two.legend(loc='lower left');")
seen, status = run("[bool(axes.get_legend().get_window_extent().x0 > axes.get_window_extent().x1) for axes in (one, two)]")
assert texts(seen, "value") == "[True, False]", seen
# A figure wider than the transcript is drawn as wide as it, its shape kept.
seen, status = run("plt.plot([1, 2])", width=320)
assert [arguments for kind, arguments, _ in seen if kind == "figure"] == [["320", "240"]], seen
# The style lays a figure out: axes placed by hand stay where they are, and it says nothing of them; the cell's warnings show.
for source in ("plt.figure(figsize=(1, 1)).add_axes((0, 0, 1, 1));", "plt.colorbar(plt.imshow([[1, 2]]), cax=plt.gcf().add_axes((0.9, 0.1, 0.03, 0.8)));",
               "plt.subplots(2, 2);", "plt.figure(figsize=(0.4, 0.4)).add_subplot().set_title('a long title');"):
    seen, status = run(source)
    assert status == 0 and [kind for kind, _, _ in seen] == ["figure"], (source, seen)
seen, status = run("import warnings\nwarnings.warn('mine')")
assert "UserWarning: mine" in texts(seen, "err"), seen
request("list")
assert any(line.startswith("numpy ") for line in expect("list")[3].decode().splitlines())
# The files download offers: beside the file (frame.csv, saved above), hidden ones aside.
request("files")
offered = expect("files")[3].decode().splitlines()
assert f"{directory}/frame.csv" in offered and not any("/." in name for name in offered), offered

started = time.monotonic()
seen, status = run('import numpy as np\nbig = pd.DataFrame({"v": np.random.default_rng(0).random(2_000_000)})\nbig')
(_, (big, _), _), = seen
low = [float(line.split("\t")[1]) for line in rows(big, 0, 3, 2).splitlines()]
high = [float(line.split("\t")[1]) for line in rows(big, 0, 3, -2).splitlines()]
assert low == sorted(low) and high == sorted(high, reverse=True) and low[0] < 0.001 and high[0] > 0.999, (low, high)
timings.append(f"2M rows and both sorts {time.monotonic() - started:.2f}")

request("run", cells + 1, "while True: pass", 1)
cells += 1
time.sleep(0.5)
started = time.monotonic()
request("interrupt")
while (got := message())[0] != "done":
    assert got[0] == "error" and b"explore.py" in got[3] and b"kernel.py" not in got[3], got
assert got[2][0] == "2", got
timings.append(f"interrupt {time.monotonic() - started:.3f}")
seen, status = run("x")
assert texts(seen, "value") == "41", seen

request("forget")
assert rows(table, 0, 10, 0) == ""

started = time.monotonic()
request("pip", 0, f"--no-index --find-links {directory}/wheels checkwheel")
# A cell sent while the install runs waits for its end, then imports what it installed.
seen, status = run("import checkwheel\ncheckwheel.VALUE")
timings.append(f"pip {time.monotonic() - started:.2f}")
assert [arguments for kind, arguments, _ in seen if kind == "pipdone"] == [["0"]], seen
assert ("require", [], b'"checkwheel"\n') in seen, seen
# pip's warnings of no ssl module, at most one line that explains them.
said = b"".join(payload for kind, _, payload in seen if kind == "pip")
assert b"truststore" not in said and b"TLS/SSL" not in said and said.count(b"ssl module") <= 1, said
assert status == 0 and texts(seen, "value") == "7", seen
wheel("2.0", 8)
request("pip", 0, f"--no-index --find-links {directory}/wheels --upgrade checkwheel")
while (got := message())[0] != "pipdone":
    pass
assert got[2] == ["0"] and b"Restart" in got[3] and b"checkwheel" in got[3], got
started = time.monotonic()
request("pip", 0, "--index-url https://pypi.org/simple --retries 0 humanize")
while (got := message())[0] != "pipdone":
    pass
assert got[2] != ["0"] and b"policy" in got[3], got
timings.append(f"a refused pip {time.monotonic() - started:.2f}")

child.stdin.close()
assert child.wait() == 0
print("KERNEL-CHECK-OK", ", ".join(timings))
