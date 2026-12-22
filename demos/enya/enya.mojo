"""enya: cher's launcher, a whitney window that finds an application as its name is typed and runs it.

  enya

The applications are those their packages declare, /usr/share/applications/*.desktop (freedesktop's
desktop entries: Name and Exec), programs that open windows. Typing narrows them to those whose name
or command holds its characters in order, any case, best first (as Neovim's telescope and fzf find):
a run of them counts, and one at the start or a word's (after - _ . or a space), and a shorter name.
The arrows, or Control with n and p (j and k), choose; Tab puts the command chosen in the line, to type
its arguments after; Enter runs the chosen application, or the line as typed where it holds a space; a
click on an application runs it. Sizes are CSS pixels times the screen's scale, which a RESIZE says.
enya is gone once it has run one, or Escape is typed, or it loses the focus: a launcher, not a window
that stays (cher shows it as a popup, centred: its keys file's `popup enya`).
"""

from std.ffi import external_call
from std.os import listdir

from aretha import Rect
from tina import CLOSE, FOCUS, FRAME, KEY, POINTER, POLL_IN, RELEASE, RESIZE, SCROLL, Ending, PollFd, Record, poll
from whitney import Atlas, DrawList, Window, default_atlas

comptime PIXELS = 16
comptime PAD = 10
comptime NARROW = 500  # A window narrower, in CSS pixels, is on a phone's screen,
comptime TOUCH = 44  # its rows at least this tall.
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
    return before == ord("-") or before == ord("_") or before == ord(".") or before == ord(" ")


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


comptime APPLICATIONS = "/usr/share/applications"


@fieldwise_init
struct Application(Copyable, Movable):
    var name: String
    var command: String


def applications() -> List[Application]:
    """The applications the packages declare: each desktop entry's Name and Exec (its field codes,
    %u and the like, left out), by name."""
    var found = List[Application]()
    try:
        for file in listdir(APPLICATIONS):
            if not file.endswith(".desktop"):
                continue
            var name = String()
            var command = String()
            try:
                with open(String(APPLICATIONS, "/", file), "r") as f:
                    var entry = False  # In its [Desktop Entry] group, not an action's.
                    for line in f.read().splitlines():
                        if line.startswith("["):
                            entry = line == "[Desktop Entry]"
                        elif not entry:
                            continue
                        elif line.startswith("Name="):
                            name = String(line[byte=5:])
                        elif line.startswith("Exec="):
                            for word in line[byte=5:].split(" "):
                                if word and not word.startswith("%"):
                                    command += (" " if command else "") + String(word)
            except:
                continue  # Not readable: not offered.
            if not name or not command:
                continue
            var at = len(found)
            while at > 0 and name.lower() < found[at - 1].name.lower():
                at -= 1
            found.insert(at, Application(name, command))
    except:
        pass  # No folder: no applications.
    return found^


@fieldwise_init
struct Found(Copyable, Movable):
    var application: Application
    var places: List[Int]  # Its name's letters the query matched (none where its command matched).
    var score: Int


