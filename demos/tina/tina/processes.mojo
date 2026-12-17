"""The process's own: how it is asked to end, and whose its terminal's signal keys are."""

from std.ffi import external_call
from std.memory import Pointer

from .errors import SystemError, checked
from .files import File

comptime _SIGPIPE: Int32 = 13
comptime _SIGTERM: Int32 = 15
comptime _ENDING_FD: Int32 = 1023  # The ending pipe's write end, where the handler finds it.
comptime _ISIG: UInt8 = 1  # In termios c_lflag's low byte, at offset 12.


def _ask_end(signal: Int32) abi("C"):
    var byte = UInt8(1)
    _ = external_call["write", Int](_ENDING_FD, Pointer(to=byte), 1)


def _ignore(signal: Int32) abi("C"):
    return


struct Ending(Movable):
    """SIGTERM as a descriptor to poll: readable once the process is asked to end, so that it leaves
    its loop and its values let go (a terminal's keys, the page's leases) rather than end at once.
    A broken pipe (SIGPIPE) ends nothing either: the write fails with EPIPE instead."""

    var read: File

    def __init__(out self) raises SystemError:
        var ends: List[Int32] = [-1, -1]
        _ = checked(Int(external_call["pipe", Int32](ends.unsafe_ptr())), "pipe")
        _ = checked(Int(external_call["dup2", Int32](ends[1], _ENDING_FD)), "dup2")
        _ = external_call["close", Int32](ends[1])
        self.read = File(fd=ends[0])
        _ = external_call["signal", Int](_SIGPIPE, _ignore)
        _ = external_call["signal", Int](_SIGTERM, _ask_end)

    def descriptor(self) -> Int32:
        return self.read.fd


struct Keyboard(Movable):
    """The terminal's signal keys (Ctrl+C) as keys while held, for a program that owns the keyboard
    (a window manager): its windows read them. The terminal's again with the value. Its terminal is
    the first standard descriptor that is one (a background job reads /dev/null); none, nothing."""

    var fd: Int32
    var saved: List[UInt8]  # termios, as tcgetattr gave it.

    def __init__(out self):
        self.fd = -1
        self.saved = List[UInt8](length=64, fill=0)
        for fd in range(3):
            if external_call["isatty", Int32](Int32(fd)) == 1 and external_call["tcgetattr", Int32](Int32(fd), self.saved.unsafe_ptr()) == 0:
                self.fd = Int32(fd)
                break
        if self.fd >= 0:
            var keys = self.saved.copy()
            keys[12] &= ~_ISIG
            _ = external_call["tcsetattr", Int32](self.fd, Int32(0), keys.unsafe_ptr())

    def __deinit__(deinit self):
        if self.fd >= 0:
            _ = external_call["tcsetattr", Int32](self.fd, Int32(0), self.saved.unsafe_ptr())
