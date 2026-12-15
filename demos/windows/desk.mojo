"""The desk of wm, a desktop's window manager over /dev/win, without its files: the windows bottom
to top, which has the focus, what the pointer holds, and what has changed on the screen.

It takes the lines of /dev/win/wm (`manage`), input@0's records (`route`) and the windows' damaged
rows (`damaged`), and leaves the events it sends to windows in `outbox`. It draws through aretha's
compositor, which holds the windows' pixels and titles: a list of draws and the damage, only what
changed. A window of kind dock lies along the bottom at the screen's width, above the rest,
undecorated, and takes no focus. It only manages windows.
"""

from layout import MutTileTensor, TensorLayout

from aretha import Compositor, Draw, Rect

from win import CLOSE, FOCUS, FRAME, KEY, POINTER, PRESS, RELEASE, SCROLL, SURFACE, TEXT_EVENT, Event, Sent, fields, number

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
    var image: Int  # Its pixels in the compositor.
    var title_mask: Int  # Its title's glyphs over its bar, (width + 2 * BORDER) by TITLE.
    var relabel: Bool  # The files' side draws the glyphs again (text.c).
    var drawn: Bool  # Its damage is on the screen: it is told FRAME, to draw its next.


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
    var compositor: Compositor
    var damage: List[Rect]  # What changed since the last frame.
    var previous: List[Rect]  # What the last frame drew: the display's other buffer lacks it.
    var files: Bool  # A window's pixels are its frame file's (else written to the compositor).

    def __init__(out self, width: Int, height: Int, files: Bool = True):
        self.windows = List[Window]()
        self.focused = 0
        self.grabbed = 0
        self.dragged = 0
        self.drag_x = 0
        self.drag_y = 0
        self.width = width
        self.height = height
        self.outbox = List[Sent]()
        self.compositor = Compositor()
        self.damage = [Rect(0, 0, width, height)]
        self.previous = [Rect(0, 0, width, height)]
        self.files = files

    def dirty(self) -> Bool:
        return len(self.damage) != 0

    def find(self, id: UInt64) -> Int:
        """The window's place bottom to top, or -1."""
        for i in range(len(self.windows)):
            if self.windows[i].id == id:
                return i
        return -1

    def send(mut self, id: UInt64, var event: Event):
        self.outbox.append(Sent(id, event^))

    @staticmethod
    def frame(w: Window) -> Rect:
        """The window with its decorations: what changes when it moves, rises or is lit."""
        if w.dock:
            return Rect(w.x, w.y, w.width, w.height)
        return Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, w.height + TITLE + 2 * BORDER)

    def touch(mut self, index: Int):
        """The window's frame to draw again."""
        if index >= 0 and not self.windows[index].minimized:
            self.damage.append(Self.frame(self.windows[index]))

    def damaged(mut self, id: UInt64, top: Int, rows: Int) raises:
        """A window's rows changed: in its frame file, or written to its image."""
        var at = self.find(id)
        if at < 0:
            return
        ref w = self.windows[at]
        self.compositor.rows_changed(w.image, top, rows)
        w.drawn = True
        if not w.minimized:
            self.damage.append(Rect(w.x, w.y + top, w.width, rows))

    def raise_window(mut self, index: Int) -> Int:
        """The window to the top; its new place."""
        var w = self.windows.pop(index)
        self.windows.append(w^)
        self.touch(len(self.windows) - 1)
        return len(self.windows) - 1

    def focus(mut self, id: UInt64):
        if id == self.focused:
            return
        var at = self.find(id)
        if at >= 0 and self.windows[at].dock:
            return
        if self.focused != 0:
            self.send(self.focused, Event.simple(FOCUS, 0))
            self.touch(self.find(self.focused))
        self.focused = id
        if id != 0:
            self.send(id, Event.simple(FOCUS, 1))
            self.touch(at)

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
        self.touch(index)
        self.windows[index].x = 0
        self.windows[index].y = self.height - self.windows[index].height
        self.touch(index)
        if self.windows[index].width != self.width:
            self.send(self.windows[index].id, Event.simple(SURFACE, 0, self.width, self.windows[index].height))

    def open(mut self, id: UInt64, width: Int, height: Int, kind: String, var title: String) raises:
        var place = 0
        for w in self.windows:
            place += Int(not w.dock)
        # Cascaded from the top left, a title bar's height apart; above the docks, where it fits.
        var x = 40 + place % 10 * (TITLE + 8)
        var y = 40 + TITLE + place % 10 * (TITLE + 8)
        if y + height > self.free_height():
            y = TITLE + BORDER
        var dock = kind == "dock"
        var image = self.compositor.file_image(String("/dev/win/", id, "/frame"), width, height) if self.files else self.compositor.image(width, height)
        var mask = self.compositor.mask(width + 2 * BORDER, TITLE)
        self.windows.append(Window(id, x, y, width, height, False, dock, title^, image, mask, not dock, False))
        if dock:
            self.place_dock(len(self.windows) - 1)
        self.touch(len(self.windows) - 1)
        self.focus(id)

    def close(mut self, index: Int):
        self.touch(index)
        var w = self.windows.pop(index)
        self.compositor.release_image(w.image)
        self.compositor.release_mask(w.title_mask)
        if self.focused == w.id:
            self.focused = 0
            self.focus(self.top_shown())
        if self.grabbed == w.id:
            self.grabbed = 0
        if self.dragged == w.id:
            self.dragged = 0

    def manage(mut self, line: StringSlice) raises:
        """A line of /dev/win/wm; its damage lines are the files' side's (`damaged`)."""
        var head = fields(line, 1)[0][0]
        if head == "new" or head == "ctl":
            var parts = fields(line, 5)
            var words = parts[0].copy()
            var id = UInt64(number(words[1]))
            var width = number(words[2])
            var height = number(words[3])
            if head == "new":
                self.open(id, width, height, words[4], parts[1].copy())
                return
            var at = self.find(id)
            if at < 0:
                return
            self.touch(at)
            self.windows[at].title = parts[1].copy()
            self.windows[at].relabel = True
            if self.windows[at].width != width or self.windows[at].height != height:
                self.windows[at].width = width
                self.windows[at].height = height
                self.compositor.resize_image(self.windows[at].image, width, height)
                self.compositor.release_mask(self.windows[at].title_mask)
                self.windows[at].title_mask = self.compositor.mask(width + 2 * BORDER, TITLE)
            # A program says its kind after its window is open, which may be after its new line.
            self.windows[at].dock = words[4] == "dock"
            if self.windows[at].dock:
                self.place_dock(at)
                if self.focused == id:
                    self.focused = 0
                    self.focus(self.top_shown())
            self.touch(at)
        elif head == "raise":
            var at = self.find(UInt64(number(fields(line, 2)[0][1])))
            if at >= 0 and not self.windows[at].dock:
                self.windows[at].minimized = False
                at = self.raise_window(at)
                self.focus(self.windows[at].id)
        elif head == "gone":
            var at = self.find(UInt64(number(fields(line, 2)[0][1])))
            if at >= 0:
                self.close(at)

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
            self.touch(at)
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
                self.touch(at)
                self.windows[at].x = Int(event.x) - self.drag_x
                self.windows[at].y = Int(event.y) - self.drag_y
                self.touch(at)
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
            self.damage.append(Rect(0, 0, self.width, self.height))
            self.previous.append(Rect(0, 0, self.width, self.height))
            for i in range(len(self.windows)):
                if self.windows[i].dock:
                    self.place_dock(i)

    def draws(self) -> List[Draw]:
        """The screen bottom to top: the desktop, each window shown framed, the docks."""
        var draws: List[Draw] = [Draw.fill(Rect(0, 0, self.width, self.height), DESKTOP)]
        for w in self.windows:
            if w.minimized or w.dock:
                continue
            var lit = w.id == self.focused
            draws.append(Draw.fill(Self.frame(w), ACCENT if lit else SHADE))
            draws.append(Draw.mask(Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, TITLE), w.title_mask, DARK if lit else TEXT))
            draws.append(Draw.fill(Rect(Self.close_left(w), Self.box_top(w), BOX, BOX), DARK if lit else QUIET))
            draws.append(Draw.fill(Rect(Self.minimize_left(w), Self.box_top(w) + BOX - 4, BOX, 4), DARK if lit else QUIET))
            draws.append(Draw.image(Rect(w.x, w.y, w.width, w.height), w.image))
        for w in self.windows:
            if w.dock:
                draws.append(Draw.image(Rect(w.x, w.y, w.width, w.height), w.image))
        return draws^

    def draw[LT: TensorLayout](mut self, screen: MutTileTensor[DType.uint32, LT, _]):
        """What changed, into the display's frame: this frame's damage and the frame before's."""
        var region = self.damage.copy()
        region.extend(self.previous.copy())
        self.compositor.draw(screen, self.draws(), region)
        self.previous = self.damage^
        self.damage = List[Rect]()
        for i in range(len(self.windows)):
            if self.windows[i].drawn:
                self.windows[i].drawn = False
                self.send(self.windows[i].id, Event.simple(FRAME))
