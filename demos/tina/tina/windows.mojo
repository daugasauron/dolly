"""Windows as files (/dev/win, contract v0): a program's window, and a manager's view of them all.

A window is its pixels, its events and its size. A program opens one (`Window.open`), writes its
rows into the frame file and says which changed (`damage`), and reads its events (`Record`s). A
manager reads every window's changes from /dev/win/wm (`Manager.changes`) and writes each window's
events (`Manager.send`). The kernel gives `fill` and `cursor` no meaning: they are requests to the
manager.
"""

from std.ffi import external_call
from std.os import getenv
from std.memory import Pointer
from std.sys import size_of

from .errors import EAGAIN, EPIPE, SystemError, checked
from .files import CLOSE_ON_EXEC, NONBLOCK, READ, READ_WRITE, WRITE, File

# A record's types: input@0's, and the window system's own (64 and up).
comptime KEY: UInt32 = 1  # action RELEASE, PRESS or REPEAT; modifiers; key() and code() as a browser's.
comptime TEXT: UInt32 = 2  # text(): typed or composed.
comptime FOCUS: UInt32 = 4  # action 1 focused, 0 not.
comptime POINTER: UInt32 = 6  # action RELEASE, PRESS or MOVE; x, y; contact(), pressure(); PRIMARY.
comptime SCROLL: UInt32 = 7  # action: the unit (0 pixel, 1 line, 2 page); x, y in thousandths of it.
comptime MOTION: UInt32 = 8  # x, y: the held pointer's move, in thousandths of a CSS pixel.
comptime CAPTURE: UInt32 = 9  # action 1 while the page holds the pointer, 0 once it let go.
# The cursor word by which a window asks its manager for the pointer (a game's aim): held by the page,
# its moves the window's, relative (MOTION). The kernel stores cursor words for the manager alone.
comptime CAPTURED = "captured"
comptime DROPPED: UInt32 = 11  # Records were lost: let go of held keys, buttons and contacts.
comptime RESIZE: UInt32 = 12  # x, y: the size to take; scale(): the screen's in thousandths, 0 unknown.
comptime CLOSE: UInt32 = 64  # The user asked to close: the program closes its window, or not.
comptime FRAME: UInt32 = 65  # The last damage is on the screen: draw the next frame now.
comptime SHOWN: UInt32 = 67  # action 1 shown, 0 hidden.

comptime RELEASE: UInt32 = 0
comptime PRESS: UInt32 = 1
comptime REPEAT: UInt32 = 2  # A key's.
comptime MOVE: UInt32 = 2  # The pointer's.
comptime PRIMARY: UInt32 = 1  # In a POINTER's flags: the mouse, or the first contact down.
comptime CONTROL: UInt32 = 2  # In modifiers.


