"""Where a program's triangles are seen: a window of its own where a manager runs, else the page, at its size.

    var stage = Stage("triangle", 960, 600)
    while stage.open():
        var drawing = stage.begin()
        drawing.draw[corner, colour](scene, vertices=3)
        stage.show(drawing)
"""

from std.ffi import external_call
from std.collections.string import atof
from std.math import align_up, sqrt
from std.os import getenv
from std.time import perf_counter

from .device import Buffer, Device, ReadWords, Words, read_words, words
from .files import CLOSE_ON_EXEC, NONBLOCK, POLL_IN, READ, READ_WRITE, File, PollFd, poll
from .glow import Glow
from .passes import Format, Pass, Picture, run
from .pixels import Rect
from .shown import InWindow
from .vectors import Vec2, Vec3, Vec4
from .windows import CLOSE, CONTROL, DROPPED, FRAME, KEY, MOVE, POINTER, PRESS, RESIZE, Record, Window, read_records, space


comptime _INPUT_ACQUIRE: UInt32 = 88  # input@0's DOLLY_INPUT_ACQUIRE.


@fieldwise_init
struct _Rows(TrivialRegisterPassable):
    var wide: ReadWords
    var screen: Words
    var width: Int32
    var height: Int32
    var stride: Int32
    var across: Int32  # The screen's own width, larger where not all its pixels are drawn,
    var share: Float32  # and how many are, along a row.


def _pack(x: Int, y: Int, rows: _Rows):
    var onto = rows.screen.unsafe_offset(y * Int(rows.across) + x)
    if rows.across == rows.width:
        onto[] = rows.wide.unsafe_offset(y * Int(rows.stride) + x)[]
        return
    var at = Vec2(
        ((Float32(x) + 0.5) * rows.share - 0.5).clamp(0, Float32(rows.width - 1)),
        ((Float32(y) + 0.5) * rows.share - 0.5).clamp(0, Float32(rows.height - 1)),
    )
    var i = Int(at[0])
    var j = Int(at[1])
    var part = at - Vec2(Float32(i), Float32(j))
    var above = _pixel(rows, i, j) * (1 - part[0]) + _pixel(rows, i + 1, j) * part[0]
    var below = _pixel(rows, i, j + 1) * (1 - part[0]) + _pixel(rows, i + 1, j + 1) * part[0]
    var c = above * (1 - part[1]) + below * part[1] + 0.5
    onto[] = UInt32(Int(c[0])) | UInt32(Int(c[1])) << 8 | UInt32(Int(c[2])) << 16 | 0xFF000000


def _pixel(rows: _Rows, x: Int, y: Int) -> Vec4:
    var c = rows.wide.unsafe_offset(min(y, Int(rows.height) - 1) * Int(rows.stride) + min(x, Int(rows.width) - 1))[]
    return Vec4(Float32(Int(c & 255)), Float32(Int(c >> 8 & 255)), Float32(Int(c >> 16 & 255)), 255)


def _within(width: Int, height: Int, pixels: Int) -> Tuple[Int, Int]:
    """The size, or one of its shape with so many pixels."""
    var share = min(sqrt(Float32(pixels) / Float32(width * height)), 1)
    return (max(Int(Float32(width) * share), 1), max(Int(Float32(height) * share), 1))


def _opened(title: StringSlice, width: Int, height: Int) raises -> Window:
    """`Window.open` without tina's C side, whose record of aretha@0 would keep the program from pages
    that have no windows: there it is seen on the page."""
    var ctl = File.open(space() + "/new", READ_WRITE | CLOSE_ON_EXEC)
    _ = ctl.write(String("title ", title, "\nsize ", width, " ", height, "\n").as_bytes())
    var state = List[UInt8](length=512, fill=0)
    var length = ctl.read(Span(state))
    var id = String(StringSlice(unsafe_from_utf8=Span(state)[:length]).split()[0])
    var files = String(space(), "/", id)
    var frame = File.open(files + "/frame", READ_WRITE | CLOSE_ON_EXEC)
    var events = File.open(files + "/events", READ | NONBLOCK | CLOSE_ON_EXEC)
    return Window(UInt64(Int(id)), width, height, ctl^, frame^, events^)


