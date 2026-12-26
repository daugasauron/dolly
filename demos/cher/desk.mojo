"""The desk of cher, a desktop's window manager over /dev/win, without its files: the windows bottom
to top, which has the focus, what the pointer holds, and what has changed on the screen.

It takes /dev/win/wm's changes (`manage`, `damaged`) and input@0's records (`route`), and leaves the
records it sends to windows in `outbox` and the pointer's shape in `cursor`. It draws through
aretha's compositor, which holds the windows' pixels and titles: a list of draws and the damage,
only what changed. A window is full (the screen beside the bar, without decorations, the top one
shown) from its asking to fill (`fill 1`), or from its opening on a phone's narrow screen, until
toggled (`toggle_full`); with `windows framed` one that asks to fill opens as a window on a wide
screen. With `windows tiled` the windows of a wide screen share it (tiles.mojo): one that opens takes
half of the one used last, a tile alone has no frame, a tile dragged by its title takes a side of the
one it is let go on or changes places with it, and `float` takes one out, over the others; one that keeps another size than its tile is scaled into it. The others are windows, framed, a title bar each with its controls at the right (minimize,
window, fullscreen, close), placed by `align` or dragged, maximized (the screen beside the bar,
framed: a second press on the title bar too) or minimized (hidden until shown again, `show_window`);
one dragged with the pointer at the screen's left or right edge takes that half, at the top all of it,
the frame it will have outlined until then; a maximized one dragged is a window again. A pointer just
outside a window takes its edge or corner, which then follows it, and an edge between windows side by
side moves them all. A desktop window (`desktop TITLE`)
is full and under every other window of its workspace. Each window is on a workspace, and only the
shown workspace's windows are drawn (a switch draws the others' last frames at once, nothing
redrawn); the window titled `bar` is on every one, across the top or the bottom. On a narrow screen
a sideways drag on the bar, or where no window is, is a swipe between workspaces: the shown one and
its neighbour follow the pointer, and the lift settles on one of them. A window's own pixels are its
program's: a value pulled sideways there moves no workspace. Sizes are CSS pixels times the screen's scale. It only manages
windows.
"""

from std.math import ceildiv

from aretha import Compositor, Draw, Rect
from tina import CAPTURE, CAPTURED, CLOSE, DAMAGE, FOCUS, GONE, KEY, MOTION, NEW, POINTER, PRESS, RELEASE, RESIZE, SCROLL, SHOWN, Change, Record, Sent
from tina import TEXT as TEXT_RECORD
from tina import space as program_space
from tiles import WHOLE, Tile, Tiles, neighbour, sides

# Decorations, in CSS pixels: a title bar, a border, and the controls at the bar's right end, each a
# cell CONTROL wide with a glyph GLYPH square in its middle.
comptime TITLE = 24
comptime BORDER = 1
comptime CONTROL = 28
comptime GLYPH = 10
comptime CONTROLS = 4  # Minimize, window (maximize or restore), fullscreen, close.
comptime GLYPHS = 5  # The glyphs' mask: minimize, window, restore, fullscreen, close.
comptime SNAP = 6  # From the screen's edge, a dragged window's pointer places it there.
comptime EDGE = 6  # The band around a window whose press takes its edge,
comptime CORNER = 18  # and how far from a corner that takes both its edges.
comptime LEAST_WIDTH = 160  # The least pixels a window's edges leave it.
comptime LEAST_HEIGHT = 80
comptime KEEPS_MS = 1200  # A window of another size than its tile this long after it was asked keeps it,
comptime ROUNDED = 32  # but for so many CSS pixels less.
comptime LEAST_TILE = (240, 120)  # What a neighbour is left, in CSS pixels, where one such needs room.
comptime ANSWER_MS = 200  # What a window has to answer a size before it is asked the next.
comptime DOUBLE_MS = 400  # Two presses on a title bar within it are one double press.
comptime REACH = 60  # Of a dragged window's title bar, what stays on the screen.
comptime NARROW = 700  # A screen narrower, in CSS pixels, is a phone's: each window is the screen.
# A swipe: a held pointer moved SLOP CSS pixels has a direction, sideways a swipe's; at the lift its
# speed over its last SAMPLE_MS of moves (none if it had not moved for STILL_MS), past FLING CSS
# pixels a second toward a neighbour, goes there, else the nearer one is shown; the settle takes
# SETTLE_MS at most, SETTLE_MIN_MS at least.
comptime SLOP = 8
comptime OPENS_MS = 60_000  # How long a program that was installed may take to open its window.
comptime LONG_MS = 500  # A finger that has rested so long on the bar is the leader.
comptime SAMPLE_MS = 100
comptime STILL_MS = 40
comptime FLING = 400
comptime SETTLE_MS = 250
comptime SETTLE_MIN_MS = 120

# The terminal's colours as RGBA words, red in the low byte.
comptime DESKTOP: UInt32 = 0xFF1C1C1C  # Behind framed windows; tiles leave none of it, and an empty workspace is DARK as they are.
comptime DARK: UInt32 = 0xFF262626
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime QUIET: UInt32 = 0xFF6C7377
comptime SHADE: UInt32 = 0xFF3A3A3A
comptime TEXT: UInt32 = 0xFFD7E3E8


@fieldwise_init
struct Asked(Copyable, Movable):
    """The size a tile asked its window to take."""

    var id: UInt64
    var width: Int
    var height: Int
    var at: Int  # ms.
    var drew: Bool  # It has shown a frame since.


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
    var opened_as: String  # Its first title, the bar's name for its workspace.
    var image: Int  # Its pixels in the compositor.
    var surface: UInt64  # Its surface, which its image is; 0 for its frame file.
    var title_mask: Int  # Its title's glyphs over its bar, (width + 2 * border) by the bar's height.
    var relabel: Bool  # The files' side draws the glyphs again (text.c).
    var drawn: Bool  # It drew: told FRAME, to draw its next, once that is on the screen.
    var workspace: Int  # 0: every one (the bar).
    var placed: Bool  # Its title has been seen: it was put on its workspace.
    var popup: Bool  # A launcher's: centred over the others at its own size, unframed.
    var minimized: Bool  # Hidden until shown again.
    var maximized: Bool  # Framed over the screen beside the bar.
    var restore: Rect  # Its frame before it was maximized or made full; empty: none.
    var desktop: Bool  # Full, under every other window of its workspace, never raised.
    var silent: Bool  # Open, and nothing said yet, its title neither: it has no keyboard, as it may be the bar.
    var zoomed: Bool  # A tile over the others for a while.
    var scale: UInt32  # The screen's as it was last told, in thousandths.
    var own: Tuple[Int, Int]  # Its picture's size: width and height, but where it is `scaled`,
    var scaled: Bool  # shown as large as its tile holds it, since it keeps another size.


def _block(mut coverage: List[UInt8], stride: Int, x: Int, y: Int, width: Int, height: Int):
    for row in range(y, y + height):
        for column in range(x, x + width):
            coverage[row * stride + column] = 255


def _outline(mut coverage: List[UInt8], stride: Int, x: Int, y: Int, side: Int, line: Int):
    """A square's edges, `line` thick."""
    _block(coverage, stride, x, y, side, line)
    _block(coverage, stride, x, y + side - line, side, line)
    _block(coverage, stride, x, y, line, side)
    _block(coverage, stride, x + side - line, y, line, side)