@fieldwise_init
struct Record(Copyable, Movable):
    """One record of a window's events file: input@0's 128-byte dolly_input_event."""

    var type: UInt32
    var action: UInt32
    var modifiers: UInt32
    var flags: UInt32
    var x: Int32
    var y: Int32
    var a: UInt32  # A POINTER's contact (0 the mouse), a RESIZE's scale (input@0's SURFACE's too).
    var b: UInt32  # A POINTER's pressure in thousandths (0 unknown).
    var key_length: UInt16
    var code_length: UInt16
    var text_length: UInt16
    var zero: UInt16
    var data: Array[UInt8, 88]  # key, code and text back to back, UTF-8.

    @staticmethod
    def of(type: UInt32, action: UInt32 = 0, x: Int = 0, y: Int = 0) -> Self:
        """A record of the type, with no key, code or text."""
        return Self(type, action, 0, 0, Int32(x), Int32(y), 0, 0, 0, 0, 0, 0, Array[UInt8, 88](fill=0))

    @staticmethod
    def of_key(name: StringSlice, action: UInt32) -> Self:
        """A KEY record of the key, whose key and code are both its name (`BrowserBack`)."""
        var record = Self.of(KEY, action)
        var bytes = name.as_bytes()
        var length = min(len(bytes), 44)
        for i in range(length):
            record.data[i] = bytes[i]
            record.data[length + i] = bytes[i]
        record.key_length = UInt16(length)
        record.code_length = UInt16(length)
        return record^

    @staticmethod
    def of_resize(width: Int, height: Int, scale: UInt32) -> Self:
        """A RESIZE to the size, on a screen of the scale in thousandths (0 unknown)."""
        var record = Self.of(RESIZE, 0, width, height)
        record.a = scale
        return record^

    def contact(self) -> UInt32:
        return self.a

    def scale(self) -> UInt32:
        return self.a

    def pressure(self) -> UInt32:
        return self.b

    def key(self) -> StringSlice[origin_of(self.data)]:
        return StringSlice(unsafe_from_utf8=Span(self.data)[: Int(self.key_length)])

    def code(self) -> StringSlice[origin_of(self.data)]:
        var start = Int(self.key_length)
        return StringSlice(unsafe_from_utf8=Span(self.data)[start : start + Int(self.code_length)])

    def text(self) -> StringSlice[origin_of(self.data)]:
        var start = Int(self.key_length) + Int(self.code_length)
        return StringSlice(unsafe_from_utf8=Span(self.data)[start : start + Int(self.text_length)])


def space() -> String:
    """The window space a program's windows go to: DOLLY_WINDOWS, which its manager sets for it,
    else /dev/win."""
    var path = getenv("DOLLY_WINDOWS")
    return path if path else String("/dev/win")


struct Space(Movable):
    """A window space of the program's own (/dev/win/space), /dev/win/sN: its children's windows go
    there with DOLLY_WINDOWS set to `path`, and a Manager(space.path) manages them. It lasts while
    the Space does; then each of its windows is told CLOSE."""

    var handle: File
    var path: String

    def __init__(out self) raises SystemError:
        self.handle = File.open("/dev/win/space", READ | CLOSE_ON_EXEC)
        var line = List[UInt8](length=64, fill=0)
        var length = self.handle.read(Span(line))
        self.path = String(StringSlice(unsafe_from_utf8=Span(line)[:length]).strip())


@fieldwise_init
struct _OpenedWindow(TrivialRegisterPassable):
    """tina.h's tina_window, as tina_window_open fills it."""

    var ctl: Int32
    var frame: Int32
    var events: Int32
    var id: UInt64
    var width: UInt32
    var height: UInt32


