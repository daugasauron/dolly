"""The desk of cher, a desktop's window manager over /dev/win, without its files: the windows bottom
to top, which has the focus, what the pointer holds, and what has changed on the screen.

It takes /dev/win/wm's changes (`manage`, `damaged`) and input@0's records (`route`), and leaves the
records it sends to windows in `outbox` and the pointer's shape in `cursor`. It draws through
aretha's compositor, which holds the windows' pixels and titles: a list of draws and the damage,
only what changed. A window is full (the screen beside the bar, without decorations, the top one
shown) from its asking to fill (`fill 1`), or from its opening on a phone's narrow screen, until
toggled (`toggle_full`). The others are windows,
framed, a title bar each, placed by `align` or dragged. Each window is on a workspace, and only the shown workspace's windows are drawn (a switch draws the others' last
frames at once, nothing redrawn); the window titled `bar` is on every one, across the top or the
bottom. It only manages windows.
"""

from aretha import Compositor, Draw, Rect
from tina import CAPTURE, CAPTURED, CLOSE, DAMAGE, FOCUS, GONE, KEY, MOTION, NEW, POINTER, PRESS, RELEASE, RESIZE, SCROLL, SHOWN, Change, Record, Sent
from tina import TEXT as TEXT_RECORD
from tina import space as program_space

comptime TITLE = 22
comptime BORDER = 2
comptime BOX = 14
comptime NARROW = 700  # A screen narrower, in CSS pixels, is a phone's: each window is the screen.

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
    var full: Bool  # It takes the screen beside the bar: from its asking, until toggled.
    var cursor: String  # The pointer's shape over its pixels.
    var title: String
    var image: Int  # Its pixels in the compositor.
    var surface: UInt64  # Its surface, which its image is; 0 for its frame file.
    var title_mask: Int  # Its title's glyphs over its bar, (width + 2 * BORDER) by TITLE.
    var relabel: Bool  # The files' side draws the glyphs again (text.c).
    var drawn: Bool  # It drew: told FRAME, to draw its next, once that is on the screen.
    var workspace: Int  # 0: every one (the bar).
    var placed: Bool  # Its title has been seen: it was put on its workspace.
    var popup: Bool  # A launcher's: centred over the others at its own size, unframed.


