"""adele: cher's file browser and picker, a whitney window on tina's directory core (tina.directory).

  adele [DIR]                                  browses, from DIR (else the home folder)
  adele pick [--multiple] [--folders] [DIR]    the same; prints the paths picked, one a line, or
                                               nothing and status 1 where cancelled

`adele pick` is how a program asks for files (tina.directory.pick runs it). Every command is a key,
as in Neovim: j and k (or the arrows) move, g and G go to the first and the last, l (or the right
arrow) opens a folder, h (the left arrow, Backspace) the one above; / narrows the list to the names
holding what is typed (Enter keeps it, Escape drops it); . shows the hidden ones; space marks (with
--multiple); Enter opens a folder, or picks a file (with the marked ones), or with --folders picks
the folder under it; y puts the path on the clipboard; q or Escape leaves (cancels a pick).
Browsing, Enter on a file runs the command ~/.config/adele/open gives for the end of its name (lines
`SUFFIX COMMAND`, the path appended, `.txt vi` say), else puts its path on the clipboard.

The bar at the top has a button for each command but the moves, the settings' as checkboxes (the
hidden ones shown), and a click on one does what its key does; a click on a row selects it, on the
selected one opens it. The tooltip at the bottom says the keys. ~/.config/adele/config turns either
off: `bar off`, `tooltip off` (lines; both on without the file).
"""

from std.ffi import external_call
from std.os import getenv
from std.sys import argv, exit

from aretha import Rect
from tina import CLOSE, FRAME, KEY, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, Ending, PollFd, Record, poll
from tina.directory import Directory, Entry, joined
from whitney import Atlas, DrawList, Window, default_atlas

comptime PIXELS = 18
comptime PAD = 10
# The terminal's palette, RGBA words, red in the low byte.
comptime GROUND: UInt32 = 0xFF262626
comptime RAISED: UInt32 = 0xFF363636
comptime TEXT: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF77736C
comptime FOLDER = ""
comptime FILE = ""
comptime MARK = ""


@fieldwise_init
struct Button(Copyable, Movable):
    var label: String  # What it does, a checkbox first for a setting.
    var key: String  # The key that does the same.
    var command: String  # Browser.command's.
    var lit: Bool  # Its state on: a search typed.
    var check: Int  # A setting's checkbox before its label: 0 none, 1 off, 2 on.


def settings() -> Tuple[Bool, Bool]:
    """~/.config/adele/config's: whether the bar and the tooltip are shown (both, without the file)."""
    var bar = True
    var tooltip = True
    try:
        with open(getenv("HOME") + "/.config/adele/config", "r") as f:
            for line in f.read().splitlines():
                var words = line.split()
                if len(words) == 2 and words[0] == "bar":
                    bar = String(words[1]) != "off"
                elif len(words) == 2 and words[0] == "tooltip":
                    tooltip = String(words[1]) != "off"
    except:
        pass
    return (bar, tooltip)