struct Window(Movable):
    """A program's window, in its space: its ctl, its frame file and its events file. Closed with
    the Window."""

    var id: UInt64
    var width: Int
    var height: Int
    var ctl: File
    var frame: File
    var events: File

    @staticmethod
    def open(title: StringSlice, width: Int, height: Int) raises SystemError -> Window:
        """A new window of the size and title (EINVAL where the size is not 1 to 65535), opened by
        tina's C side (tina.c), whose object carries aretha@0's record: a program that opens one
        links it (-Xlinker -ltina)."""
        var opened = _OpenedWindow(-1, -1, -1, 0, 0, 0)
        var c = String(title) + "\0"
        _ = checked(Int(external_call["tina_window_open", Int32](Pointer(to=opened), c.unsafe_ptr(), UInt32(width),
            UInt32(height))), "tina_window_open")
        return Window(opened.id, width, height, File(fd=opened.ctl), File(fd=opened.frame), File(fd=opened.events))

    def __init__(out self, id: UInt64, width: Int, height: Int, var ctl: File, var frame: File, var events: File):
        self.id = id
        self.width = width
        self.height = height
        self.ctl = ctl^
        self.frame = frame^
        self.events = events^

    def command(self, line: StringSlice) raises SystemError:
        """A ctl line (`title TEXT`, `size W H`, `damage X Y W H`, `fill 0|1`, `cursor WORD`),
        without its newline; EINVAL where the kernel does not know it."""
        _ = self.ctl.write((String(line) + "\n").as_bytes())

    def resize(mut self, width: Int, height: Int) raises SystemError:
        """The window at another size; its pixels black and all of it damaged."""
        self.command(String("size ", width, " ", height))
        self.width = width
        self.height = height

    def write_rows(self, top: Int, rows: Int, pixels: Span[UInt32, _]) raises SystemError:
        """`rows` rows of RGBA pixels (red in the low byte), the window's width each, from row `top`."""
        var bytes = Span(unsafe_ptr=pixels.unsafe_ptr().unsafe_bitcast[UInt8](), length=rows * self.width * 4)
        _ = self.frame.write_at(bytes, top * self.width * 4)

    def damage(self, x: Int, y: Int, width: Int, height: Int) raises SystemError:
        """The rectangle's pixels changed: the manager shows them."""
        self.command(String("damage ", x, " ", y, " ", width, " ", height))

    def read(self, mut records: List[Record]) raises SystemError -> Int:
        """The records that came, appended (none, without waiting, where none did); their count. One
        pointer: the mouse and the first finger down, further ones left out."""
        var came = List[Record]()
        var had = len(records)
        while len(records) == had and read_records(self.events, came) != 0:
            for record in came:
                if record.type != POINTER or record.a == 0 or (record.flags & PRIMARY) != 0:
                    records.append(record.copy())
            came.clear()
        return len(records) - had


