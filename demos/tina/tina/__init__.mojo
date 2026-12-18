"""The library tina, version 0: Dolly's library for Mojo programs.

So far its bindings to Dolly:
- files by descriptor and poll (`files`);
- windows as files, a program's and a manager's (`windows`, /dev/win's contract v0);
- the clipboard file (`clip`);
- the page's leases a manager holds (`leases`);
- how the process is asked to end, and whose its terminal's signal keys are (`processes`).
Its compute kernels come later.

A library, not a program. Each function's contract is its documentation, and holds while the
version does; additions keep every signature, and a change of meaning is a new version. A failed
call raises `SystemError`, its errno and the operation.
"""

comptime VERSION = 0

from .clip import CLIP_CAPACITY, read_clip, write_clip
from .errors import EAGAIN, EBUSY, EINTR, EINVAL, ENOENT, EPIPE, SystemError
from .files import (
    APPEND, CLOSE_ON_EXEC, CREATE, NONBLOCK, POLL_HANG_UP, POLL_IN, POLL_OUT, READ, READ_WRITE, TRUNCATE, WRITE,
    File, PollFd, poll,
)
from .processes import Ending, Keyboard, Told
from .windows import (
    CAPTURE, CAPTURED, CLOSE, CONTROL, DAMAGE, DROPPED, FOCUS, FRAME, GONE, KEY, MOTION, MOVE, NEW, POINTER, PRESS,
    PRIMARY, RELEASE, REPEAT, RESIZE, SCROLL, SHOWN, STATE, TEXT, Change, Manager, Record, Sent, Space, Window, change,
    read_records, space,
)
