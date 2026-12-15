"""The errors of tina: a system call that failed, as its POSIX error number and what was asked."""

from std.ffi import external_call

comptime ENOENT = 2
comptime EINTR = 4
comptime EBADF = 9
comptime EAGAIN = 11
comptime ENOMEM = 12
comptime EBUSY = 16
comptime EINVAL = 22
comptime EFBIG = 27
comptime ENOSPC = 28
comptime EPIPE = 32


@fieldwise_init
struct SystemError(TrivialRegisterPassable, Writable):
    """A system call failed: `errno` is its error number (`ENOENT`, `EAGAIN`, ...), `operation`
    the call (`open`, `read`, ...)."""

    var errno: Int
    var operation: StaticString

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.operation, ": error ", self.errno)


def errno() -> Int:
    """The calling thread's errno, as the last failed call left it."""
    return Int(external_call["__errno_location", Pointer[Int32, MutAnyOrigin]]()[])


def checked(result: Int, operation: StaticString) raises SystemError -> Int:
    """The result of a call that returns -1 and sets errno on failure."""
    if result < 0:
        raise SystemError(errno(), operation)
    return result
