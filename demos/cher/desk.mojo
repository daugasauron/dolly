"""The desk of wm, a desktop's window manager over /dev/win, without its files: the windows bottom
to top, which has the focus, what the pointer holds, and what has changed on the screen.

It takes /dev/win/wm's changes (`manage`, `damaged`) and input@0's records (`route`), and leaves the
records it sends to windows in `outbox` and the pointer's shape in `cursor`. It draws through
aretha's compositor, which holds the windows' pixels and titles: a list of draws and the damage,
only what changed. A window that asks to fill (`fill 1`) takes the screen below its title bar. It
only manages windows.
"""

from aretha import Compositor, Draw, Rect
from tina import CLOSE, DAMAGE, FOCUS, GONE, KEY, NEW, POINTER, PRESS, RELEASE, RESIZE, SCROLL, Change, Record, Sent
from tina import TEXT as TEXT_RECORD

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
    var fill: Bool  # It asked for the screen's size.
    var cursor: String  # The pointer's shape over its pixels.
    var title: String
    var image: Int  # Its pixels in the compositor.
    var surface: UInt64  # Its GPU buffer, which its image is; 0 for its frame file.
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
    var scale: UInt32  # The screen's, in thousandths: 0 until the page says.
    var cursor: String  # The pointer's shape: its window's, over a window's pixels.
    var outbox: List[Sent]
    var framed: List[UInt64]  # Windows drawn into the screen's last frame: told FRAME once it is shown.
    var compositor: Compositor
    var surfaced: List[Tuple[Int, UInt64]]  # Images whose window's surface changed, and its handle: the
    # program imports them (compositor.surface, Dolly's alone).
    var damage: List[Rect]  # What changed since the last frame.
    var files: Bool  # A window's pixels are its frame file's (else written to the compositor).
    var space: String  # The window space it manages, whose directories hold the windows' files.

    def __init__(out self, width: Int, height: Int, files: Bool = True, space: String = "/dev/win"):
        self.windows = List[Window]()
        self.focused = 0
        self.grabbed = 0
        self.dragged = 0
        self.drag_x = 0
        self.drag_y = 0
        self.width = width
        self.height = height
        self.scale = 0
        self.cursor = "default"
        self.outbox = List[Sent]()
        self.framed = List[UInt64]()
        self.compositor = Compositor(width, height)
        self.surfaced = List[Tuple[Int, UInt64]]()
        self.damage = [Rect(0, 0, width, height)]
        self.files = files
        self.space = space

    def dirty(self) -> Bool:
        return len(self.damage) != 0

    def find(self, id: UInt64) -> Int:
        """The window's place bottom to top, or -1."""
        for i in range(len(self.windows)):
            if self.windows[i].id == id:
                return i
        return -1

    def send(mut self, id: UInt64, var record: Record):
        self.outbox.append(Sent(id, record^))

    @staticmethod
    def frame(w: Window) -> Rect:
        """The window with its decorations: what changes when it moves, rises or is lit."""
        return Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, w.height + TITLE + 2 * BORDER)

    def touch(mut self, index: Int):
        """The window's frame to draw again."""
        if index >= 0:
            self.damage.append(Self.frame(self.windows[index]))

    def damaged(mut self, id: UInt64, top: Int, rows: Int) raises:
        """A window's rows changed: in its frame file, or written to its image."""
        var at = self.find(id)
        if at < 0:
            return
        ref w = self.windows[at]
        self.compositor.rows_changed(w.image, top, rows)
        w.drawn = True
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
        if self.focused != 0:
            self.send(self.focused, Record.of(FOCUS, 0))
            self.touch(self.find(self.focused))
        self.focused = id
        if id != 0:
            self.send(id, Record.of(FOCUS, 1))
            self.touch(self.find(id))

    def top(self) -> UInt64:
        """The top window, for the focus when the focused one goes."""
        return self.windows[len(self.windows) - 1].id if self.windows else 0

    def fit(mut self, index: Int):
        """A window that asks to fill: at the top left, asked to take the screen below its bar."""
        self.touch(index)
        self.windows[index].x = BORDER
        self.windows[index].y = TITLE + BORDER
        self.touch(index)
        self.send(self.windows[index].id, Record.of_resize(self.width - 2 * BORDER, self.height - TITLE - 2 * BORDER, self.scale))

    def open(mut self, change: Change) raises:
        # Cascaded from the top left, a title bar's height apart; at the top where it would not fit.
        var place = len(self.windows)
        var x = 40 + place % 10 * (TITLE + 8)
        var y = 40 + TITLE + place % 10 * (TITLE + 8)
        if y + change.height > self.height:
            y = TITLE + BORDER
        var id = change.id
        var image = self.compositor.file_image(String(self.space, "/", id, "/frame"), change.width, change.height) if self.files else self.compositor.image(change.width, change.height)
        var mask = self.compositor.mask(change.width + 2 * BORDER, TITLE)
        if change.surface != 0:
            self.surfaced.append((image, change.surface))
        self.windows.append(Window(id, x, y, change.width, change.height, change.fill, change.cursor, change.title, image, change.surface, mask, True, False))
        if change.fill:
            self.fit(len(self.windows) - 1)
        self.touch(len(self.windows) - 1)
        self.focus(id)

    def close(mut self, index: Int):
        self.touch(index)
        var w = self.windows.pop(index)
        self.compositor.release_image(w.image)
        self.compositor.release_mask(w.title_mask)
        if self.focused == w.id:
            self.focused = 0
            self.focus(self.top())
        if self.grabbed == w.id:
            self.grabbed = 0
        if self.dragged == w.id:
            self.dragged = 0

    def manage(mut self, change: Change) raises:
        """A change of /dev/win/wm; DAMAGE's rows are the files' side's (`damaged`)."""
        if change.kind == NEW:
            self.open(change)
            return
        var at = self.find(change.id)
        if at < 0 or change.kind == DAMAGE:
            return
        if change.kind == GONE:
            self.close(at)
            return
        self.touch(at)
        ref w = self.windows[at]
        w.title = change.title
        w.cursor = change.cursor
        w.relabel = True
        var resized = w.width != change.width or w.height != change.height
        if resized:
            w.width = change.width
            w.height = change.height
            self.compositor.resize_image(w.image, change.width, change.height)
            self.compositor.release_mask(w.title_mask)
            w.title_mask = self.compositor.mask(change.width + 2 * BORDER, TITLE)
        if resized or change.surface != w.surface:
            w.surface = change.surface
            self.surfaced.append((w.image, w.surface))
        var asked = change.fill and not w.fill
        w.fill = change.fill
        if asked:
            self.fit(at)
        self.touch(at)

    # A window's frame: its border and title bar, the bar's close box.
    @staticmethod
    def title_top(w: Window) -> Int:
        return w.y - TITLE - BORDER

    @staticmethod
    def close_left(w: Window) -> Int:
        return w.x + w.width - BOX - 4

    @staticmethod
    def box_top(w: Window) -> Int:
        return w.y - TITLE + (TITLE - BOX) // 2

    @staticmethod
    def inside(x: Int, y: Int, left: Int, top: Int, width: Int, height: Int) -> Bool:
        return x >= left and x < left + width and y >= top and y < top + height

    def window_at(self, x: Int, y: Int) -> Int:
        """The window whose frame holds the point, its decorations included, topmost first."""
        for i in reversed(range(len(self.windows))):
            ref w = self.windows[i]
            if Self.inside(x, y, w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, w.height + TITLE + 2 * BORDER):
                return i
        return -1

    def forward(mut self, index: Int, var record: Record):
        """The record in the window's own pixels."""
        record.x -= Int32(self.windows[index].x)
        record.y -= Int32(self.windows[index].y)
        self.send(self.windows[index].id, record^)

    def press(mut self, var record: Record):
        var x = Int(record.x)
        var y = Int(record.y)
        var at = self.window_at(x, y)
        if at < 0:
            return
        at = self.raise_window(at)
        var id = self.windows[at].id
        self.focus(id)
        ref w = self.windows[at]
        if y >= w.y:
            self.grabbed = id
            self.forward(at, record^)
        elif Self.inside(x, y, Self.close_left(w), Self.box_top(w), BOX, BOX):
            self.send(id, Record.of(CLOSE))
        else:
            self.dragged = id
            self.drag_x = x - w.x
            self.drag_y = y - w.y

    def point(mut self, x: Int, y: Int):
        """The pointer's shape at the point: its window's over its pixels, else the default."""
        var at = self.window_at(x, y)
        self.cursor = self.windows[at].cursor if at >= 0 and y >= self.windows[at].y else "default"

    def route(mut self, var record: Record) raises:
        """An input@0 record: keys to the focused window, the pointer to the window under it."""
        if record.type == KEY or record.type == TEXT_RECORD:
            if self.focused != 0:
                self.send(self.focused, record^)
        elif record.type == POINTER:
            self.point(Int(record.x), Int(record.y))
            if record.action == PRESS:
                self.press(record^)
            elif self.dragged != 0:
                var at = self.find(self.dragged)
                self.touch(at)
                self.windows[at].x = Int(record.x) - self.drag_x
                self.windows[at].y = Int(record.y) - self.drag_y
                self.touch(at)
                if record.action == RELEASE:
                    self.dragged = 0
            elif self.grabbed != 0:
                var at = self.find(self.grabbed)
                if record.action == RELEASE:
                    self.grabbed = 0
                self.forward(at, record^)
            else:
                var at = self.window_at(Int(record.x), Int(record.y))
                if at >= 0 and Int(record.y) >= self.windows[at].y:
                    self.forward(at, record^)
        elif record.type == SCROLL:
            var id = self.grabbed if self.grabbed != 0 else self.focused
            if id != 0:
                self.forward(self.find(id), record^)
        elif record.type == RESIZE and record.x > 0 and record.y > 0:
            self.width = Int(record.x)
            self.height = Int(record.y)
            self.scale = record.scale()
            self.damage.append(Rect(0, 0, self.width, self.height))
            self.compositor.resize(self.width, self.height)
            for i in range(len(self.windows)):
                if self.windows[i].fill:
                    self.fit(i)

    def draws(self) -> List[Draw]:
        """The screen bottom to top: the desktop, each window framed."""
        var draws: List[Draw] = [Draw.fill(Rect(0, 0, self.width, self.height), DESKTOP)]
        for w in self.windows:
            var lit = w.id == self.focused
            draws.append(Draw.fill(Self.frame(w), ACCENT if lit else SHADE))
            draws.append(Draw.mask(Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, TITLE), w.title_mask, DARK if lit else TEXT))
            draws.append(Draw.fill(Rect(Self.close_left(w), Self.box_top(w), BOX, BOX), DARK if lit else QUIET))
            draws.append(Draw.image(Rect(w.x, w.y, w.width, w.height), w.image))
        return draws^

    def draw(mut self) raises -> List[Rect]:
        """What changed, drawn: the damage, given back for the display to show."""
        var damage = self.damage^
        self.damage = List[Rect]()
        self.compositor.draw(self.draws(), damage)
        for i in range(len(self.windows)):
            if self.windows[i].drawn:
                self.windows[i].drawn = False
                self.framed.append(self.windows[i].id)
        return damage^
