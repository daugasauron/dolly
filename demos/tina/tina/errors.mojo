"""The errors of tina: a system call that failed, as its POSIX error number and what was asked."""

from std.ffi import external_call
from std.sys.info import CompilationTarget

# POSIX error numbers as Dolly's libc has them (WASI's), or Linux's where tina's tests run natively.
comptime _LINUX = CompilationTarget.is_linux()
comptime ENOENT = 2 if _LINUX else 44
comptime EINTR = 4 if _LINUX else 27
comptime EBADF = 9 if _LINUX else 8
comptime EAGAIN = 11 if _LINUX else 6
comptime ENOMEM = 12 if _LINUX else 48
comptime EBUSY = 16 if _LINUX else 10
comptime EINVAL = 22 if _LINUX else 28
comptime EFBIG = 27 if _LINUX else 22
comptime ENOSPC = 28 if _LINUX else 51
comptime EPIPE = 32 if _LINUX else 64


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
