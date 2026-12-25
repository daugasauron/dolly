"""box: a command in a window, that a cable can be plugged into and pulled out of (cable.h).

  box [--from NUMBER] [LINE]

The box's own number is $CABLE. LINE is a shell's; what it reads is what the box NUMBER puts out, what it puts out is shown and can be
read by the next. A line written into /tmp/cable/$CABLE/want, `from NUMBER`, is a cable that somebody plugged in. Without a LINE it shows
what can be done with what comes in. A number in the line is pulled to the left and right, or turned with the wheel: the box, and all
that hang on it, follow."""

from std.ffi import external_call
from std.os import getenv, remove
from std.os.path import exists
from std.sys import argv

from aretha import Rect
from whitney import DrawList

from kit import ACCENT, BAD, GROUND, LINE, LOOK, QUIET, RAISED, SIDE, TEXT, Kit, Program, cut, lines_of, picture, picture_size, run, shell

comptime HOME = "/tmp/cable/"
comptime OFFERS = "/etc/shakira/offers"  # What can be done: `KIND|NAME|PACKAGE|LINE` a line.
comptime NOTHING = "nothing"  # Kinds: there is no input, or it is empty yet,
comptime PICTURE = "picture"
comptime TABLE = "table"  # a text with as many commas in each of its first lines,
comptime WORDS = "text"
comptime FILM = "film"
comptime BYTES = "bytes"
comptime TRIED = 300  # Pixels: the picture that each offer is tried on.
comptime MOST = 400_000  # Bytes of a text that are shown.


def head_of(path: String, many: Int) -> List[UInt8]:
    try:
        with open(path, "r") as f:
            return f.read_bytes(many)
    except:
        return List[UInt8]()


def kind_of(path: String) -> String:
    """What a file is, by its first bytes."""
    var b = head_of(path, 4096)
    if len(b) == 0:
        return NOTHING
    if len(b) > 3:
        if (b[0] == 0x89 and b[1] == 0x50) or (b[0] == 0xFF and b[1] == 0xD8) or (b[0] == 0x47 and b[1] == 0x49 and b[2] == 0x46) or (b[0] == 0x42 and b[1] == 0x4D):
            return PICTURE
    if len(b) > 7 and ((b[4] == 0x66 and b[5] == 0x74 and b[6] == 0x79 and b[7] == 0x70) or (b[0] == 0x1A and b[1] == 0x45 and b[2] == 0xDF and b[3] == 0xA3)):
        return FILM
    var commas = List[Int]()
    var here = 0
    for c in b:
        if c == 0:
            return BYTES
        if c == 0x2C:
            here += 1
        elif c == 0x0A:
            commas.append(here)
            here = 0
    if len(commas) > 1 and commas[0] > 0 and commas[0] == commas[1]:
        return TABLE
    return WORDS


def text_of(bytes: List[UInt8]) -> String:
    """The bytes as text; what is none of ours is a dot."""
    var clean = List[UInt8](capacity=len(bytes))
    var n = 0
    while n < len(bytes):
        var c = Int(bytes[n])
        var more = 0 if c < 0x80 else (1 if 0xC2 <= c < 0xE0 else (2 if 0xE0 <= c < 0xF0 else (3 if 0xF0 <= c < 0xF5 else -1)))
        var whole = more >= 0 and n + more < len(bytes)
        for i in range(1, more + 1 if whole else 1):
            whole = whole and bytes[n + i] & 0xC0 == 0x80
        if not whole or (c < 32 and c != 9 and c != 10):
            clean.append(UInt8(ord(".")))
            n += 1
            continue
        for i in range(more + 1):
            clean.append(bytes[n + i])
        n += more + 1
    return String(from_utf8_lossy=Span(clean))


