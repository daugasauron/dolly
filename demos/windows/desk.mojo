"""The desk of wm, a desktop's window manager over /dev/win, without its files: the windows bottom
to top, which has the focus, what the pointer holds, and how they are drawn with aretha.

It takes the lines of /dev/win/wm (`manage`) and input@0's records (`route`), and leaves the
events it sends to windows in `outbox`. A window of kind dock lies along the bottom at the screen's
width, above the rest, undecorated, and takes no focus. It only manages windows.
"""

from layout import Coord, MutTileTensor, TensorLayout, TileTensor, row_major

import aretha.cpu as cpu
from aretha import Rect

comptime TITLE = 22
comptime BORDER = 2
comptime BOX = 14

# The terminal's colours as RGBA words, red in the low byte.
comptime DESKTOP: UInt32 = 0xFF1C1C1C
comptime DARK: UInt32 = 0xFF262626
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF6C7377
comptime SHADE: UInt32 = 0xFF3A3A3A
comptime TEXT: UInt32 = 0xFFD7E3E8

# input@0's record types and actions (dolly/input-abi.h), and the window system's (win.h).
comptime KEY: UInt32 = 1
comptime TEXT_EVENT: UInt32 = 2
comptime FOCUS: UInt32 = 4
comptime POINTER: UInt32 = 6
comptime SCROLL: UInt32 = 7
comptime SURFACE: UInt32 = 12
comptime RELEASE: UInt32 = 0
comptime PRESS: UInt32 = 1
comptime CLOSE: UInt32 = 64
comptime FRAME: UInt32 = 65


@fieldwise_init
struct Event(Copyable, Movable):
    """An input@0 record: 128 bytes, as dolly/input.h lays it out."""

    var type: UInt32
    var action: UInt32
    var modifiers: UInt32
    var flags: UInt32
    var x: Int32
    var y: Int32
    var reserved: Array[UInt32, 2]
    var key_length: UInt16
    var code_length: UInt16
    var text_length: UInt16
    var reserved_length: UInt16
    var data: Array[UInt8, 88]

    @staticmethod
    def simple(type: UInt32, action: UInt32 = 0, x: Int = 0, y: Int = 0) -> Self:
        return Self(
            type, action, 0, 0, Int32(x), Int32(y), Array[UInt32, 2](fill=0), 0, 0, 0, 0, Array[UInt8, 88](fill=0)
        )


@fieldwise_init
struct Sent(Copyable, Movable):
    """An event for a window's events file."""

    var id: UInt64
    var event: Event


@fieldwise_init
struct Window(Copyable, Movable):
    var id: UInt64
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var minimized: Bool
    var dock: Bool
    var title: String
    var pixels: List[UInt32]


def _fields(line: StringSlice, count: Int) -> Tuple[List[String], String]:
    """The line's first `count` words, and the rest after them (a title, with its spaces)."""
    var words = List[String]()
    var start = 0
    var bytes = line.as_bytes()
    while len(words) < count and start <= len(bytes):
        var end = start
        while end < len(bytes) and bytes[end] != UInt8(ord(" ")):
            end += 1
        words.append(String(line[byte=start:end]))
        start = end + 1
    var rest = String(line[byte=min(start, len(bytes)):]) if start <= len(bytes) else String()
    return (words^, rest^)


