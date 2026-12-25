"""What enya finds as a name is typed: the open windows, the applications that are here, and what amy
can fetch; ranked, the best first. It only reads files, which `start` and cher write:

- /tmp/cher/state, cher's windows;
- /usr/share/applications/*.desktop, the applications installed (freedesktop's desktop entries);
- /tmp/enya/.list, .applications, .own: what `amy list` and `amy applications` last said, and the
  packages that are the image's own, which amy does not remove;
- /usr/share/cher/apps, how a package's program is opened and the megabytes it fetches, and
  /usr/share/amy-categories/categories, packages' names, where an image has them;
- /tmp/enya/PACKAGE, what amy says while it installs the package or takes it away, and
  PACKAGE.failed once that failed.
"""

from std.os import getenv, listdir
from std.os.path import isdir

comptime ICONS = "/usr/share/amy-categories/icons"
comptime OWN_ICONS = "/usr/share/enya/icons"  # Those that amy's categories lack.
comptime WINDOW = 0  # An open window,
comptime HERE = 1  # an application that is installed,
comptime TOOL = 2  # an installed package without one,
comptime APART = 3  # a program that amy can fetch,
comptime PACKAGE = 4  # any other package,
comptime FILE = 5  # a file or folder of the person's.
comptime DEEP = 3  # Folders looked into for those, one in the other,
comptime MANY = 500  # and how many are kept.


@fieldwise_init
struct Entry(Copyable, Movable):
    var kind: Int
    var name: String
    var about: String  # What it is, in a line; of a window, where it is.
    var command: String  # What opens it; "" a terminal that has it. Of a window, its number; of a file, its path.
    var package: String  # The package that brings it, "" where none is known.
    var install: String  # What amy installs first, a blank between.
    var megabytes: Int  # What that fetches; -1 unknown,
    var unpacked: Int  # and once unpacked, which amy counts.
    var page: Bool  # It takes the whole page until it is quit.
    var removable: Bool
    var icon: String  # Its picture's file, "" for none.
    var opens: Bool  # It has a window of its own to open, else a terminal that has it.


@fieldwise_init
struct Found(Copyable, Movable):
    var entry: Int
    var places: List[Int]  # Its name's letters that the query matched.
    var score: Int


def lower(byte: UInt8) -> UInt8:
    return byte + 32 if byte >= UInt8(ord("A")) and byte <= UInt8(ord("Z")) else byte


def starts_word(name: Span[UInt8, _], at: Int) -> Bool:
    if at == 0:
        return True
    var before = Int(name[at - 1])
    return before == ord("-") or before == ord("_") or before == ord(".") or before == ord(" ")


def matched(name: String, query: String) -> List[Int]:
    """Where the query's characters fall in the name: all in one run where it holds them so, else
    each the first in order (any case); empty where they do not all."""
    var letters = name.as_bytes()
    var wanted = query.as_bytes()
    var places = List[Int]()
    var whole = name.lower().find(query.lower())
    if whole >= 0:
        for i in range(len(wanted)):
            places.append(whole + i)
        return places^
    for i in range(len(letters)):
        if len(places) < len(wanted) and lower(letters[i]) == lower(wanted[len(places)]):
            places.append(i)
    if len(places) < len(wanted):
        return List[Int]()
    return places^


def score(name: String, places: List[Int]) -> Int:
    """How well the places match, higher better: runs of them, a word's start, a short name."""
    var letters = name.as_bytes()
    var points = 0
    var run = 0
    for n in range(len(places)):
        var at = places[n]
        points += 1
        if n > 0 and at == places[n - 1] + 1:
            run += 1
            points += 2 * run
        else:
            run = 0
        if at == 0:
            points += 8
        elif starts_word(letters, at):
            points += 4
    return points * 100 - len(letters)


def has_word(text: String, word: String) -> Bool:
    """Whether a word of the text begins with the word, any case."""
    var padded = " " + text.lower()
    return padded.find(" " + word) >= 0 or padded.find("-" + word) >= 0 or padded.find("(" + word) >= 0


def lines_of(path: String) -> List[String]:
    """The file's lines; none where there is no file."""
    var lines = List[String]()
    try:
        with open(path, "r") as f:
            for line in f.read().splitlines():
                lines.append(String(line))
    except:
        pass
    return lines^


@fieldwise_init
struct Listed(Copyable, Movable):
    """A package as amy lists it."""

    var name: String
    var installed: Bool
    var about: String


