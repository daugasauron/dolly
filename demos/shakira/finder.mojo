"""One line to type in, and what it finds: the open windows, the programs that are here, those that amy can bring, with how much
that fetches, the person's files and what the house itself can do. Enter does the first; C-x twice, or the word at a line's
end, removes a package that was installed here."""

from std.os import listdir
from std.os.path import exists, isdir

from board import DARK, GREY, GROUND, INK, LETTERS, LINE, RAISED, YELLOW, Board, Spot, short, text_width
from hall import STILLS, Hall
from same import BRING, own_command, shows
from stage import Stage

comptime APPS = "/usr/share/cher/apps"  # Every program there is a window for: PACKAGE|INSTALL|MEGABYTES|window TITLE, page or page x|COMMAND.
comptime NAMES = "/usr/share/amy-categories/categories"  # PACKAGE | NAME | ..., under the categories' names.
comptime GUIDE = "/usr/share/amy/guide"  # PACKAGE|app, or KIND: GROUP|WHAT IT IS FOR|OTHER WORDS THAT FIND IT|..., as cher's finder reads it.
comptime LISTED = "/tmp/shakira/amy"  # What `amy list` said: NAME, installed or -, what it is.
comptime SIZES = "/etc/shakira/sizes"  # PACKAGE MEGABYTES PACKAGE MEGABYTES ...
comptime IMAGE = "/etc/dolly/image.manifest"  # What the image is of, a line /etc/dolly/files/PACKAGE each: that stays.
comptime FAILED = "/tmp/shakira/failed"  # A file each for what did not come or go: why.
comptime OWN = "/etc/shakira/programs"  # The image's own: NAME COMMAND.
comptime FILES: List[String] = ["/workspace", "/home/dolly"]

comptime WINDOW = 0
comptime HERE = 1  # A program that is installed,
comptime THERE = 2  # one that has a window and is not,
comptime WORD = 3  # something the house does,
comptime PAPERS = 4  # a file,
comptime PACKAGE = 5  # any other package,
comptime LIBRARY = 6  # and one that only programs need.
comptime OPEN_IN = "open, in "  # What is said of one that has a window, before its room's name.

comptime SETS: List[Tuple[String, String]] = [  # The words that set something, and what else they are looked for by.
    ("day", "settings theme light dark wallpaper"), ("larger", "settings letters text font size"),
    ("smaller", "settings letters text font size"), ("glass", "settings theme windows"),
]


@fieldwise_init
struct Entry(Copyable, Movable):
    var kind: Int
    var name: String
    var says: String  # The word it stands for (`act`).
    var about: String
    var size: String  # What it fetches first.
    var icon: String
    var whole: Bool  # It takes the whole screen.
    var words: String  # What else it is found by, not shown.


def own_icon(title: String, command: String) -> String:
    """The picture of the image's own program that a window belongs to, by its command or its title (`terminal: a.txt`); empty: another's."""
    for line in lines_of(OWN):
        var said = line.split(" ", 1)
        if len(said) == 2 and (command == said[1] or title == said[0] or title.startswith(String(said[0], ":"))):
            return String(said[0])
    return String()


def is_own(command: String) -> Bool:
    """Whether the window is one of the image's own programs, whose line says that it is open."""
    for line in lines_of(OWN):
        var said = line.split(" ", 1)
        if len(said) == 2 and shows(String(said[1]), command):
            return True
    return False


def where(hall: Hall, command: String) -> String:
    """Where the program is open; empty: it is not."""
    var i = hall.running(command)
    return String(OPEN_IN, hall.names[hall.windows[i].room]) if i >= 0 else String()


def rank(e: Entry, typed: String) -> Int:
    """How well what is TYPED names the entry: by its name, by what amy calls it, or by what it is; 0 not at all."""
    var package = String(e.says.split(" ", 1)[1]) if e.says.startswith("bring ") or e.says.startswith("shell ") else e.name
    var best = max(rank(e.name.lower(), typed), rank(package.lower(), typed))
    var about = (" " + e.about + " " + e.words + " ").lower().replace(",", " ").replace(":", " ").replace("-", " ")
    var words = " " + typed.replace("-", " ")
    if typed.byte_length() > 2 and about.find(words) >= 0:
        best = max(best, 400 if about.find(words + " ") >= 0 else 300)
    return best


