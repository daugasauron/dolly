"""The process's own: how it ends."""

from std.ffi import external_call

comptime _SIGPIPE: Int32 = 13
comptime _SIGTERM: Int32 = 15


def _end(signal: Int32) abi("C"):
    external_call["_exit", NoneType](Int32(0))


def _ignore(signal: Int32) abi("C"):
    return


def end_on_terminate():
    """SIGTERM ends the process at once (status 0); a broken pipe (SIGPIPE) does not end it, its
    write fails with EPIPE instead: a manager's window gone takes no records."""
    _ = external_call["signal", Int](_SIGPIPE, _ignore)
    _ = external_call["signal", Int](_SIGTERM, _end)
