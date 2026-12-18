"""enya: cher's launcher, a whitney window that finds a program on the PATH as it is typed and runs it.

  enya

Typing narrows the programs to those whose names hold its characters in order, any case, best first
(as Neovim's telescope and fzf find): a run of them counts, and one at the name's start or a word's
(after - _ .), and a shorter name. The arrows, or Control with n and p (j and k), choose; Tab puts the
name chosen in the line, to type its arguments after; Enter runs the chosen program, or the line as
typed where it holds a space, and enya ends; Escape ends it.
"""

from std.ffi import external_call
from std.os import getenv, listdir
from std.os.path import isdir

from aretha import Rect
from tina import CLOSE, FRAME, KEY, POLL_IN, RELEASE, RESIZE, Ending, PollFd, Record, poll
from whitney import Atlas, DrawList, Window, default_atlas

comptime PIXELS = 16
comptime PAD = 10
comptime CONTROL: UInt32 = 2
# The terminal's palette, RGBA words, red in the low byte.
comptime GROUND: UInt32 = 0xFF262626
comptime RAISED: UInt32 = 0xFF363636
comptime TEXT: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF77736C


def lower(byte: UInt8) -> UInt8:
    return byte + 32 if byte >= UInt8(ord("A")) and byte <= UInt8(ord("Z")) else byte


def starts_word(name: Span[UInt8, _], at: Int) -> Bool:
    if at == 0:
        return True
    var before = Int(name[at - 1])
    return before == ord("-") or before == ord("_") or before == ord(".")


def matched(name: String, query: String) -> List[Int]:
    """Where the query's characters fall in the name, each the first in order (any case); empty
    where they do not all."""
    var places = List[Int]()
    var letters = name.as_bytes()
    var wanted = query.as_bytes()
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


def programs() -> List[String]:
    """The PATH's programs, each name once (its first folder's), by name."""
    var names = List[String]()
    var path = getenv("PATH", "/usr/bin:/bin")
    for folder in path.split(":"):
        if not folder:
            continue
        try:
            for name in listdir(String(folder)):
                if name in names or isdir(String(folder, "/", name)):
                    continue
                var at = len(names)
                while at > 0 and name < names[at - 1]:
                    at -= 1
                names.insert(at, name)
        except:
            pass  # A folder that is not there.
    return names^


@fieldwise_init
struct Found(Copyable, Movable):
    var name: String
    var places: List[Int]  # Its letters the query matched.
    var score: Int