struct Desk(Movable):
    var windows: List[Window]  # Bottom to top.
    var focused: UInt64  # 0: none.
    var captured: UInt64  # The window the page holds the pointer for, its moves relative; 0: none.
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
    var workspace: Int  # The one shown, from 1.
    var places: List[Tuple[String, Int]]  # A title's start, the workspace its first window opens on.
    var popups: List[String]  # Titles' starts whose windows are popups.
    var bar: Int  # The bar's height, 0 without one.
    var bar_bottom: Bool  # The bar across the bottom, not the top.
    var open_full: Bool  # Each window opens full, as on a phone (the keys file's `windows full`).
    var panel: Int  # The keys panel's mask of its descriptions, -1 without one.
    var panel_keys: Int  # Its mask of its keys, drawn in the accent.
    var panel_width: Int
    var panel_height: Int
    var panel_side: String  # right, left, top or bottom.
    var aligned_id: UInt64  # The window align placed last, and the frame it asked of it.
    var aligned: Rect
    var panel_touch: Bool  # The panel for fingers: a band of tiles at the bottom (titles.mojo, touch_panel).
    var panel_shown: Rect  # Where it was shown: what goes when it does.
    var panel_tiles: List[Rect]  # Its tiles, raised.

    def __init__(out self, width: Int, height: Int, files: Bool = True, space: String = ""):
        self.windows = List[Window]()
        self.focused = 0
        self.captured = 0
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
        self.space = space if space else program_space()  # The program's own, by default.
        self.workspace = 1
        self.places = List[Tuple[String, Int]]()
        self.popups = List[String]()
        self.bar = 0
        self.bar_bottom = False
        self.open_full = False
        self.panel = -1
        self.panel_keys = -1
        self.panel_width = 0
        self.panel_height = 0
        self.panel_side = "left"
        self.aligned_id = 0
        self.aligned = Rect(0, 0, 0, 0)
        self.panel_touch = False
        self.panel_shown = Rect(0, 0, 0, 0)
        self.panel_tiles = List[Rect]()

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

    def bare(self, w: Window) -> Bool:
        """Without decorations: a full window, a popup, and the bar."""
        return w.full or w.popup or w.workspace == 0

    def narrow(self) -> Bool:
        """A phone's screen, NARROW CSS pixels at most (once the page has said its scale)."""
        return self.scale > 0 and self.width * 1000 < NARROW * Int(self.scale)

    def area(self) -> Rect:
        """The screen beside the bar."""
        return Rect(0, 0 if self.bar_bottom else self.bar, self.width, self.height - self.bar)

    def shown(self, w: Window) -> Bool:
        return w.workspace == 0 or w.workspace == self.workspace

    def frame(self, w: Window) -> Rect:
        """The window with its decorations: what changes when it moves, rises or is lit."""
        if self.bare(w):
            return Rect(w.x, w.y, w.width, w.height)
        return Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, w.height + TITLE + 2 * BORDER)

    def touch(mut self, index: Int):
        """The window's frame to draw again."""
        if index >= 0:
            self.damage.append(self.frame(self.windows[index]))

    def damaged(mut self, id: UInt64, top: Int, rows: Int) raises:
        """A window's rows changed: in its frame file, or written to its image."""
        var at = self.find(id)
        if at < 0:
            return
        ref w = self.windows[at]
        self.compositor.rows_changed(w.image, top, rows)
        w.drawn = True
        if self.shown(w):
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
        """The shown workspace's top window, for the focus when the focused one goes."""
        for i in reversed(range(len(self.windows))):
            if self.windows[i].workspace == self.workspace:
                return self.windows[i].id
        return 0

    def fit(mut self, index: Int):
        """A full window: beside the bar, asked to take the screen there."""
        var area = self.area()
        self.touch(index)
        self.windows[index].x = area.x
        self.windows[index].y = area.y
        self.touch(index)
        self.send(self.windows[index].id, Record.of_resize(area.width, area.height, self.scale))

    def frame_to(mut self, index: Int, frame: Rect):
        """A window placed and asked to take the size its frame leaves (its title bar's and border's)."""
        self.touch(index)
        self.windows[index].x = frame.x + BORDER
        self.windows[index].y = frame.y + TITLE + BORDER
        var width = max(frame.width - 2 * BORDER, 1)
        var height = max(frame.height - TITLE - 2 * BORDER, 1)
        self.touch(index)
        self.send(self.windows[index].id, Record.of_resize(width, height, self.scale))

    def fit_all(mut self):
        """The bar across the top or the bottom, every full window beside it."""
        for i in range(len(self.windows)):
            if self.windows[i].workspace == 0:
                self.windows[i].y = self.height - self.bar if self.bar_bottom else 0
                self.send(self.windows[i].id, Record.of_resize(self.width, self.bar, self.scale))
            elif self.windows[i].full:
                self.fit(i)
        self.everything()

    def settings(mut self, bar_bottom: Bool, panel_side: String):
        """The keys file's: the bar's place, the panel's side."""
        self.bar_bottom = bar_bottom
        self.panel_side = panel_side
        self.fit_all()

    def toggle_full(mut self):
        """The focused window full, or a window again, in the middle."""
        var at = self.find(self.focused)
        if at < 0 or self.windows[at].workspace == 0:
            return
        self.windows[at].full = not self.windows[at].full
        if not self.windows[at].full:
            self.frame_to(at, self.centre())
        self.fit_all()

    def centre(self) -> Rect:
        """Two thirds of the screen beside the bar, in its middle."""
        var area = self.area()
        return Rect(area.x + area.width // 6, area.y + area.height // 6, area.width * 2 // 3, area.height * 2 // 3)

    def align(mut self, where: String):
        """The focused window placed beside the bar: left, right, top or bottom takes that half of its
        frame where align placed it last (and it has not moved since), else of the screen, so each
        halves again (max, left, top: the top left quarter; top, left again: its top left one); center,
        the middle; max, all of it. Framed: a full window is a window again."""
        var at = self.find(self.focused)
        if at < 0 or self.windows[at].workspace == 0:
            return
        ref w = self.windows[at]
        var base = self.area()
        var placed = self.aligned  # The frame align asked of it: its size follows when the program answers.
        if not w.full and w.id == self.aligned_id and w.x == placed.x + BORDER and w.y == placed.y + TITLE + BORDER:
            base = placed
        w.full = False
        var half_width = base.width // 2
        var half_height = base.height // 2
        var frame = base
        if where == "left":
            frame = Rect(base.x, base.y, half_width, base.height)
        elif where == "right":
            frame = Rect(base.x + half_width, base.y, base.width - half_width, base.height)
        elif where == "top":
            frame = Rect(base.x, base.y, base.width, half_height)
        elif where == "bottom":
            frame = Rect(base.x, base.y + half_height, base.width, base.height - half_height)
        elif where == "center":
            frame = self.centre()
        elif where == "max":
            frame = self.area()
        self.frame_to(at, frame)
        self.aligned_id = self.windows[at].id
        self.aligned = frame
        self.fit_all()

    def workspaces(self) -> List[Int]:
        """The workspaces with windows, and the shown one, in order."""
        var found: List[Int] = [self.workspace]
        for w in self.windows:
            if w.workspace > 0 and w.workspace not in found:
                var at = len(found)
                while at > 0 and found[at - 1] > w.workspace:
                    at -= 1
                found.insert(at, w.workspace)
        return found^

    def everything(mut self):
        self.damage.append(Rect(0, 0, self.width, self.height))

    def switch(mut self, workspace: Int):
        """The workspace shown: the windows of the one left told they are hidden, its own shown."""
        if workspace == self.workspace or workspace < 1:
            return
        var told = List[Sent]()
        for w in self.windows:
            if w.workspace == self.workspace:
                told.append(Sent(w.id, Record.of(SHOWN, 0)))
            elif w.workspace == workspace:
                told.append(Sent(w.id, Record.of(SHOWN, 1)))
        self.outbox.extend(told^)
        self.workspace = workspace
        self.everything()
        self.focus(self.top())

    def step(self, by: Int) -> Int:
        """The nearest workspace with windows after the shown one (`by` 1) or before it (-1), round
        from the last to the first; the shown one where no other has any."""
        var ahead = self.workspace  # The nearest on the way.
        var wrapped = self.workspace  # The farthest back, where none is on the way.
        for w in self.windows:
            var at = w.workspace
            if at < 1 or at == self.workspace:
                continue
            if (at - self.workspace) * by > 0 and (ahead == self.workspace or (at - ahead) * by < 0):
                ahead = at
            if wrapped == self.workspace or (at - wrapped) * by < 0:
                wrapped = at
        return ahead if ahead != self.workspace else wrapped

    def empty(self) -> Int:
        """The first workspace without a window."""
        var workspace = 1
        while True:
            var taken = False
            for w in self.windows:
                taken = taken or w.workspace == workspace
            if not taken:
                return workspace
            workspace += 1

    def move(mut self, workspace: Int):
        """The focused window to the workspace, the one shown staying."""
        var at = self.find(self.focused)
        if at < 0 or workspace < 1 or workspace == self.workspace:
            return
        self.windows[at].workspace = workspace
        self.send(self.focused, Record.of(SHOWN, 0))
        self.fit_all()
        self.focus(self.top())

    def cycle(mut self):
        """The shown workspace's bottom window raised and focused: each in turn."""
        for i in range(len(self.windows)):
            if self.windows[i].workspace == self.workspace:
                var id = self.windows[i].id
                _ = self.raise_window(i)
                self.focus(id)
                return

    def close_focused(mut self):
        if self.focused != 0:
            self.send(self.focused, Record.of(CLOSE))

    def becomes_bar(mut self, index: Int):
        """The window titled bar: on every workspace, across the top or the bottom at its height."""
        self.touch(index)
        self.windows[index].workspace = 0
        self.windows[index].full = False
        self.windows[index].x = 0
        self.bar = self.windows[index].height
        if self.focused == self.windows[index].id:
            self.focused = 0
            self.focus(self.top())
        self.fit_all()

    def becomes_popup(mut self, index: Int):
        """A popup: centred over the screen beside the bar at its own size, a third down, unframed, on
        top and focused."""
        self.touch(index)
        ref w = self.windows[index]
        w.popup = True
        w.full = False
        var area = self.area()
        w.x = area.x + max(0, (area.width - w.width) // 2)
        w.y = area.y + max(0, (area.height - w.height) // 3)
        var id = w.id
        _ = self.raise_window(index)
        self.focus(id)

    def placed(mut self, index: Int):
        """A window's first title: the bar, or a workspace its title is placed on."""
        self.windows[index].placed = True
        var title = self.windows[index].title
        if title == "bar":
            self.becomes_bar(index)
            return
        for popup in self.popups:
            if title.startswith(popup):
                self.becomes_popup(index)
                return
        # A place is its title's first window's: the next opens where the user is.
        var workspace = 0
        for i in range(len(self.places)):
            if title.startswith(self.places[i][0]):
                workspace = self.places.pop(i)[1]
                break
        if workspace == 0 or workspace == self.windows[index].workspace:
            return
        var id = self.windows[index].id
        self.windows[index].workspace = workspace
        self.send(id, Record.of(SHOWN, UInt32(Int(workspace == self.workspace))))
        self.fit_all()
        self.focus(self.top())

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
        self.windows.append(Window(id, x, y, change.width, change.height, change.fill, change.fill, change.cursor, change.title, image, change.surface, mask, True, False, self.workspace, False, False))
        if change.fill:
            self.fit_all()
        self.touch(len(self.windows) - 1)
        self.focus(id)
        if change.title:
            self.placed(len(self.windows) - 1)
        var at = self.find(id)
        if at >= 0 and (self.narrow() or self.open_full) and not self.bare(self.windows[at]):
            self.windows[at].full = True
            self.fit_all()

    def close(mut self, index: Int):
        self.touch(index)
        var w = self.windows.pop(index)
        self.compositor.release_image(w.image)
        self.compositor.release_mask(w.title_mask)
        if w.workspace == 0:
            self.bar = 0
            self.fit_all()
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
            w.full = True
        var bar_height = w.height if w.workspace == 0 and resized else self.bar
        var placed = w.placed
        if asked:
            self.fit(at)
        if bar_height != self.bar:
            self.bar = bar_height
            self.everything()
            self.fit_all()
        self.touch(at)
        if not placed and change.title:
            self.placed(at)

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
        """The shown window whose frame holds the point, its decorations included, topmost (the bar) first."""
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.workspace == 0 and Self.inside(x, y, w.x, w.y, w.width, w.height):
                return i
        for i in reversed(range(len(self.windows))):
            ref w = self.windows[i]
            if not self.shown(w):
                continue
            var frame = self.frame(w)
            if Self.inside(x, y, frame.x, frame.y, frame.width, frame.height):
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
        if self.windows[at].workspace == 0:  # The bar: its own, never focused.
            self.grabbed = self.windows[at].id
            self.forward(at, record^)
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
        """The pointer's shape at the point: its window's over its pixels, else the default; hidden
        while it is held for a window."""
        var at = self.window_at(x, y)
        self.cursor = self.windows[at].cursor if at >= 0 and y >= self.windows[at].y else "default"
        if self.cursor == CAPTURED or self.captured != 0:
            self.cursor = "hidden"

    def capture_wanted(self) -> UInt64:
        """The window the pointer would be held for: the focused one, shown, its cursor `captured`
        (tina's CAPTURED: it asks for the pointer, as a game aims); 0: none."""
        var at = self.find(self.focused)
        if at >= 0 and self.windows[at].cursor == CAPTURED and self.shown(self.windows[at]):
            return self.focused
        return 0

    def route(mut self, var record: Record) raises:
        """An input@0 record: keys to the focused window, the pointer to the window under it, or all of
        the pointer to the window it is held for (its moves, its buttons, the hold's end)."""
        if self.captured != 0 and (record.type == MOTION or record.type == CAPTURE):
            self.send(self.captured, record^)
            return
        if self.captured != 0 and record.type == POINTER:
            var at = self.find(self.captured)
            if at >= 0:
                self.forward(at, record^)
            return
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
            var was_narrow = self.narrow()
            self.width = Int(record.x)
            self.height = Int(record.y)
            self.scale = record.scale()
            # A screen that becomes a phone's (its scale known after windows opened, or turned
            # narrow) makes each window the screen, as one opening on it is.
            if self.narrow() and not was_narrow:
                for i in range(len(self.windows)):
                    if not self.bare(self.windows[i]):
                        self.windows[i].full = True
            self.everything()
            self.compositor.resize(self.width, self.height)
            self.fit_all()

    def draws(self) -> List[Draw]:
        """The screen bottom to top: the desktop, each window framed."""
        var draws: List[Draw] = [Draw.fill(Rect(0, 0, self.width, self.height), DESKTOP)]
        for w in self.windows:
            if w.workspace != self.workspace:  # The bar goes over them all, last.
                continue
            if not self.bare(w):
                var lit = w.id == self.focused
                draws.append(Draw.fill(self.frame(w), ACCENT if lit else SHADE))
                draws.append(Draw.mask(Rect(w.x - BORDER, Self.title_top(w), w.width + 2 * BORDER, TITLE), w.title_mask, DARK if lit else TEXT))
                draws.append(Draw.fill(Rect(Self.close_left(w), Self.box_top(w), BOX, BOX), DARK if lit else QUIET))
            draws.append(Draw.image(Rect(w.x, w.y, w.width, w.height), w.image))
        for w in self.windows:
            if w.workspace == 0:
                draws.append(Draw.image(Rect(w.x, w.y, w.width, w.height), w.image))
        if self.panel >= 0:
            var area = self.panel_area()
            draws.append(Draw.fill(area, DARK))
            draws.append(Draw.fill(self.panel_edge(), ACCENT))
            for tile in self.panel_tiles:
                draws.append(Draw.fill(tile, SHADE))
            draws.append(Draw.mask(area, self.panel, TEXT))
            draws.append(Draw.mask(area, self.panel_keys, ACCENT))
        return draws^

    def panel_area(self) -> Rect:
        """The keys panel on its side of the screen beside the bar: a column (right, left) from the
        top, or a band (top, bottom) its width."""
        var area = self.area()
        if self.panel_touch or self.panel_side == "bottom":
            return Rect(area.x, area.y + area.height - self.panel_height, area.width, self.panel_height)
        if self.panel_side == "left":
            return Rect(area.x, area.y, self.panel_width, self.panel_height)
        if self.panel_side == "top":
            return Rect(area.x, area.y, area.width, self.panel_height)
        return Rect(area.x + area.width - self.panel_width, area.y, self.panel_width, self.panel_height)

    def panel_edge(self) -> Rect:
        """Its edge toward the screen, in the accent."""
        var area = self.panel_area()
        if self.panel_touch or self.panel_side == "bottom":
            return Rect(area.x, area.y, area.width, 1)
        if self.panel_side == "left":
            return Rect(area.x + area.width - 1, area.y, 1, area.height)
        if self.panel_side == "top":
            return Rect(area.x, area.y + area.height - 1, area.width, 1)
        return Rect(area.x, area.y, 1, area.height)

    def show_panel(mut self, width: Int, height: Int) raises:
        """A panel of that size (a band's the screen's width), its two masks to write: its keys' glyphs
        and its descriptions' (titles.mojo, panel); none for a size of 0."""
        self.hide_panel()
        if width == 0 or height == 0:
            return
        self.panel_width = width
        self.panel_height = height
        var area = self.panel_area()
        self.panel = self.compositor.mask(area.width, area.height)
        self.panel_keys = self.compositor.mask(area.width, area.height)
        self.panel_shown = area
        self.damage.append(area)

    def hide_panel(mut self):
        if self.panel >= 0:
            self.damage.append(self.panel_shown)
            self.compositor.release_mask(self.panel)
            self.compositor.release_mask(self.panel_keys)
            self.panel = -1
            self.panel_keys = -1

    def draw(mut self) raises -> List[Rect]:
        """What changed, drawn: the damage, given back for the display to show."""
        var damage = self.damage^
        self.damage = List[Rect]()
        self.compositor.draw(self.draws(), damage)
        # A hidden window's frame is not on the screen: it is told FRAME once its workspace is shown
        # (the switch draws everything), and draws nothing meanwhile, as a browser's background tab.
        for i in range(len(self.windows)):
            if self.windows[i].drawn and self.shown(self.windows[i]):
                self.windows[i].drawn = False
                self.framed.append(self.windows[i].id)
        return damage^
