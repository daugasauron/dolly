"""What the house's own programs (store.mojo, view.mojo) are made of: a whitney window with two sizes of letters, places to press
that say a word, one view that scrolls, and the loop that hands a program its words, keys and frames."""

from std.ffi import external_call
from std.memory import Pointer
from std.os import getenv, setenv
from std.time import perf_counter_ns

from aretha import Rect
from whitney.scroll import Scroller
from tina import CLOSE, FOCUS, FRAME, KEY, MOVE, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SCROLL, Ending, PollFd, Record, poll
from tina import TEXT as TEXT_RECORD
from whitney import Atlas, DrawList, Window, default_atlas

comptime LETTERS = 17  # CSS pixels: a line's,
comptime TITLES = 26  # and a heading's.
comptime NARROW = 620  # A window narrower, in CSS pixels, is laid out in one column.
comptime TOUCH = 46  # What a finger presses is as high.
comptime SLOP = 9
comptime CONTROL: UInt32 = 2
comptime LOOK = 250  # ms between two looks at what is not a record.
# RGBA words, red in the low byte: the house's.
comptime GROUND: UInt32 = 0xFF1C1C1C
comptime SIDE: UInt32 = 0xFF262626
comptime RAISED: UInt32 = 0xFF363636
comptime LINE: UInt32 = 0xFF3F3F3F
comptime TEXT: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF9A968E
comptime BAD: UInt32 = 0xFF6A7CF0


@fieldwise_init
struct Spot(Copyable, Movable):
    """A place to press, and the word that a press on it says."""

    var rect: Rect
    var says: String


def inside(r: Rect, x: Int, y: Int) -> Bool:
    return r.x <= x < r.x + r.width and r.y <= y < r.y + r.height