def rank(called: String, asked: String) -> Int:
    """How well what is ASKED for is what it is CALLED; 0 not at all. A hyphen is a blank."""
    var name = called.replace("-", " ")
    var typed = asked.replace("-", " ")
    if not typed:
        return 1
    if name == typed:
        return 1200
    if name.startswith(typed):
        return 1000 - name.byte_length()
    var at = name.find(typed)
    if at > 0:
        var before = name[byte=at - 1]
        return (800 if before == " " or before == "/" or before == "." else 500) - name.byte_length()
    # Its letters in order: every one that follows the one before it counts.
    var from_ = 0
    var close = 0
    var last = -2
    for c in typed.codepoint_slices():
        var next = name.find(c, from_)
        if next < 0:
            close = -1
            break
        close += 1 if next == last + 1 else 0
        last = next
        from_ = next + c.byte_length()
    if close >= 1 and typed.byte_length() > 2:
        return min(200 + close * 20, 299) - name.byte_length()
    return 0


struct Finder(Movable):
    var root: String  # Before every path: "" (a test's own folder).
    var open: Bool
    var typed: String
    var chosen: Int
    var top: Int  # The first line shown.
    var entries: List[Entry]
    var found: List[Int]
    var spots: List[Spot]
    var corner: Tuple[Int, Int, Int, Int]
    var drawn: String
    var lines: Int  # So many are shown at once.
    var row: Int  # A line's height.
    var turned: Int  # What the wheel has turned of a line.
    var words: List[Tuple[String, String]]  # What the house does, and the word for it.
    var listed: Int  # How much amy had said when it was last read.
    var removable: List[String]  # Installed, and not the image's own.
    var sure: String  # The package that the next word to remove it removes.
    var agreed: String  # The word that fetches something first, and was told so: the next time it does.
    var going: List[String]  # Being removed.
    var troubles: List[Tuple[String, String]]  # What did not come or go, and why.
    var ends: List[Int]  # The lines whose end has a place to press of its own.

    def __init__(out self, var root: String = String()):
        self.root = root^
        self.open = False
        self.typed = String()
        self.chosen = 0
        self.top = 0
        self.entries = List[Entry]()
        self.found = List[Int]()
        self.spots = List[Spot]()
        self.corner = (0, 0, 0, 0)
        self.drawn = String()
        self.lines = 9
        self.row = 1
        self.turned = 0
        self.words = List[Tuple[String, String]]()
        self.listed = 0
        self.removable = List[String]()
        self.sure = String()
        self.agreed = String()
        self.going = List[String]()
        self.troubles = List[Tuple[String, String]]()
        self.ends = List[Int]()

    def begin(mut self, hall: Hall, var words: List[Tuple[String, String]]):
        """Opened, nothing typed yet."""
        self.words = words^
        self.open = True
        self.typed = String()
        self.sure = String()
        self.agreed = String()
        self.chosen = 0
        self.top = 0
        self.drawn = String()
        self.gather(hall)
        self.find()

    def gather(mut self, hall: Hall):
        self.entries.clear()
        for id in hall.order:
            var i = hall.find(id)
            var here = id == hall.focused() and not hall.out  # It has the keys already.
            if i >= 0 and id < STILLS and not here and hall.windows[i].opened and hall.windows[i].title and not hall.windows[i].framed and not is_own(hall.windows[i].wish.command):
                self.entries.append(Entry(WINDOW, hall.windows[i].title, String("window ", id), String(OPEN_IN, hall.names[hall.windows[i].room]), String(), own_icon(hall.windows[i].title, hall.windows[i].wish.command), False, String()))
        var guide = List[List[String]]()
        for line in lines_of(self.root + GUIDE):
            var said = line.split("|", 4)
            if len(said) == 5:
                guide.append([String(said[0]), String(said[1]), String(said[2], " ", said[3])])
        var known = List[String]()
        for line in lines_of(self.root + OWN):
            var said = line.split(" ", 1)
            if len(said) == 2:
                self.entries.append(Entry(HERE, String(said[0]), String("run ", said[1]), where(hall, String(said[1])), String(), String(said[0]), False, own_words(guide, String(said[1]))))
                known.append(String(said[0]))
        var names = List[Tuple[String, String]]()
        for line in lines_of(self.root + NAMES):
            var said = line.split(" | ")
            if len(said) >= 2:
                names.append((String(said[0].strip()), String(said[1].strip())))
        var here = List[String]()
        var about = List[Tuple[String, String]]()
        for line in lines_of(self.root + LISTED):
            var said = line.split(" ", 1)
            if len(said) < 2:
                continue
            var rest = String(said[1].strip())
            var is_here = rest.startswith("installed")
            var text = String(rest.removeprefix("installed").removeprefix("-").strip())
            about.append((String(said[0]), text))
            if is_here:
                here.append(String(said[0]))
        var image = lines_of(self.root + IMAGE)
        self.removable.clear()
        for package in here:
            if String("/etc/dolly/files/", package) not in image:
                self.removable.append(package)
        self.troubles = troubles()
        for line in lines_of(self.root + APPS):
            var said = line.split("|")
            if len(said) != 5:
                continue
            var package = String(said[0])
            var name = package
            for one in names:
                name = one[1] if one[0] == package else name
            var text = String()
            for one in about:
                text = one[1] if one[0] == package else text
            var is_here = said[1] == "-" or package in here
            var whole = String(said[3]) == "page"
            if is_here and name.lower() in known:
                continue
            known.append(package)
            var own = own_command(package)
            var open_ = where(hall, own if own else String(BRING, "bring ", package))
            self.entries.append(Entry(HERE if is_here else THERE, name, String("bring ", package), open_ if open_ else text, String() if is_here else String(said[2].split("/")[0]), String(), whole, row(guide, package)[2]))
        for one in self.words:
            var about = String()
            for set in materialize[SETS]():
                about = set[1] if set[0] == one[1] else about
            self.entries.append(Entry(WORD, one[0], one[1], about, String(), String(), False, String()))
        for folder in materialize[FILES]():
            self.files(folder, 0)
        var sizes = List[Tuple[String, String]]()
        for line in lines_of(self.root + SIZES):
            var said = line.split(" ")
            for n in range(0, len(said) - 1, 2):
                sizes.append((String(said[n]), String(said[n + 1])))
        for one in about:
            if one[0] in known:
                continue
            var is_here = one[0] in here
            var size = String()
            for s in sizes:
                size = s[1] if s[0] == one[0] and not is_here else size
            var said = row(guide, one[0])
            var kind = PACKAGE if said[1] and not said[1].startswith("library") else LIBRARY
            self.entries.append(Entry(kind, one[0], String("shell ", one[0]), one[1], size, String("here") if is_here else String(), False, said[2]))

    def files(mut self, folder: String, deep: Int):
        try:
            for name in listdir(folder):
                if name.startswith(".") or len(self.entries) > 1500:
                    continue
                var path = String(folder, "/", name)
                if isdir(path):
                    if deep < 3:
                        self.files(path, deep + 1)
                else:
                    self.entries.append(Entry(PAPERS, String(name), String("open ", path), folder, String(), String(), False, String()))
        except:
            pass

    def find(mut self):
        """The entries that what is typed names, the best first; what only programs need after all else, but by its whole name."""
        var typed = String(self.typed.lower().strip())
        var kinds: List[Int] = [60, 50, 40, 20, 10, 0, 0]
        var ranks = List[Int]()
        self.found.clear()
        for n in range(len(self.entries)):
            ref e = self.entries[n]
            if not typed and (e.kind == WINDOW or e.kind >= PACKAGE):
                continue
            var own = rank(e, typed)
            if e.kind == WORD and e.about and typed.byte_length() > 2 and (" " + e.about).find(" " + typed) >= 0:
                own = 1300
            if own == 0:
                continue
            if typed and e.kind == LIBRARY and own < 1200:
                own //= 20
            own += kinds[e.kind] if typed else (kinds[e.kind] * 10 - len(self.found))
            var at = len(ranks)
            while at > 0 and ranks[at - 1] < own:
                at -= 1
            ranks.insert(at, own)
            self.found.insert(at, n)
        self.chosen = 0
        self.top = 0

    def move(mut self, by: Int):
        if len(self.found) == 0:
            return
        self.sure = String()
        self.chosen = (self.chosen + by).clamp(0, len(self.found) - 1)
        self.top = self.top.clamp(self.chosen - self.lines + 1, self.chosen)

    def pull(mut self, top: Int, by: Int):
        """A finger moves the list that began at TOP, BY pixels."""
        self.top = (top + by // max(self.row, 1)).clamp(0, max(len(self.found) - self.lines, 0))
        self.chosen = self.chosen.clamp(self.top, self.top + self.lines - 1)

    def wheel(mut self, by: Int, lines: Bool):
        self.turned += by * (Int(40) if lines else 1)
        var rows = self.turned // 40_000 if self.turned > 0 else -(-self.turned // 40_000)
        self.turned -= rows * 40_000
        self.pull(self.top, rows * self.row)

    def called(self, says: String) -> String:
        """The name of what the word stands for."""
        for e in self.entries:
            if e.says == says:
                return e.name
        return String()

    def megabytes(self, package: String) -> Tuple[Float64, Float64]:
        """What the program's list says the package fetches with all that it needs, and how much that is unpacked; one that is
        not in it (a tool) what amy's page says it fetches (apps/store.mojo); 0 unknown."""
        for line in lines_of(APPS):
            var said = line.split("|")
            if len(said) == 5 and said[0] == package:
                try:
                    var sides = said[2].split("/")
                    return (atof(sides[0]), atof(sides[len(sides) - 1]))
                except:
                    break
        for line in lines_of(SIZES):
            var words = line.split()
            for n in range(0, len(words) - 1, 2):
                if words[n] == package:
                    try:
                        return (atof(words[n + 1]), 0)
                    except:
                        return (0, 0)
        return (0, 0)

    def own(self, name: String) -> String:
        """The image's own command for a terminal, files, the web."""
        for line in lines_of(OWN):
            var said = line.split(" ", 1)
            if len(said) == 2 and said[0] == name:
                return String(said[1])
        return String()

    def refresh(mut self, hall: Hall):
        """What amy said has come since."""
        var now = 0
        for line in lines_of(LISTED):
            now += line.byte_length()
        for trouble in troubles():
            now += trouble[0].byte_length() + trouble[1].byte_length()
        if now == self.listed:
            return
        self.listed = now
        self.going.clear()
        var chosen = self.said()
        var under = self.chosen - self.top
        self.gather(hall)
        self.find()
        self.drawn = String()
        # The line that Enter does stays that line, wherever it is now.
        for n in range(len(self.found)):
            if chosen and self.entries[self.found[n]].says == chosen:
                self.chosen = n
                self.top = max(n - under, 0)

    def package(self, n: Int) -> String:
        """What amy calls the line N of what was found; empty for what is none of amy's."""
        if not 0 <= n < len(self.found):
            return String()
        ref says = self.entries[self.found[n]].says
        return String(says.split(" ", 1)[1]) if says.startswith("bring ") or says.startswith("shell ") else String()

    def goes(self, n: Int) -> Bool:
        """Whether the line N can be removed."""
        var package = self.package(n)
        return package in self.removable and package not in self.going

    def trouble(self, n: Int) -> String:
        var package = self.package(n)
        for one in self.troubles:
            if package and one[0] == package:
                return one[1]
        return String()

    def remove(mut self, package: String) -> Bool:
        """Asked to remove it: True the second time."""
        var sure = self.sure == package
        self.sure = String() if sure else package
        if sure:
            self.going.append(package)
        return sure

    def asks(mut self, says: String) -> Bool:
        """Whether the word fetches something, which is said first: the second time it is done."""
        for n in range(len(self.found)):
            ref e = self.entries[self.found[n]]
            if e.says == says and e.kind != HERE and e.size and e.size != "0" and self.agreed != says:
                self.agreed = says
                self.chosen = n
                self.drawn = String()
                return True
        return False

    def again(mut self, hall: Hall, var words: List[Tuple[String, String]]):
        """A setting was changed: the list stays, with what it is called now."""
        var typed = self.typed
        var chosen = self.chosen
        self.begin(hall, words^)
        self.typed = typed
        self.find()
        self.chosen = min(chosen, max(len(self.found) - 1, 0))

    def said(self) -> String:
        """The word of the one chosen; empty where there is none."""
        return self.entries[self.found[self.chosen]].says if self.chosen < len(self.found) else String()

    def key(mut self, key: String, control: Bool) -> String:
        """A key typed here: what it says to do, `shut` to go, or nothing."""
        if key == "Escape" or (control and key == "c"):
            return "shut"
        if key == "Enter":
            return self.said()  # Nothing of that name: the line says so, and stays.
        if control and key == "x":
            return String("remove ", self.package(self.chosen)) if self.goes(self.chosen) else String()
        if key == "ArrowDown" or (control and (key == "n" or key == "j")):
            self.move(1)
        elif key == "ArrowUp" or (control and (key == "p" or key == "k")):
            self.move(-1)
        elif key == "PageDown":
            self.move(self.lines)
        elif key == "PageUp":
            self.move(-self.lines)
        elif key == "Backspace" or (control and key == "u"):
            var kept = String()
            var many = self.typed.count_codepoints() - 1 if not control else 0
            for c in self.typed.codepoint_slices():
                if many > 0:
                    kept += String(c)
                many -= 1
            self.typed = kept
            self.sure = String()
            self.find()
        elif not control and key.count_codepoints() == 1:
            self.typed += key
            self.sure = String()
            self.find()
        return String()

    def tells(self, fingers: Bool) -> String:
        """What Enter does with the one chosen."""
        if self.chosen >= len(self.found):
            return "nothing is called that" if exists(LISTED) else "nothing so far: the list of programs is being read"
        var package = self.package(self.chosen)
        if package in self.going:
            return "it is being removed"
        if package and self.sure == package:
            return "press  sure?  and it is removed" if fingers else "C-x again: removes it"
        var trouble = self.trouble(self.chosen)
        if trouble:
            return String("press it: tries again. " if fingers else "Enter: tries again. ", trouble)
        if self.agreed and self.agreed == self.said():
            ref e = self.entries[self.found[self.chosen]]
            return String("Press it again" if fingers else "Enter again", " gets it: ", e.name, ", ", e.size, " MB")
        return self.enters() + ("     C-x: removes it" if self.goes(self.chosen) and not fingers else "")

    def enters(self) -> String:
        ref e = self.entries[self.found[self.chosen]]
        if e.kind == WINDOW or e.about.startswith(OPEN_IN):
            return "Enter: goes there"
        if e.kind == PAPERS:
            return "Enter: opens it"
        if e.kind == WORD:
            return "Enter: does it"
        var first = String("Enter: ")
        if e.size and e.size != "0":
            first += String("fetches ", e.size, " MB, then ")
        if e.kind >= PACKAGE:
            return first + ("opens a shell that has it")
        return first + (String("opens it over the whole screen, until you quit it") if e.whole else String("opens it in this room"))

    def update(mut self, mut stage: Stage, hall: Hall, icons: List[Tuple[String, List[Float32]]], layer: Int, over: Int) raises -> Bool:
        """Drawn, if something in it has changed."""
        var key = String(stage.width, " ", stage.height, " ", self.typed, " ", self.chosen, " ", self.top, " ", over, " ", len(self.found), " ", len(self.entries), " ", self.sure, " ", len(self.going), " ", len(self.troubles), " ", len(self.removable), " ", hall.fingers)
        if key == self.drawn:
            return False
        self.drawn = key
        var phone = hall.fingers and hall.tall()
        var size = Float32(hall.css(16)) if hall.fingers else max(Float32(stage.height) * LETTERS, Float32(hall.css(14)))
        var line = max(hall.css(1), 1)
        var row = hall.css(46) if hall.fingers else Int(size * 1.95)
        self.row = row
        var wide = stage.width - 2 * hall.css(8) if phone else min(stage.width * 62 // 100, Int(size * 46))
        var pad = Int(size * 0.8)
        var head = Int(size * 2.6)
        self.lines = min(9, (stage.height - hall.bar_high - head - 2 * row) // row) if not phone else min(8, (stage.height // 2 - head) // row)
        var high = head + self.lines * row + Int(size * 2.1)
        var board = Board(wide, high, GROUND)
        board.fill(0, 0, wide, head, DARK)
        var large = size * 1.25
        var at = pad + board.text(pad, (head - Int(large * 1.25)) // 2, large, self.typed, INK)
        board.fill(at + line, head // 4, max(Int(large * 0.5), 2), head // 2, YELLOW)
        if not self.typed:
            _ = board.text(at + Int(large), (head - Int(large * 1.25)) // 2, large, short(large, "a program, a file, a window", wide - at - Int(large) - pad), GREY)
        board.fill(0, head - line, wide, line, YELLOW)
        self.spots.clear()
        var pointed = self.top + (self.ends[over - self.lines] if self.lines <= over < self.lines + len(self.ends) else over)
        self.ends.clear()
        var removals = List[Spot]()
        var first = pad + Int(size * 1.9)
        var name_wide = (wide - first) * (62 if phone else 36) // 100
        for n in range(self.top, min(self.top + self.lines, len(self.found))):
            ref e = self.entries[self.found[n]]
            var y = head + (n - self.top) * row
            var lit = n == self.chosen
            if lit:
                board.fill(0, y, wide, row, YELLOW)
            elif n == pointed and over >= 0:
                board.fill(0, y, wide, row, RAISED)
            var ink = DARK if lit else INK
            var soft = DARK if lit else GREY
            var text_y = y + (row - Int(size * 1.25)) // 2
            var side = Int(size * 1.35)
            for icon in icons:
                if icon[0] == e.icon:
                    board.icon(icon[1], pad, y + (row - side) // 2, side, DARK if lit else YELLOW)
                    break
            _ = board.text(first, text_y, size, short(size, e.name, name_wide - pad), ink)
            var right = String(e.size, " MB") if e.size and e.size != "0" else (String("open") if e.kind == WINDOW or e.about.startswith(OPEN_IN) else (String("here") if e.kind == HERE or e.icon == "here" else String()))
            var package = self.package(n)
            var ends = self.goes(n) and (hall.fingers or lit or (n == pointed and over >= 0))
            if package in self.going:
                right = "going"
            elif ends:
                right = "sure?" if self.sure == package else "remove"
            elif self.trouble(n):
                right = "failed"
            var right_wide = text_width(size, right)
            _ = board.text(wide - pad - right_wide, text_y, size, right, ink if ends else soft)
            var left = first + name_wide
            if not phone:
                _ = board.text(left, text_y, size, short(size, e.about, wide - pad - right_wide - pad - left), soft)
            var end = max(right_wide + 2 * pad, hall.css(44)) if ends else 0
            self.spots.append(Spot(0, y, wide - end, row, e.says))
            if ends:
                self.ends.append(n - self.top)
                removals.append(Spot(wide - end, y, end, row, String("remove ", package)))
        while len(self.spots) < self.lines:  # So that a line's end is always counted from the lines on.
            self.spots.append(Spot(0, 0, 0, 0, String()))
        self.spots.extend(removals^)
        board.fill(0, high - Int(size * 2.1), wide, line, LINE)
        var foot = self.tells(hall.fingers)
        _ = board.text(pad, high - Int(size * 1.7), size, short(size, foot, wide - 2 * pad), INK)
        board.frame(0, 0, wide, high, YELLOW, line)
        var x = (stage.width - wide) // 2
        var y = hall.css(8) if phone else max((stage.height - hall.bar_high - high) * 2 // 5, 0)
        self.corner = (x, y, wide, high)
        stage.lay(layer, board, x, y)
        return True


def row(guide: List[List[String]], package: String) -> List[String]:
    """What the guide says of the package: its name, its group, its words; empty where it has none."""
    for one in guide:
        if one[0] == package:
            return one.copy()
    return [package, String(), String()]


def own_words(guide: List[List[String]], command: String) -> String:
    """The program that the image's own command starts, and its words."""
    for word in command.split():
        if "=" not in word:
            return String(word, " ", row(guide, String(word))[2])
    return String()


def troubles() -> List[Tuple[String, String]]:
    var all = List[Tuple[String, String]]()
    try:
        for name in listdir(FAILED):
            var lines = lines_of(String(FAILED, "/", name))
            if len(lines) > 0:
                all.append((String(name), lines[len(lines) - 1]))
    except:
        pass
    return all^


def lines_of(path: String) -> List[String]:
    var lines = List[String]()
    try:
        with open(path, "r") as f:
            for line in f.read().splitlines():
                lines.append(String(line))
    except:
        pass
    return lines^