struct Launcher(Movable):
    var window: Window
    var atlas: Atlas
    var line: Int
    var cell: Int
    var ascent: Int
    var programs: List[String]
    var query: String
    var found: List[Found]
    var selected: Int
    var top: Int
    var running: Bool

    def __init__(out self) raises:
        self.window = Window("enya", 640, 400)
        self.atlas = default_atlas(self.window.compositor, PIXELS)
        self.line = self.atlas.font.line_height() + 6
        self.ascent = self.atlas.font.ascent
        self.cell = (self.atlas.glyph(self.window.compositor, ord("0")).advance + 32) // 64
        self.programs = programs()
        self.query = String()
        self.found = List[Found]()
        self.selected = 0
        self.top = 0
        self.running = True
        self.find()

    def rows(self) -> Int:
        """Rows of programs between the line typed and the tooltip."""
        return max((self.window.height() - 2 * self.line) // self.line, 1)

    def find(mut self):
        """`found` again for the query: its first word's matches, best first."""
        self.found.clear()
        var words = self.query.split(" ")
        var wanted = String(words[0]) if len(words) > 0 else String()
        for name in self.programs:
            var places = matched(name, wanted)
            if wanted and not places:
                continue
            var found = Found(name, places.copy(), score(name, places) if wanted else 0)
            var at = len(self.found)
            while at > 0 and found.score > self.found[at - 1].score:
                at -= 1
            self.found.insert(at, found^)
        self.selected = 0
        self.top = 0

    def move(mut self, to: Int):
        self.selected = max(0, min(to, len(self.found) - 1))
        if self.selected < self.top:
            self.top = self.selected
        elif self.selected >= self.top + self.rows():
            self.top = self.selected - self.rows() + 1

    def run(mut self):
        """The chosen program, or the line as typed where it holds a space; enya ends."""
        var command = self.query if " " in self.query else (self.found[self.selected].name if self.found else String())
        if command:
            var line = command + " &\0"  # A C string; the shell returns at once.
            _ = external_call["system", Int32](line.unsafe_ptr())
        self.running = False

    def key(mut self, record: Record) -> Bool:
        """A key: the line typed, a choice, or a run; whether anything shown changed."""
        var key = String(record.key())
        var control = (record.modifiers & CONTROL) != 0
        if key == "ArrowDown" or (control and (key == "n" or key == "j")):
            self.move(self.selected + 1)
        elif key == "ArrowUp" or (control and (key == "p" or key == "k")):
            self.move(self.selected - 1)
        elif key == "Enter":
            self.run()
        elif key == "Escape":
            self.running = False
        elif key == "Tab" and self.found:
            self.query = self.found[self.selected].name + " "
            self.find()
        elif key == "Backspace":
            var kept = String()
            var count = self.query.count_codepoints()
            var n = 0
            for piece in self.query.codepoint_slices():
                n += 1
                if n < count:
                    kept += String(piece)
            self.query = kept^
            self.find()
        elif not control and key.count_codepoints() == 1:
            self.query += key
            self.find()
        else:
            return False
        return True

    def draw(mut self) raises:
        var width = self.window.width()
        var height = self.window.height()
        var list = DrawList()
        list.rect(Rect(0, 0, width, height), GROUND)
        # The line typed, and how many programs it finds.
        var baseline = self.ascent + 3
        var pen = list.text(self.atlas, self.window.compositor, "> ", PAD, baseline, ACCENT)
        pen = list.text(self.atlas, self.window.compositor, self.query, pen, baseline, TEXT)
        _ = list.text(self.atlas, self.window.compositor, "_", pen, baseline, ACCENT)
        var count = String(len(self.found), "/", len(self.programs))
        _ = list.text(self.atlas, self.window.compositor, count, width - PAD - count.byte_length() * self.cell, baseline, QUIET)
        # The programs found, the letters matched in the accent.
        for row in range(self.rows()):
            var at = self.top + row
            if at >= len(self.found):
                break
            var y = (row + 1) * self.line
            if at == self.selected:
                list.rect(Rect(0, y, width, self.line), RAISED)
            ref found = self.found[at]
            var x = PAD
            var at_byte = 0
            for letter in found.name.codepoint_slices():
                x = list.text(self.atlas, self.window.compositor, letter, x, y + self.ascent + 3, ACCENT if at_byte in found.places else TEXT)
                at_byte += letter.byte_length()
        # The tooltip: each key in the accent, then what it does.
        var x = PAD
        var hints: List[Tuple[String, String]] = [(String("↑/↓"), String("choose")), (String("tab"), String("complete")), (String("enter"), String("run")), (String("esc"), String("quit"))]
        for hint in hints:
            x = list.text(self.atlas, self.window.compositor, hint[0], x, height - self.line + self.ascent + 3, ACCENT)
            x = list.text(self.atlas, self.window.compositor, String(" ", hint[1], "  "), x, height - self.line + self.ascent + 3, QUIET)
        self.window.present(list.draws, [Rect(0, 0, width, height)])


def main() raises:
    var ending = Ending()
    var launcher = Launcher()
    var records = List[Record]()
    var waiting = False  # For the manager's FRAME: the last frame is not on the screen yet.
    var dirty = True
    while launcher.running:
        var fds: List[PollFd] = [PollFd(launcher.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0)]
        _ = poll(Span(fds), 0 if dirty and not waiting else -1)
        if fds[1].revents != 0:
            break
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = launcher.window.read(records)
            for ref record in records:
                if record.type == KEY and record.action != RELEASE:
                    dirty = launcher.key(record) or dirty
                elif record.type == RESIZE and record.x > 0 and record.y > 0:
                    launcher.window.resize(Int(record.x), Int(record.y))
                    launcher.move(launcher.selected)
                    dirty = True
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE:
                    launcher.running = False
        if launcher.running and dirty and not waiting:
            launcher.draw()
            waiting = True
            dirty = False