def human(size: Int) -> String:
    """A size as people read it: 512, 3.2K, 41M."""
    if size < 1024:
        return String(size)
    var units = "KMGT"
    var value = Float64(size)
    var unit = -1
    while value >= 1024 and unit < 3:
        value /= 1024
        unit += 1
    var tenths = Int(value * 10 + 0.5)
    var number = String(tenths // 10) if tenths >= 100 else String(tenths // 10, ".", tenths % 10)
    return number + String(units[byte=unit])


def without_last(text: String) -> String:
    var kept = String()
    var count = text.count_codepoints()
    var n = 0
    for piece in text.codepoint_slices():
        n += 1
        if n < count:
            kept += String(piece)
    return kept^


struct Browser(Movable):
    var window: Window
    var atlas: Atlas
    var line: Int  # A row's height.
    var cell: Int  # A character's width (the font is monospaced).
    var ascent: Int
    var icons: Bool  # The font has the Nerd Font's icons (whitney-fonts); else plain characters stand in.
    var directory: Directory
    var selected: Int  # In `directory.shown`.
    var top: Int  # The first row shown.
    var marked: List[String]  # Paths marked (--multiple).
    var searching: Bool  # Typing narrows the list.
    var picking: Bool
    var multiple: Bool
    var folders: Bool
    var picked: List[String]
    var running: Bool
    var note: String  # Said for a while: "copied", an error.
    var bar: Bool  # The buttons at the top.
    var tooltip: Bool  # The keys at the bottom.
    var pressed: List[Tuple[Rect, String]]  # Each button's place and command, as last drawn.

    def __init__(out self, start: String, picking: Bool, multiple: Bool, folders: Bool) raises:
        self.window = Window("adele", 760, 520)
        self.atlas = default_atlas(self.window.compositor, PIXELS)
        self.line = self.atlas.font.line_height() + 6
        self.ascent = self.atlas.font.ascent
        self.icons = self.atlas.font.has(0xF07B)
        self.cell = (self.atlas.glyph(self.window.compositor, ord("0")).advance + 32) // 64
        self.directory = Directory(start)
        self.selected = 0
        self.top = 0
        self.marked = List[String]()
        self.searching = False
        self.picking = picking
        self.multiple = multiple
        self.folders = folders
        self.picked = List[String]()
        self.running = True
        self.note = String()
        var shown = settings()
        self.bar = shown[0]
        self.tooltip = shown[1]
        self.pressed = List[Tuple[Rect, String]]()

    def first_row(self) -> Int:
        """Where the entries begin: below the bar and the path."""
        return (2 if self.bar else 1) * self.line

    def rows(self) -> Int:
        """Rows of entries between the path and the tooltip."""
        var below = self.line if self.tooltip else 0
        return max((self.window.height() - self.first_row() - below) // self.line, 1)

    def go(mut self, path: String):
        try:
            var directory = Directory(path, self.directory.hidden)
            self.directory = directory^
            self.selected = 0
            self.top = 0
            self.note = String()
        except e:
            self.note = String("cannot open ", path)

    def move(mut self, to: Int):
        var count = len(self.directory.shown)
        self.selected = max(0, min(to, count - 1))
        if self.selected < self.top:
            self.top = self.selected
        elif self.selected >= self.top + self.rows():
            self.top = self.selected - self.rows() + 1

    def current(self) -> String:
        return self.directory.child(self.selected) if self.directory.shown else self.directory.path

    def pick(mut self, path: String):
        """The pick done: the marked paths with it, printed once the window has gone."""
        self.picked = self.marked.copy() if self.marked else List[String]()
        if path not in self.picked:
            self.picked.append(path)
        self.running = False

    def open_file(mut self, path: String):
        """A file opened while browsing: its command from ~/.config/adele/open, else its path copied."""
        try:
            with open(getenv("HOME") + "/.config/adele/open", "r") as f:
                for line in f.read().splitlines():
                    var words = line.split(" ", 1)
                    if len(words) == 2 and path.endswith(String(words[0])):
                        var command = String(words[1]) + " '" + path.replace("'", "'\\''") + "' &\0"
                        _ = external_call["system", Int32](command.unsafe_ptr())
                        self.note = String("opened with ", words[1])
                        return
        except:
            pass
        self.copy(path)

    def copy(mut self, path: String):
        try:
            with open("/dev/clip", "w") as f:
                f.write(path)
            self.note = String("copied")
        except:
            self.note = String("no clipboard")

    def enter(mut self):
        if not self.directory.shown:
            return
        var entry = self.directory.entry(self.selected)
        var path = self.current()
        if entry.folder and self.picking and self.folders:
            self.pick(path)
        elif entry.folder:
            self.go(path)
        elif self.picking and not self.folders:
            self.pick(path)
        elif not self.picking:
            self.open_file(path)

    def key(mut self, record: Record) -> Bool:
        """A key's command; whether anything shown changed."""
        var key = String(record.key())
        if self.searching:
            if key == "Escape":
                self.searching = False
                self.directory.query = String()
            elif key == "Enter":
                self.searching = False
            elif key == "Backspace":
                self.directory.query = without_last(self.directory.query)
            elif key.count_codepoints() == 1:
                self.directory.query += key
            else:
                return False
            self.directory.narrow()
            self.move(0)
            return True
        if key == "j" or key == "ArrowDown":
            self.move(self.selected + 1)
        elif key == "k" or key == "ArrowUp":
            self.move(self.selected - 1)
        elif key == "g" or key == "Home":
            self.move(0)
        elif key == "G" or key == "End":
            self.move(len(self.directory.shown) - 1)
        elif key == "PageDown":
            self.move(self.selected + self.rows())
        elif key == "PageUp":
            self.move(self.selected - self.rows())
        elif key == "l" or key == "ArrowRight":
            return self.command("open")
        elif key == "h" or key == "ArrowLeft" or key == "Backspace":
            return self.command("up")
        elif key == "Enter":
            return self.command("enter")
        elif key == "/":
            return self.command("find")
        elif key == ".":
            return self.command("hidden")
        elif key == " ":
            return self.command("mark")
        elif key == "y":
            return self.command("copy")
        elif key == "q" or key == "Escape":
            return self.command("quit")
        else:
            return False
        return True

    def command(mut self, command: String) -> Bool:
        """A command, a key's or a button's: open, up, enter, find, hidden, mark, copy or quit; whether
        anything shown changed."""
        if command == "open":
            if self.directory.shown and self.directory.entry(self.selected).folder:
                self.go(self.current())
        elif command == "up":
            var was = self.directory.path
            self.go(self.directory.parent())
            for i in range(len(self.directory.shown)):
                if self.directory.child(i) == was:
                    self.move(i)
        elif command == "enter":
            self.enter()
        elif command == "find":
            self.searching = True
            self.directory.query = String()
            self.directory.narrow()
        elif command == "hidden":
            self.directory.hidden = not self.directory.hidden
            self.directory.narrow()
            self.move(0)
        elif command == "mark" and self.multiple and self.directory.shown:
            var path = self.current()
            var at = -1
            for i in range(len(self.marked)):
                if self.marked[i] == path:
                    at = i
            if at >= 0:
                _ = self.marked.pop(at)
            else:
                self.marked.append(path)
            self.move(self.selected + 1)
        elif command == "copy":
            self.copy(self.current())
        elif command == "quit":
            self.running = False
        else:
            return False
        return True

    def click(mut self, x: Int, y: Int) -> Bool:
        """A click: a button's command; on a row, that row selected, the selected one opened."""
        var command = String()
        for pressed in self.pressed:
            var at = pressed[0]
            if x >= at.x and x < at.x + at.width and y >= at.y and y < at.y + at.height:
                command = pressed[1]
        if command:
            return self.command(command)
        var first = self.first_row()
        if y < first or y >= first + self.rows() * self.line:
            return False
        var row = self.top + (y - first) // self.line
        if row >= len(self.directory.shown):
            return False
        if row == self.selected:
            self.enter()
        else:
            self.move(row)
        return True

    def buttons(self) -> Tuple[List[Button], List[Button]]:
        """The bar's buttons at its left, and at its right: a command each, as its key does it."""
        var searched = self.searching or self.directory.query.byte_length() > 0
        var left: List[Button] = [
            Button(String("up"), String("h"), String("up"), False, 0),
            Button(String("find"), String("/"), String("find"), searched, 0),
            Button(String("hidden"), String("."), String("hidden"), False, 2 if self.directory.hidden else 1),
        ]
        if self.multiple:
            left.append(Button(String("mark ", len(self.marked)) if self.marked else String("mark"), String("space"), String("mark"), False, 0))
        if not self.picking:
            left.append(Button(String("copy path"), String("y"), String("copy"), False, 0))
        var right: List[Button] = [
            Button(String("pick") if self.picking else String("open"), String("enter"), String("enter"), False, 0),
            Button(String("cancel") if self.picking else String("quit"), String("q"), String("quit"), False, 0),
        ]
        return (left^, right^)

    def hints(self) -> List[Tuple[String, String]]:
        """The tooltip's keys and what each does."""
        var hints: List[Tuple[String, String]] = [(String("hjkl/arrows"), String("navigate")), (String("/"), String("find")), (String("."), String("hidden"))]
        if self.multiple:
            hints.append((String("space"), String("mark")))
        hints.append((String("enter"), String("pick") if self.picking else String("open")))
        if not self.picking:
            hints.append((String("y"), String("copy path")))
        hints.append((String("q"), String("cancel") if self.picking else String("quit")))
        return hints^

    def box(self) -> Int:
        """A checkbox's side: most of a line."""
        return self.line - 12

    def button_width(self, button: Button) -> Int:
        var checkbox = self.box() + self.cell if button.check else 0
        return checkbox + (button.label.count_codepoints() + 1 + button.key.count_codepoints()) * self.cell + 20

    def button(mut self, mut list: DrawList, button: Button, x: Int) raises -> Int:
        """A button at x on the bar, flat: a setting's checkbox (an outlined box, filled in the accent
        where on), its label, then its key in the accent; its width."""
        var width = self.button_width(button)
        list.rect(Rect(x, 2, width, self.line - 4), ACCENT if button.lit else RAISED)
        var pen = x + 10
        if button.check:
            var side = self.box()
            var top = (self.line - side) // 2
            list.rect(Rect(pen, top, side, side), TEXT)
            list.rect(Rect(pen + 2, top + 2, side - 4, side - 4), RAISED)
            if button.check == 2:
                list.rect(Rect(pen + 4, top + 4, side - 8, side - 8), ACCENT)
            pen += side + self.cell
        pen = list.text(self.atlas, self.window.compositor, button.label, pen, self.ascent + 3, GROUND if button.lit else TEXT)
        _ = list.text(self.atlas, self.window.compositor, button.key, pen + self.cell, self.ascent + 3, GROUND if button.lit else ACCENT)
        self.pressed.append((Rect(x, 0, width, self.line), button.command))
        return width

    def draw(mut self) raises:
        var width = self.window.width()
        var height = self.window.height()
        var list = DrawList()
        list.rect(Rect(0, 0, width, height), GROUND)
        self.pressed.clear()
        if self.bar:
            var buttons = self.buttons()
            var x = PAD
            for button in buttons[0]:
                x += self.button(list, button, x) + 6
            var right = width - PAD
            for button in buttons[1]:
                right -= self.button_width(button) + 6
            for button in buttons[1]:
                right += self.button(list, button, right) + 6
        # The folder's path, and what adele is doing; without the tooltip, the search or a note.
        var path_row = self.line if self.bar else 0
        var side = String("pick") if self.picking else String("browse")
        var side_colour = QUIET
        if not self.tooltip and (self.searching or self.directory.query):
            side = String("/", self.directory.query, String("_") if self.searching else String())
            side_colour = ACCENT
        elif not self.tooltip and self.note:
            side = self.note
            side_colour = TEXT
        _ = list.text(self.atlas, self.window.compositor, self.directory.path, PAD, path_row + self.ascent + 3, ACCENT)
        _ = list.text(self.atlas, self.window.compositor, side, width - PAD - side.count_codepoints() * self.cell, path_row + self.ascent + 3, side_colour)
        var columns = max((width - 2 * PAD) // max(self.cell, 1) - 4, 8)
        for row in range(self.rows()):
            var at = self.top + row
            if at >= len(self.directory.shown):
                break
            var y = self.first_row() + row * self.line
            if at == self.selected:
                list.rect(Rect(0, y, width, self.line), RAISED)
            var entry = self.directory.entry(at)
            var baseline = y + self.ascent + 3
            var path = joined(self.directory.path, entry.name)
            if path in self.marked:
                _ = list.text(self.atlas, self.window.compositor, String(MARK) if self.icons else String("✓"), PAD, baseline, ACCENT)
            var icon = String(FOLDER) if entry.folder else String(FILE)
            if not self.icons:
                icon = String("▸") if entry.folder else String("·")
            _ = list.text(self.atlas, self.window.compositor, icon, PAD + 2 * self.cell, baseline, ACCENT if entry.folder else QUIET)
            var size = String() if entry.folder else human(entry.size)
            var room = columns - 4 - size.byte_length() - 2
            var name = entry.name
            if name.count_codepoints() > room:
                var short = String()
                var n = 0
                for piece in name.codepoint_slices():
                    if n == room - 1:
                        break
                    short += String(piece)
                    n += 1
                name = short + "…"
            _ = list.text(self.atlas, self.window.compositor, name, PAD + 4 * self.cell, baseline, TEXT)
            if size:
                _ = list.text(self.atlas, self.window.compositor, size, width - PAD - size.byte_length() * self.cell, baseline, QUIET)
        # The tooltip: the search being typed, a note, or the keys (each in the accent, then what it does).
        if self.tooltip:
            var baseline = height - self.line + self.ascent + 3
            if self.searching or self.directory.query:
                _ = list.text(self.atlas, self.window.compositor, String("/", self.directory.query, String("_") if self.searching else String()), PAD, baseline, ACCENT)
            elif self.note:
                _ = list.text(self.atlas, self.window.compositor, self.note, PAD, baseline, TEXT)
            else:
                var x = PAD
                for hint in self.hints():
                    x = list.text(self.atlas, self.window.compositor, hint[0], x, baseline, ACCENT)
                    x = list.text(self.atlas, self.window.compositor, String(" ", hint[1], "  "), x, baseline, QUIET)
        self.window.present(list.draws, [Rect(0, 0, width, height)])


def main() raises:
    var arguments = argv()
    var picking = len(arguments) > 1 and arguments[1] == "pick"
    var multiple = False
    var folders = False
    var start = getenv("HOME", "/")
    for i in range(2 if picking else 1, len(arguments)):
        var argument = String(arguments[i])
        if argument == "--multiple":
            multiple = True
        elif argument == "--folders":
            folders = True
        else:
            start = argument
    var ending = Ending()
    var browser = Browser(start, picking, multiple, folders)
    var records = List[Record]()
    var waiting = False  # For the manager's FRAME: the last frame is not on the screen yet.
    var dirty = True
    while browser.running:
        var fds: List[PollFd] = [PollFd(browser.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0)]
        _ = poll(Span(fds), 0 if dirty and not waiting else -1)
        if fds[1].revents != 0:
            break
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = browser.window.read(records)
            for ref record in records:
                if record.type == KEY and record.action != RELEASE:
                    dirty = browser.key(record) or dirty
                elif record.type == POINTER and record.action == PRESS:
                    dirty = browser.click(Int(record.x), Int(record.y)) or dirty
                elif record.type == RESIZE and record.x > 0 and record.y > 0:
                    browser.window.resize(Int(record.x), Int(record.y))
                    browser.move(browser.selected)
                    dirty = True
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE:
                    browser.running = False
        if browser.running and dirty and not waiting:
            browser.draw()
            waiting = True
            dirty = False
    var picked = browser.picked.copy()
    _ = browser^  # Its window gone before the paths are printed.
    for path in picked:
        print(path)
    if picking and not picked:
        exit(1)
