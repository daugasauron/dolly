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
`SUFFIX COMMAND`, the path appended, `.txt vi` say), else the one a package gives in a file of its own
in /usr/share/adele/open, of the same lines; without either it puts the path on the clipboard.

Browsing, a makes a file (a folder where the name ends with /), r renames, x cuts and c copies, p pastes what was cut
or copied, d deletes after asking: what is typed, or asked, takes the second bar's place until Enter or Escape.

The bar at the top has a button for each command but the moves, the settings' as checkboxes (the
hidden ones shown), and a click on one does what its key does; a click on a row selects it, on the
selected one opens it. The wheel scrolls the list, and so does a drag. The tooltip at the bottom says
the keys. Browsing, a wide window shows at the right what the selected one holds: a text file's first
lines, a folder's names. ~/.config/adele/config turns each off: `bar off`, `tooltip off`, `preview off`
(lines; all on without the file). Sizes are CSS pixels times the screen's scale, which a RESIZE says (CHER_SCALE at first);
on a phone's narrow screen the rows are a finger's height, a tap opens a folder at once, and no keys
are said. A folder is read again within a second of a name's coming or going.
"""

from std.ffi import external_call
from std.os import getenv, listdir, makedirs
from std.os.path import exists, isfile
from std.sys import argv, exit
from std.time import perf_counter_ns

from aretha import Rect
from tina import CLOSE, FOCUS, FRAME, KEY, MOVE, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SCROLL, Ending, PollFd, Record, poll
from tina import TEXT as TEXT_RECORD
from tina.directory import Directory, Entry, joined
from whitney import Atlas, DrawList, Window, default_atlas
from whitney.scroll import Scroller

comptime PIXELS = 18
comptime PAD = 10
comptime PREVIEW_BYTES = 16384  # Of a file, what its preview reads,
comptime PREVIEW_LINES = 200  # and shows at most.
comptime NARROW = 700  # A window narrower, in CSS pixels, is a phone's screen,
comptime TOUCH = 44  # its rows at least this tall.
comptime OPENERS = "/usr/share/adele/open"  # Packages' files of what opens which name.
comptime SLOP = 8  # A press moved farther drags the list.
comptime STEP = 4  # ms between a scroll's steps that move nothing.
comptime NEW = 1  # What is asked for: a new entry's name,
comptime NAME = 2  # another name,
comptime DELETE = 3  # whether it is to go.
comptime LOOK = 1000  # ms between looks at whether the folder has changed.
# The terminal's palette, RGBA words, red in the low byte.
comptime GROUND: UInt32 = 0xFF262626
comptime RAISED: UInt32 = 0xFF363636
comptime TEXT: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF8E8982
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


def settings() -> Tuple[Bool, Bool, Bool]:
    """~/.config/adele/config's: whether the bar, the tooltip and the preview are shown (all, without the
    file)."""
    var bar = True
    var preview = True
    var tooltip = True
    try:
        with open(getenv("HOME") + "/.config/adele/config", "r") as f:
            for line in f.read().splitlines():
                var words = line.split()
                if len(words) == 2 and words[0] == "bar":
                    bar = String(words[1]) != "off"
                elif len(words) == 2 and words[0] == "tooltip":
                    tooltip = String(words[1]) != "off"
                elif len(words) == 2 and words[0] == "preview":
                    preview = String(words[1]) != "off"
    except:
        pass
    return (bar, tooltip, preview)


def preview(path: String, entry: Entry) -> List[String]:
    """What an entry holds, in lines: a folder's names, a text file's beginning; else why not."""
    if entry.folder:
        var names = List[String]()
        try:
            var inside = Directory(path)
            for i in range(min(len(inside.shown), PREVIEW_LINES)):
                names.append(inside.entry(i).name + ("/" if inside.entry(i).folder else ""))
        except:
            return [String("(cannot be opened)")]
        return names^ if names else [String("(empty)")]
    if not isfile(path):
        return [String("(not a file)")]  # A device or a pipe: a read may wait, or take what is another's.
    var bytes: List[UInt8]
    try:
        with open(path, "r") as f:
            bytes = f.read_bytes(PREVIEW_BYTES)
    except:
        return [String("(cannot be read)")]
    if not bytes:
        return [String("(empty)")]
    if UInt8(0) in bytes:
        return [String("(not text)")]
    # Cut where a character may be halved: the read's end, whose line is not whole either.
    if len(bytes) == PREVIEW_BYTES:
        while bytes and bytes[len(bytes) - 1] != UInt8(ord("\n")):
            _ = bytes.pop()
    var lines = List[String]()
    try:
        for line in StringSlice(from_utf8=Span(bytes)).split("\n"):
            if len(lines) == PREVIEW_LINES:
                break
            var shown = String()
            for letter in line.codepoint_slices():
                if letter == "\t":
                    shown += "    "
                elif letter >= " ":
                    shown += String(letter)
            lines.append(shown^)
    except:
        return [String("(not text)")]
    return lines^


def opener(path: String) -> String:
    """The command that opens the file: the person's, else a package's, those in their files' order; empty
    for none."""
    var files: List[String] = [getenv("HOME") + "/.config/adele/open"]
    try:
        var given = listdir(OPENERS)
        sort(given)
        for name in given:
            files.append(joined(OPENERS, name))
    except:
        pass  # No package gives any.
    for file in files:
        try:
            with open(file, "r") as f:
                for line in f.read().splitlines():
                    var words = line.split(" ", 1)
                    if len(words) == 2 and path.endswith(String(words[0])):
                        return String(words[1])
        except:
            pass
    return String()


def quoted(path: String) -> String:
    """As one word of the shell."""
    return "'" + path.replace("'", "'\\''") + "'"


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
    var scale: Int  # The screen's, in thousandths.
    var line: Int  # A row's height.
    var cell: Int  # A character's width (the font is monospaced).
    var baseline: Int  # A row's text's, from its top.
    var icons: Bool  # The font has the Nerd Font's icons (whitney-fonts); else drawn ones stand in.
    var directory: Directory
    var names: List[String]  # The folder's, as they were at the last look.
    var selected: Int  # In `directory.shown`.
    var scrolled: Int  # The pixels of rows above the first shown.
    var held: Bool  # The pointer is down on the list,
    var held_y: Int  # there,
    var scroller: Scroller  # How far the list is to scroll;
    var dragging: Bool  # it has moved: it scrolls;
    var opens: Bool  # else the row under it opens as it goes up.
    var marked: List[String]  # Paths marked (--multiple).
    var searching: Bool  # Typing narrows the list.
    var asking: Int  # 0 nothing, NEW, NAME or DELETE,
    var typed: String  # and the name as it is typed;
    var ending: String  # what it ends with (.txt) unless a dot is typed;
    var fresh: Bool  # a name given to begin with: the first key replaces it.
    var taken: String  # The path that was cut or copied,
    var cut: Bool  # and which of them.
    var poured: String  # The file that the window's ring gives (demos/shakira/apps/cable.h), and how often that changed.
    var pours: Int
    var picking: Bool
    var multiple: Bool
    var folders: Bool
    var picked: List[String]
    var running: Bool
    var note: String  # Said for a while: "copied", an error.
    var keyed: Int  # How many records of keys it has read.
    var asked: Bool  # The opener was told that number (`%k`): the keys behind it are the opened window's, up to the next FOCUS.
    var bar: Bool  # The buttons at the top.
    var tooltip: Bool  # The keys at the bottom.
    var preview: Bool  # What the selected one holds, at the right.
    var previewed: String  # The path whose lines are read.
    var lines: List[String]
    var pressed: List[Tuple[Rect, String]]  # Each button's place and command, as last drawn.

    def __init__(out self, start: String, picking: Bool, multiple: Bool, folders: Bool) raises:
        var scale = getenv("CHER_SCALE")
        self.scale = 1000 * max(1, Int(scale)) if scale else 1000
        self.window = Window("adele", 760 * self.scale // 1000, 520 * self.scale // 1000)
        self.atlas = default_atlas(self.window.compositor, PIXELS * self.scale // 1000)
        self.icons = self.atlas.font.has(0xF07B)
        self.line = 0
        self.cell = 0
        self.baseline = 0
        self.directory = Directory(start)
        self.names = List[String]()
        self.selected = 0
        self.scrolled = 0
        self.held = False
        self.held_y = 0
        self.scroller = Scroller()
        self.dragging = False
        self.opens = False
        self.marked = List[String]()
        self.searching = False
        self.asking = 0
        self.typed = String()
        self.ending = String()
        self.fresh = False
        self.taken = String()
        self.cut = False
        self.poured = String()
        self.pours = 0
        self.picking = picking
        self.multiple = multiple
        self.folders = folders
        self.picked = List[String]()
        self.running = True
        self.note = String()
        self.keyed = 0
        self.asked = False
        var shown = settings()
        self.bar = shown[0]
        self.tooltip = shown[1]
        self.preview = shown[2] and not picking
        self.previewed = String()
        self.lines = List[String]()
        self.pressed = List[Tuple[Rect, String]]()
        self.measure()

    def css(self, pixels: Int) -> Int:
        """CSS pixels as the screen's."""
        return pixels * self.scale // 1000

    def narrow(self) -> Bool:
        """A phone's screen."""
        return self.window.width() < self.css(NARROW)

    def keys_said(self) -> Bool:
        """Whether the tooltip is shown: a phone has no keys to say."""
        return self.tooltip and not self.narrow()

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
        self.scroll_to(self.scrolled)
        self.move(self.selected)

    def first_row(self) -> Int:
        """Where the entries begin: below the bar and the path."""
        return (1 + self.bars()) * self.line

    def bars(self) -> Int:
        """The rows of buttons, or of a question: browsing, the second is what can be done with a file."""
        return (0 if not self.bar else (1 if self.picking else 2)) if self.asking == 0 else max(2 if self.bar else 1, 1)

    def rows(self) -> Int:
        """Rows of entries between the path and the tooltip."""
        return max(self.view() // self.line, 1)

    def view(self) -> Int:
        """The height the entries have."""
        return self.window.height() - self.first_row() - (self.line if self.keys_said() else 0)

    def scroll_to(mut self, scrolled: Int):
        self.scrolled = max(0, min(scrolled, len(self.directory.shown) * self.line - self.view()))

    def go(mut self, path: String):
        try:
            var directory = Directory(path, self.directory.hidden)
            self.directory = directory^
            self.selected = 0
            self.scrolled = 0
            self.note = String()
        except e:
            self.note = String("cannot open ", path)

    def look(mut self) -> Bool:
        """The folder as it is by now, the same entry selected; whether anything changed."""
        var was = self.directory.entry(self.selected).name if self.directory.shown else String()
        try:
            var names = listdir(self.directory.path)
            if names == self.names:
                return False
            self.names = names^
            self.directory.load()
        except:
            self.go(self.directory.parent())
            return True
        var at = 0
        for i in range(len(self.directory.shown)):
            if self.directory.entry(i).name == was:
                at = i
        self.move(at)
        return True

    def move(mut self, to: Int):
        var count = len(self.directory.shown)
        self.selected = max(0, min(to, count - 1))
        if self.selected * self.line < self.scrolled:
            self.scrolled = self.selected * self.line
        elif (self.selected + 1) * self.line > self.scrolled + self.view():
            self.scrolled = (self.selected - self.rows() + 1) * self.line

    def current(self) -> String:
        return self.directory.child(self.selected) if self.directory.shown else self.directory.path

    def pick(mut self, path: String):
        """The pick done: the marked paths with it, printed once the window has gone."""
        self.picked = self.marked.copy() if self.marked else List[String]()
        if path not in self.picked:
            self.picked.append(path)
        self.running = False

    def open_file(mut self, path: String):
        """A file opened while browsing: by its command (`opener`), else its path copied."""
        var program = opener(path)
        if not program:
            self.copy(path)
            return
        self.asked = "%k" in program
        var command = program.replace("%k", String(self.keyed)) + " " + quoted(path) + " &\0"
        _ = external_call["system", Int32](command.unsafe_ptr())
        self.note = "opening it"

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
        self.note = String()
        if self.asking != 0:
            return self.answer(key)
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
        elif key == "a" and not self.picking:
            return self.command("new")
        elif key == "r" and not self.picking:
            return self.command("rename")
        elif key == "x" and not self.picking:
            return self.command("cut")
        elif key == "c" and not self.picking:
            return self.command("take")
        elif key == "p" and not self.picking:
            return self.command("paste")
        elif (key == "d" or key == "Delete") and not self.picking:
            return self.command("delete")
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
        elif command == "new":
            self.asking = NEW
            self.typed = String()
            self.ending = String()
            self.fresh = False
        elif command == "yes":
            self.settle()
        elif command == "no":
            self.asking = 0
        elif command == "paste":
            self.paste()
        elif not self.directory.shown:
            return False
        elif command == "rename":
            self.asking = NAME
            var name = self.directory.entry(self.selected).name
            var dot = name.rfind(".") if not self.directory.entry(self.selected).folder else -1
            self.typed = String(name[byte=:dot]) if dot > 0 else name
            self.ending = String(name[byte=dot:]) if dot > 0 else String()
            self.fresh = True
        elif command == "delete":
            self.asking = DELETE
        elif command == "cut" or command == "take":
            self.taken = self.current()
            self.cut = command == "cut"
            self.note = String(self.directory.entry(self.selected).name, " is ", "cut" if self.cut else "copied", "; paste puts it where you go")
        else:
            return False
        return True

    def answer(mut self, key: String) -> Bool:
        """A key while something is asked."""
        if key == "Escape" or (self.asking == DELETE and key == "n"):
            self.asking = 0
        elif key == "Enter" or (self.asking == DELETE and key == "y"):
            self.settle()
        elif self.asking == DELETE:
            return False
        elif key == "Backspace":
            self.typed = String() if self.fresh else without_last(self.typed)
            self.fresh = False
        elif key == "ArrowRight" or key == "End":
            self.fresh = False
        elif key.count_codepoints() == 1:
            if self.fresh:
                self.typed = String()
            if key == ".":
                self.ending = String()
            self.fresh = False
            self.typed += key
        else:
            return False
        return True

    def settle(mut self):
        """What was asked is answered: it is done."""
        var asked = self.asking
        self.asking = 0
        if asked == DELETE:
            var name = self.directory.entry(self.selected).name
            self.ran(String("rm -r -- ", quoted(self.current())), String(name, " is deleted"), String(name, " could not be deleted"))
            _ = self.look()
            return
        var name = String(self.typed.strip()) + (self.ending if self.typed else String())
        if not name:
            return
        var path = joined(self.directory.path, name)
        if exists(path.rstrip("/")):
            self.note = String(name, " is there already")
        elif asked == NEW:
            var folder = name.endswith("/")
            var holds = path if folder else String(path[byte = : path.rfind("/")])
            self.ran(
                String("mkdir -p -- ", quoted(holds), "" if folder else String(" && : > ", quoted(path))), String(name, " is made"), String(name, " could not be made")
            )
        else:
            var was = self.current()
            self.ran(String("mv -- ", quoted(was), " ", quoted(path)), String("now ", name), String(name, " could not be its name"))
            if self.taken == was and not exists(was):
                self.taken = path
        _ = self.look()
        self.select(String(name.rstrip("/").split("/")[0]))

    def paste(mut self):
        """What was cut or copied comes into this folder; beside one of its name, as `NAME 2`."""
        if not self.taken:
            self.note = String("nothing was cut or copied")
            return
        var name = String(self.taken[byte = self.taken.rfind("/") + 1 :])
        var into = self.directory.path
        if (into + "/").startswith(self.taken + "/"):
            self.note = String(name, " cannot go into itself")
            return
        if self.cut and joined(into, name) == self.taken:
            self.note = String(name, " is here already")
            return
        var dot = name.rfind(".")
        var stem = String(name[byte=:dot]) if dot > 0 else name
        var ending = String(name[byte=dot:]) if dot > 0 else String()
        var n = 2
        while exists(joined(into, name)):
            name = String(stem, " ", n, ending)
            n += 1
        var there = quoted(joined(into, name))
        self.ran(
            String("mv -- " if self.cut else "cp -r -- ", quoted(self.taken), " ", there), String(name, " is here"), String(name, " could not be brought here")
        )
        if self.cut:
            self.taken = String()
        _ = self.look()
        self.select(name)

    def select(mut self, name: String):
        for i in range(len(self.directory.shown)):
            if self.directory.entry(i).name == name:
                self.move(i)

    def ran(mut self, command: String, done: String, failed: String):
        """A command of the shell's, waited for, and what is said then."""
        var line = command + " 2> /dev/null\0"
        self.note = done if external_call["system", Int32](line.unsafe_ptr()) == 0 else failed
        self.previewed = String()

    def press(mut self, x: Int, y: Int) -> Bool:
        """The pointer down: a button's command; on a row, that row selected, the selected one (on a
        phone a folder at once) opened as the pointer goes up, unless it moved."""
        var command = String()
        for pressed in self.pressed:
            var at = pressed[0]
            if x >= at.x and x < at.x + at.width and y >= at.y and y < at.y + at.height:
                command = pressed[1]
        self.note = String()
        if command:
            return self.command(command)
        if self.asking != 0:  # Beside the question: nothing is done.
            self.asking = 0
            return True
        var first = self.first_row()
        if y < first or y >= first + self.view() or x >= self.list_width():
            return False
        var row = (self.scrolled + y - first) // self.line
        self.held = True
        self.held_y = y
        self.opens = False
        self.dragging = self.scroller.moving()  # It stops the list, and picks nothing.
        self.scroller.press(y, Int(perf_counter_ns()))
        if not self.dragging and row < len(self.directory.shown):
            var folder = self.narrow() and self.directory.entry(row).folder and not self.folders
            self.opens = row == self.selected or folder
            self.move(row)
        return True

    def drag(mut self, y: Int) -> Bool:
        """The pointer moved: held on the list, the list follows it."""
        if not self.held or (not self.dragging and abs(y - self.held_y) < self.css(SLOP)):
            return False
        self.dragging = True
        self.scroller.drag(y, Int(perf_counter_ns()))
        return self.scroller.moving()

    def lift(mut self) -> Bool:
        """The pointer up: the list runs out where it was moving."""
        var opens = self.held and self.opens and not self.dragging
        if self.held and self.dragging:
            self.scroller.lift(self.scale, Int(perf_counter_ns()))
        self.held = False
        if opens:
            self.enter()
        return opens

    def wheel(mut self, unit: UInt32, thousandths: Int) -> Bool:
        """A scroll's way, in thousandths of a CSS pixel, a line or a page."""
        self.scroller.wheel(thousandths, unit, self.line, self.view(), self.scale, Int(perf_counter_ns()))
        return self.scroller.moving()

    def advance(mut self) -> Bool:
        """The list where it is for the next frame; whether that is elsewhere."""
        var was = self.scrolled
        var wanted = was + self.scroller.step(Int(perf_counter_ns()))
        self.scroll_to(wanted)
        if self.scrolled != wanted:
            self.scroller.stop()  # Its end.
        return self.scrolled != was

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

    def tools(self) -> List[Button]:
        """The second bar's: what can be done with files."""
        var tools: List[Button] = [Button(String("new"), String("a"), String("new"), False, 0)]
        if self.directory.shown:
            tools.append(Button(String("rename"), String("r"), String("rename"), False, 0))
            tools.append(Button(String("cut"), String("x"), String("cut"), False, 0))
            tools.append(Button(String("copy"), String("c"), String("take"), False, 0))
        tools.append(Button(String("paste"), String("p"), String("paste"), self.taken.byte_length() > 0, 0))
        if self.directory.shown:
            tools.append(Button(String("delete"), String("d"), String("delete"), False, 0))
        return tools^

    def question(mut self, mut list: DrawList, top: Int) raises:
        """What is asked, in the row that begins at `top`, with its two answers."""
        var ask = String("new, a folder with / at its end: ") if self.asking == NEW else (
            String("its name: ") if self.asking == NAME else String("delete ", self.directory.entry(self.selected).name, "?")
        )
        if self.narrow() and self.asking == NEW:
            ask = String("new: ")
        var yes = Button(String("delete") if self.asking == DELETE else String("ok"), String("enter"), String("yes"), True, 0)
        var no = Button(String("keep") if self.asking == DELETE else String("cancel"), String("esc"), String("no"), False, 0)
        var x = self.window.width() - self.css(PAD) - self.button_width(no)
        _ = self.button(list, no, x, top)
        x -= self.button_width(yes) + self.css(6)
        _ = self.button(list, yes, x, top)
        var pen = list.text(self.atlas, self.window.compositor, ask, self.css(PAD), top + self.baseline, ACCENT)
        if self.asking == DELETE:
            return
        var room = max((x - pen) // max(self.cell, 1) - 2 - self.ending.count_codepoints(), 4)
        var seen = self.typed
        while seen.count_codepoints() > room:  # Its end is seen.
            var first = 0
            for letter in seen.codepoint_slices():
                first = letter.byte_length()
                break
            var rest = String(seen[byte=first:])
            seen = rest^
        if self.fresh:
            list.rect(Rect(pen, top + self.css(4), seen.count_codepoints() * self.cell, self.line - self.css(8)), RAISED)
        pen = list.text(self.atlas, self.window.compositor, seen, pen, top + self.baseline, TEXT)
        list.rect(Rect(pen, top + self.css(4), max(self.css(2), 1), self.line - self.css(8)), ACCENT)
        _ = list.text(self.atlas, self.window.compositor, self.ending, pen + self.css(2), top + self.baseline, QUIET)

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
        return self.atlas.font.line_height() - self.css(6)

    def button_key(self, button: Button) -> String:
        """The key a button names, after a space; none on a phone."""
        return String() if self.narrow() else String(" ", button.key)

    def icon(self, mut list: DrawList, folder: Bool, x: Int, y: Int, ground: UInt32):
        """A folder, or a sheet with a corner folded, in the row that begins at y."""
        var height = self.css(12)
        var top = y + (self.line - height) // 2
        if folder:
            list.rect(Rect(x, top, self.css(6), self.css(3)), ACCENT)
            list.rect(Rect(x, top + self.css(2), self.css(14), height - self.css(2)), ACCENT)
            return
        var line = self.css(1)
        var width = self.css(10)
        list.rect(Rect(x + self.css(2), top, width, height), QUIET)
        list.rect(Rect(x + self.css(2) + line, top + line, width - 2 * line, height - 2 * line), ground)
        list.rect(Rect(x + self.css(2) + width - self.css(4), top, self.css(4), self.css(4)), QUIET)

    def button_width(self, button: Button) -> Int:
        var checkbox = self.box() + self.cell if button.check else 0
        return checkbox + (button.label.count_codepoints() + self.button_key(button).count_codepoints()) * self.cell + 2 * self.button_pad()

    def button_pad(self) -> Int:
        """The room beside a button's words: a finger's screen has less of it than a finger's height."""
        return self.css(6 if self.narrow() else 10)

    def button(mut self, mut list: DrawList, button: Button, x: Int, y: Int = 0) raises -> Int:
        """A button at x on the bar, flat: a setting's checkbox (an outlined box, filled in the accent
        where on), its label, then its key in the accent; its width."""
        var width = self.button_width(button)
        list.rect(Rect(x, y + self.css(2), width, self.line - self.css(4)), ACCENT if button.lit else RAISED)
        var pen = x + self.button_pad()
        if button.check:
            var side = self.box()
            var top = (self.line - side) // 2
            list.rect(Rect(pen, top, side, side), TEXT)
            list.rect(Rect(pen + self.css(2), top + self.css(2), side - self.css(4), side - self.css(4)), RAISED)
            if button.check == 2:
                list.rect(Rect(pen + self.css(4), top + self.css(4), side - self.css(8), side - self.css(8)), ACCENT)
            pen += side + self.cell
        pen = list.text(self.atlas, self.window.compositor, button.label, pen, y + self.baseline, GROUND if button.lit else TEXT)
        _ = list.text(self.atlas, self.window.compositor, self.button_key(button), pen, y + self.baseline, GROUND if button.lit else ACCENT)
        self.pressed.append((Rect(x, y, width, self.line), button.command))
        return width

    def draw_preview(mut self, mut list: DrawList, x: Int) raises:
        """What the selected one holds, from x to the window's right edge, over what of the list goes there."""
        var first = self.first_row()
        list.rect(Rect(x, first, self.window.width() - x, self.view()), GROUND)
        list.rect(Rect(x, first, max(self.css(1), 1), self.view()), RAISED)
        if not self.directory.shown:
            return
        var path = self.current()
        if path != self.previewed:
            self.lines = preview(path, self.directory.entry(self.selected))
            self.previewed = path
        var text = self.atlas.font.line_height()
        var left = x + self.css(PAD)
        var columns = (self.window.width() - left) // max(self.cell, 1)
        for i in range(min(len(self.lines), self.view() // text)):
            var shown = String()
            var n = 0
            for letter in self.lines[i].codepoint_slices():
                if n == columns:
                    break
                shown += String(letter)
                n += 1
            _ = list.text(self.atlas, self.window.compositor, shown, left, first + i * text + self.atlas.font.ascent, QUIET)

    def list_width(self) -> Int:
        """The list's part of the window: beside a preview, two fifths."""
        return self.window.width() * 2 // 5 if self.preview and not self.narrow() else self.window.width()

    def pour(mut self):
        """In a house whose windows have rings, the file selected is what comes out of this one's."""
        var number = getenv("CABLE")
        if not number or self.picking or not self.directory.shown or self.directory.entry(self.selected).folder:
            return
        var path = self.current()
        if path == self.poured:
            return
        self.poured = path
        self.pours += 1
        try:
            var at = "/tmp/cable/" + number
            makedirs(at, exist_ok=True)
            with open(at + "/run.new", "w") as f:
                f.write(self.pours, " ended 0 0 ", self.directory.entry(self.selected).size, " ", path, "\n")
            var new = at + "/run.new\0"
            var run = at + "/run\0"
            _ = external_call["rename", Int32](new.unsafe_ptr(), run.unsafe_ptr())  # Whole at once: a reader never sees half of it.
        except:
            pass

    def draw(mut self) raises:
        var width = self.list_width()
        var height = self.window.height()
        var list = DrawList()
        list.rect(Rect(0, 0, self.window.width(), height), GROUND)
        var columns = max((width - 2 * self.css(PAD)) // max(self.cell, 1) - 4, 8)
        for at in range(self.scrolled // self.line, len(self.directory.shown)):
            var y = self.first_row() + at * self.line - self.scrolled
            if y >= self.first_row() + self.view():
                break
            if at == self.selected:
                list.rect(Rect(0, y, width, self.line), RAISED)
            var entry = self.directory.entry(at)
            var baseline = y + self.baseline
            var path = joined(self.directory.path, entry.name)
            if path in self.marked:
                _ = list.text(self.atlas, self.window.compositor, String(MARK) if self.icons else String("✓"), self.css(PAD), baseline, ACCENT)
            if self.icons:
                _ = list.text(self.atlas, self.window.compositor, String(FOLDER) if entry.folder else String(FILE), self.css(PAD) + 2 * self.cell, baseline, ACCENT if entry.folder else QUIET)
            else:
                self.icon(list, entry.folder, self.css(PAD - 5) + 2 * self.cell, y, RAISED if at == self.selected else GROUND)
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
            _ = list.text(self.atlas, self.window.compositor, name, self.css(PAD) + 4 * self.cell, baseline, TEXT)
            if size:
                _ = list.text(self.atlas, self.window.compositor, size, width - self.css(PAD) - size.byte_length() * self.cell, baseline, QUIET)
        if not self.directory.shown:
            var why = String("nothing of that name") if self.directory.query else String("this folder is empty")
            _ = list.text(self.atlas, self.window.compositor, why, self.css(PAD) + 4 * self.cell, self.first_row() + self.baseline, QUIET)
        if width < self.window.width():
            self.draw_preview(list, width)
            width = self.window.width()
        # What is over the list, which a scroll moves under it: the bar's buttons, then the folder's path.
        list.rect(Rect(0, 0, width, self.first_row()), GROUND)
        self.pressed.clear()
        if self.bar:
            var buttons = self.buttons()
            var right = width - self.css(PAD)
            for button in buttons[1]:
                right -= self.button_width(button) + self.css(6)
            var x = self.css(PAD)
            for button in buttons[0]:  # One that has no room before those at the right is left out: the last ones, which have a key.
                if x + self.button_width(button) <= right:
                    x += self.button(list, button, x) + self.css(6)
            for button in buttons[1]:
                right += self.button(list, button, right) + self.css(6)
        var path_row = self.bars() * self.line
        if self.asking != 0:
            self.question(list, path_row - self.line)
        elif path_row > self.line:
            var x = self.css(PAD)
            var close = self.css(4 if self.narrow() else 6)
            for tool in self.tools():
                x += self.button(list, tool, x, self.line) + close
        # The folder's path, and what adele is doing; without the tooltip, the search or a note.
        var side = String("pick") if self.picking else String("browse")
        var side_colour = QUIET
        if not self.keys_said() and (self.searching or self.directory.query):
            side = String("/", self.directory.query, String("_") if self.searching else String())
            side_colour = ACCENT
        elif not self.keys_said() and self.note:
            side = self.note
            side_colour = TEXT
        # A phone has room for one of them.
        if not (self.narrow() and side_colour != QUIET):
            _ = list.text(self.atlas, self.window.compositor, self.directory.path, self.css(PAD), path_row + self.baseline, ACCENT)
        _ = list.text(self.atlas, self.window.compositor, side, width - self.css(PAD) - side.count_codepoints() * self.cell, path_row + self.baseline, side_colour)
        # The tooltip: the search being typed, a note, or the keys (each in the accent, then what it does).
        if self.keys_said():
            list.rect(Rect(0, height - self.line, width, self.line), GROUND)
            var baseline = height - self.line + self.baseline
            if self.searching or self.directory.query:
                _ = list.text(self.atlas, self.window.compositor, String("/", self.directory.query, String("_") if self.searching else String()), self.css(PAD), baseline, ACCENT)
            elif self.note:
                _ = list.text(self.atlas, self.window.compositor, self.note, self.css(PAD), baseline, TEXT)
            else:
                var x = self.css(PAD)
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
    var looked = perf_counter_ns()  # When the folder was last looked at.
    while browser.running:
        var fds: List[PollFd] = [PollFd(browser.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0)]
        _ = poll(Span(fds), LOOK if waiting else (0 if dirty else (STEP if browser.scroller.moving() else LOOK)))
        if fds[1].revents != 0:
            break
        if perf_counter_ns() - looked > LOOK * 1_000_000:
            looked = perf_counter_ns()
            dirty = browser.look() or dirty
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = browser.window.read(records)
            for ref record in records:
                if record.type == FOCUS:
                    browser.asked = False
                elif record.type == KEY or record.type == TEXT_RECORD:
                    browser.keyed += 1
                if record.type == KEY and record.action != RELEASE and not browser.asked:
                    dirty = browser.key(record) or dirty
                elif record.type == POINTER and record.action == PRESS:
                    dirty = browser.press(Int(record.x), Int(record.y)) or dirty
                elif record.type == POINTER and record.action == MOVE:
                    dirty = browser.drag(Int(record.y)) or dirty
                elif record.type == POINTER and record.action == RELEASE:
                    dirty = browser.lift() or dirty
                elif record.type == SCROLL:
                    dirty = browser.wheel(record.action, Int(record.y)) or dirty
                elif record.type == RESIZE and record.x > 0 and record.y > 0:
                    browser.resize(Int(record.x), Int(record.y), Int(record.scale()))
                    dirty = True
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE:
                    browser.running = False
        if not waiting and browser.scroller.moving():
            dirty = browser.advance() or dirty
        if browser.running and dirty and not waiting:
            browser.draw()
            browser.pour()
            waiting = True
            dirty = False
    var picked = browser.picked.copy()
    _ = browser^  # Its window gone before the paths are printed.
    for path in picked:
        print(path)
    if picking and not picked:
        exit(1)