@fieldwise_init
struct Program(Copyable, Movable):
    """A line of cher's apps: how a package's program is opened."""

    var package: String
    var install: String
    var megabytes: Int
    var unpacked: Int
    var page: Bool
    var command: String


struct Finder(Movable):
    var root: String  # Before every path: "" (a test's own folder).
    var entries: List[Entry]
    var query: String
    var found: List[Found]
    var selected: Int
    var packages: Int  # How many amy lists.
    var files: List[Entry]  # The person's, read once.

    def __init__(out self, var root: String = String()):
        self.root = root^
        self.entries = List[Entry]()
        self.query = String()
        self.found = List[Found]()
        self.selected = 0
        self.packages = 0
        self.files = List[Entry]()
        self.look_in(self.root + "/workspace", 1)
        self.look_in(self.root + getenv("HOME", "/home/dolly"), 1)
        self.gather()
        self.find()

    def gather(mut self):
        """Everything there is, read again."""
        self.entries.clear()
        self.windows()
        var listed = List[Listed]()
        for line in lines_of(self.root + "/tmp/enya/.list"):
            var said = line.split(" ", 1)
            if len(said) < 2:
                continue
            var rest = String(said[1].strip())
            var installed = rest.startswith("installed")
            listed.append(Listed(String(said[0]), installed, String(rest.removeprefix("installed" if installed else "-").strip())))
        self.packages = len(listed)
        var own = lines_of(self.root + "/tmp/enya/.own")
        var programs = List[Program]()
        for line in lines_of(self.root + "/usr/share/cher/apps"):
            var said = line.split("|")
            # A program that no package brings is in the list as its own desktop entry.
            if len(said) == 5 and String(said[1]) != "-":
                var size = said[2].split("/")
                var program = Program(String(said[0]), String(said[1]), self.number(String(size[0])), self.number(String(size[len(size) - 1])), said[3] == "page", String(said[4]))
                if said[3] == "page x":  # It can be an X server's window instead of the page.
                    program.command = String("/usr/share/cher/run x ", program.command)
                    program.install += " xorg-server xdotool"
                programs.append(program^)
        var names = List[Tuple[String, String]]()
        for line in lines_of(self.root + "/usr/share/amy-categories/categories"):
            var said = line.split("|")
            if len(said) >= 2:
                names.append((String(said[0].strip()), String(said[1].strip())))
        var words = Dict[String, String]()
        for line in lines_of(self.root + "/usr/share/enya/about"):
            var said = line.split("|", 1)
            if len(said) == 2:
                words[String(said[0])] = String(said[1])
        for ref one in listed:
            if one.name in words:
                one.about = words.get(one.name, one.about)
        # The package each desktop entry comes from: NAME ENTRY.desktop...
        var brings = List[Tuple[String, String]]()
        for line in lines_of(self.root + "/tmp/enya/.applications"):
            var said = line.split(" ")
            for n in range(1, len(said)):
                brings.append((String(said[n]), String(said[0])))
        var icons = List[String]()
        for folder in [ICONS, OWN_ICONS]:
            try:
                for file in listdir(self.root + folder):
                    icons.append(String(self.root, folder, "/", file))
            except:
                pass  # None in this image.
        var known = List[String]()
        self.applications(brings, programs, listed, own, icons, words, known)
        for ref one in listed:
            if one.name in known:
                continue
            var name = one.name
            for ref pair in names:
                if pair[0] == one.name:
                    name = pair[1]
            var entry = Entry(TOOL if one.installed else PACKAGE, name, one.about, String(), one.name, String() if one.installed else one.name, -1, -1, False, one.installed and one.name not in own, icon_of(one.name, icons), False)
            for ref pair in brings:
                entry.opens = entry.opens or pair[1] == one.name
            for ref program in programs:
                if program.package == one.name:
                    entry.opens = True
                    entry.command = program.command
                    entry.page = program.page
                    entry.kind = HERE if one.installed else APART
                    entry.megabytes = program.megabytes
                    entry.unpacked = program.unpacked
                    entry.install = lacking(program.install, listed)
            self.entries.append(entry^)
        for ref file in self.files:
            self.entries.append(file.copy())

    def look_in(mut self, folder: String, depth: Int):
        """The files and folders in the folder, and in its folders; not the hidden ones."""
        try:
            for name in listdir(folder):
                if name.startswith(".") or name == "node_modules" or len(self.files) == MANY:
                    continue
                var path = String(folder, "/", name)
                var inside = isdir(path)
                self.files.append(Entry(FILE, String(name), String("a folder in " if inside else "a file in ", folder), path, String(), String(), 0, 0, False, False, String(), True))
                if inside and depth < DEEP:
                    self.look_in(path, depth + 1)
        except:
            pass  # None there.

    def number(self, text: String) -> Int:
        try:
            return Int(text)
        except:
            return -1

    def windows(mut self):
        """cher's windows, but the focused one, the bar and enya's."""
        for line in lines_of(self.root + "/tmp/cher/state"):
            var said = line.split(" ", 8)
            if len(said) < 9 or String(said[0]) != "window":
                continue
            var flags = String(said[3])
            var title = String(said[8])
            if title == "enya" or title == "bar" or "focused" in flags or "desktop" in flags:
                continue
            var where = String("open, on workspace ", said[2], ", put away" if "minimized" in flags else "")
            self.entries.append(Entry(WINDOW, title, where, String(said[1]), String(), String(), 0, 0, False, False, String(), True))

    def applications(mut self, brings: List[Tuple[String, String]], programs: List[Program], listed: List[Listed], own: List[String], icons: List[String], words: Dict[String, String], mut known: List[String]):
        """The applications the packages declare: each desktop entry's Name, Comment and Exec (its field
        codes, %u and the like, left out), by name. An X program's is opened as cher's apps say."""
        var folder = self.root + "/usr/share/applications"
        var first = len(self.entries)
        var files = List[String]()
        try:
            for file in listdir(folder):
                files.append(String(file))
        except:
            return  # No folder: no applications.
        for file in files:
            if not file.endswith(".desktop"):
                continue
            var name = String()
            var about = String()
            var command = String()
            var hidden = False
            var inside = False  # In its [Desktop Entry] group, not an action's.
            for line in lines_of(String(folder, "/", file)):
                if line.startswith("["):
                    inside = line == "[Desktop Entry]"
                elif not inside:
                    continue
                elif line.startswith("Name="):
                    name = String(line.removeprefix("Name="))
                elif line.startswith("Comment="):
                    about = String(line.removeprefix("Comment="))
                elif line == "NoDisplay=true":
                    hidden = True
                elif line.startswith("Exec="):
                    for word in line.removeprefix("Exec=").split(" "):
                        if word and not word.startswith("%"):
                            command += (" " if command else "") + String(word)
            if hidden or not name or not command:
                continue
            var package = String()
            for ref pair in brings:
                if pair[0] == file:
                    package = pair[1]
            var page = False
            for ref program in programs:
                if program.package == package and (program.page or "/run x " in program.command):
                    command = program.command
                    page = program.page
            var install = String()
            for ref program in programs:
                if program.package == package:
                    install = lacking(program.install, listed)
            var removable = False
            for ref one in listed:
                if one.name == package:
                    removable = package not in own
                    about = one.about if not about or package in words else about
            var at = len(self.entries)
            while at > first and name.lower() < self.entries[at - 1].name.lower():
                at -= 1
            self.entries.insert(at, Entry(HERE, name, about, command, package, install, 0, 0, page, removable, icon_of(package, icons), True))
            if package:
                known.append(package)

    def find(mut self):
        """`found` again for the query. Nothing typed: the windows, then the applications here, then the
        programs that can be fetched. Typed: what its first word matches, best first, in the name, else in
        what it is; at equal names an application before a window of its name, and what is here before
        what is not."""
        self.found.clear()
        var words = self.query.split(" ")
        var wanted = String(words[0]) if len(words) > 0 else String()
        for number in range(len(self.entries)):
            ref entry = self.entries[number]
            var places = List[Int]()
            var points = 0
            if not self.query:
                if entry.kind == TOOL or entry.kind == PACKAGE or entry.kind == FILE:
                    continue
                points = -entry.kind
            else:
                var text = entry.name
                places = matched(text, self.query)
                if not places:
                    places = matched(text, wanted)
                points = score(text, places) if places else 0
                # Letters scattered over a name are a find only of what is here.
                if places and entry.kind >= TOOL and places[len(places) - 1] - places[0] >= len(places):
                    places.clear()
                if not places:
                    var package = matched(entry.package, wanted) if entry.kind != WINDOW and entry.kind != FILE else List[Int]()
                    if package and package[len(package) - 1] - package[0] < len(package):
                        points = score(entry.package, package) * 3 // 4
                    elif wanted.byte_length() > (2 if entry.kind == PACKAGE else 1) and entry.kind != WINDOW and entry.kind != FILE and has_word(entry.about, wanted.lower()):
                        points = 300
                    else:
                        continue
                if entry.name.lower() == self.query.lower() or entry.package.lower() == self.query.lower():
                    points += 1_000_000
                elif entry.kind == PACKAGE:
                    points //= 10  # A library or the like: after every program.
                points += [40, 60, 20, 30, 0, 10][entry.kind]
            var at = len(self.found)
            while at > 0 and points > self.found[at - 1].score:
                at -= 1
            self.found.insert(at, Found(number, places^, points))
        self.selected = 0

    def move(mut self, to: Int):
        self.selected = max(0, min(to, len(self.found) - 1))

    def again(mut self):
        """Everything read again, the same entry chosen."""
        var chosen = self.entries[self.found[self.selected].entry].copy() if self.found else Entry(-1, "", "", "", "", "", 0, 0, False, False, "", False)
        self.gather()
        self.find()
        for n in range(len(self.found)):
            ref entry = self.entries[self.found[n].entry]
            if (chosen.package and entry.package == chosen.package) or (entry.kind == chosen.kind and entry.name == chosen.name):
                self.selected = n
                break