struct Desk(Movable):
    var windows: List[Window]  # Bottom to top.
    var focused: UInt64  # 0: none.
    var grabbed: UInt64
    var dragged: UInt64
    var drag_x: Int
    var drag_y: Int
    var width: Int
    var height: Int
    var outbox: List[Sent]
    var dirty: Bool

    def __init__(out self, width: Int, height: Int):
        self.windows = List[Window]()
        self.focused = 0
        self.grabbed = 0
        self.dragged = 0
        self.drag_x = 0
        self.drag_y = 0
        self.width = width
        self.height = height
        self.outbox = List[Sent]()
        self.dirty = True

    def find(self, id: UInt64) -> Int:
        """The window's place bottom to top, or -1."""
        for i in range(len(self.windows)):
            if self.windows[i].id == id:
                return i
        return -1

    def send(mut self, id: UInt64, var event: Event):
        self.outbox.append(Sent(id, event^))

    def raise_window(mut self, index: Int) -> Int:
        """The window to the top; its new place."""
        var w = self.windows.pop(index)
        self.windows.append(w^)
        self.dirty = True
        return len(self.windows) - 1

    def focus(mut self, id: UInt64):
        if id == self.focused:
            return
        var at = self.find(id)
        if at >= 0 and self.windows[at].dock:
            return
        if self.focused != 0:
            self.send(self.focused, Event.simple(FOCUS, 0))
        self.focused = id
        if id != 0:
            self.send(id, Event.simple(FOCUS, 1))
        self.dirty = True

    def top_shown(self) -> UInt64:
        """The top window shown, for the focus when the focused one goes."""
        for i in reversed(range(len(self.windows))):
            if not self.windows[i].minimized and not self.windows[i].dock:
                return self.windows[i].id
        return 0

    def free_height(self) -> Int:
        """The screen's rows above the docks, where the other windows are placed."""
        var height = self.height
        for w in self.windows:
            if w.dock:
                height -= w.height
        return height

    def place_dock(mut self, index: Int):
        """Along the bottom, asked to take the screen's width."""
        self.windows[index].x = 0
        self.windows[index].y = self.height - self.windows[index].height
        if self.windows[index].width != self.width:
            self.send(self.windows[index].id, Event.simple(SURFACE, 0, self.width, self.windows[index].height))

    def open(mut self, id: UInt64, width: Int, height: Int, kind: String, var title: String):
        var place = 0
        for w in self.windows:
            place += Int(not w.dock)
        # Cascaded from the top left, a title bar's height apart; above the docks, where it fits.
        var x = 40 + place % 10 * (TITLE + 8)
        var y = 40 + TITLE + place % 10 * (TITLE + 8)
        if y + height > self.free_height():
            y = TITLE + BORDER
        var dock = kind == "dock"
        self.windows.append(
            Window(id, x, y, width, height, False, dock, title^, List[UInt32](length=width * height, fill=0))
        )
        if dock:
            self.place_dock(len(self.windows) - 1)
        self.focus(id)

    def close(mut self, index: Int):
        var id = self.windows[index].id
        _ = self.windows.pop(index)
        if self.focused == id:
            self.focused = 0
            self.focus(self.top_shown())
        if self.grabbed == id:
            self.grabbed = 0
        if self.dragged == id:
            self.dragged = 0
        self.dirty = True

    def manage(mut self, line: StringSlice) raises:
        """A line of /dev/win/wm."""
        var head = _fields(line, 1)[0][0]
        if head == "new" or head == "ctl":
            var parts = _fields(line, 5)
            var words = parts[0].copy()
            var id = UInt64(atol(words[1]))
            var width = atol(words[2])
            var height = atol(words[3])
            if head == "new":
                self.open(id, width, height, words[4], parts[1].copy())
                return
            var at = self.find(id)
            if at < 0:
                return
            self.windows[at].title = parts[1].copy()
            if self.windows[at].width != width or self.windows[at].height != height:
                self.windows[at].width = width
                self.windows[at].height = height
                self.windows[at].pixels = List[UInt32](length=width * height, fill=0)
            self.windows[at].dock = words[4] == "dock"
            if self.windows[at].dock:
                self.place_dock(at)
        elif head == "raise":
            var at = self.find(UInt64(atol(_fields(line, 2)[0][1])))
            if at >= 0 and not self.windows[at].dock:
                self.windows[at].minimized = False
                at = self.raise_window(at)
                self.focus(self.windows[at].id)
        elif head == "gone":
            var at = self.find(UInt64(atol(_fields(line, 2)[0][1])))
            if at >= 0:
                self.close(at)
        self.dirty = True

    # A window's frame: its border and title bar, the bar's minimize and close boxes.
    @staticmethod
    def title_top(w: Window) -> Int:
        return w.y - TITLE - BORDER

    @staticmethod
    def close_left(w: Window) -> Int:
        return w.x + w.width - BOX - 4

    @staticmethod
    def minimize_left(w: Window) -> Int:
        return Self.close_left(w) - BOX - 6

    @staticmethod
    def box_top(w: Window) -> Int:
        return w.y - TITLE + (TITLE - BOX) // 2

    @staticmethod
    def inside(x: Int, y: Int, left: Int, top: Int, width: Int, height: Int) -> Bool:
        return x >= left and x < left + width and y >= top and y < top + height

    def window_at(self, x: Int, y: Int) -> Int:
        """The window whose frame holds the point, its decorations included: a dock first."""
        for i in reversed(range(len(self.windows))):
            ref w = self.windows[i]
            if w.dock and Self.inside(x, y, w.x, w.y, w.width, w.height):
                return i
        for i in reversed(range(len(self.windows))):
            ref w = self.windows[i]
            if not w.minimized and not w.dock and Self.inside(
                x, y, w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, w.height + TITLE + 2 * BORDER
            ):
                return i
        return -1

    def forward(mut self, index: Int, var event: Event):
        """The event in the window's own pixels."""
        event.x -= Int32(self.windows[index].x)
        event.y -= Int32(self.windows[index].y)
        self.send(self.windows[index].id, event^)

    def press(mut self, var event: Event):
        var x = Int(event.x)
        var y = Int(event.y)
        var at = self.window_at(x, y)
        if at < 0:
            return
        if self.windows[at].dock:
            self.grabbed = self.windows[at].id
            self.forward(at, event^)
            return
        at = self.raise_window(at)
        var id = self.windows[at].id
        self.focus(id)
        ref w = self.windows[at]
        if y >= w.y:
            self.grabbed = id
            self.forward(at, event^)
        elif Self.inside(x, y, Self.close_left(w), Self.box_top(w), BOX, BOX):
            self.send(id, Event.simple(CLOSE))
        elif Self.inside(x, y, Self.minimize_left(w), Self.box_top(w), BOX, BOX):
            self.windows[at].minimized = True
            self.focus(self.top_shown())
        else:
            self.dragged = id
            self.drag_x = x - w.x
            self.drag_y = y - w.y

    def route(mut self, var event: Event):
        """An input@0 record: keys to the focused window, the pointer to the window under it."""
        if event.type == KEY or event.type == TEXT_EVENT:
            if self.focused != 0:
                self.send(self.focused, event^)
        elif event.type == POINTER:
            if event.action == PRESS:
                self.press(event^)
            elif self.dragged != 0:
                var at = self.find(self.dragged)
                self.windows[at].x = Int(event.x) - self.drag_x
                self.windows[at].y = Int(event.y) - self.drag_y
                self.dirty = True
                if event.action == RELEASE:
                    self.dragged = 0
            elif self.grabbed != 0:
                var at = self.find(self.grabbed)
                if event.action == RELEASE:
                    self.grabbed = 0
                self.forward(at, event^)
            else:
                var at = self.window_at(Int(event.x), Int(event.y))
                if at >= 0 and Int(event.y) >= self.windows[at].y:
                    self.forward(at, event^)
        elif event.type == SCROLL:
            var id = self.grabbed if self.grabbed != 0 else self.focused
            if id != 0:
                self.forward(self.find(id), event^)
        elif event.type == SURFACE and event.x > 0 and event.y > 0:
            self.width = Int(event.x)
            self.height = Int(event.y)
            self.dirty = True
            for i in range(len(self.windows)):
                if self.windows[i].dock:
                    self.place_dock(i)

    def draw[LT: TensorLayout](mut self, screen: MutTileTensor[DType.uint32, LT, _]):
        """The desk on the CPU: the desktop, each window shown framed bottom to top, the docks."""
        comptime assert screen.flat_rank == 2
        var clip = Rect(0, 0, self.width, self.height)
        cpu.fill(screen, clip, DESKTOP)
        for w in self.windows:
            if w.minimized or w.dock:
                continue
            var lit = w.id == self.focused
            _fill(screen, clip, Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, w.height + TITLE + 2 * BORDER), ACCENT if lit else SHADE)
            _fill(screen, clip, Rect(Self.close_left(w), Self.box_top(w), BOX, BOX), DARK if lit else QUIET)
            _fill(screen, clip, Rect(Self.minimize_left(w), Self.box_top(w) + BOX - 4, BOX, 4), DARK if lit else QUIET)
            _blit(screen, clip, w)
        for w in self.windows:
            if w.dock:
                _blit(screen, clip, w)
        for w in self.windows:
            if not w.minimized:
                self.send(w.id, Event.simple(FRAME))
        self.dirty = False


