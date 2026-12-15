"""The window system's records for the managers in Mojo, as win.h and dolly/input.h and
dolly/touch.h lay them out, and the lines of /dev/win/wm."""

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
comptime BACK: UInt32 = 66
comptime SHOWN: UInt32 = 67
comptime INSETS: UInt32 = 68
# touch@0's phases (dolly/touch-abi.h).
comptime DOWN: UInt32 = 1
comptime MOVE: UInt32 = 2
comptime UP: UInt32 = 3
comptime CANCEL: UInt32 = 4
comptime BUTTON: UInt32 = 5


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


@fieldwise_init
struct Touch(Copyable, Movable):
    """A touch@0 record: 32 bytes, as dolly/touch.h lays it out."""

    var id: UInt32
    var phase: UInt32
    var x: Int32
    var y: Int32
    var pressure: UInt32
    var dropped: UInt32
    var time: UInt32
    var lease: UInt32


def number(text: StringSlice) -> Int:
    """The decimal digits at the start of the text (a field of /dev/win/wm's lines), as an Int."""
    var value = 0
    for byte in text.as_bytes():
        if byte < UInt8(ord("0")) or byte > UInt8(ord("9")):
            break
        value = value * 10 + Int(byte - UInt8(ord("0")))
    return value
