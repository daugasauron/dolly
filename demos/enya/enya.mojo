"""enya: cher's launcher, a whitney window that finds a program as its name is typed: goes to an open
window, opens an application, and fetches with amy what is not here yet, then opens it.

  enya

What there is, and in which order, is finder.mojo's. The arrows, or Control with n and p (j and k),
choose; Left and Right, or a tap on their names, show the programs, the tools, the languages or the libraries
that amy has, by groups, each with an example of its use; Enter, a click or a tap does what the last line says of the one chosen; Tab puts its command
in the line, to type arguments after, and a line that begins with a command runs as typed; Control with x,
or the word at a line's end, stops an install, and removes, asked twice, a package that the session installed.
An install goes on when enya closes: `start` does it, opens the program once it is here, and
leaves what amy says in /tmp/enya, which enya shows as the line's progress whenever it is opened.
enya is gone once it has opened something that is here, or Escape is typed, or it loses the focus: a
launcher, not a window that stays (cher shows it as a popup, centred: its keys file's `popup enya`).
Sizes are CSS pixels times the screen's scale, which a RESIZE says.
"""

from std.ffi import external_call
from std.os.path import exists
from std.time import perf_counter_ns

from aretha import Compositor, Rect
from finder import ABSENT, APART, FILE, HEADING, HERE, PACKAGE, SHELVES, TOOL, WINDOW, Doing, Entry, Finder, doings, lines_of
from tina import CLOSE, FOCUS, FRAME, KEY, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SCROLL, Ending, PollFd, Record, poll
from whitney import Atlas, DrawList, Window, default_atlas
from whitney.scroll import Scroller

comptime BEGINS_NS = 2_000_000_000  # What is asked of amy has begun by then, or was too quick to be seen.
comptime PIXELS = 16
comptime PAD = 12
comptime NARROW = 500  # A window narrower, in CSS pixels, is on a phone's screen,
comptime TOUCH = 58  # its rows this tall, in two lines.
comptime SLACK = 10  # A finger that has moved further moves the list.
comptime STEP = 4  # ms: how soon a list in motion is looked at again.
comptime CONTROL: UInt32 = 2
comptime SIGUSR1: Int32 = 10
comptime START = "/usr/share/enya/start"
# The terminal's palette, RGBA words, red in the low byte.
comptime GROUND: UInt32 = 0xFF262626
comptime RAISED: UInt32 = 0xFF363636
comptime TEXT: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF8E8982
comptime BAD: UInt32 = 0xFF6D78E5