def _page_input() raises -> File:
    """The page's keys and pointer. As `_opened`, without the library (libdolly-input) whose record would keep the
    program from pages that have no input@0."""
    var generation = UInt64(0)
    if external_call["dolly_process_call", Int64](_INPUT_ACQUIRE, Int(0), UInt64(0), Pointer(to=generation), UInt64(8)) != 8:
        raise Error("the page's pointer is another program's, or it has none")
    return File.open("/dev/input", READ | NONBLOCK | CLOSE_ON_EXEC)


struct Stage(Movable):
    """Frames of a program, one after the other; nearer triangles hide further ones, and edges are smooth."""

    var device: Device
    var width: Int  # Of what is drawn, which is shown as large as the window or the page.
    var height: Int
    var pixels: Int  # At most so many.
    var window: Optional[Window]
    var began: Float64
    var glow: Optional[Glow]
    var smooth: Picture  # Four samples a pixel, and their depths.
    var depth: Picture
    var drawn: Picture  # One.
    var wide: Buffer  # The same as words, in the rows a picture is copied by.
    var screen: Buffer  # And in rows of the width, which the page shows and a manager imports.
    var given: InWindow  # What of it the manager was given.
    var waiting: Bool  # The last frame is not on the screen yet.
    var input: Optional[File]  # The page's, if it is this program's.
    var held: Bool  # A mouse button or a finger is down, last seen at `pointer`,
    var pointer: Vec2
    var dragged: Vec2  # and came this far since `drag`.
    var pressed: List[String]  # Since `keys`.
    var tuned: Dict[String, Vec3]  # What `tune` last read.

    def __init__(out self, title: StringSlice, width: Int, height: Int, glow: Float32 = 0, pixels: Int = 1_000_000) raises:
        """A window opens at the size, which its manager may change; on the page a frame has the page's shape, and the
        size where the page's input is another program's. No frame has more than `pixels`: a larger screen shows it
        enlarged. With a `glow` a pixel's colour is light, which may be far brighter than 1: that much of it, 0 to 1,
        spills over the picture around it, and very bright light runs into white."""
        self.device = Device()
        self.width, self.height = _within(width, height, pixels)
        self.pixels = pixels
        self.window = None
        if getenv("DOLLY_WINDOWS"):
            self.window = _opened(title, width, height)
        self.began = perf_counter()
        self.glow = None
        if glow > 0:
            self.glow = Glow(self.device, self.width, self.height, glow)
        self.smooth = Picture(self.device, self.width, self.height, Format.LIGHT if glow > 0 else Format.COLOUR, samples=4)
        self.depth = Picture(self.device, self.width, self.height, Format.DEPTH, samples=4)
        self.drawn = Picture(self.device, self.width, self.height, Format.COLOUR)
        self.wide = self.device.buffer(align_up(self.width, 64) * self.height)
        self.screen = self.device.buffer(width * height)
        self.given = InWindow()
        self.waiting = False
        self.input = None
        self.held = False
        self.pointer = Vec2(0)
        self.dragged = Vec2(0)
        self.pressed = []
        self.tuned = {}
        if self.window:
            return
        try:
            self.input = _page_input()
        except:
            return
        while self.seconds() < 0.3:  # The page says its size as its input is taken.
            var ready: List[PollFd] = [PollFd(self.input.value().fd, POLL_IN, 0)]
            _ = poll(Span(ready), 50)
            var records = List[Record]()
            _ = read_records(self.input.value(), records)
            var sized = False
            for record in records:
                _ = self._goes_on(record)
                sized = sized or record.type == RESIZE
            if sized:
                return

    def seconds(self) -> Float32:
        """Since the stage was made."""
        return Float32(perf_counter() - self.began)

    def shape(self) -> Float32:
        """The width over the height, as `Mat4.perspective` takes it: a manager may change it."""
        return Float32(self.width) / Float32(self.height)

    def drag(mut self) raises -> Vec2:
        """How far a pressed mouse or a finger moved since the last call, right and down, in heights of the picture."""
        self._listen()
        var moved = self.dragged / Float32(self.window.value().height if self.window else self.height)
        self.dragged = Vec2(0)
        return moved

    def keys(mut self) raises -> List[String]:
        """The keys pressed since the last call, by a browser's names ("a", " ", "ArrowLeft")."""
        self._listen()
        var pressed = self.pressed^
        self.pressed = []
        return pressed^

    def _listen(mut self) raises:
        if not self.window and not self.input:
            self.input = _page_input()

    def open(mut self) raises -> Bool:
        """Waits until the last frame is seen; False once the user closed the window or typed Ctrl+C."""
        if not self.window:
            self.device.synchronize()
        while True:
            var records = List[Record]()
            if self.window:
                var ready: List[PollFd] = [PollFd(self.window.value().events.fd, POLL_IN, 0)]
                _ = poll(Span(ready), -1 if self.waiting else 0)
                _ = self.window.value().read(records)
            elif self.input:
                _ = read_records(self.input.value(), records)
            for record in records:
                if not self._goes_on(record):
                    return False
            if not self.waiting:
                return True

    def _goes_on(mut self, record: Record) raises -> Bool:
        """What the record says is noted; False if it ends the program."""
        if record.type == CLOSE:
            return False
        if record.type == KEY and record.action == PRESS:
            if record.modifiers & CONTROL and record.key() == "c":
                return False
            self.pressed.append(String(record.key()))
        if record.type == FRAME:
            self.waiting = False
        elif record.type == RESIZE and record.x > 0 and record.y > 0:
            self._resize(Int(record.x), Int(record.y))
        elif record.type == POINTER:
            var at = Vec2(Float32(record.x), Float32(record.y))
            if self.held and record.action == MOVE:
                self.dragged += at - self.pointer
            else:
                self.held = record.action == PRESS
            self.pointer = at
        elif record.type == DROPPED:
            self.held = False
        return True

    def tune(mut self, name: String, value: Vec3) raises -> Vec3:
        """`value`, or what the file `tune` in the working folder says of the name, a line `name 1.0 0.46 0.1`: a change
        of it is seen in the next frame, without a compile."""
        try:
            with open("tune", "r") as file:
                for line in file.read().splitlines():
                    var words = line.split()
                    if len(words) == 4 and words[0] == name:
                        self.tuned[name] = Vec3(Float32(atof(words[1])), Float32(atof(words[2])), Float32(atof(words[3])))
        except:
            pass  # No such file, or half of one: what was read last holds.
        return self.tuned.get(name, value)

    def _resize(mut self, across: Int, down: Int) raises:
        var width, height = _within(across, down, self.pixels)
        if self.window:
            if across == self.window.value().width and down == self.window.value().height:
                return
            self.given.resize(self.window.value(), self.device, across, down)
        elif width == self.width and height == self.height:
            return
        self.width = width
        self.height = height
        if self.glow:
            self.glow = Glow(self.device, width, height, self.glow.value().amount)
        self.smooth = Picture(self.device, width, height, Format.LIGHT if self.glow else Format.COLOUR, samples=4)
        self.depth = Picture(self.device, width, height, Format.DEPTH, samples=4)
        self.drawn = Picture(self.device, width, height, Format.COLOUR)
        self.wide = self.device.buffer(align_up(width, 64) * height)
        self.screen = self.device.buffer(across * down if self.window else width * height)
        self.waiting = False

    def begin(self, clear: Vec4 = Vec4(0, 0, 0, 1)) raises -> Pass:
        """The next frame, `clear` where nothing is drawn."""
        var shown = self.glow.value().light.view if self.glow else self.drawn.view
        return Pass.on(self.device, self.smooth, self.depth, shown=shown, clear=clear)

    def show(mut self, drawing: Pass) raises:
        """The frame, drawn and shown."""
        drawing.end()
        if self.glow:
            self.glow.value().finish(self.device, self.drawn)
        var stride = align_up(self.width, 64)
        self.drawn.copy_to(self.device, self.wide, stride)
        var across = self.window.value().width if self.window else self.width
        var down = self.window.value().height if self.window else self.height
        var share = Float32(self.width) / Float32(across)
        var rows = _Rows(read_words(self.wide), words(self.screen), Int32(self.width), Int32(self.height), Int32(stride), Int32(across), share)
        run[_pack](self.device, rows, across, down)
        if not self.window:
            self.device.present(self.screen, across, down)
            return
        self.given.show(self.window.value(), self.device, self.screen, [Rect(0, 0, across, down)])
        self.waiting = True
