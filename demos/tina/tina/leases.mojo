"""The leases a manager holds over the page's devices: the display (display@0), input (input@0),
touch (touch@0) and the clipboard (clipboard@0), each through its library (-ldolly-display,
-ldolly-input, -ldolly-touch, -ldolly-clipboard). A lease is the foreground program's or its
descendant's; each acquire raises SystemError with the library's error (ENOSYS where the page has no
such module, EPERM for another program's process). Each lease ends with its value.
"""

from std.ffi import external_call
from std.memory import Pointer
from std.sys import size_of

from .errors import SystemError
from .files import CLOSE_ON_EXEC, READ, File
from .windows import RESIZE, Record, read_records

comptime MAX_WIDTH = 4096  # display@0's largest screen, in pixels (dolly/display-abi.h).
comptime MAX_HEIGHT = 2304


def fit(mut record: Record):
    """A RESIZE larger than display@0's largest screen (the page's canvas in its device pixels: an
    iPhone's at three a CSS pixel is 2556 tall) made to fit it: its width, height and scale times one
    factor, so that a screen laid out at the scale is the canvas's shape and the page scales it up
    to the canvas; any other record as it was."""
    var width = Int(record.x)
    var height = Int(record.y)
    if record.type != RESIZE or width <= 0 or height <= 0 or (width <= MAX_WIDTH and height <= MAX_HEIGHT):
        return
    # The smaller of MAX_WIDTH / width and MAX_HEIGHT / height, as a fraction: to / of.
    var to = MAX_WIDTH
    var of = width
    if MAX_HEIGHT * width < MAX_WIDTH * height:
        to = MAX_HEIGHT
        of = height
    record.x = Int32(max(1, min(MAX_WIDTH, width * to // of)))
    record.y = Int32(max(1, min(MAX_HEIGHT, height * to // of)))
    record.a = UInt32(Int(record.a) * to // of)


def _acquired(status: Int32, operation: StaticString) raises SystemError:
    """A library's status: 0, or a negative errno."""
    if status != 0:
        raise SystemError(-Int(status), operation)


@fieldwise_init
struct Surface(Copyable, Movable, TrivialRegisterPassable):
    """The screen as the display lease shows it: dolly_display_surface."""

    var generation: UInt64
    var width: UInt32
    var height: UInt32
    var stride: UInt32
    var pixel_format: UInt32


@fieldwise_init
struct Frame(Copyable, Movable, TrivialRegisterPassable):
    """A frame to draw: dolly_display_frame. `pixels` is 0 where the display gave none."""

    var pixels: Int
    var capacity: UInt64
    var buffer_index: UInt32
    var width: UInt32
    var height: UInt32
    var stride: UInt32
    var pixel_format: UInt32


struct Display(Movable):
    """The display's lease: the screen's size, and frames of two buffers that take turns."""

    var surface: Surface
    var sequence: UInt32  # The page's last frame seen.

    def __init__(out self) raises SystemError:
        self.surface = Surface(0, 0, 0, 0, 0)
        self.sequence = 0
        _acquired(external_call["dolly_display_acquire", Int32](Pointer(to=self.surface)), "dolly_display_acquire")

    def __deinit__(deinit self):
        _ = external_call["dolly_display_release", Int32](self.surface.generation)

    def frame(mut self, width: Int, height: Int) -> Frame:
        """The next frame, at the size (which the screen then takes); its pixels 0 where none is free,
        or where the display refused the size (a frame of another size is never given for it)."""
        var frame = Frame(0, 0, 0, 0, 0, 0, 0)
        if (UInt32(width) != self.surface.width or UInt32(height) != self.surface.height) and not self.set_size(width, height):
            return frame
        if external_call["dolly_display_begin_frame", Int32](self.surface.generation, Pointer(to=frame)) != 0 or
            frame.width != UInt32(width) or frame.height != UInt32(height):
            frame.pixels = 0
        return frame

    def set_size(mut self, width: Int, height: Int) -> Bool:
        """The screen at the size, which the page scales to its canvas; False where the display refused
        it (larger than MAX_WIDTH by MAX_HEIGHT: `fit`), the screen as it was."""
        var generation = self.surface.generation  # A copy: the call writes the surface.
        var status = external_call["dolly_display_set_size", Int32](generation, UInt32(width), UInt32(height), Pointer(to=self.surface))
        return status == 0 and self.surface.width == UInt32(width) and self.surface.height == UInt32(height)

    def present(self, frame: Frame):
        _ = external_call["dolly_display_present", Int32](self.surface.generation, frame.buffer_index)

    def wait(mut self):
        """Until the page has shown a frame after the last one seen, 100 ms at most."""
        _ = external_call["dolly_display_wait_frame", Int32](self.surface.generation, Pointer(to=self.sequence), Float64(100))

    def shown(mut self) -> Bool:
        """Whether the page has shown a frame after the last one seen, not waiting; that frame is
        then the last one seen."""
        return external_call["dolly_display_wait_frame", Int32](self.surface.generation, Pointer(to=self.sequence), Float64(0)) == 1

    def set_cursor(self, name: StringSlice):
        """The pointer's shape over the screen, by its name in the window contract (`default`,
        `text`, `pointer`, `hidden`, ...); `default` for a name the display does not know."""
        _ = external_call["dolly_display_set_cursor", Int32](self.surface.generation, cursor_number(name))


def cursor_number(name: StringSlice) -> UInt32:
    """display@0's number of a cursor's name (dolly/display-abi.h)."""
    var names: List[StaticString] = [
        "text", "default", "crosshair", "pointer", "hidden", "ns-resize", "ew-resize", "nwse-resize", "nesw-resize",
        "move", "wait", "progress", "not-allowed", "help",
    ]
    for i in range(len(names)):
        if name == names[i]:
            return UInt32(i)
    return 1


struct Input(Movable):
    """The input lease: the page's keys, text, pointer and resizes as records, from /dev/input."""

    var generation: UInt64
    var records: File

    def __init__(out self) raises SystemError:
        self.generation = 0
        _acquired(external_call["dolly_input_acquire", Int32](Pointer(to=self.generation)), "dolly_input_acquire")
        self.records = File.open("/dev/input", READ | CLOSE_ON_EXEC)

    def __deinit__(deinit self):
        _ = external_call["dolly_input_release", Int32](self.generation)

    def read(self, mut records: List[Record]) raises SystemError -> Int:
        """The page's records waiting, added to `records`, a resize fitted to the display (`fit`);
        how many."""
        var count = read_records(self.records, records)
        for i in range(len(records) - count, len(records)):
            fit(records[i])
        return count

    def relative(self, held: Bool) raises SystemError:
        """The pointer held by the page (pointer lock) and its moves given relative, as MOTION
        records, or let go; CAPTURE says when the page holds it and when it let go."""
        _acquired(external_call["dolly_input_set_pointer_relative", Int32](self.generation, Int32(1 if held else 0)), "dolly_input_set_pointer_relative")


@fieldwise_init
struct Touch(Copyable, Movable, TrivialRegisterPassable):
    """A finger at a moment: dolly_touch_record. phase DOWN, MOVE, UP, CANCEL; BUTTON for a press
    of the page's button whose index is `id`."""

    var id: UInt32
    var phase: UInt32
    var x: Int32
    var y: Int32
    var pressure: UInt32
    var dropped: UInt32
    var time: UInt32
    var lease: UInt32


comptime DOWN: UInt32 = 1
comptime MOVE: UInt32 = 2
comptime UP: UInt32 = 3
comptime CANCEL: UInt32 = 4
comptime BUTTON: UInt32 = 5


struct Fingers(Movable):
    """The touch lease: every finger on the page's canvas as a record, from /dev/touch, and the
    page's buttons beside its keyboard."""

    var generation: UInt64
    var records: File

    def __init__(out self) raises SystemError:
        self.generation = 0
        _acquired(external_call["dolly_touch_acquire", Int32](Pointer(to=self.generation)), "dolly_touch_acquire")
        self.records = File.open("/dev/touch", READ | CLOSE_ON_EXEC)

    def __deinit__(deinit self):
        _ = external_call["dolly_touch_release", Int32](self.generation)

    def read(self, mut touches: List[Touch]) raises SystemError -> Int:
        """One read of the fingers' records, appended; their count."""
        var buffer = List[UInt8](length=64 * size_of[Touch](), fill=0)
        var length = self.records.read(Span(buffer))
        for at in range(length // size_of[Touch]()):
            touches.append(buffer.unsafe_ptr().unsafe_offset(at * size_of[Touch]()).unsafe_bitcast[Touch]()[])
        return length // size_of[Touch]()

    def buttons(self, labels: List[String]) raises SystemError:
        """The page's buttons, by label; a press is a BUTTON record of the button's index."""
        var c = List[String]()
        var pointers = List[Int]()
        for label in labels:
            c.append(label + "\0")
        for text in c:
            pointers.append(Int(text.unsafe_ptr()))
        _acquired(external_call["dolly_touch_buttons", Int32](self.generation, pointers.unsafe_ptr(), len(pointers)), "dolly_touch_buttons")
        _ = c^


struct Clipboard(Movable):
    """The clipboard's lease: while held with the input lease, a user's paste comes as its chord's
    keys, the browser's text in /dev/clip first."""

    var generation: UInt64

    def __init__(out self) raises SystemError:
        self.generation = 0
        _acquired(external_call["dolly_clipboard_acquire", Int32](Pointer(to=self.generation)), "dolly_clipboard_acquire")

    def __deinit__(deinit self):
        _ = external_call["dolly_clipboard_release", Int32](self.generation)