def icon_of(package: String, icons: List[String]) -> String:
    """The package's picture among the files, PACKAGE.png or PACKAGE.svg."""
    # A package may be another way to the program that the picture is of.
    var name = "pi" if package.startswith("pi-") else String(package.removesuffix("-whitney").removeprefix("mojo-"))
    for ref file in icons:
        if package and (file.endswith(String("/", name, ".png")) or file.endswith(String("/", name, ".svg"))):
            return file
    return String()


def lacking(install: String, listed: List[Listed]) -> String:
    """Those of the packages that are not installed, a blank between."""
    var lacks = String()
    for name in install.split(" "):
        var here = False
        for ref one in listed:
            here = here or (one.name == name and one.installed)
        if name and not here:
            lacks += (" " if lacks else "") + String(name)
    return lacks^


struct Doing(Copyable, Movable):
    """What is being done with a package, from what amy says of it."""

    var package: String
    var failed: Bool
    var says: String  # A few words: what is fetched now, or why it failed.
    var fetched: Float64  # Megabytes so far, of all it fetched.
    var total: Float64  # Of all that it has named so far.
    var note: String  # What is to be known before it starts, as the start script says it.

    def __init__(out self, var package: String, failed: Bool, var says: String, fetched: Float64, total: Float64):
        self.package = package^
        self.failed = failed
        self.says = says^
        self.fetched = fetched
        self.total = total
        self.note = String()