struct Kit(Movable):
    var window: Window
    var atlas: Atlas
    var heads: Atlas
    var scale: Int  # The screen's, in thousandths.
    var cell: Int  # A letter's width, in the line's size
    var head_cell: Int  # and in the heading's.
    var line: Int  # A row of text's height.
    var spots: List[Spot]
    var pointed: String  # The word under the mouse.
    var fingers: Bool  # A phone's: what is only for a mouse is left out.
    var scroller: Scroller
    var view: Rect  # What scrolls,
    var scrolled: Int  # how far it has,
    var most: Int  # and how far it can.
    var held: Optional[Tuple[Int, Int]]  # Where the pointer went down,
    var dragging: Bool  # and whether it has moved the view since.
    var over: Tuple[Int, Int]  # Where the pointer is.
    var panned: Tuple[Int, Int]  # How far, since the program last took it.
    var lifted: Bool  # It has just been let go.
    var pressed: String  # The word the pointer went down on.
    var often: Int  # ms between two looks.
    var running: Bool
    var dirty: Bool
    var keyed: Int  # How many records of keys it has read.
    var asked: Bool  # It has asked for a window: the keys behind that are the window's, up to the house's FOCUS (Hall.behind).

    def __init__(out self, title: String, width: Int, height: Int) raises:
        # Drawn on the processor, which tina's file of that home asks for.
        var home = getenv("HOME")
        _ = setenv("HOME", "/etc/shakira/processor")
        self.window = Window(title, width, height)
        _ = setenv("HOME", home)
        self.atlas = default_atlas(self.window.compositor, LETTERS)
        self.heads = default_atlas(self.window.compositor, TITLES)
        self.scale = 1000
        self.cell = 0
        self.head_cell = 0
        self.line = 0
        self.spots = List[Spot]()
        self.pointed = String()
        self.fingers = False
        self.scroller = Scroller()
        self.view = Rect(0, 0, 0, 0)
        self.scrolled = 0
        self.most = 0
        self.held = None
        self.dragging = False
        self.panned = (0, 0)
        self.over = (0, 0)
        self.pressed = String()
        self.lifted = False
        self.often = LOOK
        self.running = True
        self.dirty = True
        self.keyed = 0
        self.asked = False
        self.measure()

    def css(self, pixels: Int) -> Int:
        return pixels * self.scale // 1000

    def narrow(self) -> Bool:
        return self.window.width() < self.css(NARROW)

    def touched(self) -> Int:
        """What is pressed is at least so high."""
        return self.css(TOUCH if self.narrow() else 30)

    def measure(mut self) raises:
        self.cell = (self.atlas.glyph(self.window.compositor, ord("0")).advance + 32) // 64
        self.head_cell = (self.heads.glyph(self.window.compositor, ord("0")).advance + 32) // 64
        self.line = self.atlas.font.line_height() + self.css(4)

    def resize(mut self, width: Int, height: Int, scale: Int) raises:
        self.window.resize(width, height)
        if scale != 0 and scale != self.scale:
            self.scale = scale
            self.atlas.size(self.css(LETTERS))
            self.heads.size(self.css(TITLES))
        self.measure()
        self.dirty = True

    def write(mut self, mut list: DrawList, text: String, x: Int, y: Int, colour: UInt32, wide: Int = 1 << 20) raises -> Int:
        """A line of TEXT whose row begins at Y, cut where it is wider than WIDE; its end."""
        return list.text(self.atlas, self.window.compositor, cut(text, wide // max(self.cell, 1)), x, y + self.css(2) + self.atlas.font.ascent, colour)

    def head(mut self, mut list: DrawList, text: String, x: Int, y: Int, colour: UInt32, wide: Int = 1 << 20) raises -> Int:
        return list.text(self.heads, self.window.compositor, cut(text, wide // max(self.head_cell, 1)), x, y + self.heads.font.ascent, colour)

    def wide(self, text: String) -> Int:
        return text.count_codepoints() * self.cell

    def button_wide(self, text: String) -> Int:
        return self.wide(text) + 2 * self.css(12)

    def button(mut self, mut list: DrawList, text: String, x: Int, y: Int, high: Int, says: String, lit: Bool = False) raises -> Int:
        """A flat button; its width."""
        var wide = self.button_wide(text)
        var over = self.pointed == says and not self.fingers and says != ""
        list.rect(Rect(x, y, wide, high), ACCENT if lit else (LINE if over else RAISED))
        _ = self.write(list, text, x + self.css(12), y + (high - self.line) // 2, SIDE if lit else (TEXT if says else QUIET))
        if says:
            self.spot(Rect(x, y, wide, high), says)
        return wide

    def spot(mut self, rect: Rect, says: String):
        self.spots.append(Spot(rect.copy(), says))

    def at(self, x: Int, y: Int) -> String:
        """The word there: the last drawn is on top. What scrolls ends at the view's edges."""
        for n in reversed(range(len(self.spots))):
            if inside(self.spots[n].rect, x, y):
                return self.spots[n].says
        return String()

    def scrolls(mut self, view: Rect, high: Int):
        """What is in VIEW is HIGH pixels high."""
        self.view = view.copy()
        self.most = max(high - view.height, 0)
        self.scrolled = self.scrolled.clamp(0, self.most)

    def show(mut self, top: Int, high: Int):
        """Scrolled so far that this part of the view's content is seen."""
        if top < self.scrolled:
            self.scrolled = top
        elif top + high > self.scrolled + self.view.height:
            self.scrolled = top + high - self.view.height
        self.scrolled = self.scrolled.clamp(0, self.most)
        self.scroller.stop()

    def bar(mut self, mut list: DrawList):
        """Where the view is in all of it."""
        if self.most == 0:
            return
        var all = self.view.height + self.most
        var high = max(self.view.height * self.view.height // all, self.css(24))
        var top = self.view.y + (self.view.height - high) * self.scrolled // self.most
        list.rect(Rect(self.view.x + self.view.width - self.css(4), top, self.css(4), high), LINE)

    def present(mut self, list: DrawList) raises:
        self.window.present(list.draws, [Rect(0, 0, self.window.width(), self.window.height())], list.triangles)


trait Program:
    def draw(mut self, mut kit: Kit) raises:
        """All of the window, and its spots."""
        ...

    def say(mut self, mut kit: Kit, word: String) raises:
        """What was pressed."""
        ...

    def key(mut self, mut kit: Kit, key: String, control: Bool) raises:
        ...

    def look(mut self, mut kit: Kit) raises:
        """A few times a second: what others have done since."""
        ...

    def wheel(mut self, mut kit: Kit, by: Int, x: Int, y: Int) -> Bool:
        """The wheel with Control held, or on a word that takes it (`turns`); whether it was taken."""
        ...

    def turns(self, word: String) -> Bool:
        """Whether the wheel over this word is the program's."""
        return False

    def drag(mut self, mut kit: Kit, word: String, by: Int) -> Bool:
        """The pointer went down on WORD and is BY pixels to the right of there; whether that was taken."""
        return False


def run[P: Program](mut program: P, mut kit: Kit) raises:
    var ending = Ending()
    var records = List[Record]()
    var waiting = False  # For the manager's FRAME.
    var began = 0  # Where the pointer went down, across.
    var taken = False
    var looked = Int(perf_counter_ns())
    while kit.running:
        var fds: List[PollFd] = [PollFd(kit.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0)]
        _ = poll(Span(fds), kit.often if waiting else (0 if kit.dirty else (4 if kit.scroller.moving() else kit.often)))
        if fds[1].revents != 0:
            return
        if Int(perf_counter_ns()) - looked > kit.often * 1_000_000:
            looked = Int(perf_counter_ns())
            program.look(kit)
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = kit.window.read(records)
            for record in records:
                var x = Int(record.x)
                var y = Int(record.y)
                if record.type == FOCUS:
                    kit.asked = False
                elif record.type == KEY or record.type == TEXT_RECORD:
                    kit.keyed += 1
                if record.type == KEY and record.action != RELEASE and not kit.asked:
                    program.key(kit, String(record.key()), record.modifiers & CONTROL != 0)
                    kit.dirty = True
                elif record.type == POINTER and record.action == PRESS:
                    kit.fingers = record.a > 0 or kit.fingers
                    kit.held = Optional((x, y))
                    kit.dragging = kit.scroller.moving()
                    kit.panned = (0, 0)
                    kit.scroller.press(y, Int(perf_counter_ns()))
                    kit.pointed = kit.at(x, y)
                    kit.pressed = kit.pointed
                    began = x
                    taken = False
                    kit.dirty = True
                elif record.type == POINTER and record.action == MOVE:
                    kit.over = (x, y)
                    if kit.held and kit.pressed and program.drag(kit, String(kit.pressed), x - began):
                        taken = True
                        kit.dirty = True
                    elif kit.held:
                        var from_ = kit.held.value()
                        if not kit.dragging and max(abs(x - from_[0]), abs(y - from_[1])) >= kit.css(SLOP):
                            kit.dragging = True
                            kit.pointed = String()
                        if kit.dragging:
                            kit.panned = (kit.panned[0] + x - from_[0], kit.panned[1] + y - from_[1])
                            kit.held = Optional((x, y))
                            if kit.most > 0:
                                kit.scroller.drag(y, Int(perf_counter_ns()))
                            kit.dirty = True
                    else:
                        var word = kit.at(x, y)
                        if word != kit.pointed:
                            kit.pointed = word
                            kit.dirty = True
                elif record.type == POINTER and record.action == RELEASE:
                    if taken:
                        kit.lifted = True
                        _ = program.drag(kit, String(kit.pressed), x - began)
                        kit.lifted = False
                    elif kit.held and not kit.dragging:
                        var word = kit.at(x, y)
                        if word and word == kit.pointed:
                            program.say(kit, word)
                    elif kit.dragging and kit.most > 0:
                        kit.scroller.lift(kit.scale, Int(perf_counter_ns()))
                    kit.held = None
                    if kit.fingers:
                        kit.pointed = String()
                    kit.dirty = True
                elif record.type == SCROLL:
                    if (record.modifiers & CONTROL != 0 or program.turns(kit.pointed)) and program.wheel(kit, Int(record.y), kit.over[0], kit.over[1]):
                        kit.dirty = True
                    else:
                        kit.scroller.wheel(Int(record.y), record.action, kit.line, kit.view.height, kit.scale, Int(perf_counter_ns()))
                elif record.type == RESIZE and record.x > 0 and record.y > 0:
                    kit.resize(x, y, Int(record.scale()))
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE:
                    kit.running = False
        if not waiting and kit.scroller.moving():
            var wanted = kit.scrolled + kit.scroller.step(Int(perf_counter_ns()))
            var now = wanted.clamp(0, kit.most)
            if now != wanted:
                kit.scroller.stop()
            if now != kit.scrolled:
                kit.scrolled = now
                kit.dirty = True
        if kit.running and kit.dirty and not waiting:
            kit.dirty = False
            kit.spots.clear()
            program.draw(kit)
            waiting = True


def cut(text: String, letters: Int) -> String:
    """So many of its letters, the last three dots where some are missing."""
    if text.count_codepoints() <= letters:
        return text
    var out = String()
    var n = 0
    for c in text.codepoint_slices():
        if n >= letters - 1:
            break
        out += String(c)
        n += 1
    return out + "…"


def folded(text: String, letters: Int, most: Int) -> List[String]:
    """In lines of so many letters, broken between words; MOST of them, the last cut."""
    var lines = List[String]()
    var line = String()
    for word in text.split(" "):
        if line and line.count_codepoints() + 1 + word.count_codepoints() > letters:
            if len(lines) == most - 1:
                line += " " + String(word)
                continue
            lines.append(line)
            line = String()
        line += (" " if line else "") + String(word)
    if line:
        lines.append(cut(line, letters))
    return lines^


def shell(command: String):
    """Started, not waited for. In a shell of its own: Dolly's puts one program behind it, not a ( list )."""
    var line = String("/bin/sh -c ", quoted(command), " > /dev/null 2>&1 &\0")
    _ = external_call["system", Int32](line.unsafe_ptr())


def opens(mut kit: Kit, name: String, command: String):
    """A program with a window of its own: the house starts it, one after the other, and so knows whose window comes."""
    var line = String("run ", kit.keyed, " ", name, " | ", command)
    kit.asked = says(line)
    if not kit.asked:
        shell(command)


def says(line: String) -> Bool:
    """One of the house's lines (told.mojo); False: there is no house."""
    var ended = line + "\0"
    return external_call["house_told", Int32](ended.unsafe_ptr()) != 0


def quoted(path: String) -> String:
    return "'" + path.replace("'", "'\\''") + "'"


def lines_of(path: String) -> List[String]:
    var lines = List[String]()
    try:
        with open(path, "r") as f:
            for line in f.read().splitlines():
                lines.append(String(line))
    except:
        pass
    return lines^


def picture(mut kit: Kit, path: String, side_wide: Int, side_high: Int, ground: UInt32) raises -> Int:
    """The picture file at so many pixels, over GROUND, as an image of the window's; -1 where it cannot be read."""
    var name = path + "\0"
    var pixels = List[UInt32](length=max(side_wide * side_high, 1), fill=ground)
    if external_call["icon_read", Int32](name.unsafe_ptr(), pixels.unsafe_ptr(), Int32(side_wide), Int32(side_high)) == 0:
        return -1
    var image = kit.window.compositor.image(side_wide, side_high)
    kit.window.compositor.write_rows(image, 0, side_high, pixels.unsafe_ptr().as_imm())
    return image


def picture_size(path: String) -> Tuple[Int, Int]:
    var name = path + "\0"
    var size: List[Int32] = [0, 0]
    _ = external_call["icon_size", Int32](name.unsafe_ptr(), size.unsafe_ptr())
    return (Int(size[0]), Int(size[1]))
