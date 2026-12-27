"""What enya finds as a name is typed: the open windows, the applications that are here, and what amy
can fetch; ranked, the best first. It only reads files, which `start` and cher write:

- /tmp/cher/state, cher's windows;
- /usr/share/applications/*.desktop, the applications installed (freedesktop's desktop entries);
- /tmp/enya/.list, .applications, .own: what `amy list` and `amy applications` last said, and the
  packages that are the image's own, which amy does not remove;
- /usr/share/amy/guide, what the packages are for and how they are used, by groups (amy-guide's);
- /usr/share/cher/apps, how a package's program is opened and the megabytes it fetches, and
  /usr/share/amy-categories/categories, packages' names, where an image has them;
- /tmp/enya/PACKAGE, what amy says while it installs the package or takes it away, and
  PACKAGE.failed once that failed.
"""

from std.os import getenv, listdir
from std.os.path import exists, isdir

comptime ICONS = "/usr/share/amy-categories/icons"
comptime OWN_ICONS = "/usr/share/enya/icons"  # Those that amy's categories lack.
comptime WINDOW = 0  # An open window,
comptime HERE = 1  # an application that is installed,
comptime TOOL = 2  # an installed package without one,
comptime APART = 3  # a program that amy can fetch,
comptime PACKAGE = 4  # any other package,
comptime FILE = 5  # a file or folder of the person's,
comptime ABSENT = 6  # a program that cher knows and this site does not offer.
comptime HEADING = 7  # The name of the group whose rows follow; it is never the one chosen.
comptime SHELVES: List[String] = ["programs", "tools", "languages", "libraries"]  # What is shown with nothing typed.
comptime KINDS: List[String] = ["app", "tool", "language", "library"]  # The guide's words for them.
comptime FILLERS = " a an and any for i in me my of on the to with "  # Words that say nothing of a program.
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
    var also: String  # Other words that find it, not shown.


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