struct Launcher(Movable):
    var window: Window
    var atlas: Atlas
    var scale: Int  # The screen's, in thousandths.
    var line: Int  # A row's height.
    var cell: Int
    var baseline: Int  # A row's text's, from its top.
    var applications: List[Application]
    var query: String
    var found: List[Found]
    var named: Bool  # The line is an application's whole name, which may hold spaces.
    var selected: Int
    var top: Int
    var running: Bool

    def __init__(out self) raises:
        self.window = Window("enya", 560, 360)
        self.atlas = default_atlas(self.window.compositor, PIXELS)
        self.scale = 1000
        self.line = 0
        self.cell = 0
        self.baseline = 0
        self.applications = applications()
        self.query = String()
        self.found = List[Found]()
        self.named = False
        self.selected = 0
        self.top = 0
        self.running = True
        self.measure()
        self.find()

    def css(self, pixels: Int) -> Int:
        """CSS pixels as the screen's."""
        return pixels * self.scale // 1000

    def narrow(self) -> Bool:
        return self.window.width() < self.css(NARROW)

    def measure(mut self) raises:
        """A row's height and its text's place, for the font's size and the window's width."""
        var text = self.atlas.font.line_height()
        self.line = max(text + self.css(6), self.css(TOUCH) if self.narrow() else 0)
        self.baseline = (self.line - text) // 2 + self.atlas.font.ascent
        self.cell = (self.atlas.glyph(self.window.compositor, ord("0")).advance + 32) // 64

    def resize(mut self, width: Int, height: Int, scale: Int) raises:
        """The window at the size its manager gives, on a screen of the scale (0 unknown)."""
        self.window.resize(width, height)
        if scale != 0 and scale != self.scale:
            self.scale = scale
            self.atlas.size(self.css(PIXELS))
        self.measure()
        self.move(self.selected)

    def row_at(self, y: Int) -> Int:
        """The application shown at the height, or -1."""
        var row = self.top + y // self.line - 1
        return row if y >= self.line and row < min(self.top + self.rows(), len(self.found)) else -1

    def pointer(mut self, action: UInt32, y: Int) -> Bool:
        """The pointer chooses the application under it, and runs it as a press on it ends there."""
        var row = self.row_at(y)
        if row < 0:
            return False
        var chosen = row == self.selected
        if action == RELEASE:
            if chosen:
                self.run()
        elif not chosen:
            self.selected = row
        return not chosen

    def rows(self) -> Int:
        """Rows of applications between the line typed and the tooltip."""
        return max((self.window.height() - 2 * self.line) // self.line, 1)

    def find(mut self):
        """`found` again for the query: its first word's matches, best first, and before them the
        application that it names whole."""
        self.found.clear()
        self.named = False
        var words = self.query.split(" ")
        var wanted = String(words[0]) if len(words) > 0 else String()
        for application in self.applications:
            var places = matched(application.name, wanted)
            var points = score(application.name, places) if wanted else 0
            if wanted and not places:
                var in_command = matched(application.command, wanted)
                if not in_command:
                    continue
                points = score(application.command, in_command)
            if wanted and application.name.lower() == self.query.lower():
                self.named = True
                points = Int.MAX
            var found = Found(application.copy(), places.copy(), points)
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
        """The chosen application, or the line as typed where it holds a space and is no application's
        name; enya ends."""
        var command = self.query if " " in self.query and not self.named else (self.found[self.selected].application.command if self.found else String())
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
            self.query = self.found[self.selected].application.command + " "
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
        # The line typed, and how many applications it finds.
        var baseline = self.baseline
        var pen = list.text(self.atlas, self.window.compositor, "> ", self.css(PAD), baseline, ACCENT)
        pen = list.text(self.atlas, self.window.compositor, self.query, pen, baseline, TEXT)
        _ = list.text(self.atlas, self.window.compositor, "_", pen, baseline, ACCENT)
        var count = String(len(self.found), "/", len(self.applications))
        _ = list.text(self.atlas, self.window.compositor, count, width - self.css(PAD) - count.byte_length() * self.cell, baseline, QUIET)
        # The applications found, the letters matched in the accent, each one's command after.
        for row in range(self.rows()):
            var at = self.top + row
            if at >= len(self.found):
                break
            var y = (row + 1) * self.line
            if at == self.selected:
                list.rect(Rect(0, y, width, self.line), RAISED)
            ref found = self.found[at]
            var x = self.css(PAD)
            var at_byte = 0
            for letter in found.application.name.codepoint_slices():
                x = list.text(self.atlas, self.window.compositor, letter, x, y + self.baseline, ACCENT if at_byte in found.places else TEXT)
                at_byte += letter.byte_length()
            _ = list.text(self.atlas, self.window.compositor, String("  ", found.application.command), x, y + self.baseline, QUIET)
        # The tooltip: each key in the accent, then what it does.
        var x = self.css(PAD)
        var hints: List[Tuple[String, String]] = [(String("↑/↓"), String("choose")), (String("tab"), String("complete")), (String("enter"), String("run")), (String("esc"), String("quit"))]
        for hint in hints:
            x = list.text(self.atlas, self.window.compositor, hint[0], x, height - self.line + self.baseline, ACCENT)
            x = list.text(self.atlas, self.window.compositor, String(" ", hint[1], "  "), x, height - self.line + self.baseline, QUIET)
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
                elif record.type == POINTER:
                    dirty = launcher.pointer(record.action, Int(record.y)) or dirty
                elif record.type == SCROLL:
                    launcher.move(launcher.selected + (1 if record.y > 0 else -1))
                    dirty = True
                elif record.type == RESIZE and record.x > 0 and record.y > 0:
                    launcher.resize(Int(record.x), Int(record.y), Int(record.scale()))
                    dirty = True
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE or (record.type == FOCUS and record.action == 0):
                    launcher.running = False  # Closed, or the focus gone elsewhere: a launcher does not stay.
        if launcher.running and dirty and not waiting:
            launcher.draw()
            waiting = True
            dirty = False
