"""Dolly's clipboard as a file, /dev/clip: text, at most 262,144 bytes of UTF-8. Any program reads
or writes it; a user's paste puts the browser's text there first, then sends the paste chord's keys
to the focused window, which reads it."""

from .errors import SystemError
from .files import CLOSE_ON_EXEC, READ, WRITE, File

comptime CLIP_CAPACITY = 262144


def read_clip() raises SystemError -> String:
    """The clipboard's text."""
    var file = File.open("/dev/clip", READ | CLOSE_ON_EXEC)
    var text = List[UInt8](length=CLIP_CAPACITY, fill=0)
    var length = 0
    while length < CLIP_CAPACITY:
        var got = file.read(Span(text)[length:])
        if got == 0:
            break
        length += got
    return String(from_utf8_lossy=Span(text)[:length])


def write_clip(text: StringSlice) raises SystemError:
    """The text the clipboard's, which the page offers to the browser's clipboard while the user acts
    on the page (EFBIG past CLIP_CAPACITY)."""
    var file = File.open("/dev/clip", WRITE | CLOSE_ON_EXEC)
    var bytes = text.as_bytes()
    var written = 0
    while written < len(bytes):
        written += file.write(bytes[written:])