def amount(megabytes: Float64) -> String:
    """12.3 or 123."""
    var tenths = Int(megabytes * 10 + 0.5)
    return String(tenths // 10) if tenths >= 1000 else String(tenths // 10, ".", tenths % 10)


struct Face(Movable):
    """The launcher's look: what is where, and its drawing."""

    var atlas: Atlas
    var scale: Int  # The screen's, in thousandths.
    var width: Int
    var height: Int
    var line: Int  # A line of text's height,
    var row: Int  # and a row's.
    var cell: Int
    var ascent: Int
    var scrolled: Int  # Pixels of the list above what is shown.
    var icons: Dict[String, Int]  # The files' pictures as the compositor's images, -1 where one cannot be read.
    var sure: String  # The package that the next word to remove it removes.
    var fingers: Bool  # cher is used by finger,
    var keyed: Bool  # and a key has come all the same.

    def __init__(out self, var atlas: Atlas, mut compositor: Compositor, width: Int, height: Int) raises:
        self.atlas = atlas^
        self.scale = 1000
        self.width = width
        self.height = height
        self.line = 0
        self.row = 0
        self.cell = 0
        self.ascent = 0
        self.scrolled = 0
        self.icons = Dict[String, Int]()
        self.sure = String()
        self.fingers = "fingers" in lines_of("/tmp/cher/state")
        self.keyed = False
        self.measure(compositor)

    def css(self, pixels: Int) -> Int:
        """CSS pixels as the screen's."""
        return pixels * self.scale // 1000

    def narrow(self) -> Bool:
        """Rows for a finger."""
        return self.fingers or self.width < self.css(NARROW)

    def measure(mut self, mut compositor: Compositor) raises:
        """A row's height and its text's place, for the font's size and the window's width."""
        self.line = self.atlas.font.line_height()
        self.row = max(self.line * 2 + self.css(10), self.css(TOUCH)) if self.narrow() else self.line + self.css(10)
        self.ascent = self.atlas.font.ascent
        self.cell = (self.atlas.glyph(compositor, ord("0")).advance + 32) // 64

    def resize(mut self, mut compositor: Compositor, width: Int, height: Int, scale: Int) raises:
        self.width = width
        self.height = height
        if scale != 0 and scale != self.scale:
            self.scale = scale
            self.atlas.size(self.css(PIXELS))
            for icon in self.icons.values():
                if icon >= 0:
                    compositor.release_image(icon)
            self.icons.clear()
        self.measure(compositor)

    def typed(self) -> Int:
        """The height of what is typed's line."""
        return self.line + self.css(20)

    def strip(self) -> Int:
        """The shelves' names' height."""
        return self.line + self.css(24 if self.narrow() else 12)

    def head(self) -> Int:
        return self.typed() + self.strip()

    def under(self) -> Int:
        """The height of the line about the one chosen, over the last."""
        return self.line + self.css(12)

    def title(self, finder: Finder, shelf: Int) -> String:
        """The shelf's name, with how much is on it where there is room."""
        var name = materialize[SHELVES]()[shelf]
        return name if self.narrow() or finder.counts[shelf] == 0 else String(name, " ", finder.counts[shelf])

    def shelf_at(self, finder: Finder, x: Int, y: Int) -> Int:
        """The shelf whose name is there, or -1."""
        if y < self.typed() or y >= self.head():
            return -1
        var left = 0
        for n in range(len(materialize[SHELVES]())):
            left += self.title(finder, n).byte_length() * self.cell + 2 * self.css(PAD) - (self.css(PAD) if self.narrow() else 0)
            if x < left:
                return n
        return -1

    def foot(self) -> Int:
        return self.line + self.css(18)

    def view(self) -> Int:
        """The rows' height, between the line typed and the last one."""
        return max(self.height - self.head() - self.under() - self.foot(), self.row)

    def rows(self) -> Int:
        return self.view() // self.row

    def scroll_to(mut self, finder: Finder, wanted: Int):
        self.scrolled = max(0, min(wanted, len(finder.found) * self.row - self.view()))

    def follow(mut self, finder: Finder):
        """The one chosen shown."""
        var top = finder.selected * self.row
        var above = finder.selected > 0 and finder.is_heading(finder.selected - 1)  # Its group's name with it.
        self.scroll_to(finder, max(min(self.scrolled, top - (self.row if above else 0)), top + self.row - self.view()))

    def row_at(self, finder: Finder, y: Int) -> Int:
        """The row shown at the height, or -1."""
        if y < self.head() or y >= self.head() + self.view():
            return -1
        var row = (self.scrolled + y - self.head()) // self.row
        return row if row < len(finder.found) and not finder.is_heading(row) else -1

    def offers(self, finder: Finder, busy: List[Doing], n: Int) -> String:
        """The word at the row's end that ends an install or removes what is here: at every such row under a
        finger, else the chosen one's."""
        ref entry = finder.entries[finder.found[n].entry]
        if not self.narrow() and n != finder.selected:
            return String()
        var at = work_on(entry, busy)
        if at >= 0 and not busy[at].failed:
            return String("stop") if busy[at].stoppable() else String()
        return String() if not entry.removable else String("sure?") if self.sure == entry.package else String("remove")

    def at_offer(self, finder: Finder, busy: List[Doing], n: Int, x: Int) -> Bool:
        return n >= 0 and self.offers(finder, busy, n) and x >= self.width - self.css(PAD) * 2 - 6 * self.cell

    def words(mut self, mut list: DrawList, mut compositor: Compositor, text: String, x: Int, y: Int, colour: UInt32, room: Int) raises -> Int:
        """The text from x, its line's top at y, cut to the room with a mark; the pen's x after."""
        var cells = max(room // self.cell, 0)
        if text.count_codepoints() <= cells:
            return list.text(self.atlas, compositor, text, x, y + self.ascent, colour)
        var cut = String()
        for letter in text.codepoint_slices():
            if cells <= 1:
                break
            cut += String(letter)
            cells -= 1
        return list.text(self.atlas, compositor, cut + "…", x, y + self.ascent, colour) if cut else x

    def draw(mut self, finder: Finder, busy: List[Doing], listing: Bool, mut compositor: Compositor) raises -> DrawList:
        var list = DrawList()
        var pad = self.css(PAD)
        list.rect(Rect(0, 0, self.width, self.height), GROUND)
        # The line typed.
        var y = self.css(10)
        var pen = list.text(self.atlas, compositor, "> ", pad, y + self.ascent, ACCENT)
        if finder.query:
            pen = list.text(self.atlas, compositor, finder.query, pen, y + self.ascent, TEXT)
        list.rect(Rect(pen + 1, y, max(self.cell, 2), self.line), ACCENT)
        var beside = String()
        if not finder.query:
            beside = String("press Keyboard, below, to type") if self.fingers and not self.keyed else String("type a name, or what it should do: convert a picture")
        elif finder.near and not listing:
            beside = String("nothing is called that; nearly so:")
        if beside:
            _ = self.words(list, compositor, beside, pen + 2 * self.cell, y, QUIET, self.width - pen - 2 * self.cell - pad)
        var left = 0
        for n in range(len(materialize[SHELVES]())):
            var name = self.title(finder, n)
            var wide = name.byte_length() * self.cell + 2 * pad - (pad if self.narrow() else 0)
            var shown = n == finder.shelf and not finder.query
            var margin = (wide - name.byte_length() * self.cell) // 2
            _ = list.text(self.atlas, compositor, name, left + margin, self.typed() + (self.strip() - self.line) // 2 + self.ascent, TEXT if shown else QUIET)
            if shown:
                list.rect(Rect(left + margin, self.head() - self.css(3), wide - 2 * margin, self.css(2)), ACCENT)
            left += wide
        list.rect(Rect(0, self.head() - max(self.css(1), 1), self.width, max(self.css(1), 1)), RAISED)
        list.clip(Rect(0, self.head(), self.width, self.view()))
        for n in range(self.scrolled // self.row, min((self.scrolled + self.view() - 1) // self.row + 1, len(finder.found))):
            self.draw_row(list, compositor, finder, busy, n, self.head() + n * self.row - self.scrolled)
        list.unclip()
        if not finder.found:
            var says = String("asking amy what there is …")
            if finder.line:
                says = String("Enter runs it as a command.")
            elif not listing:
                says = String("No answer from the network: only what is here is known.") if exists("/tmp/enya/.refused") else String("Nothing is called that.")
            _ = self.words(list, compositor, says, pad, self.head() + self.css(5), QUIET, self.width - 2 * pad)
        self.draw_foot(list, compositor, finder, busy)
        return list^

    def side(self) -> Int:
        """An icon's."""
        return self.css(32) if self.narrow() else self.line

    def icon(mut self, mut compositor: Compositor, file: String) raises -> Int:
        """The file's picture as an image, -1 for none: read the first time it is shown."""
        if file not in self.icons:
            var side = self.side()
            var pixels = List[UInt32](length=side * side, fill=0)
            var path = file + "\0"  # A C string.
            var image = -1
            if external_call["enya_icon", Int32](path.unsafe_ptr(), Int32(side), pixels.unsafe_ptr()) == 0:
                image = compositor.image(side, side)
                compositor.write_rows(image, 0, side, pixels.unsafe_ptr().as_imm())
            self.icons[file] = image
        return self.icons[file]

    def draw_row(mut self, mut list: DrawList, mut compositor: Compositor, finder: Finder, busy: List[Doing], n: Int, top: Int) raises:
        var pad = self.css(PAD)
        ref found = finder.found[n]
        ref entry = finder.entries[found.entry]
        if entry.kind == HEADING:
            _ = self.words(list, compositor, entry.name, pad, top + self.row - self.line - self.css(5), ACCENT, self.width - 2 * pad)
            return
        if n == finder.selected:
            list.rect(Rect(0, top, self.width, self.row), RAISED)
            list.rect(Rect(0, top, self.css(3), self.row), ACCENT)
        var y = top + (self.row - (2 if self.narrow() else 1) * self.line) // 2
        var side = self.side()
        if entry.icon:
            var image = self.icon(compositor, entry.icon)
            if image >= 0:
                list.image(Rect(pad, top + (self.row - side) // 2, side, side), image, alpha=True)
        var left = pad + side + self.css(10)
        var about = entry.about
        var tint = QUIET
        # At the right: how far amy is, the word that removes, or what it costs.
        var state = String()
        var state_tint = QUIET
        var working = False
        var offer = self.offers(finder, busy, n)
        var at = work_on(entry, busy)
        if at >= 0 and busy[at].failed:
            about = busy[at].says
            tint = BAD
            state = "failed"
            state_tint = BAD
        elif at >= 0:
            ref doing = busy[at]
            about = doing.says
            working = True
            tint = TEXT
            # As the bar says it: the megabytes the list promised, though amy counts them unpacked.
            var listed = entry.megabytes > 0 and entry.unpacked > 0
            var total = Float64(entry.megabytes) if listed else doing.total
            var fetched = min(doing.fetched * total / Float64(entry.unpacked), total) if listed else doing.fetched
            if doing.says == "starting" or (doing.says == "unpacking" and not offer):
                about = doing.note if doing.note else entry.about
                state = doing.says
                state_tint = ACCENT
            elif doing.says == "asking":
                # The page hands over one install's packages at a time.
                for other in busy:
                    if other.package != doing.package and other.stoppable() and other.says != "asking":
                        about = String("waits until ", finder.name_of(other.package), " is here")
            elif doing.says == "being fetched" and entry.kind <= TOOL:  # Installed in between: no size is listed any more.
                about = String("unpacking")
            elif doing.says == "being fetched" and total > 0 and fetched >= 0.05:  # amy has no count before the download is whole.
                state = String(amount(fetched), " of ", amount(total), " MB")
                state_tint = ACCENT
                if offer:
                    about += String(", ", state)
                var line = max(self.css(2), 1)
                list.rect(Rect(0, top + self.row - line, Int(Float64(self.width) * min(fetched / total, 1)), line), ACCENT)
        elif offer == "sure?" and finder.has_window(entry):
            about = String("open: close it first, or remove it") if self.narrow() else String("it is open: close it first, or remove it all the same")
            tint = TEXT
        if offer:
            state = offer
            state_tint = BAD if offer == "sure?" else TEXT
        elif working:
            pass
        elif entry.kind == ABSENT:
            state = "not offered"
        elif not state and entry.kind == WINDOW:
            state = "open"
            state_tint = ACCENT
        elif not state and (entry.kind == APART or entry.kind == PACKAGE):
            state = String(entry.megabytes, " MB") if entry.megabytes > 0 else "fetch"
        elif not state and entry.kind != FILE:
            state = "here"
        var right = self.width - pad - state.count_codepoints() * self.cell
        var state_y = top + (self.row - self.line) // 2
        _ = list.text(self.atlas, compositor, state, right, state_y + self.ascent, state_tint)
        # Its name, the letters matched lit; then, or under it, what it is.
        var x = left
        var at_byte = 0
        for letter in entry.name.codepoint_slices():
            if x + self.cell > right - self.cell:
                break
            x = list.text(self.atlas, compositor, letter, x, y + self.ascent, ACCENT if at_byte in found.places else TEXT)
            at_byte += letter.byte_length()
        if self.narrow():
            _ = self.words(list, compositor, about, left, y + self.line, tint, right - left - self.cell)
        else:
            var column = max(x + 2 * self.cell, left + 18 * self.cell)
            _ = self.words(list, compositor, about, column, y, tint, right - column - 2 * self.cell)

    def draw_foot(mut self, mut list: DrawList, mut compositor: Compositor, finder: Finder, busy: List[Doing]) raises:
        """What Enter does with the one chosen, then the other keys that do something now; under a
        finger, what a tap does."""
        var top = self.height - self.foot()
        list.rect(Rect(0, top, self.width, max(self.css(1), 1)), RAISED)
        var hints = List[Tuple[String, String]]()
        if finder.found:
            ref entry = finder.entries[finder.found[finder.selected].entry]
            hints.append((String("tap") if self.narrow() else String("enter"), does(entry, busy)))
            if not self.narrow():
                if self.offers(finder, busy, finder.selected) == "stop":
                    hints.append((String("C-x"), String("stop")))
                elif entry.removable:
                    hints.append((String("C-x"), String("again removes it") if self.sure == entry.package else String("remove")))
                if entry.command and entry.kind == HERE:
                    hints.append((String("tab"), String("arguments")))
        elif finder.line:
            hints.append((String("enter"), String("run it")))
        elif exists("/tmp/enya/.refused"):
            hints.append((String("enter"), String("tries again")))
        if not self.narrow():
            hints.append((String("esc"), String("close")))
        if not self.narrow() and not finder.query:
            hints.append((String("← →"), String("tools, languages, libraries")))
        # Over it amy's own words of a failure, how it is used, or what a reload leaves of what was installed.
        list.rect(Rect(0, top - self.under(), self.width, max(self.css(1), 1)), RAISED)
        var quiet = String()
        if finder.found:
            ref entry = finder.entries[finder.found[finder.selected].entry]
            var at = work_on(entry, busy)
            var use = finder.row(entry.package).use if entry.kind != WINDOW and entry.kind != FILE else String()
            if at >= 0 and busy[at].raw:
                quiet = busy[at].raw
            elif use:
                quiet = String("try  ", use) if use.startswith("$ ") else use
            elif entry.removable:
                quiet = String("A reload forgets what is not saved")
                var saves = lines_of("/usr/share/cher/saves")  # The page's key, where the image can be saved.
                if saves and self.fingers:
                    quiet = String("Save, in the row below the picture, keeps it")
                elif saves:
                    quiet += String(": ", saves[0], " keeps files and programs, not open windows")
        if quiet:
            _ = self.words(list, compositor, quiet, self.css(PAD), top - self.under() + self.css(6), TEXT, self.width - 2 * self.css(PAD))
        var x = self.css(PAD)
        for hint in hints:
            if x + (hint[0].count_codepoints() + 1) * self.cell > self.width:
                break
            x = list.text(self.atlas, compositor, hint[0], x, top + self.css(9) + self.ascent, ACCENT)
            x = self.words(list, compositor, String(" ", hint[1]), x, top + self.css(9), QUIET, self.width - x) + 2 * self.cell


def work_on(entry: Entry, busy: List[Doing]) -> Int:
    """amy's work on it, or -1; one that goes on before one that failed."""
    var at = -1
    for n in range(len(busy)):
        if entry.package and busy[n].package == entry.package and (at < 0 or busy[at].failed):
            at = n
    return at


def does(entry: Entry, busy: List[Doing]) -> String:
    """What Enter does with it."""
    var at = work_on(entry, busy)
    if at >= 0:
        if busy[at].says == "stopping":
            return "does nothing yet: it is being stopped"
        return "tries again" if busy[at].failed else "is at it already; it goes on if you close this"
    if entry.kind == ABSENT:
        return "does nothing: this site does not offer it"
    if entry.kind == WINDOW:
        return "goes there"
    var says = String()
    if entry.install:
        says = String("fetches ", entry.megabytes, " MB, ") if entry.megabytes > 0 else String("fetches what it lacks, ")
    if entry.page:
        return says + "opens it over the whole page until you quit it"
    return says + ("opens it" if entry.opens else "opens a terminal that says how")


struct Launcher(Movable):
    var window: Window
    var face: Face
    var finder: Finder
    var busy: List[Doing]
    var asked: List[Tuple[String, Int]]  # Packages whose work was asked for and has not been seen, and when.
    var opening: String  # The package that Enter was pressed for: enya goes once that is open.
    var looked: Int  # When the files of amy's work were last read.
    var listing: Bool  # amy is being asked what there is.
    var entered: Bool  # Enter was pressed before amy's answer: what is typed opens with it.
    var pressed: Int  # The height a finger or button went down at, or -1.
    var moved: Bool  # It has moved the list since, or stopped it.
    var scroller: Scroller
    var running: Bool

    def __init__(out self) raises:
        self.window = Window("enya", 780, 560)
        self.face = Face(default_atlas(self.window.compositor, PIXELS), self.window.compositor, 780, 560)
        self.finder = Finder()
        self.busy = doings()
        self.asked = List[Tuple[String, Int]]()
        self.opening = String()
        self.looked = perf_counter_ns()
        self.pressed = -1
        self.moved = False
        self.scroller = Scroller()
        self.running = True
        shell(String("rm -f /tmp/enya/.refused; ", START, " list"))
        self.listing = True
        self.entered = False

    def look(mut self) -> Bool:
        """What amy has done since; whether anything shown changed."""
        self.looked = perf_counter_ns()
        var now = doings()
        # Asked for a moment ago, it has not begun: it is not done.
        for n in reversed(range(len(self.asked))):
            var begun = False
            for doing in now:
                begun = begun or doing.package == self.asked[n][0]
            if not begun and self.looked - self.asked[n][1] < BEGINS_NS:
                for doing in self.busy:
                    if doing.package == self.asked[n][0]:
                        now.append(doing.copy())
            else:
                _ = self.asked.pop(n)
        var changed = len(now) != len(self.busy)
        for n in range(min(len(now), len(self.busy))):
            changed = changed or now[n].says != self.busy[n].says or now[n].fetched != self.busy[n].fetched or now[n].note != self.busy[n].note or now[n].failed != self.busy[n].failed
        var fewer = len(now) < len(self.busy)
        var opens = False
        for doing in now:
            opens = opens or doing.package == self.opening
        if self.opening and not opens:
            self.running = False
        self.busy = now^
        # `start list` says when it begins and ends; before it has begun, the list there is stands.
        var listing = exists("/tmp/enya/.listing")
        if fewer or (self.listing and not listing and (exists("/tmp/enya/.list") or exists("/tmp/enya/.refused"))):
            self.finder.again()
            self.face.follow(self.finder)
            changed = True
            self.listing = listing
            if self.entered and not listing:
                self.entered = False
                self.open()
        return changed

    def wait(self) -> Int:
        """How long to sleep, in milliseconds: until something comes, or a while where amy works."""
        for doing in self.busy:
            if not doing.failed:
                return 150
        return 150 if self.listing else -1

    def pointer(mut self, record: Record) -> Bool:
        """The pointer chooses the row under it; a press that ends where it began does what the row says,
        and one that moves on moves the list."""
        var y = Int(record.y)
        var row = self.face.row_at(self.finder, y)
        if record.action == PRESS:
            self.pressed = y
            self.moved = self.scroller.moving()
            self.scroller.press(y, Int(perf_counter_ns()))
            if self.moved:
                return False
        elif self.pressed >= 0 and record.action != RELEASE:
            self.moved = self.moved or abs(y - self.pressed) > self.face.css(SLACK)
            if self.moved:
                self.scroller.drag(y, Int(perf_counter_ns()))
                return False
        elif record.action == RELEASE:
            var began = self.pressed
            self.pressed = -1
            if self.moved:
                self.scroller.lift(self.face.scale, Int(perf_counter_ns()))
            var shelf = self.face.shelf_at(self.finder, Int(record.x), y)
            if not self.moved and began >= 0 and shelf >= 0:
                self.turn(shelf)
                return True
            if self.moved or began < 0 or row < 0:
                return False
            self.finder.move(row)
            if self.face.at_offer(self.finder, self.busy, row, Int(record.x)):
                self.remove()
            else:
                self.open()
            return True
        if row < 0 or row == self.finder.selected:
            return False
        self.choose(row)
        return True

    def advance(mut self) -> Bool:
        """The list where it is for the next frame, one of the rows shown chosen; whether that is elsewhere."""
        var was = self.face.scrolled
        var wanted = was + self.scroller.step(Int(perf_counter_ns()))
        self.face.scroll_to(self.finder, wanted)
        if self.face.scrolled != wanted:
            self.scroller.stop()  # Its end.
        if self.face.scrolled == was:
            return False
        var first = (self.face.scrolled + self.face.row - 1) // self.face.row
        var last = (self.face.scrolled + self.face.view()) // self.face.row - 1
        self.finder.move(max(first, min(self.finder.selected, last)))
        return True

    def turn(mut self, shelf: Int):
        self.type(String())
        self.finder.turn(shelf)
        self.face.follow(self.finder)

    def choose(mut self, row: Int):
        self.scroller.stop()
        self.finder.move(row)
        self.face.sure = String()
        self.face.follow(self.finder)

    def type(mut self, var query: String, tabbed: Bool = False):
        self.finder.tabbed = tabbed
        self.entered = False
        self.opening = String()
        self.finder.query = query^
        self.finder.find()
        self.face.sure = String()
        self.scroller.stop()
        self.face.scrolled = 0

    def remove(mut self):
        """The install of the one chosen stopped, or its package removed, once asked twice."""
        if not self.finder.found:
            return
        ref entry = self.finder.entries[self.finder.found[self.finder.selected].entry]
        var at = work_on(entry, self.busy)
        if at >= 0 and not self.busy[at].failed:
            if self.busy[at].stoppable():
                shell(String(START, " stop ", quoted(entry.package)))
                self.busy[at].says = String("stopping")
                self.opening = String()
            return
        if not entry.removable:
            return
        if self.face.sure != entry.package:
            self.face.sure = entry.package
            return
        self.face.sure = String()
        shell(String(START, " remove ", quoted(entry.package)))
        self.busy.append(Doing(entry.package, False, String("being removed"), 0, 0))
        self.asked.append((entry.package, Int(perf_counter_ns())))

    def open(mut self):
        """What the last line says of the one chosen; the line as typed where that is a command's. enya stays
        while something is fetched, to show it."""
        if self.finder.line:
            started(self.finder.query)
            self.running = False
            return
        if not self.finder.found:
            if exists("/tmp/enya/.refused") and not self.listing:
                shell(String("rm -f /tmp/enya/.refused /tmp/enya/.list; ", START, " list"))
                self.listing = True
            self.entered = self.listing
            return
        ref entry = self.finder.entries[self.finder.found[self.finder.selected].entry]
        if entry.kind == ABSENT:
            return
        for n in range(len(self.busy)):
            if entry.package and self.busy[n].package == entry.package:
                if not self.busy[n].failed:
                    return
                _ = self.busy.pop(n)
                break
        if entry.kind == WINDOW:
            shell(String(START, " window ", entry.command))
        elif entry.kind == FILE:
            started(String(START, " path ", quoted(entry.command)))
        else:
            var name = entry.package if entry.package else entry.name
            started(String(START, " open ", quoted(name), " ", quoted(entry.command), " ", entry.install))
        if entry.install:
            self.busy.append(Doing(entry.package, False, String("asking"), 0, 0))
            self.asked.append((entry.package, Int(perf_counter_ns())))
            self.opening = entry.package
        else:
            self.running = False

    def key(mut self, record: Record) -> Bool:
        """A key: the line typed, a choice, or what is done; whether anything shown changed."""
        self.face.keyed = True
        var key = String(record.key())
        var control = (record.modifiers & CONTROL) != 0
        if key == "ArrowDown" or (control and (key == "n" or key == "j")):
            self.choose(self.finder.selected + 1)
        elif key == "ArrowUp" or (control and (key == "p" or key == "k")):
            self.choose(self.finder.selected - 1)
        elif key == "ArrowRight" or key == "ArrowLeft":
            self.turn(self.finder.shelf + (1 if key == "ArrowRight" else -1))
        elif key == "PageDown" or (control and key == "d"):
            self.choose(self.finder.selected + self.face.rows())
        elif key == "PageUp" or (control and key == "u"):
            self.choose(self.finder.selected - self.face.rows())
        elif key == "Enter":
            self.open()
        elif key == "Escape" or (control and key == "c"):
            self.running = False
        elif control and key == "x":
            self.remove()
        elif key == "Tab":
            if self.finder.found and self.finder.entries[self.finder.found[self.finder.selected].entry].kind == HERE:
                self.type(self.finder.entries[self.finder.found[self.finder.selected].entry].command + " ", True)
        elif control and key == "w":
            self.type(String())
        elif key == "Backspace":
            var kept = String()
            var count = self.finder.query.count_codepoints()
            var n = 0
            for piece in self.finder.query.codepoint_slices():
                n += 1
                if n < count:
                    kept += String(piece)
            self.type(kept^, self.finder.tabbed and " " in self.finder.query)
        elif not control and key.count_codepoints() == 1:
            self.type(self.finder.query + key, self.finder.tabbed)
        else:
            return False
        return True

    def draw(mut self) raises:
        var list = self.face.draw(self.finder, self.busy, self.listing, self.window.compositor)
        self.window.present(list.draws, [Rect(0, 0, self.window.width(), self.window.height())])


def quoted(text: String) -> String:
    """The text as one word of a shell's line."""
    return String("'", text.replace("'", "'\\''"), "'")


def shell(line: String):
    """The line run by a shell that does not wait for it."""
    var command = line + " &\0"  # A C string.
    _ = external_call["system", Int32](command.unsafe_ptr())


def started(line: String):
    """The line run by cher, whose child may take the page over it, as enya's could not once enya is gone; with no
    cher, by a shell."""
    try:
        var pid: Int
        with open("/tmp/cher/pid", "r") as f:
            pid = Int(String(f.read().strip()))
        with open("/tmp/cher/command.enya", "w") as f:
            f.write("run ", line, "\n")
        var from_path = String("/tmp/cher/command.enya\0")
        var to_path = String("/tmp/cher/command\0")
        if external_call["rename", Int32](from_path.unsafe_ptr(), to_path.unsafe_ptr()) == 0 and external_call["kill", Int32](Int32(pid), SIGUSR1) == 0:
            return
    except:
        pass
    shell(line)


def main() raises:
    var ending = Ending()
    var launcher = Launcher()
    var records = List[Record]()
    var waiting = False  # For the manager's FRAME: the last frame is not on the screen yet.
    var dirty = True
    while launcher.running:
        var fds: List[PollFd] = [PollFd(launcher.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0)]
        _ = poll(Span(fds), launcher.wait() if waiting else (0 if dirty else (STEP if launcher.scroller.moving() else launcher.wait())))
        if fds[1].revents != 0:
            break
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = launcher.window.read(records)
            for ref record in records:
                if record.type == KEY and record.action != RELEASE:
                    dirty = launcher.key(record) or dirty
                elif record.type == POINTER:
                    dirty = launcher.pointer(record) or dirty
                elif record.type == SCROLL:
                    launcher.scroller.wheel(Int(record.y), record.action, launcher.face.line, launcher.face.view(), launcher.face.scale, Int(perf_counter_ns()))
                elif record.type == RESIZE and record.x > 0 and record.y > 0:
                    launcher.window.resize(Int(record.x), Int(record.y))
                    launcher.face.resize(launcher.window.compositor, Int(record.x), Int(record.y), Int(record.scale()))
                    launcher.face.follow(launcher.finder)
                    dirty = True
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE or (record.type == FOCUS and record.action == 0):
                    launcher.running = False  # Closed, or the focus gone elsewhere: a launcher does not stay.
        if launcher.wait() > 0 and perf_counter_ns() - launcher.looked > 120_000_000:
            dirty = launcher.look() or dirty
        if not waiting and launcher.scroller.moving():
            dirty = launcher.advance() or dirty
        if launcher.running and dirty and not waiting:
            launcher.draw()
            waiting = True
            dirty = False