def doings(root: String = String()) -> List[Doing]:
    """The packages being installed or taken away, and those for which that failed."""
    var found = List[Doing]()
    try:
        for file in listdir(root + "/tmp/enya"):
            if file.startswith("."):
                continue
            var failed = file.endswith(".failed")
            var package = String(file.removesuffix(".failed"))
            var text = String()
            with open(String(root, "/tmp/enya/", file), "r") as f:
                text = f.read()
            found.append(read_doing(package, failed, text))
    except:
        pass
    return found^


def read_doing(package: String, failed: Bool, text: String) -> Doing:
    var doing = Doing(package, failed, String(), 0, 0)
    var now = String()  # The package the last line fetches.
    var fetched: Float64 = 0
    var total: Float64 = 0
    # amy writes over a fetch's line with a carriage return: each says how much has come.
    for raw in text.replace("\r", "\n").splitlines():
        var line = String(raw.strip())
        if line.startswith("amy: fetching ") and line.endswith(" MB"):
            var words = line.split(" ")
            var amounts = words[len(words) - 2].split("/")
            if String(words[2]) != now:
                doing.fetched += fetched
                doing.total += total
                now = String(words[2])
            try:
                fetched = Float64(String(amounts[0]))
                total = Float64(String(amounts[1])) if len(amounts) > 1 else 0
            except:
                pass
            doing.says = "unpacking" if total > 0 and fetched >= total else "being fetched"
        elif line.startswith("amy: fetching "):
            doing.says = "being fetched"
        elif line == "removing":
            doing.says = "being removed"
        elif line == "starting":
            doing.says = "starting"
        elif line.startswith("note "):
            doing.note = String(line.removeprefix("note "))
        elif line and failed:
            doing.says = String(line.removeprefix("amy: "))
    doing.fetched += fetched
    doing.total += total
    if not doing.says and not failed:
        doing.says = "asking"
    return doing^