def _clipped(clip: Rect, rect: Rect) -> Rect:
    var left = max(rect.x, clip.x)
    var top = max(rect.y, clip.y)
    var right = min(rect.x + rect.width, clip.x + clip.width)
    var bottom = min(rect.y + rect.height, clip.y + clip.height)
    return Rect(left, top, max(right - left, 0), max(bottom - top, 0))


def _fill[LT: TensorLayout](screen: MutTileTensor[DType.uint32, LT, _], clip: Rect, rect: Rect, colour: UInt32):
    comptime assert screen.flat_rank == 2
    var inside = _clipped(clip, rect)
    if inside.width > 0 and inside.height > 0:
        cpu.fill(screen, inside, colour)


def _blit[LT: TensorLayout](screen: MutTileTensor[DType.uint32, LT, _], clip: Rect, w: Window):
    """A window's pixels where they are on the screen: the rows and columns inside it."""
    comptime assert screen.flat_rank == 2
    var inside = _clipped(clip, Rect(w.x, w.y, w.width, w.height))
    if inside.width <= 0 or inside.height <= 0:
        return
    var pixels = TileTensor(w.pixels.unsafe_ptr(), row_major(w.height, w.width)).as_imm()
    comptime assert pixels.flat_rank == 2
    for row in range(inside.height):
        var from_row = inside.y - w.y + row
        var from_column = inside.x - w.x
        for column in range(inside.width):
            screen[inside.y + row, inside.x + column] = pixels[from_row, from_column + column]