def read_records(file: File, mut records: List[Record]) raises SystemError -> Int:
    """One read of a file of records (a window's events, /dev/input), appended; their count. 0
    where a nonblocking file has none."""
    var buffer = List[UInt8](length=64 * size_of[Record](), fill=0)
    var length: Int
    try:
        length = file.read(Span(buffer))
    except e:
        if e.errno == EAGAIN:
            return 0
        raise e
    for at in range(length // size_of[Record]()):
        records.append(buffer.unsafe_ptr().unsafe_offset(at * size_of[Record]()).unsafe_bitcast[Record]()[].copy())
    return length // size_of[Record]()


comptime NEW = 0  # A Change's kinds: a window opened,
comptime STATE = 1  # its size, fill, cursor or title changed,
comptime DAMAGE = 2  # its pixels changed,
comptime GONE = 3  # it closed.


@fieldwise_init
struct Change(Copyable, Movable):
    """A line of /dev/win/wm: `new` and `ctl` with the window's state (ID W H FILL CURSOR SURFACE
    TITLE), `damage` with a rectangle, `gone`."""

    var kind: Int
    var id: UInt64
    var width: Int  # NEW and STATE: the window's size; DAMAGE: the rectangle's.
    var height: Int
    var x: Int  # DAMAGE: the rectangle's corner.
    var y: Int
    var fill: Bool
    var cursor: String
    var surface: UInt64  # The window's gpu@0 buffer, its pixels in place of the frame file's; 0: none.
    var title: String


def change(line: StringSlice) -> Optional[Change]:
    """The change a line of /dev/win/wm says, without its newline; none for a line not of v0."""
    var parts = fields(line, 7)
    var w = parts[0].copy()
    var title = parts[1].copy()
    if len(w) < 2:
        return None
    var id = UInt64(number(w[1]))
    if w[0] == "gone":
        return Change(GONE, id, 0, 0, 0, 0, False, String(), 0, String())
    if w[0] == "damage" and len(w) >= 6:
        return Change(DAMAGE, id, number(w[4]), number(w[5]), number(w[2]), number(w[3]), False, String(), 0, String())
    if (w[0] == "new" or w[0] == "ctl") and len(w) >= 7:
        return Change(NEW if w[0] == "new" else STATE, id, number(w[2]), number(w[3]), 0, 0, w[4] == "1", w[5], UInt64(number(w[6])), title^)
    return None


@fieldwise_init
struct Sent(Copyable, Movable):
    """A record for a window: what a manager's logic leaves to be delivered (`Manager.deliver`)."""

    var id: UInt64
    var record: Record


struct Manager(Movable):
    """The manager's side of a window space (`path`, the program's own space by default): its wm
    (one opener at a time, EBUSY for a second) and the windows' events files, opened as records are
    first sent to them."""

    var path: String
    var wm: File
    var ids: List[UInt64]
    var events: List[File]

    def __init__(out self) raises SystemError:
        """The manager of the program's own space: DOLLY_WINDOWS, else /dev/win."""
        self = Self(space())

    def __init__(out self, path: String) raises SystemError:
        self.path = path
        self.wm = File.open(path + "/wm", READ_WRITE | NONBLOCK | CLOSE_ON_EXEC)
        self.ids = List[UInt64]()
        self.events = List[File]()

    def changes(mut self, mut out: List[Change]) raises SystemError:
        """The changes since the last read, appended, each window's merged; none, without
        waiting, where there are none. A new manager is told of every window as NEW."""
        var lines = List[UInt8](length=65536, fill=0)
        while True:
            var length: Int
            try:
                length = self.wm.read(Span(lines))
            except e:
                if e.errno == EAGAIN:
                    return
                raise e
            if length <= 0:
                return
            for line in StringSlice(unsafe_from_utf8=Span(lines)[:length]).split("\n"):
                var parsed = change(line)
                if parsed:
                    out.append(parsed.take())
                    if out[len(out) - 1].kind == GONE:
                        self._forget(out[len(out) - 1].id)

    def send(mut self, id: UInt64, record: Record) raises SystemError -> Bool:
        """The record to the window's events; False where it was dropped (its pipe full, or the
        window gone), which the manager says with a DROPPED before the next that fits."""
        var at = self._events(id)
        if at < 0:
            return False
        try:
            var bytes = Span(unsafe_ptr=Pointer(to=record).unsafe_bitcast[UInt8](), length=size_of[Record]())
            _ = self.events[at].write(bytes)
        except e:
            if e.errno == EAGAIN or e.errno == EPIPE:
                return False
            raise e
        return True

    def scanout(self, id: UInt64) raises SystemError:
        """The kernel presents the window's damage itself, with no copy through the manager, while
        the manager's display lease is shown at the window's size (EINVAL where it is not; ENOENT
        for a window gone), until the window resizes or goes, the manager goes, or `scanout(0)`."""
        _ = self.wm.write(String("scanout ", id, "\n").as_bytes())

    def deliver(mut self, mut outbox: List[Sent]) raises SystemError:
        """Each record to its window, the outbox emptied; one that does not fit is dropped."""
        for sent in outbox:
            _ = self.send(sent.id, sent.record)
        outbox.clear()

    def descriptor(self) -> Int32:
        """/dev/win/wm's, to poll for changes."""
        return self.wm.fd

    def file(self, id: UInt64, name: StringSlice) -> String:
        """A window's file in the space: `frame`, `events` or `ctl`."""
        return String(self.path, "/", id, "/", name)

    def _events(mut self, id: UInt64) -> Int:
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                return i
        try:
            self.events.append(File.open(self.file(id, "events"), WRITE | NONBLOCK | CLOSE_ON_EXEC))
        except:
            return -1  # The window is gone.
        self.ids.append(id)
        return len(self.ids) - 1

    def _forget(mut self, id: UInt64):
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                _ = self.ids.pop(i)
                _ = self.events.pop(i)
                return


def fields(line: StringSlice, count: Int) -> Tuple[List[String], String]:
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


def number(text: StringSlice) -> Int:
    """The decimal digits at the start of the text, as an Int."""
    var value = 0
    for byte in text.as_bytes():
        if byte < UInt8(ord("0")) or byte > UInt8(ord("9")):
            break
        value = value * 10 + Int(byte - UInt8(ord("0")))
    return value
