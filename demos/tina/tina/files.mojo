"""Files by descriptor: open, read and write, at an offset too, and poll.

A `File` owns its descriptor and closes it when it is destroyed. Reads return the bytes read, 0 at
the end of a file; a nonblocking descriptor with nothing to read raises `SystemError` with `EAGAIN`.
"""

from std.ffi import external_call

from .errors import EINTR, SystemError, checked, errno

comptime READ: Int32 = 0
comptime WRITE: Int32 = 1
comptime READ_WRITE: Int32 = 2
comptime CREATE: Int32 = 0o100
comptime TRUNCATE: Int32 = 0o1000
comptime APPEND: Int32 = 0o2000
comptime NONBLOCK: Int32 = 0o4000
comptime CLOSE_ON_EXEC: Int32 = 0o2000000

comptime POLL_IN: Int16 = 1  # Readable.
comptime POLL_OUT: Int16 = 4  # Writable.
comptime POLL_HANG_UP: Int16 = 16


struct File(Movable):
    """An open file's descriptor, closed with the File."""

    var fd: Int32

    def __init__(out self, *, fd: Int32):
        """A descriptor this File now owns."""
        self.fd = fd

    @staticmethod
    def open(path: StringSlice, flags: Int32, mode: Int = 0o644) raises SystemError -> File:
        """The file at `path`, opened with `flags` (READ, WRITE or READ_WRITE, and CREATE, TRUNCATE,
        APPEND, NONBLOCK, CLOSE_ON_EXEC); `mode`, its permissions where CREATE makes it."""
        var c = String(path) + "\0"
        # openat, not open, which Mojo declares otherwise. Variadic: its mode by a pointer on Wasm.
        var fd = external_call["openat", Int32](Int32(-100), c.unsafe_ptr(), flags, mode)
        return File(fd=Int32(checked(Int(fd), "open")))

    def __deinit__(deinit self):
        if self.fd >= 0:
            _ = external_call["close", Int32](self.fd)

    def read(self, buffer: Span[mut=True, UInt8, _]) raises SystemError -> Int:
        """Bytes read into the buffer, at most its length."""
        return checked(external_call["read", Int](self.fd, buffer.unsafe_ptr(), len(buffer)), "read")

    def read_at(self, buffer: Span[mut=True, UInt8, _], offset: Int) raises SystemError -> Int:
        """Bytes read from `offset` into the buffer, the file's position unmoved."""
        return checked(external_call["pread", Int](self.fd, buffer.unsafe_ptr(), len(buffer), offset), "pread")

    def write(self, bytes: Span[UInt8, _]) raises SystemError -> Int:
        """Bytes written, at most the span's."""
        return checked(external_call["write", Int](self.fd, bytes.unsafe_ptr(), len(bytes)), "write")

    def write_at(self, bytes: Span[UInt8, _], offset: Int) raises SystemError -> Int:
        """Bytes written at `offset`, the file's position unmoved."""
        return checked(external_call["pwrite", Int](self.fd, bytes.unsafe_ptr(), len(bytes), offset), "pwrite")


@fieldwise_init
struct PollFd(Copyable, Movable, TrivialRegisterPassable):
    """A descriptor to wait on, as struct pollfd: the events asked for, and those that came."""

    var fd: Int32
    var events: Int16
    var revents: Int16


def poll(fds: Span[mut=True, PollFd, _], timeout_ms: Int) raises SystemError -> Int:
    """Waits until one of the descriptors has an event it asked for, or `timeout_ms` passed (-1:
    no limit, 0: none); each one's `revents` then says. The number of descriptors with events: 0
    also where a signal ended the wait (EINTR), so that its handler's effect is seen next."""
    for i in range(len(fds)):
        fds[i].revents = 0
    var ready = Int(external_call["poll", Int32](fds.unsafe_ptr(), len(fds), Int32(timeout_ms)))
    if ready < 0 and errno() == EINTR:
        return 0
    return checked(ready, "poll")