def control_glyphs(control: Int, title: Int, size: Int, line: Int) -> List[UInt8]:
    """The controls' glyphs as coverage, side by side, each in a cell `control` wide and `title`
    tall, `size` square in its middle, its lines `line` thick: minimize (a line), window (a square),
    restore (two), fullscreen (four corners) and close (an X)."""
    var stride = GLYPHS * control
    var coverage = List[UInt8](length=stride * title, fill=0)
    var left = (control - size) // 2
    var top = (title - size) // 2
    _block(coverage, stride, left, top + (size - line) // 2, size, line)
    _outline(coverage, stride, control + left, top, size, line)
    # Restore: a square in front, and the edges of one behind it, up and to the right, that show.
    var x = 2 * control + left
    var offset = size // 3
    var front = size - offset
    _outline(coverage, stride, x, top + offset, front, line)
    _block(coverage, stride, x + offset, top, front, line)
    _block(coverage, stride, x + size - line, top, line, front)
    _block(coverage, stride, x + offset, top, line, offset)
    _block(coverage, stride, x + front, top + front - line, offset, line)
    # Fullscreen: four corners, an arm along each edge from each.
    x = 3 * control + left
    var arm = size // 3
    for corner in range(4):
        var right = corner % 2
        var bottom = corner // 2
        _block(coverage, stride, x + (size - arm) * right, top + (size - line) * bottom, arm, line)
        _block(coverage, stride, x + (size - line) * right, top + (size - arm) * bottom, line, arm)
    # Close: two diagonals, their edges' pixels covered as far as the line reaches them.
    x = 4 * control + left
    var half = Float64(line) / 2.0
    for row in range(size):
        for column in range(size):
            var cx = Float64(column) + 0.5
            var cy = Float64(row) + 0.5
            var away = min(abs(cx - cy), abs(cx + cy - Float64(size))) * 0.7071067811865476
            var covered = min(max(half + 0.5 - away, 0.0), 1.0)
            coverage[(top + row) * stride + x + column] = UInt8(Int(covered * 255.0))
    return coverage^


struct Stretch(Copyable, Movable):
    """A window's edges held by the pointer: those it holds follow it, the others stay. The window is
    asked a size at a time, the newest once it has answered, and is placed by the size it answers."""

    var id: UInt64  # The window, until it is placed otherwise; 0: none.
    var held: Bool  # The pointer still has it.
    var across: Int  # The edge held: -1 the left, 1 the right, 0 neither;
    var down: Int  # -1 the top, 1 the bottom.
    var x: Int  # The press's point,
    var y: Int
    var frame: Rect  # and the window's pixels then.
    var width: Int  # The size it is to have,
    var height: Int
    var asked_width: Int  # the one asked last,
    var asked_height: Int
    var asked_at: Int  # and when, until it answers (0: nothing owed).

    def __init__(out self):
        self.id = 0
        self.held = False
        self.across = 0
        self.down = 0
        self.x = 0
        self.y = 0
        self.frame = Rect(0, 0, 0, 0)
        self.width = 0
        self.height = 0
        self.asked_width = 0
        self.asked_height = 0
        self.asked_at = 0


struct Swipe(Movable):
    """A narrow screen's swipe between workspaces: the press held until its first move says which way
    it goes, the slide that follows the pointer sideways, and the settle after the lift."""

    var holding: Bool  # A press held back: sideways it is the swipe's, else the bar's after all.
    var held: Record
    var sliding: Bool
    var x: Int  # The press's point.
    var y: Int
    var samples: List[Tuple[Int, Int]]  # The moves' times (ms) and x, the last SAMPLE_MS of them.
    var settling: Bool
    var start: Int  # When the settle began (ms) and how long it takes,
    var length: Int
    var start_slide: Int  # from where to where it slides,
    var end_slide: Int
    var workspace: Int  # and the workspace shown at its end (0: the same).

    def __init__(out self):
        self.holding = False
        self.held = Record.of(0)
        self.sliding = False
        self.x = 0
        self.y = 0
        self.samples = List[Tuple[Int, Int]]()
        self.settling = False
        self.start = 0
        self.length = 0
        self.start_slide = 0
        self.end_slide = 0
        self.workspace = 0

    def sample(mut self, now: Int, x: Int):
        self.samples.append((now, x))
        while len(self.samples) > 1 and now - self.samples[0][0] > SAMPLE_MS:
            _ = self.samples.pop(0)

    def speed(self, now: Int) -> Int:
        """The pointer's speed sideways over its last moves, in pixels a second; none where it has not
        moved for STILL_MS by now."""
        var count = len(self.samples)
        if count < 2 or now - self.samples[count - 1][0] > STILL_MS:
            return 0
        var ms = self.samples[count - 1][0] - self.samples[0][0]
        if ms <= 0:
            return 0
        return (self.samples[count - 1][1] - self.samples[0][1]) * 1000 // ms


@fieldwise_init
struct Waiting(Copyable, Movable):
    """A program that a workspace waits with: started when that is shown the first time."""

    var workspace: Int
    var name: String  # Its window's title begins so.
    var command: String
    var begun: Bool
    var failed: Bool


struct Desk(Movable):
    var windows: List[Window]  # Bottom to top.
    var focused: UInt64  # 0: none.
    var captured: UInt64  # The window the page holds the pointer for, its moves relative; 0: none.
    var grabbed: UInt64
    var dragged: UInt64
    var drag_x: Int
    var drag_y: Int
    var drag_from: Rect  # The dragged window's frame before,
    var snap: Rect  # and the frame it takes when let go here; empty: none.
    var eaten: Bool  # The pointer's press was on a control: its moves and its release are cher's too.
    var width: Int
    var height: Int
    var scale: UInt32  # The screen's, in thousandths: 0 until the page says.
    var title: Int  # The decorations in the screen's pixels: a title bar's height, a border's width,
    var border: Int
    var control: Int  # a control's width,
    var glyphs: Int  # and the controls' glyphs (control_glyphs) as a mask; -1 until a frame draws them.
    var cursor: String  # The pointer's shape: its window's, over a window's pixels.
    var outbox: List[Sent]
    var early: List[Record]  # Keys typed before any window had them: the first one's.
    var begun: Bool  # A window has had the keys.
    var pointed: Int  # The last pointer: 1 a finger, 0 the mouse, -1 none yet.
    var framed: List[UInt64]  # Windows drawn into the screen's last frame: told FRAME once it is shown.
    var blank: List[UInt64]  # Windows whose frame file is `empty` yet: DARK, not the file's black.
    var compositor: Compositor
    var surfaced: Dict[Int, UInt64]  # The handles of the windows' surfaces that changed, the last of each, by its
    # image: the program imports them (compositor.surface, Dolly's alone).
    var damage: List[Rect]  # What changed since the last frame.
    var files: Bool  # A window's pixels are its frame file's (else written to the compositor).
    var space: String  # The window space it manages, whose directories hold the windows' files.
    var workspace: Int  # The one shown, from 1.
    var places: List[Tuple[String, Int]]  # A title's start, the workspace its first window opens on.
    var waits: List[Waiting]  # What is started when its workspace is first shown.
    var starts: List[String]  # Commands to run now, taken by cher.
    var typed: Int  # The keys that went down for a window,
    var installs: List[Tuple[String, Int]]  # and how many had when each program that is being installed was asked for.
    var beside_until: Int  # The next window that opens before then leaves the keys where they are,
    var aside: List[UInt64]  # as these did, until they are focused.
    var known: List[String]  # The names of all that ever waited.
    var key: String  # The leader, as it is said to a person.
    var ground: Int  # The line on an empty workspace, a mask, or -1,
    var ground_place: Rect  # where it is,
    var ground_share: Int  # How much of what comes is there, in thousandths, a line under it; -1 none.
    var ground_said: String  # and what it says, on which screen.
    var server: UInt64  # The window of an X server whose program has not drawn yet; 0 none.
    var opening: String  # That program (the bar's `NAME opening 3 s`, which ends as the program has a window of its own there).
    var popups: List[String]  # Titles' starts whose windows are popups.
    var desktops: List[String]  # Titles' starts whose windows are desktops.
    var bar: Int  # The bar's height, 0 without one.
    var bar_bottom: Bool  # The bar across the bottom, not the top.
    var open_full: Bool  # Each window opens full, as on a phone (the keys file's `windows full`).
    var open_framed: Bool  # One that asks to fill opens framed on a wide screen (`windows framed`).
    var open_tiled: Bool  # The windows of a wide screen share it (`windows tiled`),
    var tiles: Tiles  # and how.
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
    var now: Int  # The caller's clock in milliseconds, for a swipe: set before `route` and `animate`.
    var given: List[UInt64]  # Windows that keep their size and were given room for it once.
    var asked: List[Asked]  # Of the tiles' windows, those that may not have answered yet.
    var stretches: List[Stretch]  # The edge the pointer took, then those that move with it.
    var title_press: Tuple[UInt64, Int, Int, Int]  # The window whose title bar was pressed last, when and where.
    var swipe: Swipe
    var slide: Int  # How far the shown workspace is moved sideways by a swipe, its neighbour beside it.

    def __init__(out self, width: Int, height: Int, files: Bool = True, space: String = ""):
        self.windows = List[Window]()
        self.focused = 0
        self.captured = 0
        self.grabbed = 0
        self.dragged = 0
        self.drag_x = 0
        self.drag_y = 0
        self.drag_from = Rect(0, 0, 0, 0)
        self.snap = Rect(0, 0, 0, 0)
        self.eaten = False
        self.width = width
        self.height = height
        self.scale = 0
        self.title = TITLE
        self.border = BORDER
        self.control = CONTROL
        self.glyphs = -1
        self.cursor = "default"
        self.outbox = List[Sent]()
        self.early = List[Record]()
        self.typed = 0
        self.installs = List[Tuple[String, Int]]()
        self.beside_until = 0
        self.aside = List[UInt64]()
        self.begun = False
        self.pointed = -1
        self.framed = List[UInt64]()
        self.blank = List[UInt64]()
        self.compositor = Compositor(width, height)
        self.surfaced = Dict[Int, UInt64]()
        self.damage = [Rect(0, 0, width, height)]
        self.files = files
        self.space = space if space else program_space()  # The program's own, by default.
        self.workspace = 1
        self.places = List[Tuple[String, Int]]()
        self.waits = List[Waiting]()
        self.starts = List[String]()
        self.known = List[String]()
        self.key = String()
        self.ground = -1
        self.ground_place = Rect(0, 0, 0, 0)
        self.ground_share = -1
        self.ground_said = String()
        self.server = 0
        self.opening = String()
        self.popups = List[String]()
        self.desktops = List[String]()
        self.bar = 0
        self.bar_bottom = False
        self.open_full = False
        self.open_framed = False
        self.open_tiled = False
        self.tiles = Tiles()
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
        self.now = 0
        self.given = List[UInt64]()
        self.asked = List[Asked]()
        self.stretches = List[Stretch]()
        self.title_press = (UInt64(0), 0, 0, 0)
        self.swipe = Swipe()
        self.slide = 0

    def dirty(self) -> Bool:
        return len(self.damage) != 0

    def css(self, pixels: Int) -> Int:
        """CSS pixels as the screen's: a phone's are two or three of them (the page's scale)."""
        return pixels * (Int(self.scale) if self.scale > 0 else 1000) // 1000

    def find(self, id: UInt64) -> Int:
        """The window's place bottom to top, or -1."""
        for i in range(len(self.windows)):
            if self.windows[i].id == id:
                return i
        return -1

    def send(mut self, id: UInt64, var record: Record):
        if record.type == RESIZE and record.scale() != 0:
            var at = self.find(id)
            if at >= 0:
                self.windows[at].scale = record.scale()
        self.outbox.append(Sent(id, record^))

    def tell_scale(mut self, index: Int):
        """The screen's scale to a window that was not told it: a RESIZE to the size it has."""
        ref w = self.windows[index]
        if self.scale != 0 and w.scale != self.scale:
            self.send(w.id, Record.of_resize(w.width, w.height, self.scale))

    def bare(self, w: Window) -> Bool:
        """Without decorations: a full window, a popup, and the bar."""
        return w.full or w.popup or w.workspace == 0

    def narrow(self) -> Bool:
        """A phone's screen, NARROW CSS pixels at most (once the page has said its scale)."""
        return self.scale > 0 and self.width * 1000 < NARROW * Int(self.scale)

    def handheld(self) -> Bool:
        """A phone's screen, upright or on its side."""
        return self.scale > 0 and min(self.width, self.height) * 1000 < NARROW * Int(self.scale)

    def fingers(self) -> Bool:
        """Whether it is used by finger: the last pointer was one, or none has come yet and the screen is a phone's."""
        return self.pointed == 1 or (self.pointed < 0 and self.handheld())

    def frames(self) -> Bool:
        """Whether a window that asks to fill opens framed: `windows framed`, on a wide screen."""
        return self.open_framed and not self.narrow()

    def area(self) -> Rect:
        """The screen beside the bar."""
        return Rect(0, 0 if self.bar_bottom else self.bar, self.width, self.height - self.bar)

    def shown(self, w: Window) -> Bool:
        return w.workspace == 0 or (w.workspace == self.workspace and not w.minimized)

    def frame(self, w: Window) -> Rect:
        """The window with its decorations: what changes when it moves, rises or is lit."""
        if self.bare(w):
            return Rect(w.x, w.y, w.width, w.height)
        return Rect(w.x - self.border, self.title_top(w), w.width + 2 * self.border, w.height + self.title + 2 * self.border)

    @staticmethod
    def picture(w: Window) -> Rect:
        """Where the window's pixels are on the screen: all of it, or its picture in the middle, its proportions kept."""
        if not w.scaled:
            return Rect(w.x, w.y, w.width, w.height)
        var width = w.width
        var height = max(w.own[1] * w.width // max(w.own[0], 1), 1)
        if height > w.height:
            height = w.height
            width = max(w.own[0] * w.height // max(w.own[1], 1), 1)
        return Rect(w.x + (w.width - width) // 2, w.y + (w.height - height) // 2, width, height)

    def show_as(mut self, index: Int, width: Int, height: Int) raises:
        """The size that the window has on the screen."""
        ref w = self.windows[index]
        if w.width == width and w.height == height:
            return
        w.width = width
        w.height = height
        w.relabel = True
        self.compositor.release_mask(w.title_mask)
        w.title_mask = self.compositor.mask(width + 2 * self.border, self.title)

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
        for n in reversed(range(len(self.blank))):
            if self.blank[n] == id and (w.surface != 0 or not self.empty(id)):
                _ = self.blank.pop(n)
                self.damage.append(Rect(w.x, w.y, w.width, w.height))
        if self.shown(w):
            var at = Self.picture(w)
            var first = top * at.height // max(w.own[1], 1)
            var past = ceildiv((top + rows) * at.height, max(w.own[1], 1))
            self.damage.append(Rect(at.x, at.y + first, at.width, past - first))
        for i in range(len(self.asked)):
            if self.asked[i].id == id and not self.asked[i].drew:
                self.asked[i].drew = True
                self.asked[i].at = self.now

    def empty(self, id: UInt64) -> Bool:
        """Whether the window's frame file is black all over: a new size damages all of it before its program has drawn, and an X
        server shows a black screen until its program has."""
        if not self.files:
            return False
        try:
            with open(String(self.space, "/", id, "/frame"), "r") as file:
                while True:
                    var bytes = file.read_bytes(1 << 16)
                    if len(bytes) == 0:
                        return True
                    for at in range(0, len(bytes) - 3, 4):  # Its colours alone: an X server's black is opaque.
                        if bytes[at] | bytes[at + 1] | bytes[at + 2] != 0:
                            return False
        except:
            return False

    def sized(mut self) raises:
        """The decorations at the screen's scale: the title masks made again where it changed."""
        var title = self.css(TITLE)
        if title == self.title:
            return
        self.title = title
        self.border = max(1, self.css(BORDER))
        self.control = self.css(CONTROL)
        if self.glyphs >= 0:
            self.compositor.release_mask(self.glyphs)
            self.glyphs = -1
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            self.compositor.release_mask(w.title_mask)
            w.title_mask = self.compositor.mask(w.width + 2 * self.border, self.title)
            w.relabel = True
        self.everything()

    def raise_window(mut self, index: Int) -> Int:
        """The window to the top; its new place. A desktop stays at the bottom."""
        if self.windows[index].desktop:
            self.touch(index)
            return index
        var w = self.windows.pop(index)
        # A tile stays under the windows over the tiles.
        var place = len(self.windows)
        if self.tiled(w.id) and not w.zoomed and not w.maximized:
            for i in reversed(range(len(self.windows))):
                ref other = self.windows[i]
                if other.workspace == w.workspace and not other.desktop and not self.tiles.holds(other.id):
                    place = i
        self.windows.insert(place, w^)
        self.touch(place)
        return place

    def focus(mut self, id: UInt64):
        if id == self.focused:
            return
        if self.focused != 0:
            self.send(self.focused, Record.of(FOCUS, 0))
            self.touch(self.find(self.focused))
        self.focused = id
        for i in reversed(range(len(self.aside))):
            if self.aside[i] == id:
                _ = self.aside.pop(i)
        if id != 0:
            self.send(id, Record.of(FOCUS, 1))
            self.touch(self.find(id))

    def top(self) -> UInt64:
        """The shown workspace's top window, for the focus when the focused one goes."""
        for i in reversed(range(len(self.windows))):
            if self.windows[i].workspace == self.workspace and not self.windows[i].minimized:
                return self.windows[i].id
        return 0

    def drag_to(mut self, index: Int, x: Int, y: Int):
        """A dragged window's place: its title bar stays where the pointer can take it again, below the
        bar and REACH of it on the screen, the controls beside that."""
        var area = self.area()
        ref w = self.windows[index]
        var reach = self.css(REACH)
        var most = area.x + area.width - reach
        var least = area.x + min(reach + CONTROLS * self.control, w.width) - w.width
        w.x = max(least, min(most, x))
        w.y = max(area.y + self.title + self.border, min(area.y + area.height, y))

    def snap_at(self, x: Int, y: Int) -> Rect:
        """The frame a window let go with the pointer there takes: a half of the screen beside the bar at
        its left or right edge, all of it at the top; else empty."""
        var area = self.area()
        var near = self.css(SNAP)
        if y < area.y + near:
            return area
        if x < area.x + near:
            return Rect(area.x, area.y, area.width // 2, area.height)
        if x >= area.x + area.width - near:
            return Rect(area.x + area.width // 2, area.y, area.width - area.width // 2, area.height)
        return Rect(0, 0, 0, 0)

    def outline(self) -> List[Rect]:
        """The edges of the frame a dragged window will take."""
        var line = self.css(3)
        var s = self.snap
        if s.width == 0:
            return List[Rect]()
        return [
            Rect(s.x, s.y, s.width, line), Rect(s.x, s.y + s.height - line, s.width, line),
            Rect(s.x, s.y, line, s.height), Rect(s.x + s.width - line, s.y, line, s.height),
        ]

    def drag(mut self, x: Int, y: Int, dropped: Bool) raises:
        """The dragged window with the pointer. A maximized one becomes a window again once it has a
        way, as wide as before, the pointer as far along its title bar."""
        var at = self.find(self.dragged)
        if self.tiled(self.dragged):
            self.drag_tile(x, y, dropped)
            return
        if self.windows[at].maximized:
            var moved = max(abs(x - self.drag_x - self.windows[at].x), abs(y - self.drag_y - self.windows[at].y))
            if moved >= self.css(SLOP):
                var restore = self.windows[at].restore
                self.drag_x = self.drag_x * restore.width // max(self.windows[at].width, 1)
                self.windows[at].maximized = False
                self.drag_from = restore
                self.frame_to(at, Rect(x - self.drag_x - self.border, y - self.drag_y - self.title - self.border, restore.width, restore.height))
        if not self.windows[at].maximized:
            self.touch(at)
            self.drag_to(at, x - self.drag_x, y - self.drag_y)
            self.touch(at)
            self.damage.extend(self.outline())
            # A press let go where it was is no drag, also on a title bar at the screen's edge.
            var moved = max(abs(x - self.title_press[2]), abs(y - self.title_press[3])) >= self.css(SLOP)
            self.snap = self.snap_at(x, y) if moved else Rect(0, 0, 0, 0)
            if dropped and self.snap.width != 0:
                if self.snap.width == self.area().width:  # All of it.
                    self.windows[at].maximized = True
                    self.windows[at].restore = self.drag_from
                self.frame_to(at, self.snap)
            if dropped:
                self.snap = Rect(0, 0, 0, 0)
            self.damage.extend(self.outline())
        if dropped:
            self.dragged = 0

    def fit(mut self, index: Int):
        """A full window: beside the bar, asked to take the screen there."""
        var area = self.area()
        self.unstretch(self.windows[index].id)
        self.touch(index)
        self.windows[index].x = area.x
        self.windows[index].y = area.y
        self.touch(index)
        self.send(self.windows[index].id, Record.of_resize(area.width, area.height, self.scale))

    def frame_to(mut self, index: Int, frame: Rect):
        """A window placed and asked to take the size its frame leaves (its title bar's and border's)."""
        self.unstretch(self.windows[index].id)
        self.touch(index)
        self.windows[index].x = frame.x + self.border
        self.windows[index].y = frame.y + self.title + self.border
        var width = max(frame.width - 2 * self.border, 1)
        var height = max(frame.height - self.title - 2 * self.border, 1)
        self.touch(index)
        self.send(self.windows[index].id, Record.of_resize(width, height, self.scale))

    def fit_all(mut self) raises:
        """The bar across the top or the bottom, every full window beside it, every maximized one over
        the screen there."""
        for i in range(len(self.windows)):
            if self.windows[i].workspace == 0:
                self.windows[i].y = self.height - self.bar if self.bar_bottom else 0
                self.send(self.windows[i].id, Record.of_resize(self.width, self.bar, self.scale))
            elif self.tiles.holds(self.windows[i].id):
                continue
            elif self.windows[i].full:
                self.fit(i)
            elif self.windows[i].maximized:
                self.frame_to(i, self.area())
        for workspace in self.workspaces():
            self.lay(workspace)
        self.everything()

    def tiled(self, id: UInt64) -> Bool:
        """Whether the window has a tile now: a phone's screen shares nothing."""
        return self.tiles.holds(id) and not self.narrow()

    def tile(mut self, index: Int) raises:
        """A window given its part of its workspace: half of the one there that was used last."""
        var id = self.windows[index].id
        var workspace = self.windows[index].workspace
        var beside = self.beside(id, workspace)
        self.tiles.add(id, workspace, beside.id, beside.frame.width >= beside.frame.height)
        self.unzoom(workspace, id)
        self.lay(workspace)

    def beside(self, id: UInt64, workspace: Int) -> Tile:
        """The tile that a window opening there shares: the one used last; 0 where there is none."""
        var found = Tile(0, self.area())
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.id != id and w.workspace == workspace and self.tiles.holds(w.id):
                found.id = w.id
        for tile in self.tiles.frames(workspace, self.area()):
            if tile.id == found.id:
                found = tile.copy()
        return found^

    def opens_at(self) -> Tuple[Int, Int]:
        """The size a window opened now would be asked, for a program that has to know it before."""
        var frame = self.area()
        if self.narrow() or self.open_full:
            return (frame.width, frame.height)
        if self.open_tiled:
            var beside = self.beside(0, self.workspace)
            if beside.id == 0:
                return (frame.width, frame.height)
            frame = beside.frame
            if frame.width >= frame.height:
                frame.width //= 2
            else:
                frame.height //= 2
        else:
            frame = self.centre()
        return (max(frame.width - 2 * self.border, 1), max(frame.height - self.title - 2 * self.border, 1))

    def keeps(mut self) raises -> Int:
        """A window that stays larger than its tile gets the room it needs from its neighbour, or its tile back
        from the window that halved it, which halves another. Else, or smaller, its picture is scaled into its tile. How many ms until the next is looked at, -1: none."""
        var next = -1
        for n in reversed(range(len(self.asked))):
            var ask = self.asked[n].copy()
            # A window with a surface says its size with its next frame: hidden or busy, it is not refusing.
            var here = self.find(ask.id)
            if here >= 0 and self.windows[here].surface != 0 and not ask.drew:
                continue
            var left = ask.at + KEEPS_MS - self.now
            if left > 0:
                next = left if next < 0 else min(next, left)
                continue
            _ = self.asked.pop(n)
            var at = self.find(ask.id)
            if at < 0 or not self.tiles.holds(ask.id):
                continue
            ref w = self.windows[at]
            # One a little smaller took the size and rounded it: to whole letters, say.
            var rounded = w.own[0] <= ask.width and w.own[1] <= ask.height and max(ask.width - w.own[0], ask.height - w.own[1]) <= self.css(ROUNDED)
            if w.scaled or rounded:
                continue
            var workspace = w.workspace
            var frame = self.frame(w)
            var area = self.area()
            var alone = self.narrow() or w.full or w.maximized
            var fits = w.width <= ask.width and w.height <= ask.height
            if alone or fits:
                self.scale_into(at, ask.width, ask.height)
                continue
            if (
                ask.id not in self.given
                and self.tiles.make_room(ask.id, True, frame.width, self.css(LEAST_TILE[0]), area)
                and self.tiles.make_room(ask.id, False, frame.height, self.css(LEAST_TILE[1]), area)
            ):
                self.given.append(ask.id)
                self.lay(workspace)
                continue
            if self.tiles.alone(ask.id, frame.width, frame.height, area):
                self.lay(workspace)
                continue
            self.scale_into(self.find(ask.id), ask.width, ask.height)
        return next

    def scale_into(mut self, index: Int, width: Int, height: Int) raises:
        """The window's picture shown in that size, as large as goes."""
        self.touch(index)
        self.windows[index].scaled = True
        self.show_as(index, width, height)
        self.touch(index)

    def untile(mut self, id: UInt64, workspace: Int) raises:
        """A window's part given back, and its picture's own size."""
        if self.tiles.holds(id):
            var at = self.find(id)
            if at >= 0 and self.windows[at].scaled:
                self.touch(at)
                self.windows[at].scaled = False
                self.show_as(at, self.windows[at].own[0], self.windows[at].own[1])
            self.tiles.remove(id)
            self.lay(workspace)

    def unzoom(mut self, workspace: Int, but: UInt64 = 0):
        """The workspace's tiles beside each other again where one was over the rest."""
        for i in range(len(self.windows)):
            if self.windows[i].workspace == workspace and self.windows[i].id != but and self.tiles.holds(self.windows[i].id):
                self.windows[i].zoomed = False
                self.windows[i].maximized = False

    def lay(mut self, workspace: Int) raises:
        """The workspace's tiles placed: one alone has the screen beside the bar to itself, bare."""
        var tiles = self.tiles.frames(workspace, self.area())
        for tile in tiles:
            var at = self.find(tile.id)
            if at < 0:
                continue
            self.touch(at)
            self.windows[at].full = self.narrow() or len(tiles) == 1 or self.windows[at].zoomed
            var inside = self.area()
            if self.windows[at].full:
                self.fit(at)
            else:
                inside = inside if self.windows[at].maximized else tile.frame
                self.frame_to(at, inside)
                inside.width -= 2 * self.border
                inside.height -= self.title + 2 * self.border
            if self.windows[at].scaled:
                self.show_as(at, inside.width, inside.height)
            for n in reversed(range(len(self.asked))):
                if self.asked[n].id == tile.id:
                    _ = self.asked.pop(n)
            self.asked.append(Asked(tile.id, inside.width, inside.height, self.now, False))
        if workspace == self.workspace:
            self.everything()

    def go(mut self, where: String) raises:
        """The focus to the tile on that side of the focused one."""
        var at = self.find(self.focused)
        if at < 0 or not self.tiled(self.focused):
            self.focus(self.top())
            return
        if self.windows[at].zoomed or self.windows[at].maximized:
            self.unzoom(self.workspace)
            self.lay(self.workspace)
        var next = neighbour(self.tiles.frames(self.workspace, self.area()), self.focused, where)
        if next != 0:
            _ = self.raise_window(self.find(next))
            self.focus(next)

    def push(mut self, where: String) raises:
        """The focused window's border moved to that side by a twentieth of the screen: a tile's with its neighbour,
        whichever side of it that is on, else its right or lower one."""
        var at = self.find(self.focused)
        if at < 0 or self.bare(self.windows[at]):
            return
        var across = where == "left" or where == "right"
        var more = where == "right" or where == "bottom"
        if self.tiled(self.focused):
            self.tiles.push(self.focused, across, WHOLE // 20 if more else -(WHOLE // 20))
            self.lay(self.workspace)
            return
        var frame = self.frame(self.windows[at])
        var by = (self.area().width if across else self.area().height) // (20 if more else -20)
        frame.width = max(frame.width + (by if across else 0), self.css(LEAST_WIDTH))
        frame.height = max(frame.height + (0 if across else by), self.css(LEAST_HEIGHT))
        self.frame_to(at, frame)

    def float(mut self) raises:
        """The focused window out of the tiles, over them in the middle; or into them again."""
        var at = self.find(self.focused)
        if at < 0 or self.windows[at].workspace == 0 or self.windows[at].popup or self.windows[at].desktop:
            return
        var id = self.windows[at].id
        if not self.tiles.holds(id):
            self.tile(at)
            return
        self.windows[at].zoomed = False
        self.windows[at].maximized = False
        self.windows[at].full = self.narrow()
        self.untile(id, self.windows[at].workspace)
        at = self.raise_window(self.find(id))
        if self.windows[at].full:
            self.fit(at)
        else:
            self.frame_to(at, self.centre())

    def drop_at(self, x: Int, y: Int) -> Tuple[UInt64, String, Rect]:
        """What a tile let go there takes: the tile under the pointer, the side of it (\"\": they change
        places), and that part of it; 0 over none or over itself."""
        for tile in self.tiles.frames(self.workspace, self.area()):
            var f = tile.frame
            if not Self.inside(x, y, f.x, f.y, f.width, f.height) or tile.id == self.dragged:
                continue
            var left = (x - f.x) * 100 // f.width
            var top = (y - f.y) * 100 // f.height
            var near = min(min(left, 100 - left), min(top, 100 - top))
            if near > 30:
                return (tile.id, String(), f)
            if near == left:
                return (tile.id, String("left"), Rect(f.x, f.y, f.width // 2, f.height))
            if near == 100 - left:
                return (tile.id, String("right"), Rect(f.x + f.width // 2, f.y, f.width - f.width // 2, f.height))
            if near == top:
                return (tile.id, String("top"), Rect(f.x, f.y, f.width, f.height // 2))
            return (tile.id, String("bottom"), Rect(f.x, f.y + f.height // 2, f.width, f.height - f.height // 2))
        return (UInt64(0), String(), Rect(0, 0, 0, 0))

    def drag_tile(mut self, x: Int, y: Int, dropped: Bool) raises:
        """A dragged tile stays while an outline shows the place it would take; let go, it takes it."""
        var id = self.dragged
        self.damage.extend(self.outline())
        var onto = self.drop_at(x, y)
        self.snap = onto[2]
        if dropped:
            self.snap = Rect(0, 0, 0, 0)
            self.dragged = 0
            if onto[0] != 0:
                if onto[1]:
                    var side = sides(onto[1])
                    self.tiles.remove(id)
                    self.tiles.add(id, self.workspace, onto[0], side[0], side[1])
                else:
                    self.tiles.swap(id, onto[0])
                self.unzoom(self.workspace)
                self.lay(self.workspace)
        self.damage.extend(self.outline())

    def learn(mut self) raises:
        """The tiles as the edges let go leave them."""
        var tiles = self.tiles.frames(self.workspace, self.area())
        var moved = False
        for i in range(len(tiles)):
            for s in self.stretches:
                if s.id == tiles[i].id:
                    tiles[i].frame.width += s.width - s.frame.width
                    tiles[i].frame.height += s.height - s.frame.height
                    moved = True
        if moved:
            self.stretches.clear()
            self.tiles.learn(self.workspace, tiles)
            self.lay(self.workspace)

    def settings(mut self, bar_bottom: Bool, panel_side: String) raises:
        """The keys file's: the bar's place, the panel's side."""
        self.bar_bottom = bar_bottom
        self.panel_side = panel_side
        self.fit_all()

    def toggle_full(mut self) raises:
        """The focused window full, or a window again where it was (maximized, if it was)."""
        var at = self.find(self.focused)
        if at < 0 or self.windows[at].workspace == 0 or self.windows[at].desktop:
            return
        if self.tiled(self.focused):
            self.windows[at].zoomed = not self.windows[at].zoomed
            self.lay(self.workspace)
            _ = self.raise_window(at)
            return
        if not self.windows[at].full:
            if not self.windows[at].maximized:
                self.windows[at].restore = self.frame(self.windows[at])
            self.windows[at].full = True
        else:
            self.windows[at].full = False
            var restore = self.windows[at].restore
            var frame = self.area() if self.windows[at].maximized else (restore if restore.width > 0 else self.centre())
            self.frame_to(at, frame)
        self.fit_all()

    def toggle_maximized(mut self, index: Int) raises:
        """A window maximized, or framed again where it was."""
        if index < 0 or self.bare(self.windows[index]):
            return
        var maximized = not self.windows[index].maximized
        if maximized:
            self.windows[index].restore = self.frame(self.windows[index])
        var frame = self.area() if maximized else self.windows[index].restore
        self.windows[index].maximized = maximized
        if self.tiled(self.windows[index].id):
            var workspace = self.windows[index].workspace
            _ = self.raise_window(index)
            self.lay(workspace)
            return
        self.frame_to(index, frame)

    def minimize(mut self, index: Int) raises:
        """A window hidden until shown again (`show_window`), the focus to the top one left."""
        if index < 0 or self.windows[index].desktop or self.windows[index].workspace == 0 or self.windows[index].minimized:
            return
        self.touch(index)
        self.windows[index].minimized = True
        self.send(self.windows[index].id, Record.of(SHOWN, 0))
        self.untile(self.windows[index].id, self.windows[index].workspace)
        self.focus(self.top())

    def show_window(mut self, id: UInt64) raises:
        """A window shown, on its workspace, raised and focused; on a wide screen the one focused
        already is minimized instead, as a taskbar's button does."""
        var at = self.find(id)
        if at < 0 or self.windows[at].workspace == 0:
            return
        var shown_focused = id == self.focused and self.windows[at].workspace == self.workspace and not self.windows[at].minimized
        if shown_focused and not self.narrow() and not self.windows[at].desktop:
            self.minimize(at)
            return
        self.switch(self.windows[at].workspace)
        at = self.find(id)
        if self.windows[at].minimized:
            self.windows[at].minimized = False
            self.send(id, Record.of(SHOWN, 1))
            if self.open_tiled:
                self.tile(at)
        _ = self.raise_window(at)
        self.focus(id)

    def show_desktop(mut self):
        """The desktop's workspace shown (the first desktop window's, else the shown one) with the
        desktop alone: every other window there minimized."""
        var workspace = self.workspace
        for w in self.windows:
            if w.desktop:
                workspace = w.workspace
                break
        self.switch(workspace)
        for i in range(len(self.windows)):
            var id = self.windows[i].id
            if self.windows[i].workspace == self.workspace and not self.windows[i].desktop and not self.windows[i].minimized:
                self.windows[i].minimized = True
                self.send(id, Record.of(SHOWN, 0))
        self.everything()
        self.focus(self.top())

    def centre(self) -> Rect:
        """Two thirds of the screen beside the bar, in its middle."""
        var area = self.area()
        return Rect(area.x + area.width // 6, area.y + area.height // 6, area.width * 2 // 3, area.height * 2 // 3)

    def cascaded(self, id: UInt64) -> Rect:
        """Where a window that asks to fill opens framed: the middle two thirds, a title bar's height
        down and right of it for each other framed window shown."""
        var others = 0
        for w in self.windows:
            others += Int(w.id != id and self.shown(w) and not self.bare(w))
        var frame = self.centre()
        var step = (others % 5) * self.title
        return Rect(frame.x + step, frame.y + step, frame.width, frame.height)

    def align(mut self, where: String) raises:
        """The focused window placed beside the bar: left, right, top or bottom takes that half of its
        frame where align placed it last (and it has not moved since), else of the screen, so each
        halves again (max, left, top: the top left quarter; top, left again: its top left one); center,
        the middle; max, all of it. Framed: a full window is a window again. Among tiles that whole side
        of the screen is its, and center takes it out of them."""
        var at = self.find(self.focused)
        if at < 0 or self.windows[at].workspace == 0 or self.windows[at].desktop:
            return
        if self.open_tiled and not self.narrow():
            var id = self.windows[at].id
            if where == "center":
                if self.tiles.holds(id):
                    self.float()
            elif where == "max":
                if not self.windows[at].maximized:
                    self.toggle_maximized(at)
            else:
                self.windows[at].zoomed = False
                self.windows[at].maximized = False
                self.unzoom(self.workspace)
                self.tiles.to_side(id, self.workspace, where)
                self.lay(self.workspace)
            return
        ref w = self.windows[at]
        var base = self.area()
        var placed = self.aligned  # The frame align asked of it: its size follows when the program answers.
        if not w.full and w.id == self.aligned_id and w.x == placed.x + self.border and w.y == placed.y + self.title + self.border:
            base = placed
        w.full = False
        w.maximized = False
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
        if frame.width < self.css(160) or frame.height < self.css(90):
            return  # Halved again nobody could read it.
        self.frame_to(at, frame)
        self.aligned_id = self.windows[at].id
        self.aligned = frame
        self.fit_all()

    def workspaces(self) -> List[Int]:
        """The workspaces with windows, those a program waits on, and the shown one, in order."""
        var used = List[Int]()
        for w in self.windows:
            used.append(w.workspace)
        for wait in self.waits:
            used.append(wait.workspace)
        var found: List[Int] = [self.workspace]
        for workspace in used:
            if workspace > 0 and workspace not in found:
                var at = len(found)
                while at > 0 and found[at - 1] > workspace:
                    at -= 1
                found.insert(at, workspace)
        return found^

    def name(self, workspace: Int) -> String:
        """What the bar calls the workspace: its first window's program, or the one that it waits for."""
        var first: UInt64 = 0
        var name = String()
        for w in self.windows:
            if w.workspace == workspace and w.opened_as and not w.popup and not w.desktop and (first == 0 or w.id < first):
                first = w.id
                name = w.opened_as
        if first == 0:
            for wait in self.waits:
                if wait.workspace == workspace:
                    return wait.name
        return name

    def begin(mut self):
        """What waits on the shown workspace started, if it has not been."""
        for i in range(len(self.waits)):
            if self.waits[i].workspace == self.workspace and not self.waits[i].begun:
                self.waits[i].begun = True
                self.waits[i].failed = False
                self.starts.append(self.waits[i].command)

    def not_started(mut self, name: String):
        """What was started came to nothing: it waits again, for the next time its workspace is shown."""
        for i in range(len(self.waits)):
            if self.waits[i].name == name:
                self.waits[i].begun = False
                self.waits[i].failed = True

    def await_program(mut self, name: String):
        """Another program opens NAME for the shown workspace, which says so until it has a window."""
        self.waits.append(Waiting(self.workspace, name, String(), True, False))

    def ended(mut self, name: String):
        """What `await_program` named is over: nothing waits for it."""
        for i in reversed(range(len(self.waits))):
            if self.waits[i].name == name:
                _ = self.waits.pop(i)

    def installs_now(mut self, name: String):
        """NAME is asked for, and has to be installed first."""
        self.opens_now(name)
        self.beside_until = 0
        self.installs.append((name, self.typed))

    def opens_now(mut self, name: String):
        """NAME is installed and opens now: beside, where somebody has typed since it was asked for."""
        for i in reversed(range(len(self.installs))):
            if self.installs[i][0] == name:
                if self.installs.pop(i)[1] != self.typed:
                    self.beside_until = self.now + OPENS_MS

    def lowered(mut self, id: UInt64):
        """A window that opened beside is under the one in use."""
        var at = self.find(id)
        var front = self.find(self.focused)
        if id in self.aside and 0 <= front < at:
            var w = self.windows.pop(at)
            self.windows.insert(front, w^)
            self.touch(front)

    def awaits(self) -> Bool:
        """Whether the shown workspace has no window yet but one that has been started."""
        for wait in self.waits:
            if wait.workspace == self.workspace and wait.begun:
                return True
        return False

    def unseen(self, fetching: String) -> Bool:
        """Whether there is nothing to look at yet: no program has drawn, and none is on its way that the ground could speak of."""
        for wait in self.waits:
            if wait.workspace == self.workspace:
                return False
        for w in self.windows:
            if w.workspace != 0 and w.id not in self.blank:
                return False
        return not fetching

    def bare_server(self, w: Window) -> Bool:
        """Whether it is an X server's window that shows nothing of its program yet."""
        return w.id == self.server and w.id in self.blank

    def shows_server(self) -> Bool:
        for w in self.windows:
            if w.workspace != 0 and self.shown(w) and self.bare_server(w):
                return True
        return False

    def look_for(mut self, fetching: String):
        """FETCHING is the bar's: which program is `opening`. Its X server's window has its name until it has one of its own."""
        var words = fetching.split()
        if len(words) < 2 or not words[1] == "opening":
            return
        for w in self.windows:
            if w.title == String(words[0]) and w.id in self.blank and w.id != self.server:
                self.server = w.id
                self.opening = String(words[0])
                self.everything()
                return

    def ground_says(mut self, fetching: String = "") -> String:
        """What the shown workspace says where it has no window, or one that is a `bare_server`; "" where it has one. FETCHING is the
        bar's: `ladybird 12 of 66 MB`, then `ladybird unpacking 3 s` and `ladybird starting 3 s`, and what else is to be known of it."""
        self.ground_share = -1
        if self.shows_server():
            return String(self.opening, " starts")
        for w in self.windows:
            if w.workspace != 0 and self.shown(w):
                return String()
        for wait in self.waits:
            if wait.workspace == self.workspace:
                if wait.failed:
                    return String(wait.name, " did not open. Come back here to try again.")
                var words = fetching.split()
                if len(words) == 5 and words[2] == "of" and words[0].lower().startswith(wait.name.lower()):
                    # amy counts what it was given, and is given nothing before the download is whole.
                    if words[1] == "0":
                        return String(wait.name, " is fetched and opens here: ", words[3], " MB")
                    try:
                        self.ground_share = min(Int(String(words[1])) * 1000 // max(Int(String(words[3])), 1), 1000)
                        return String(wait.name, " is fetched and opens here: ", words[1], " of ", words[3], " MB")
                    except:
                        pass
                if len(words) >= 4 and words[3] == "s" and words[0].lower().startswith(wait.name.lower()):
                    return String(wait.name, " has come and is ", "being unpacked: " if words[1] == "unpacking" else "starting: ", words[2], " s", "; it" if len(words) > 4 else "", String(fetching.strip()).removeprefix(String(" ").join(words[:4])))
                return String(wait.name, " opens here in a moment.")
        return String("Nothing is open here: ", "tap menu" if self.fingers() else String("press ", self.key, " for the menu"), ".")

    def everything(mut self):
        self.damage.append(Rect(0, 0, self.width, self.height))

    def switch(mut self, workspace: Int):
        """The workspace shown: the windows of the one left told they are hidden, its own shown."""
        if workspace == self.workspace or workspace < 1:
            return
        var told = List[Sent]()
        for w in self.windows:
            if w.minimized:
                continue
            if w.workspace == self.workspace:
                told.append(Sent(w.id, Record.of(SHOWN, 0)))
            elif w.workspace == workspace:
                told.append(Sent(w.id, Record.of(SHOWN, 1)))
        self.outbox.extend(told^)
        self.workspace = workspace
        self.begin()
        self.everything()
        self.focus(self.top())

    def step(self, by: Int) -> Int:
        """The next of the workspaces after the shown one (`by` 1) or before it (-1), round from the
        last to the first."""
        var order = self.workspaces()
        for i in range(len(order)):
            if order[i] == self.workspace:
                return order[(i + by + len(order)) % len(order)]
        return self.workspace

    def neighbour(self, toward: Int) -> Int:
        """The workspace a slide that way shows beside the shown one: the one before for a slide to
        the right (toward above 0), the one after for a slide to the left, without wrapping; 0: none."""
        var order = self.workspaces()
        for i in range(len(order)):
            if order[i] != self.workspace:
                continue
            if toward > 0 and i > 0:
                return order[i - 1]
            if toward < 0 and i + 1 < len(order):
                return order[i + 1]
        return 0

    def empty(self) -> Int:
        """The first workspace without a window, that nothing waits on."""
        var workspace = 1
        while True:
            var taken = False
            for w in self.windows:
                taken = taken or w.workspace == workspace
            for wait in self.waits:
                taken = taken or wait.workspace == workspace
            if not taken:
                return workspace
            workspace += 1

    def move(mut self, workspace: Int) raises:
        """The focused window to the workspace, the one shown staying."""
        var at = self.find(self.focused)
        if at < 0 or workspace < 1 or workspace == self.workspace:
            return
        var tiled = self.tiles.holds(self.focused)
        self.untile(self.focused, self.workspace)
        self.windows[at].workspace = workspace
        self.send(self.focused, Record.of(SHOWN, 0))
        if tiled:
            self.tile(at)
        self.fit_all()
        self.focus(self.top())

    def cycle(mut self):
        """The shown workspace's bottom window raised and focused: each in turn."""
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.workspace == self.workspace and not w.desktop and not w.minimized:
                var id = w.id
                _ = self.raise_window(i)
                self.focus(id)
                return

    def close_focused(mut self):
        if self.focused != 0:
            self.send(self.focused, Record.of(CLOSE))

    def becomes_bar(mut self, index: Int) raises:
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
        top and focused. Its size is CSS pixels: on a screen of another scale it is asked that many of
        the screen's, as far as it has them."""
        self.touch(index)
        self.windows[index].popup = True
        self.windows[index].full = False
        self.centre_popup(index)
        var id = self.windows[index].id
        var area = self.area()
        var width = min(self.css(self.windows[index].width), area.width)
        var height = min(self.css(self.windows[index].height), area.height)
        if width != self.windows[index].width or height != self.windows[index].height:
            self.send(id, Record.of_resize(width, height, self.scale))
        _ = self.raise_window(index)
        self.focus(id)

    def centre_popup(mut self, index: Int):
        var area = self.area()
        ref w = self.windows[index]
        w.x = area.x + max(0, (area.width - w.width) // 2)
        w.y = area.y + max(0, (area.height - w.height) // 3)

    def becomes_desktop(mut self, index: Int) raises:
        """A desktop: full, at the bottom of its workspace's windows."""
        self.touch(index)
        var w = self.windows.pop(index)
        w.desktop = True
        w.full = True
        w.maximized = False
        self.windows.insert(0, w^)
        self.fit_all()

    def placed(mut self, index: Int) raises:
        """A window's first title: the bar, a desktop, a popup, or a workspace its title is placed on."""
        self.windows[index].placed = True
        var title = self.windows[index].title
        self.windows[index].opened_as = title
        if title == "bar":
            self.becomes_bar(index)
            return
        for desktop in self.desktops:
            if title.startswith(desktop):
                self.becomes_desktop(index)
                return
        if self.is_popup(title):
            self.becomes_popup(index)
            return
        self.on_place(index, title)

    def on_place(mut self, index: Int, title: String) raises:
        """A window on the workspace that its title is placed on, else the shown one, and in its tiles."""
        var id = self.windows[index].id
        # A place is its title's first window's: the next opens where the user is.
        var workspace = 0
        for i in range(len(self.places)):
            if title.startswith(self.places[i][0]):
                workspace = self.places.pop(i)[1]
                break
        # What its workspace waited for goes there; opened otherwise, before, it is where the user is.
        for i in range(len(self.waits)):
            if title.startswith(self.waits[i].name):
                var wait = self.waits.pop(i)
                workspace = wait.workspace if wait.begun else workspace
                break
        if workspace == 0 or workspace == self.windows[index].workspace:
            if self.open_tiled:
                self.tile(index)
            return
        self.windows[index].workspace = workspace
        if self.open_tiled:
            self.tile(index)
        self.send(id, Record.of(SHOWN, UInt32(Int(workspace == self.workspace))))
        self.fit_all()
        self.focus(self.top())

    def speaks(mut self, index: Int):
        """A window's first line: the keyboard is its, where it opened."""
        self.windows[index].silent = False
        if not self.shown(self.windows[index]):
            return
        if self.now < self.beside_until and self.focused != 0 and not self.is_popup(self.windows[index].title):
            self.beside_until = 0
            self.aside.append(self.windows[index].id)
            return
        self.focus(self.windows[index].id)

    def is_popup(self, title: String) -> Bool:
        for popup in self.popups:
            if title.startswith(popup):
                return True
        return False

    def open(mut self, change: Change) raises:
        # Cascaded from the top left, a title bar's height apart; moved up and left where it would not fit.
        var place = len(self.windows)
        var step = self.title + self.css(8)
        var x = self.css(40) + place % 10 * step
        var y = self.css(40) + self.title + place % 10 * step
        var area = self.area()
        if y + change.height + self.border > area.y + area.height:
            y = area.y + self.title + self.border
        if x + change.width + self.border > area.x + area.width:
            x = max(area.x + area.width - change.width, area.x + 2 * self.border) - self.border
        var id = change.id
        var image = self.compositor.file_image(String(self.space, "/", id, "/frame"), change.width, change.height) if self.files else self.compositor.image(change.width, change.height)
        var mask = self.compositor.mask(change.width + 2 * self.border, self.title)
        if self.files:
            self.blank.append(id)
        if change.surface != 0:
            self.surfaced[image] = change.surface
        var framed = change.fill and self.frames()  # It asks to fill, and opens as a window.
        var frame = self.cascaded(id)
        self.windows.append(
            Window(
                id, x, y, change.width, change.height, change.fill, change.fill and not framed, change.cursor, change.title, "", image,
                change.surface, mask, True, False, self.workspace, False, False, False, False, Rect(0, 0, 0, 0), False, True, False, 1000,
                (change.width, change.height), False,
            )
        )
        if framed:
            self.frame_to(len(self.windows) - 1, frame)
        elif change.fill:
            self.fit_all()
        self.touch(len(self.windows) - 1)
        # Its first line may have come before this one was read: a window opens 1 by 1, with neither.
        if change.title or change.fill or change.width > 1 or change.height > 1:
            self.speaks(len(self.windows) - 1)
        if change.title:
            self.placed(len(self.windows) - 1)
        var at = self.find(id)
        if at >= 0 and (self.narrow() or self.open_full) and not self.bare(self.windows[at]):
            self.windows[at].full = True
            self.fit_all()
        # One larger than the screen beside the bar opens maximized; restored, it is in the middle.
        if at >= 0 and not change.fill and not self.tiles.holds(id) and not self.bare(self.windows[at]):
            var frame_of = self.frame(self.windows[at])
            if frame_of.width > area.width or frame_of.height > area.height:
                self.windows[at].maximized = True
                self.windows[at].restore = self.centre()
                self.frame_to(at, area)
        if at >= 0:
            self.tell_scale(at)
        self.lowered(id)

    def close(mut self, index: Int) raises:
        self.touch(index)
        self.untile(self.windows[index].id, self.windows[index].workspace)
        var w = self.windows.pop(index)
        self.compositor.release_image(w.image)
        _ = self.surfaced.pop(w.image, 0)
        for n in reversed(range(len(self.blank))):
            if self.blank[n] == w.id:
                _ = self.blank.pop(n)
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
            self.damage.extend(self.outline())
            self.snap = Rect(0, 0, 0, 0)
        self.unstretch(w.id)

    def manage(mut self, change: Change) raises:
        """A change of /dev/win/wm; DAMAGE's rows are the files' side's (`damaged`)."""
        self.changed(change)
        # Not in focus(): the bar has the keys for a moment, until its title is seen.
        if not self.begun and self.focused != 0:
            self.begun = True
            for record in self.early:
                self.send(self.focused, record.copy())
            self.early.clear()

    def changed(mut self, change: Change) raises:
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
        var frames = self.frames()
        ref w = self.windows[at]
        w.title = change.title
        w.cursor = change.cursor
        w.relabel = True
        var resized = w.own[0] != change.width or w.own[1] != change.height
        if resized:
            # The edges the pointer does not hold stay where they are.
            for i in range(len(self.stretches)):
                ref s = self.stretches[i]
                if s.id == change.id and (s.asked_at != 0 or (change.width == s.asked_width and change.height == s.asked_height)):
                    w.x += w.width - change.width if s.across < 0 else 0
                    w.y += w.height - change.height if s.down < 0 else 0
                    s.asked_at = 0
            w.own = (change.width, change.height)
            w.scaled = w.scaled and (w.width != change.width or w.height != change.height)
            self.compositor.resize_image(w.image, change.width, change.height)
        if resized or change.surface != w.surface:
            w.surface = change.surface
            self.surfaced[w.image] = w.surface
        var asked = change.fill and not w.fill
        w.fill = change.fill
        var desktop = w.desktop
        var placed = w.placed
        if not w.scaled:
            self.show_as(at, change.width, change.height)
        # Asked to fill: full, or as a window where windows open framed (a desktop is full).
        var tiled = self.tiles.holds(change.id)
        var fills = asked and not tiled and (desktop or not frames)
        var bar_height = change.height if self.windows[at].workspace == 0 and resized else self.bar
        if fills:
            self.windows[at].full = True
            self.fit(at)
        elif asked and not tiled and not self.bare(self.windows[at]):
            self.frame_to(at, self.cascaded(change.id))
        if bar_height != self.bar:
            self.bar = bar_height
            self.everything()
            self.fit_all()
        if resized and self.windows[at].popup:
            self.centre_popup(at)
        self.touch(at)
        if resized:
            for i in range(len(self.stretches)):
                if self.stretches[i].id == change.id:
                    self.ask_size(i)
        if self.windows[at].silent:
            self.speaks(at)
        if not placed and change.title:
            self.placed(at)
        self.lowered(change.id)

    def edge_at(self, x: Int, y: Int) -> Tuple[Int, Int, Int]:
        """The window whose edge a press at the point takes, or -1, and the edge as Stretch has it: in the
        band around its frame, where no window over it is."""
        var over = self.window_at(x, y)
        if over >= 0 and self.windows[over].workspace == 0:
            return (-1, 0, 0)
        var band = self.css(EDGE)
        var corner = self.css(CORNER)
        for i in reversed(range(len(self.windows))):
            ref w = self.windows[i]
            if not self.shown(w) or w.workspace == 0:
                continue
            var frame = self.frame(w)
            var right = frame.x + frame.width
            var bottom = frame.y + frame.height
            if self.bare(w) or w.maximized:
                if Self.inside(x, y, frame.x, frame.y, frame.width, frame.height):
                    break
                continue
            if Self.inside(x, y, frame.x + self.border, frame.y + self.border, frame.width - 2 * self.border, frame.height - 2 * self.border):
                break
            if not Self.inside(x, y, frame.x - band, frame.y - band, frame.width + 2 * band, frame.height + 2 * band):
                continue
            # On a side, that edge, and within CORNER of its ends the one there too.
            var reach_x = corner if y < frame.y + self.border or y >= bottom - self.border else self.border
            var reach_y = corner if x < frame.x + self.border or x >= right - self.border else self.border
            var across = -1 if x < frame.x + reach_x else (1 if x >= right - reach_x else 0)
            var down = -1 if y < frame.y + reach_y else (1 if y >= bottom - reach_y else 0)
            return (i, across, down)
        return (-1, 0, 0)

    @staticmethod
    def edge_cursor(across: Int, down: Int) -> String:
        """The pointer over an edge or a corner."""
        if down == 0:
            return "ew-resize"
        if across == 0:
            return "ns-resize"
        return "nwse-resize" if across == down else "nesw-resize"

    def take_edge(mut self, x: Int, y: Int) -> Bool:
        """Whether a press takes a window's edge: the window is raised and focused, the edge held, and
        with a side those of the windows it lies against (`along`)."""
        var edge = self.edge_at(x, y)
        if edge[0] < 0:
            return False
        var id = self.windows[self.raise_window(edge[0])].id
        self.stretches.clear()
        self.hold(id, edge[1], edge[2], x, y)
        if edge[1] == 0 or edge[2] == 0:
            self.along(x, y)
        self.focus(id)
        return True

    def hold(mut self, id: UInt64, across: Int, down: Int, x: Int, y: Int):
        ref w = self.windows[self.find(id)]
        var s = Stretch()
        s.id = id
        s.held = True
        s.across = across
        s.down = down
        s.x = x
        s.y = y
        s.frame = Rect(w.x, w.y, w.width, w.height)
        s.width = w.width
        s.height = w.height
        s.asked_width = w.width
        s.asked_height = w.height
        self.stretches.append(s^)

    def along(mut self, x: Int, y: Int):
        """The windows side by side with one held, or over and under it, held by the edge between them;
        and those along that edge from there: two halves, or a half and two quarters, move it together."""
        var near = self.css(EDGE)
        var at = 0
        while at < len(self.stretches):  # It grows meanwhile.
            var across = self.stretches[at].across
            var down = self.stretches[at].down
            var held = self.frame(self.windows[self.find(self.stretches[at].id)])
            at += 1
            var beside = List[UInt64]()
            for w in self.windows:
                if not self.shown(w) or w.workspace == 0 or self.bare(w) or w.maximized or self.holds(w.id):
                    continue
                var frame = self.frame(w)
                var gap = frame.x - held.x - held.width if across > 0 else held.x - frame.x - frame.width
                var shared = min(held.y + held.height, frame.y + frame.height) - max(held.y, frame.y)
                if down != 0:
                    gap = frame.y - held.y - held.height if down > 0 else held.y - frame.y - frame.height
                    shared = min(held.x + held.width, frame.x + frame.width) - max(held.x, frame.x)
                if abs(gap) <= near and shared > 0:
                    beside.append(w.id)
            for id in beside:
                self.hold(id, -across, -down, x, y)

    def holds(self, id: UInt64) -> Bool:
        for s in self.stretches:
            if s.id == id:
                return True
        return False

    def stretching(self) -> Bool:
        return len(self.stretches) > 0 and self.stretches[0].held

    def unstretch(mut self, id: UInt64):
        """The window placed otherwise: no edge of it is held, nor kept where it was."""
        for i in range(len(self.stretches)):
            if self.stretches[i].id == id:
                _ = self.stretches.pop(i)
                return

    def stretch_to(mut self, x: Int, y: Int):
        """The held edges moved with the pointer, as far as each window has its least size: the sizes
        that leaves them."""
        var dx = x
        var dy = y
        for s in self.stretches:
            var spare_x = max(s.frame.width - self.css(LEAST_WIDTH), 0)
            var spare_y = max(s.frame.height - self.css(LEAST_HEIGHT), 0)
            if s.across != 0:
                dx = max(dx, s.x - spare_x) if s.across > 0 else min(dx, s.x + spare_x)
            if s.down != 0:
                dy = max(dy, s.y - spare_y) if s.down > 0 else min(dy, s.y + spare_y)
            if s.down < 0:  # Its title bar not behind the bar.
                dy = max(dy, s.y - max(s.frame.y - self.area().y - self.title - self.border, 0))
        for i in range(len(self.stretches)):
            ref s = self.stretches[i]
            s.width = s.frame.width + (dx - s.x) * s.across
            s.height = s.frame.height + (dy - s.y) * s.down
            self.ask_size(i)

    def ask_size(mut self, index: Int):
        """A held window asked the size its edges leave it, once it answered the one before."""
        ref s = self.stretches[index]
        if s.width == s.asked_width and s.height == s.asked_height:
            return
        if s.asked_at != 0 and self.now - s.asked_at < ANSWER_MS:
            return
        s.asked_width = s.width
        s.asked_height = s.height
        s.asked_at = max(self.now, 1)
        self.send(s.id, Record.of_resize(s.width, s.height, self.scale))

    # A window's frame: its title bar with its controls at the right end.
    def title_top(self, w: Window) -> Int:
        return w.y - self.title - self.border

    def controls_left(self, w: Window) -> Int:
        # On the screen, too, where the window reaches past it.
        return min(w.x + w.width + self.border, max(self.width, w.x + CONTROLS * self.control)) - CONTROLS * self.control

    def control_at(self, w: Window, x: Int, y: Int) -> Int:
        """The control of the window's title bar at the point (0 minimize, 1 window, 2 fullscreen, 3
        close), or -1."""
        var left = self.controls_left(w)
        if self.bare(w) or not Self.inside(x, y, left, self.title_top(w), CONTROLS * self.control, self.title):
            return -1
        return (x - left) // self.control

    @staticmethod
    def glyph(w: Window, control: Int) -> Int:
        """The glyph a control shows: the window control's restore while maximized."""
        if control == 0:
            return 0
        if control == 1:
            return 2 if w.maximized else 1
        return control + 1

    @staticmethod
    def inside(x: Int, y: Int, left: Int, top: Int, width: Int, height: Int) -> Bool:
        return x >= left and x < left + width and y >= top and y < top + height

    @staticmethod
    def on_picture(w: Window, x: Int, y: Int) -> Bool:
        var at = Self.picture(w)
        return Self.inside(x, y, at.x, at.y, at.width, at.height)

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
        ref w = self.windows[index]
        var at = Self.picture(w)
        record.x -= Int32(at.x)
        record.y -= Int32(at.y)
        if w.scaled:
            record.x = Int32(Int(record.x) * w.own[0] // at.width)
            record.y = Int32(Int(record.y) * w.own[1] // at.height)
        self.send(w.id, record^)

    def shared(self, x: Int, y: Int) -> UInt64:
        """The window that has the pointer, where the point is in it too, for a further finger there;
        0: none."""
        var id = self.captured if self.captured != 0 else self.grabbed
        var at = self.window_at(x, y)
        return id if at >= 0 and self.windows[at].id == id and Self.on_picture(self.windows[at], x, y) else 0

    def contact(mut self, id: UInt64, var record: Record):
        """A further finger's record, to the window it went down in, if that is still there."""
        var at = self.find(id)
        if at >= 0:
            self.forward(at, record^)

    def press(mut self, var record: Record) raises:
        var x = Int(record.x)
        var y = Int(record.y)
        self.eaten = False
        if self.take_edge(x, y):
            return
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
        var control = self.control_at(self.windows[at], x, y)
        if y >= self.windows[at].y:
            if not Self.on_picture(self.windows[at], x, y):
                self.eaten = True  # Beside its picture.
                return
            self.grabbed = id
            self.forward(at, record^)
        elif control >= 0:
            self.eaten = True
            if control == 0:
                self.minimize(at)
            elif control == 1:
                self.toggle_maximized(at)
            elif control == 2:
                self.toggle_full()
            else:
                self.send(id, Record.of(CLOSE))
        elif (
            self.title_press[0] == id and self.now - self.title_press[1] < DOUBLE_MS
            and max(abs(x - self.title_press[2]), abs(y - self.title_press[3])) < self.css(SLOP)
        ):
            self.title_press = (UInt64(0), 0, 0, 0)
            self.eaten = True
            self.toggle_maximized(at)
        else:
            self.title_press = (id, self.now, x, y)
            self.unstretch(id)
            self.dragged = id
            self.drag_from = self.frame(self.windows[at])
            self.drag_x = x - self.windows[at].x
            self.drag_y = y - self.windows[at].y

    def point(mut self, x: Int, y: Int):
        """The pointer's shape at the point: its window's over its pixels, else the default; hidden
        while it is held for a window."""
        var at = self.window_at(x, y)
        var edge = self.edge_at(x, y)
        self.cursor = self.windows[at].cursor if at >= 0 and y >= self.windows[at].y else "default"
        if self.stretching():
            self.cursor = Self.edge_cursor(self.stretches[0].across, self.stretches[0].down)
        elif edge[0] >= 0 and self.grabbed == 0 and self.dragged == 0:
            self.cursor = Self.edge_cursor(edge[1], edge[2])
        if self.cursor == CAPTURED or self.captured != 0:
            self.cursor = "hidden"

    def capture_wanted(self) -> UInt64:
        """The window the pointer would be held for: the focused one, shown, its cursor `captured`
        (tina's CAPTURED: it asks for the pointer, as a game aims); 0: none."""
        var at = self.find(self.focused)
        if at >= 0 and self.windows[at].cursor == CAPTURED and self.shown(self.windows[at]):
            return self.focused
        return 0

    def swipes(self, x: Int, y: Int) -> Bool:
        """Whether a press there may begin a swipe: on a narrow screen with another workspace to go
        to, no keys panel up, on the bar or where no window is."""
        if not self.narrow() or self.panel >= 0 or len(self.workspaces()) < 2:
            return False
        var at = self.window_at(x, y)
        return at < 0 or self.windows[at].workspace == 0

    def slide_to(mut self, x: Int):
        """The shown workspace moved as far as the pointer from its press, its neighbour beside it; a
        third as far where none is that way."""
        var moved = x - self.swipe.x
        var slide = moved if self.neighbour(moved) > 0 else moved // 3
        self.slide = max(-self.width, min(self.width, slide))
        self.everything()

    def lift(mut self):
        """The pointer let go of a slide: on to the neighbour where it was flung toward it, or past
        half the screen and not flung back; else back. The settle's speed starts at the pointer's."""
        var speed = self.swipe.speed(self.now)
        var toward = 1 if self.slide > 0 else -1
        var beside = self.neighbour(self.slide)
        var fling = speed * toward
        var goes = beside > 0 and (fling > self.css(FLING) or (fling >= -self.css(FLING) and abs(self.slide) * 2 > self.width))
        self.swipe.sliding = False
        self.swipe.settling = True
        self.swipe.start = self.now
        self.swipe.start_slide = self.slide
        self.swipe.end_slide = toward * self.width if goes else 0
        self.swipe.workspace = beside if goes else 0
        # An ease out starts at three times its mean speed: as fast as the pointer went, within bounds.
        var distance = abs(self.swipe.end_slide - self.slide)
        self.swipe.length = max(SETTLE_MIN_MS, min(SETTLE_MS, 3000 * distance // max(abs(speed), 1)))
        if distance == 0:
            self.settled()

    def animate(mut self) -> Bool:
        """A swipe's settle at the clock (`now`): the slide where it is by now, and the workspace it
        goes to shown at its end. Whether it still moves."""
        if not self.swipe.settling:
            return False
        var elapsed = self.now - self.swipe.start
        if elapsed >= self.swipe.length:
            self.settled()
            return False
        var left = 1.0 - Float64(elapsed) / Float64(self.swipe.length)
        var eased = 1.0 - left * left * left
        self.slide = self.swipe.start_slide + Int(Float64(self.swipe.end_slide - self.swipe.start_slide) * eased)
        self.everything()
        return True

    def settled(mut self):
        """A settle ended, its time up or by a press: where it went shown, nothing moved."""
        if not self.swipe.settling:
            return
        self.swipe.settling = False
        self.slide = 0
        self.everything()
        self.switch(self.swipe.workspace)

    def swiped(mut self, record: Record) raises -> Bool:
        """Whether a swipe takes the pointer's record. A press where one may begin is held until the
        pointer has gone SLOP one way: sideways it slides the workspaces, else the press goes to the
        bar after all, and the record that decided with it (as does a release that comes first)."""
        var x = Int(record.x)
        if record.action == PRESS:
            self.settled()
            if not self.swipes(x, Int(record.y)):
                return False
            self.swipe.holding = True
            self.swipe.held = record.copy()
            self.swipe.x = x
            self.swipe.y = Int(record.y)
            self.swipe.samples.clear()
            self.swipe.sample(self.now, x)
            return True
        if self.swipe.holding:
            var dx = x - self.swipe.x
            var dy = Int(record.y) - self.swipe.y
            if record.action != RELEASE and max(abs(dx), abs(dy)) < self.css(SLOP):
                return True
            self.swipe.holding = False
            if record.action != RELEASE and abs(dx) > abs(dy):
                self.swipe.sliding = True
                self.swipe.sample(self.now, x)
                self.slide_to(x)
                return True
            self.press(self.swipe.held.copy())
            return False
        if self.swipe.sliding:
            self.slide_to(x)
            if record.action == RELEASE:
                self.lift()
            else:
                self.swipe.sample(self.now, x)
            return True
        return False

    def route(mut self, var record: Record) raises:
        """An input@0 record: keys to the focused window, the pointer to the window under it, or all of
        the pointer to the window it is held for (its moves, its buttons, the hold's end)."""
        if record.type == POINTER:
            self.pointed = 1 if record.a > 0 else 0
        if self.captured != 0 and (record.type == MOTION or record.type == CAPTURE):
            self.send(self.captured, record^)
            return
        if self.captured != 0 and record.type == POINTER:
            var at = self.find(self.captured)
            if at >= 0:
                self.forward(at, record^)
            return
        if record.type == KEY or record.type == TEXT_RECORD:
            self.typed += Int(record.type == TEXT_RECORD or record.action != RELEASE)
            if self.focused != 0:
                self.send(self.focused, record^)
            elif not self.begun and len(self.early) < 256:
                self.early.append(record^)
        elif record.type == POINTER:
            self.point(Int(record.x), Int(record.y))
            if self.swiped(record):
                return
            if record.action == PRESS:
                self.press(record^)
            elif self.eaten:
                self.eaten = record.action != RELEASE
            elif self.stretching():
                for i in range(len(self.stretches)):
                    if record.action == RELEASE:
                        self.stretches[i].asked_at = 0  # The last size, whatever is owed.
                    self.stretches[i].held = record.action != RELEASE
                self.stretch_to(Int(record.x), Int(record.y))
                if record.action == RELEASE and self.tiled(self.stretches[0].id):
                    self.learn()
            elif self.dragged != 0:
                self.drag(Int(record.x), Int(record.y), record.action == RELEASE)
            elif self.grabbed != 0:
                var at = self.find(self.grabbed)
                if record.action == RELEASE:
                    self.grabbed = 0
                self.forward(at, record^)
            elif record.a == 0:  # The mouse over a window; a finger whose window closed is no other's.
                var at = self.window_at(Int(record.x), Int(record.y))
                if at >= 0 and Self.on_picture(self.windows[at], Int(record.x), Int(record.y)):
                    self.forward(at, record^)
        elif record.type == SCROLL:
            var id = self.grabbed if self.grabbed != 0 else self.focused
            if id != 0:  # Its x and y are how far, not where.
                self.send(id, record^)
        elif record.type == RESIZE and record.x > 0 and record.y > 0:
            var was_narrow = self.narrow()
            self.width = Int(record.x)
            self.height = Int(record.y)
            self.scale = record.scale()
            self.sized()
            # A screen that becomes a phone's (its scale known after windows opened, or turned
            # narrow) makes each window the screen, as one opening on it is.
            if self.narrow() and not was_narrow:
                for i in range(len(self.windows)):
                    if not self.bare(self.windows[i]):
                        self.windows[i].full = True
            self.everything()
            self.compositor.resize(self.width, self.height)
            self.fit_all()
            for i in range(len(self.windows)):
                self.tell_scale(i)

    def flags(self, w: Window) -> String:
        """The window's state as cher's state file says it: focused, minimized, maximized, full, desktop,
        blank (it has not drawn yet) and beside (it opened, and the keys stayed where they were), those it is, joined by commas; - for none."""
        var flags = List[String]()
        if w.id == self.focused:
            flags.append("focused")
        if w.minimized:
            flags.append("minimized")
        if w.maximized:
            flags.append("maximized")
        if w.full:
            flags.append("full")
        if w.desktop:
            flags.append("desktop")
        if w.id in self.blank:
            flags.append("blank")
        if w.id in self.aside:
            flags.append("beside")
        return String(",").join(flags) if flags else String("-")

    def decorations(self, w: Window, dx: Int, mut draws: List[Draw]):
        """A window's frame, moved sideways by dx: its border and title bar in the accent where it is
        focused, else in the shade; its title, which stops before the controls, and the controls."""
        var lit = w.id == self.focused
        var frame = self.frame(w)
        draws.append(Draw.fill(Rect(frame.x + dx, frame.y, frame.width, frame.height), ACCENT if lit else SHADE))
        var top = self.title_top(w)
        var left = self.controls_left(w)
        if left > frame.x:
            draws.append(Draw.mask(Rect(frame.x + dx, top, left - frame.x, self.title), w.title_mask, DARK if lit else TEXT))
        if self.glyphs < 0:
            return
        for control in range(CONTROLS):
            var cell = Rect(left + control * self.control + dx, top, self.control, self.title)
            draws.append(Draw.mask(cell, self.glyphs, DARK if lit else QUIET, from_x=Self.glyph(w, control) * self.control))

    def draws(self) -> List[Draw]:
        """The screen bottom to top: the desktop, each window framed; during a swipe the shown
        workspace's windows moved by the slide, and its neighbour's beside them."""
        var draws: List[Draw] = [Draw.fill(Rect(0, 0, self.width, self.height), DARK if self.open_tiled else DESKTOP)]
        if self.ground >= 0 and not self.shows_server():
            ref at = self.ground_place
            draws.append(Draw.mask(Rect(at.x + self.slide, at.y, at.width, at.height), self.ground, TEXT))
            if self.ground_share >= 0:
                var line = max(1, self.css(2))
                draws.append(Draw.fill(Rect(at.x + self.slide, at.y + at.height, at.width, line), SHADE))
                draws.append(Draw.fill(Rect(at.x + self.slide, at.y + at.height, at.width * self.ground_share // 1000, line), ACCENT))
        var beside = self.neighbour(self.slide)
        var beside_dx = self.slide - self.width if self.slide > 0 else self.slide + self.width
        for w in self.windows:
            if w.minimized or w.workspace == 0:  # The bar goes over them all, last.
                continue
            var dx = self.slide
            if w.workspace != self.workspace:
                if beside == 0 or w.workspace != beside:
                    continue
                dx = beside_dx
            if not self.bare(w):
                self.decorations(w, dx, draws)
            var inside = Rect(w.x + dx, w.y, w.width, w.height)
            var at = Self.picture(w)
            var server = self.bare_server(w)
            if w.id in self.blank or w.scaled or server:
                draws.append(Draw.fill(inside, DARK))
            if server and self.ground >= 0 and self.ground_place.width <= w.width:
                draws.append(Draw.mask(Rect(inside.x + (w.width - self.ground_place.width) // 2, w.y + (w.height - self.ground_place.height) * 2 // 5,
                    self.ground_place.width, self.ground_place.height), self.ground, TEXT))
            if w.id not in self.blank and not server:
                draws.append(Draw.image(Rect(at.x + dx, at.y, at.width, at.height), w.image))
        for w in self.windows:
            if w.workspace == 0:
                draws.append(Draw.image(Rect(w.x, w.y, w.width, w.height), w.image))
        for edge in self.outline():
            draws.append(Draw.fill(edge, ACCENT))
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

    def panel_moved(self) -> Bool:
        """Whether the panel's place is another than it was laid out for: its tiles and its words are at the old one."""
        var area = self.panel_area()
        ref shown = self.panel_shown
        return self.panel >= 0 and (area.x != shown.x or area.y != shown.y or area.width != shown.width or area.height != shown.height)

    def hide_panel(mut self):
        if self.panel >= 0:
            self.damage.append(self.panel_shown)
            self.compositor.release_mask(self.panel)
            self.compositor.release_mask(self.panel_keys)
            self.panel = -1
            self.panel_keys = -1

    def show_ground(mut self, said: String, width: Int, height: Int) raises:
        """The line on an empty workspace: a mask of that size above the middle, to write (titles.mojo, ground)."""
        if self.ground >= 0:
            self.damage.append(Rect(self.ground_place.x, self.ground_place.y, self.ground_place.width, self.ground_place.height + self.css(4)))
            self.compositor.release_mask(self.ground)
            self.ground = -1
        self.ground_said = said
        if width == 0:
            return
        var area = self.area()
        self.ground_place = Rect(area.x + (area.width - width) // 2, area.y + (area.height - height) * 2 // 5, width, height)
        self.ground = self.compositor.mask(width, height)
        self.damage.append(Rect(self.ground_place.x, self.ground_place.y, width, height + self.css(4)))

    def draw(mut self) raises -> List[Rect]:
        """What changed, drawn: the damage, given back for the display to show."""
        if self.glyphs < 0:
            self.glyphs = self.compositor.mask(GLYPHS * self.control, self.title)
            var glyphs = control_glyphs(self.control, self.title, self.css(GLYPH), max(1, self.css(1)))
            self.compositor.write_mask(self.glyphs, glyphs.unsafe_ptr().as_imm())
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