def sized(bytes: Int) -> String:
    if bytes < 1000:
        return String(bytes, " bytes")
    if bytes < 1_000_000:
        return String(bytes // 1000, " KB")
    return String(bytes // 1_000_000, ".", bytes // 100_000 % 10, " MB")


@fieldwise_init
struct Number(Copyable, Movable):
    """A number in the line: its first letter, how many, and how many of them are behind the point."""

    var at: Int
    var many: Int
    var behind: Int


def numbers_of(letters: List[String]) -> List[Number]:
    var found = List[Number]()
    var n = 0
    while n < len(letters):
        if not is_digit(letters[n]) or (n > 0 and is_letter(letters[n - 1]) and letters[n - 1] != "x"):
            var word = is_letter(letters[n]) and letters[n] != "x"
            n += 1
            while word and n < len(letters) and (is_letter(letters[n]) or is_digit(letters[n])):
                n += 1
            continue
        var first = n
        var behind = 0
        while n < len(letters) and is_digit(letters[n]):
            n += 1
        if n + 1 < len(letters) and letters[n] == "." and is_digit(letters[n + 1]):
            n += 1
            while n < len(letters) and is_digit(letters[n]):
                n += 1
                behind += 1
        found.append(Number(first, n - first, behind))
    return found^


def staged(line: String) -> String:
    """A box's line as a part of one command: the file it seeks in is made of what comes through the pipe."""
    return String("{ IN=$(mktemp); cat > $IN; ", line, "; rm $IN; }") if "$IN" in line else line


def is_digit(c: String) -> Bool:
    return "0" <= c <= "9" and c.byte_length() == 1


def is_letter(c: String) -> Bool:
    return c.byte_length() == 1 and ("a" <= c <= "z" or "A" <= c <= "Z" or c == "_")


struct State(Movable):
    """box_state of cable.h."""

    var words: List[Int]

    def __init__(out self):
        self.words = List[Int](length=6, fill=0)

    def ask(mut self, box: Int):
        external_call["box_look", NoneType](box, self.words.unsafe_ptr())

    def turn(self) -> Int:
        return self.words[0]

    def came(self) -> Int:
        return self.words[1]

    def went(self) -> Int:
        return self.words[2]

    def took(self) -> Int:
        return self.words[3]

    def runs(self) -> Bool:
        return self.words[4] & 0xFFFFFFFF != 0

    def code(self) -> Int:
        return self.words[4] >> 32


struct Offer(Copyable, Movable):
    var name: String
    var package: String
    var line: String
    var image: Int  # What it makes of a small one of the picture; -1 not there (yet).
    var size: Tuple[Int, Int]

    def __init__(out self, name: String, package: String, line: String):
        self.image = -1
        self.size = (0, 0)
        self.name = name
        self.package = package
        self.line = line


struct Box(Program, Movable):
    var number: Int
    var source: Int  # The box it reads, 0 none.
    var box: Int  # cable.c's.
    var state: State
    var letters: List[String]  # The line, as it is being written,
    var ran: String  # and as it was last run.
    var caret: Int
    var writes: Bool  # Somebody types in it: it runs with Enter.
    var naming: Bool  # The line is a name for the command that is to be made of the boxes.
    var kept: String  # The one that was made.
    var comes: String  # The kind of what comes in,
    var puts: String  # and of what goes out.
    var lacks: String  # The package its command is in, while it is being fetched.
    var image: Int
    var image_size: Tuple[Int, Int]
    var drawn: Int  # The run whose output is seen,
    var drawn_bytes: Int  # and how much of it.
    var lines: List[String]
    var offers: List[Offer]
    var chosen: Int
    var tried: String  # The picture the offers were tried on.
    var columns: Int  # They hang side by side: 1 for those without pictures.
    var pulled: Tuple[Int, String]  # The number that is being pulled, and the line as it was.

    def __init__(out self, number: Int, source: Int, line: String):
        self.number = number
        self.source = source
        self.box = external_call["box_make", Int](Int32(number))
        self.state = State()
        self.letters = List[String]()
        self.ran = String()
        self.caret = 0
        self.writes = False
        self.naming = False
        self.kept = String()
        self.comes = NOTHING
        self.puts = NOTHING
        self.lacks = String()
        self.image = -1
        self.image_size = (0, 0)
        self.drawn = 0
        self.drawn_bytes = 0
        self.lines = List[String]()
        self.offers = List[Offer]()
        self.chosen = 0
        self.tried = String()
        self.columns = 1
        self.pulled = (-1, String())
        self.write(line)

    def write(mut self, line: String):
        self.letters.clear()
        for c in line.codepoint_slices():
            self.letters.append(String(c))
        self.caret = len(self.letters)

    def line(self) -> String:
        return String().join(self.letters)

    # What it runs.

    def go(mut self, mut kit: Kit) raises:
        """The line as it stands, from now on."""
        self.ran = self.line()
        self.lacks = String()
        if self.ran:
            for package in self.packages(self.ran):
                if not exists("/etc/dolly/files/" + package):
                    self.lacks = package
                    shell("/etc/shakira/have " + package)
                    return
        var line = self.ran + "\0"
        external_call["box_set", NoneType](self.box, line.unsafe_ptr(), Int32(self.source))
        kit.often = 8
        kit.window.command("title " + (cut(self.ran, 60) if self.ran else String("what now?")))

    def packages(self, line: String) -> List[String]:
        """What the line's commands are in, as far as the offers know."""
        var found = List[String]()
        for part in line.split("|"):
            var words = part.split()
            if len(words) == 0 or exists("/usr/bin/" + String(words[0])) or exists("/bin/" + String(words[0])):
                continue
            for offer in lines_of(OFFERS):
                var parts = offer.split("|", 3)
                if len(parts) == 4 and parts[2] and parts[3].startswith(String(words[0], " ")):
                    found.append(String(parts[2]))
                    break
        return found^

    def path_in(self) -> String:
        """The file with what the box reads."""
        var lines = lines_of(String(HOME, self.source, "/run"))
        if self.source == 0 or len(lines) == 0:
            return String()
        var parts = lines[0].split(" ", 5)
        return String(parts[5]) if len(parts) == 6 else String()

    def path_out(self) -> String:
        return String(HOME, self.number, "/out.", self.state.turn())

    def look(mut self, mut kit: Kit) raises:
        var want = String(HOME, self.number, "/want")
        if exists(want):
            for line in lines_of(want):
                var words = line.split()
                if len(words) == 2 and words[0] == "from":
                    self.source = Int(words[1])
                elif len(words) > 1 and words[0] == "line":
                    self.write(String(line[byte=5:]))
            remove(want)
            self.go(kit)
            kit.dirty = True
        if self.lacks:
            if exists("/etc/dolly/files/" + self.lacks) and not exists("/tmp/shakira/doing/" + self.lacks):
                self.go(kit)
            kit.dirty = True
            return
        var comes = kind_of(self.path_in()) if self.source != 0 else String(NOTHING)
        if comes != self.comes or (len(self.offers) == 0 and not self.ran):
            self.comes = comes
            self.offer()
            self.tried = String()
            kit.dirty = True
        if self.comes == PICTURE and not self.ran:
            self.try_out(kit)
        var changed = external_call["box_turn", Int32](self.box) != 0
        self.state.ask(self.box)
        kit.often = 8 if self.state.runs() else 60
        if changed or (not self.state.runs() and (self.drawn != self.state.turn() or self.drawn_bytes != self.state.went())):
            self.show(kit)
            kit.dirty = True

    def show(mut self, mut kit: Kit) raises:
        """What it has put out so far. While a run goes on, the picture of the one before stays."""
        var path = self.path_out()
        var kind = kind_of(path)
        if self.state.runs() and (kind == PICTURE or kind == NOTHING):
            return
        self.drawn = self.state.turn()
        self.drawn_bytes = self.state.went()
        self.puts = kind
        if self.image >= 0:
            kit.window.compositor.release_image(self.image)
            self.image = -1
        self.lines.clear()
        if kind == PICTURE:
            var size = picture_size(path)
            if size[0] > 0:
                var by = min(Float64(1), 2048 / Float64(max(size[0], size[1])))
                self.image_size = (max(Int(Float64(size[0]) * by), 1), max(Int(Float64(size[1]) * by), 1))
                self.image = picture(kit, path, self.image_size[0], self.image_size[1], 0xFF2A2A2A)
                self.image_size = size
        elif kind == WORDS or kind == TABLE:
            for line in text_of(head_of(path, MOST)).splitlines():
                self.lines.append(String(line))
        if self.state.code() != 0 or kind == NOTHING:
            for line in lines_of(String(HOME, self.number, "/said")):
                self.lines.append(line)

    def offer(mut self):
        self.offers.clear()
        self.chosen = 0
        for line in lines_of(OFFERS):
            var parts = line.split("|", 3)
            if len(parts) == 4 and (String(parts[0]) == self.comes or (self.comes == TABLE and parts[0] == WORDS)):
                self.offers.append(Offer(String(parts[1]), String(parts[2]), String(parts[3])))

    def try_out(mut self, mut kit: Kit) raises:
        """Each thing that can be done is done, one after the other, with a small one of the picture: one chooses by what it makes."""
        var path = self.path_in()
        var small = String(HOME, self.number, "/small.png")
        if path != self.tried:
            self.tried = path
            var all = String("/etc/shakira/have imagemagick && magick '", path, "' -resize ", TRIED, "x", TRIED, " ", small)
            for n in range(len(self.offers)):
                if self.offers[n].image >= 0:
                    kit.window.compositor.release_image(self.offers[n].image)
                    self.offers[n].image = -1
                if self.shows(n):
                    var at = String(HOME, self.number, "/try.", n)
                    all += String("; rm -f ", at, "; ", self.offers[n].line, " < ", small, " > ", at, ".part && mv ", at, ".part ", at)
            shell(all)
        for n in range(len(self.offers)):
            var at = String(HOME, self.number, "/try.", n)
            if self.shows(n) and self.offers[n].image < 0 and exists(at) and exists(small):
                var size = picture_size(at)
                if size[0] > 0:
                    self.offers[n].image = picture(kit, at, size[0], size[1], 0xFF2A2A2A)
                    self.offers[n].size = size
                    kit.dirty = True
                    return  # One a look: the window answers in between.

    def shows(self, n: Int) -> Bool:
        """Whether what the offer makes is a picture that can be tried."""
        return self.offers[n].package == "imagemagick" and self.offers[n].line.endswith("png:-")

    # Its numbers.

    def number_at(self, word: String) -> Int:
        """Which of the line's numbers holds the letter that WORD, `at N`, is of; -1 none."""
        if not word.startswith("at ") or self.naming:
            return -1
        try:
            var at = Int(word[byte=3:])
            var found = numbers_of(self.letters)
            for n in range(len(found)):
                if found[n].at <= at < found[n].at + found[n].many:
                    return n
        except:
            pass
        return -1

    def turn(mut self, mut kit: Kit, n: Int, line: String, steps: Int) raises:
        """The Nth number of LINE is so many steps larger."""
        self.write(line)
        var found = numbers_of(self.letters)
        if n >= len(found):
            return
        var number = found[n].copy()
        var whole = 0
        for i in range(number.at, number.at + number.many):
            if self.letters[i] != ".":
                whole = whole * 10 + ord(self.letters[i]) - 48
        # A large number goes in larger steps: a hundred of them are as much as it is.
        whole = max(whole + steps * (max(whole // 100, 1) if number.behind == 0 else 1), 0)
        var text = String(whole)
        while text.byte_length() <= number.behind:
            text = "0" + text
        var out = String()
        var many = text.byte_length()
        var at = 0
        for c in text.codepoint_slices():
            out += "." if number.behind > 0 and at == many - number.behind else ""
            out += String(c)
            at += 1
        var before = String().join(self.letters[: number.at])
        var after = String().join(self.letters[number.at + number.many :])
        self.write(before + out + after)
        self.writes = False
        self.go(kit)
        kit.dirty = True

    def turns(self, word: String) -> Bool:
        return self.number_at(word) >= 0

    def wheel(mut self, mut kit: Kit, by: Int, x: Int, y: Int) -> Bool:
        var n = self.number_at(kit.at(x, y))
        if n < 0:
            return False
        try:
            self.turn(kit, n, self.line(), 1 if by < 0 else -1)
        except:
            pass
        return True

    def drag(mut self, mut kit: Kit, word: String, by: Int) -> Bool:
        if self.pulled[0] < 0:
            var n = self.number_at(word)
            if n < 0 or abs(by) < kit.css(4):
                return False
            self.pulled = (n, self.line())
        try:
            self.turn(kit, self.pulled[0], String(self.pulled[1]), by // max(kit.css(5), 1))
        except:
            pass
        if not kit.held or kit.lifted:
            self.pulled = (-1, String())
        return True

    # What it does.

    def say(mut self, mut kit: Kit, word: String) raises:
        if word.startswith("at "):
            self.writes = True
            self.caret = Int(word[byte=3:])
        elif word == "end":
            self.writes = True
            self.caret = len(self.letters)
        elif word.startswith("offer "):
            var n = Int(word[byte=6:])
            self.write(String(self.offers[n].line))
            self.writes = False
            self.go(kit)
        elif word == "again":
            external_call["box_again", NoneType](self.box)
            kit.often = 8
        elif word == "else":
            self.write("")
            self.writes = False
            self.go(kit)
            self.offer()
        elif word == "keep":
            self.naming = True
            self.writes = True
            self.write("")
        elif word == "save":
            var end = ".png" if self.puts == PICTURE else (".mkv" if self.puts == FILM else ".txt")
            shell(String("cp ", self.path_out(), " /workspace/box-", self.number, end, "; /etc/shakira/open /workspace/box-", self.number, end))

    def key(mut self, mut kit: Kit, key: String, control: Bool) raises:
        if not self.writes:
            if not self.ran and len(self.offers) > 0 and key.startswith("Arrow"):
                var by = self.columns if key == "ArrowDown" or key == "ArrowUp" else 1
                self.chosen = (self.chosen + (by if key == "ArrowDown" or key == "ArrowRight" else -by)).clamp(0, len(self.offers) - 1)
                var top = self.chosen // self.columns * self.high_of(kit)  # It is seen.
                kit.show(min(max(kit.scrolled, top + self.high_of(kit) + kit.css(44) - kit.view.height), top), kit.view.height)
                return
            if not self.ran and len(self.offers) > 0 and key == "Enter" and len(self.letters) == 0:
                self.say(kit, String("offer ", self.chosen))
                return
            if key == "PageDown" or key == "ArrowDown" or key == "PageUp" or key == "ArrowUp":
                var by = kit.line * 3 if key.startswith("Arrow") else kit.view.height - kit.line
                kit.show((kit.scrolled + (by if key.endswith("Down") else -by)).clamp(0, kit.most), kit.view.height)
                return
            self.writes = True
        if key == "Enter":
            self.writes = False
            if self.naming:
                self.keep(kit)
            else:
                self.go(kit)
        elif key == "Escape":
            self.writes = False
            self.naming = False
            self.write(String(self.ran))
        elif key == "ArrowLeft":
            self.caret = max(self.caret - 1, 0)
        elif key == "ArrowRight":
            self.caret = min(self.caret + 1, len(self.letters))
        elif key == "Home" or (control and key == "a"):
            self.caret = 0
        elif key == "End" or (control and key == "e"):
            self.caret = len(self.letters)
        elif key == "Backspace" and self.caret > 0:
            self.caret -= 1
            _ = self.letters.pop(self.caret)
        elif key == "Delete" and self.caret < len(self.letters):
            _ = self.letters.pop(self.caret)
        elif control and key == "u":
            self.write("")
        elif not control and key.count_codepoints() == 1:
            self.letters.insert(self.caret, key)
            self.caret += 1

    def keep(mut self, mut kit: Kit) raises:
        """All the boxes up to this one as a command, which the shell knows from now on."""
        var name = self.line()
        self.naming = False
        self.write(String(self.ran))
        for c in name.codepoint_slices():
            if not (is_letter(String(c)) or is_digit(String(c)) or c == "-"):
                return
        if not name or exists("/usr/bin/" + name) or exists("/bin/" + name):
            return
        var chain = staged(self.ran)
        var at = self.source
        var first = self.path_in()
        for _ in range(64):
            if at == 0:
                break
            var lines = lines_of(String(HOME, at, "/line"))
            if len(lines) < 2:  # A program that shows a file: the command is for any other one, too.
                chain = String("cat \"${1:-", first, "}\" | ") + chain
                break
            chain = staged(lines[1]) + " | " + chain
            at = Int(lines[0])
            var run = lines_of(String(HOME, at, "/run"))
            if at != 0 and len(run) > 0:
                var parts = run[0].split(" ", 5)
                first = String(parts[5]) if len(parts) == 6 else String()
        with open("/usr/bin/" + name, "w") as f:
            f.write("#!/bin/sh\n# Made of boxes joined by hand.\n", chain, "\n")
        self.kept = name

    # What it looks like.

    def draw(mut self, mut kit: Kit) raises:
        var list = DrawList()
        var width = kit.window.width()
        var height = kit.window.height()
        list.rect(Rect(0, 0, width, height), GROUND)
        var top = self.draw_line(kit, list, width)
        var low = kit.touched() + kit.css(12) if self.ran or self.kept else 0
        var area = Rect(0, top, width, max(height - top - low, 1))
        list.clip(area)
        if self.lacks:
            kit.scrolls(area, 0)
            var told = lines_of("/tmp/shakira/doing/" + self.lacks)
            _ = kit.write(list, String("Fetching ", self.lacks, ", this once. ", told[len(told) - 1] if len(told) > 0 else String()), kit.css(16), top + kit.css(16), QUIET, width - kit.css(32))
        elif not self.ran:
            self.draw_offers(kit, list, area)
        elif self.image >= 0:
            self.draw_picture(kit, list, area)
        else:
            self.draw_words(kit, list, area)
        list.unclip()
        kit.bar(list)
        if low > 0:
            self.draw_foot(kit, list, width, height - low, low)
        kit.present(list)

    def draw_line(mut self, mut kit: Kit, mut list: DrawList, width: Int) raises -> Int:
        """The command, a letter a place to press, in as many rows as it takes; where it ends."""
        var pad = kit.css(14)
        var each = max(kit.line, kit.touched() - kit.css(6)) if kit.narrow() else kit.line + kit.css(4)
        var across = max((width - 2 * pad - 2 * kit.cell) // max(kit.cell, 1), 8)
        var rows = len(self.letters) // across + 1
        var high = rows * each + kit.css(16)
        list.rect(Rect(0, 0, width, high), SIDE)
        list.rect(Rect(0, high - kit.css(1), width, kit.css(1)), ACCENT if self.writes else LINE)
        kit.spot(Rect(0, 0, width, high), "end")
        var y = kit.css(8)
        _ = kit.write(list, "?" if self.naming else "$", pad, y + (each - kit.line) // 2, ACCENT)
        var left = pad + 2 * kit.cell
        var found = numbers_of(self.letters) if not self.naming else List[Number]()
        var row = List[String]()
        for n in range(len(self.letters)):
            var number = False
            for one in found:
                number = number or one.at <= n < one.at + one.many
            var x = left + n % across * kit.cell
            var at = y + n // across * each + (each - kit.line) // 2
            if number:
                list.rect(Rect(x, at + kit.line - kit.css(2), kit.cell, max(kit.css(1), 1)), ACCENT)
            _ = kit.write(list, self.letters[n], x, at, ACCENT if number else TEXT)
            kit.spot(Rect(x, y + n // across * each, kit.cell, each), String("at ", n))
        if len(self.letters) == 0:
            var hint = String("a name for this command, then Enter") if self.naming else String("or write any command here")
            _ = kit.write(list, hint, left, y + (each - kit.line) // 2, QUIET, width - left - pad)
        if self.writes:
            list.rect(Rect(left + self.caret % across * kit.cell, y + self.caret // across * each + (each - kit.line) // 2, max(kit.css(2), 1), kit.line), ACCENT)
        return high

    def high_of(self, kit: Kit) -> Int:
        """An offer's height."""
        return kit.css(150) if self.columns > 1 else max(kit.touched() + kit.css(4), kit.line * 2 + kit.css(12))

    def draw_tries(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        """The offers as what they make of the picture."""
        var pad = kit.css(10)
        var wide = (area.width - pad) // self.columns
        var each = self.high_of(kit)
        var head = kit.css(38)
        var rows = (len(self.offers) + self.columns - 1) // self.columns
        kit.scrolls(area, head + rows * each + pad)
        var y = area.y - kit.scrolled
        _ = kit.write(list, "What shall be made of it?", pad + kit.css(4), y + kit.css(10), TEXT, area.width - 2 * pad)
        for n in range(len(self.offers)):
            var says = String("offer ", n)
            var x = pad + n % self.columns * wide
            var top = y + head + n // self.columns * each
            var box = Rect(x, top, wide - pad, each - pad)
            if box.y + box.height <= area.y or box.y >= area.y + area.height:
                continue
            var lit = kit.pointed == says or (n == self.chosen and not kit.fingers)
            list.rect(box, RAISED if lit else SIDE)
            if lit:
                list.rect(Rect(box.x, box.y + box.height - kit.css(3), box.width, kit.css(3)), ACCENT)
            var into = Rect(box.x + kit.css(4), box.y + kit.css(4), box.width - kit.css(8), box.height - kit.line - kit.css(14))
            if self.offers[n].image >= 0:
                var size = self.offers[n].size
                var by = min(Float64(into.width) / Float64(size[0]), Float64(into.height) / Float64(size[1]))
                var w = max(Int(Float64(size[0]) * by), 1)
                var h = max(Int(Float64(size[1]) * by), 1)
                list.image(Rect(into.x + (into.width - w) // 2, into.y + (into.height - h) // 2, w, h), self.offers[n].image)
            else:
                var says_it = String("is being tried") if self.shows(n) else String("as a text")
                _ = kit.write(list, says_it, into.x + kit.css(6), into.y + (into.height - kit.line) // 2, QUIET, into.width - kit.css(12))
            _ = kit.write(list, self.offers[n].name, box.x + kit.css(8), box.y + box.height - kit.line - kit.css(6), ACCENT if lit else TEXT, box.width - kit.css(12))
            var seen = max(box.y, area.y)
            kit.spot(Rect(box.x, seen, box.width, min(box.y + box.height, area.y + area.height) - seen), says)

    def draw_offers(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        self.columns = max(area.width // kit.css(176), 2) if self.comes == PICTURE else 1
        if self.columns > 1:
            self.draw_tries(kit, list, area)
            return
        var pad = kit.css(14)
        var each = self.high_of(kit)
        var head = kit.css(44)
        kit.scrolls(area, head + len(self.offers) * each + pad)
        var y = area.y - kit.scrolled
        var asks = String("What shall be done with this ", self.comes, "?") if self.comes != NOTHING else String("What shall run here?")
        _ = kit.write(list, asks, pad, y + kit.css(12), TEXT, area.width - 2 * pad)
        y += head
        for n in range(len(self.offers)):
            var says = String("offer ", n)
            if y + each > area.y and y < area.y + area.height:
                if kit.pointed == says or (n == self.chosen and not kit.fingers):
                    list.rect(Rect(0, y, area.width, each), RAISED)
                _ = kit.write(list, self.offers[n].name, pad, y + kit.css(5), ACCENT, area.width - 2 * pad)
                _ = kit.write(list, self.offers[n].line, pad, y + kit.css(5) + kit.line, QUIET, area.width - 2 * pad)
                kit.spot(Rect(0, max(y, area.y), area.width, min(each, area.y + area.height - y)), says)
            y += each

    def draw_picture(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        kit.scrolls(area, 0)
        var pad = kit.css(10)
        var by = min(Float64(area.width - 2 * pad) / Float64(self.image_size[0]), Float64(area.height - 2 * pad) / Float64(self.image_size[1]))
        by = min(by, max(Float64(kit.scale) / 1000, 1) * 4)
        var wide = max(Int(Float64(self.image_size[0]) * by), 1)
        var high = max(Int(Float64(self.image_size[1]) * by), 1)
        list.image(Rect(area.x + (area.width - wide) // 2, area.y + (area.height - high) // 2, wide, high), self.image)

    def draw_words(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        var pad = kit.css(14)
        kit.scrolls(area, len(self.lines) * kit.line + 2 * pad)
        var colour = BAD if self.state.code() != 0 and self.puts == NOTHING else TEXT
        for n in range(max((kit.scrolled - pad) // kit.line, 0), len(self.lines)):
            var y = area.y + pad + n * kit.line - kit.scrolled
            if y >= area.y + area.height:
                break
            _ = kit.write(list, self.lines[n], pad, y, colour, area.width - 2 * pad)
        if len(self.lines) == 0:
            var said = String("It is at work.") if self.state.runs() else (String("Waits for what comes in.") if self.comes == NOTHING and self.source != 0 else String("It has put out nothing."))
            if self.puts == FILM:
                said = String("A film, ", sized(self.state.went()), ". Save keeps it and plays it.")
            elif self.puts == BYTES:
                said = sized(self.state.went()) + " that are neither a picture nor a text."
            _ = kit.write(list, said, pad, area.y + pad, QUIET, area.width - 2 * pad)

    def draw_foot(mut self, mut kit: Kit, mut list: DrawList, width: Int, y: Int, high: Int) raises:
        list.rect(Rect(0, y, width, high), SIDE)
        list.rect(Rect(0, y, width, kit.css(1)), LINE)
        var right = width - kit.css(8)
        var each = kit.touched()
        var ends: List[Tuple[String, String]] = []
        if self.ran and not self.lacks:
            ends = [(String("Else" if kit.narrow() else "Something else"), String("else"))]
            if not kit.narrow():
                ends.append((String("Save"), String("save")))
            ends.append((String("Keep" if kit.narrow() else "Keep as a command"), String("keep")))
        for end in ends:
            right -= kit.button_wide(end[0])
            _ = kit.button(list, end[0], right, y + kit.css(6), each, end[1])
            right -= kit.css(6)
        var said = String()
        if self.kept:
            said = String("Now ", self.kept, " is a command.")
        elif self.ran:
            said = String(sized(self.state.came()), " in, ") if self.source != 0 else String()
            said += String(sized(self.state.went()), " out, ", self.state.took(), " ms")
            if self.state.runs():
                said += ", at work"
            elif self.state.code() != 0:
                said += String(", ended with ", self.state.code())
        _ = kit.write(list, said, kit.css(14), y + (high - kit.line) // 2, BAD if self.state.code() != 0 and not self.state.runs() else QUIET, right - kit.css(14))


def main() raises:
    var number = Int(getenv("CABLE", "0"))
    if number == 0:
        number = 1000 + Int(external_call["getpid", Int32]())
    var source = 0
    var words = List[String]()
    for word in argv()[1:]:
        words.append(String(word))
    if len(words) > 1 and words[0] == "--from":
        source = Int(words[1])
        var rest = List[String](words[2:])
        words = rest^
    var line = String(" ").join(words)
    var kit = Kit(line if line else String("what now?"), 560, 460)
    var box = Box(number, source, line)
    if line:
        box.go(kit)
    kit.often = 8
    box.look(kit)
    run(box, kit)
    external_call["box_end", NoneType](box.box)