def typing_errors(typed: String, meant: String) -> Int:
    """How many letters typed wrong, too many, too few or in the wrong order lead from the name, or from
    its beginning, to what was typed."""
    var a = typed.as_bytes()
    var b = meant.as_bytes()
    var before = List[Int](length=len(b) + 1, fill=0)
    var row = [n for n in range(len(b) + 1)]
    for i in range(1, len(a) + 1):
        var next = List[Int](length=len(b) + 1, fill=i)
        for j in range(1, len(b) + 1):
            next[j] = min(min(row[j], next[j - 1]) + 1, row[j - 1] + (0 if a[i - 1] == b[j - 1] else 1))
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                next[j] = min(next[j], before[j - 2] + 1)
        before = row^
        row = next^
    var least = len(a)
    for errors in row:
        least = min(least, errors)
    return least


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
struct Row(Copyable, Movable):
    """A line of the guide: PACKAGE|GROUP|WHAT IT IS FOR|OTHER WORDS THAT FIND IT|MEGABYTES|HOW IT IS USED."""

    var package: String
    var kind: String
    var group: String  # Its name, "" of an app's.
    var about: String
    var also: String
    var megabytes: Int
    var use: String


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
    var shelf: Int  # Which of `SHELVES` is shown with nothing typed.
    var counts: List[Int]  # How much is on each.
    var guide: List[Row]  # In its order,
    var guided: Dict[String, Int]  # and where a package is in it.
    var packages: Int  # How many amy lists.
    var files: List[Entry]  # The person's, read once.
    var near: Bool  # Nothing is called what is typed; `found` is what is nearly.
    var line: Bool  # What is typed runs as a command: it begins with one, or Tab put it there.
    var tabbed: Bool

    def __init__(out self, var root: String = String()):
        self.root = root^
        self.entries = List[Entry]()
        self.query = String()
        self.found = List[Found]()
        self.selected = 0
        self.shelf = 0
        self.counts = List[Int](length=len(materialize[SHELVES]()), fill=0)
        self.guide = List[Row]()
        self.guided = Dict[String, Int]()
        self.packages = 0
        self.files = List[Entry]()
        self.near = False
        self.line = False
        self.tabbed = False
        for line in lines_of(self.root + "/usr/share/amy/guide"):
            var said = line.split("|", 5)
            if len(said) == 6:
                var group = said[1].split(": ", 1)
                self.guided[String(said[0])] = len(self.guide)
                self.guide.append(Row(String(said[0]), String(group[0]), String(group[1]) if len(group) == 2 else String(), String(said[2]), String(said[3]), self.number(String(said[4])), String(said[5])))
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
        for ref one in listed:
            if one.name in self.guided:
                one.about = self.row(one.name).about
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
        self.applications(brings, programs, listed, own, icons, known)
        for ref one in listed:
            if one.name in known:
                continue
            var name = one.name
            for ref pair in names:
                if pair[0] == one.name:
                    name = pair[1]
            var entry = Entry(TOOL if one.installed else PACKAGE, name, one.about, String(), one.name, String() if one.installed else one.name, -1, -1, False, one.installed and one.name not in own, icon_of(one.name, icons), False, String())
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
        for ref program in programs:
            var listed_too = not listed  # No list yet: nobody knows what the site lacks.
            for ref one in listed:
                listed_too = listed_too or one.name == program.package
            if listed_too:
                continue
            var name = program.package
            for ref pair in names:
                if pair[0] == name:
                    name = pair[1]
                    break
            self.entries.append(Entry(ABSENT, name, self.row(program.package).about, String(), program.package, String(), -1, -1, False, False, icon_of(program.package, icons), False, String()))
        for ref entry in self.entries:
            if entry.kind != WINDOW:
                entry.also = self.row(entry.package).also
                if entry.kind == PACKAGE and entry.megabytes < 0:
                    entry.megabytes = self.row(entry.package).megabytes
        for n in range(len(self.counts)):
            self.counts[n] = 0
        for ref entry in self.entries:
            if entry.kind == HERE or entry.kind == APART:
                self.counts[0] += 1
            var kind = self.row(entry.package).kind
            for n in range(1, len(self.counts)):
                if entry.kind != WINDOW and entry.kind != ABSENT and kind == materialize[KINDS]()[n]:
                    self.counts[n] += 1
        for ref file in self.files:
            self.entries.append(file.copy())
        for ref row in self.guide:
            if row.group and (len(self.entries) == 0 or self.entries[len(self.entries) - 1].kind != HEADING or self.entries[len(self.entries) - 1].name != row.group):
                self.entries.append(Entry(HEADING, row.group, String(), String(), String(), String(), 0, 0, False, False, String(), False, String()))

    def row(self, package: String) -> Row:
        """The guide's row for the package; one that says nothing where it has none."""
        if package in self.guided:
            return self.guide[self.guided.get(package, 0)].copy()
        return Row(package, String(), String(), String(), String(), -1, String())

    def shelved(mut self):
        """`found`: the packages of the shelf, the guide's groups in its order, each under its name."""
        var numbers = Dict[String, Int]()
        for n in range(len(self.entries)):
            ref entry = self.entries[n]
            if entry.kind != WINDOW and entry.kind != FILE and entry.kind != ABSENT:
                numbers[entry.name if entry.kind == HEADING else entry.package] = n
        var group = String()
        for ref row in self.guide:
            if row.kind != materialize[KINDS]()[self.shelf] or row.package not in numbers:
                continue
            if row.group != group:
                group = row.group
                self.found.append(Found(numbers.get(group, 0), List[Int](), 0))
            self.found.append(Found(numbers.get(row.package, 0), List[Int](), 0))
        self.move(0)

    def turn(mut self, shelf: Int):
        """Another shelf, nothing typed."""
        self.shelf = max(0, min(shelf, len(materialize[SHELVES]()) - 1))
        self.query = String()
        self.tabbed = False
        self.find()

    def is_heading(self, n: Int) -> Bool:
        return self.entries[self.found[n].entry].kind == HEADING

    def look_in(mut self, folder: String, depth: Int):
        """The files and folders in the folder, and in its folders; not the hidden ones."""
        try:
            for name in listdir(folder):
                if name.startswith(".") or name == "node_modules" or len(self.files) == MANY:
                    continue
                var path = String(folder, "/", name)
                var inside = isdir(path)
                self.files.append(Entry(FILE, String(name), String("a folder in " if inside else "a file in ", folder), path, String(), String(), 0, 0, False, False, String(), True, String()))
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
            self.entries.append(Entry(WINDOW, title, where, String(said[1]), String(), String(), 0, 0, False, False, String(), True, String()))

    def applications(mut self, brings: List[Tuple[String, String]], programs: List[Program], listed: List[Listed], own: List[String], icons: List[String], mut known: List[String]):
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
                    about = one.about if not about or package in self.guided else about
            var at = len(self.entries)
            while at > first and name.lower() < self.entries[at - 1].name.lower():
                at -= 1
            self.entries.insert(at, Entry(HERE, name, about, command, package, install, 0, 0, page, removable, icon_of(package, icons), True, String()))
            if package:
                known.append(package)

    def find(mut self):
        """`found` again for the query. Nothing typed: the windows, then the applications here, then the
        programs that can be fetched. One word: what it matches, best first, in the name, else in what it is;
        at equal names an application before a window of its name, and what is here before what is not. Several:
        what all of them match; else the line is a command's where it begins with one; else what most of them
        match. Where nothing does, what is called nearly so (`near`)."""
        self.found.clear()
        self.near = False
        self.line = self.tabbed
        self.selected = 0
        if self.tabbed:
            return
        var words = List[String]()
        var option = False
        var typed = self.query.lower().split()
        for word in typed:
            option = option or word.startswith("-")
            if len(typed) == 1 or String(" ", word, " ") not in FILLERS:
                words.append(String(word))
        if not words and self.shelf > 0:
            self.shelved()
            return
        for number in range(len(self.entries)):
            ref entry = self.entries[number]
            if entry.kind == HEADING:
                continue
            if not words:
                if entry.kind < TOOL or entry.kind == APART:
                    self.rank(Found(number, List[Int](), -entry.kind))
                continue
            # The whole of what is typed as a name, else each word for itself.
            var best = Found(number, List[Int](), 0)
            if len(words) == 1 or self.query.lower() in entry.name.lower():
                best = self.matches(entry, words[0] if len(words) == 1 else self.query, words[0] if len(words) == 1 else self.query.lower(), number)
            else:
                var held = 0
                for word in words:
                    var one = self.matches(entry, word, word, number)
                    var scattered = len(one.places) > 0 and one.places[len(one.places) - 1] - one.places[0] >= len(one.places)
                    if one.score > 0 and not scattered:
                        held += 1
                        best.score += one.score // len(words)
                        for place in one.places:
                            best.places.append(place)
                if held == len(words):
                    best.score += 100_000
                elif held > 0:
                    best.score += held * 10_000
            if best.score > 0:
                self.rank(best^)
        if len(words) > 1 and (not self.found or self.found[0].score < 100_000 or option) and self.runs(self.query):
            self.found.clear()
            self.line = True
        elif len(words) > 1 and self.found and self.found[0].score >= 100_000:  # What all of them match, alone.
            while self.found[len(self.found) - 1].score < 100_000:
                _ = self.found.pop()
        if words and not self.found and not self.line:
            self.nearly(words)

    def rank(mut self, var one: Found):
        var at = len(self.found)
        while at > 0 and one.score > self.found[at - 1].score:
            at -= 1
        self.found.insert(at, one^)

    def matches(self, entry: Entry, wanted: String, word: String, number: Int) -> Found:
        """How well the entry answers to the word (`word` its small letters); no points: not at all."""
        var places = matched(entry.name, wanted)
        var points = score(entry.name, places) if places else 0
        # Letters scattered over a name are a find only of what is here.
        if places and entry.kind >= TOOL and places[len(places) - 1] - places[0] >= len(places):
            places.clear()
        # Inside a word they say less than at its beginning.
        elif places and not starts_word(entry.name.as_bytes(), places[0]):
            points //= 2
        var named = entry.name.lower() == word or entry.package.lower() == word
        if entry.kind != WINDOW and entry.kind != FILE:
            # A description that begins with the word names the command: "rg, which searches files".
            named = named or (entry.kind == TOOL or entry.kind == PACKAGE) and entry.about.lower().startswith(word + ", ")
            # So does the guide's example, "$ rg dolly", for that word alone: "rg cat" is a line to run, and echo is many examples' beginning.
            named = named or self.query.strip().lower() == word and word not in ("echo", "printf") and entry.package in self.guided and self.guide[self.guided.get(entry.package, 0)].use.startswith(String("$ ", word, " "))
            if not places:
                var package = matched(entry.package, wanted)
                points = 0
                if package and package[len(package) - 1] - package[0] < len(package):
                    points = score(entry.package, package) * 3 // 4
                elif word.byte_length() > (2 if entry.kind == PACKAGE else 1) and (entry.kind != PACKAGE or entry.package in self.guided) and (has_word(entry.about, word) or has_word(entry.also, word)):
                    points = 300 if entry.kind < TOOL or entry.package in self.guided else 100
        elif not places:
            points = 0
        if named:
            points += 1_000_000
        elif points <= 0:
            return Found(number, List[Int](), 0)
        elif entry.kind == PACKAGE and (entry.package not in self.guided or self.guide[self.guided.get(entry.package, 0)].kind == "library"):
            points //= 100  # One that programs need: after all that people use.
        # What cannot be had comes last, whatever it is called.
        return Found(number, places^, max(points + [40, 60, 20, 30, 0, 10, 0, 0][entry.kind], 1) if entry.kind != ABSENT else 1 + points // 100_000)

    def runs(self, line: String) -> Bool:
        """Whether the line begins with a command that is here."""
        var first = String(line.split(" ")[0])
        if "/" in first:
            return exists(first)
        for folder in getenv("PATH", "/usr/bin:/bin").split(":"):
            if exists(String(self.root, folder, "/", first)):
                return True
        return False

    def nearly(mut self, words: List[String]):
        """What is called what is typed but for a letter, or two in a long word: its name, or a word of what it is."""
        for number in range(len(self.entries)):
            ref entry = self.entries[number]
            if entry.kind == HEADING:
                continue
            var least = 0
            for word in words:
                var allowed = 0 if word.byte_length() < 4 else 1 if word.byte_length() < 8 else 2
                var errors = allowed + 1
                for text in [entry.name, entry.package, entry.about, entry.also]:
                    for part in text.lower().replace("-", " ").replace(",", " ").split(" "):
                        # Not a short word's beginning for a long one.
                        if part.byte_length() + allowed >= word.byte_length():
                            errors = min(errors, typing_errors(word, String(part)))
                if errors > allowed:
                    least = -1
                    break
                least += errors
            if least >= 0:
                self.rank(Found(number, List[Int](), 100 - 20 * least - (30 if entry.kind == PACKAGE or entry.kind == FILE else 50 if entry.kind == ABSENT else 0)))
        self.near = len(self.found) > 0

    def name_of(self, package: String) -> String:
        for ref entry in self.entries:
            if entry.package == package:
                return entry.name
        return package

    def has_window(self, entry: Entry) -> Bool:
        """Whether one of the open windows bears its name."""
        for ref other in self.entries:
            if other.kind == WINDOW and entry.name.lower() in other.name.lower():
                return True
        return False

    def move(mut self, to: Int):
        """That one chosen; past a heading in the way, the one after it."""
        var up = to < self.selected
        self.selected = max(0, min(to, len(self.found) - 1))
        if self.found and self.is_heading(self.selected):
            self.selected += -1 if up and self.selected > 0 else 1

    def again(mut self):
        """Everything read again, the same entry chosen."""
        var chosen = self.entries[self.found[self.selected].entry].copy() if self.found else Entry(-1, "", "", "", "", "", 0, 0, False, False, "", False, "")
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
    var raw: String  # amy's own line of why it failed, where `says` is another.

    def __init__(out self, var package: String, failed: Bool, var says: String, fetched: Float64, total: Float64):
        self.package = package^
        self.failed = failed
        self.says = says^
        self.fetched = fetched
        self.total = total
        self.note = String()
        self.raw = String()

    def stoppable(self) -> Bool:
        return not self.failed and self.says in ["asking", "being fetched", "unpacking"]

    def opened(self) -> Bool:
        """amy is done with it."""
        return self.says == "starting"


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


def went_well(line: String) -> Bool:
    """Whether the line tells of a step that was done. amy writes its own of these as it ends, after why it failed."""
    if line.startswith("dollyfile: "):
        return line.endswith(" paths)") or line.endswith(" first")
    return " installed: " in line or line.startswith("amy: it sets environment variables")


def read_doing(package: String, failed: Bool, text: String) -> Doing:
    var doing = Doing(package, failed, String(), 0, 0)
    var now = String()  # The package the last line fetches.
    var fetched: Float64 = 0
    var total: Float64 = 0
    var stopping = False
    var why = String()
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
        elif line == "stopping":
            stopping = True
        elif line.startswith("note "):
            doing.note = String(line.removeprefix("note "))
        elif line and failed and not went_well(line) and not (why and line.endswith(": not installed")):
            why = String(line.removeprefix("amy: "))
    if why:
        doing.says = why
    if failed and doing.says.endswith("I/O error"):
        doing.raw = doing.says
        doing.says = String("No answer from the network.")
    if stopping and not failed:
        doing.says = String("stopping")
    doing.fetched += fetched
    doing.total += total
    if not doing.says and not failed:
        doing.says = "asking"
    return doing^
