"""The bindings of tina that run anywhere: files (open, read and write, at offsets, poll), a failed call's
SystemError, /dev/win/wm's lines as changes, and a record's layout. /dev/win and /dev/clip
themselves are Dolly's: demos/cher's browser tests use them."""

from std.sys import size_of
from std.testing import assert_equal, assert_false, assert_true

from tina import (
    CREATE, DAMAGE, ENOENT, GONE, NEW, POLL_IN, READ, READ_WRITE, STATE, TRUNCATE, File, PollFd, Record,
    SystemError, change, poll,
)
from tina.leases import fit


def main() raises:
    var path = "/tmp/tina-bindings-test"
    var file = File.open(path, READ_WRITE | CREATE | TRUNCATE)
    assert_equal(file.write("hello, tina".as_bytes()), 11)
    _ = file.write_at("T".as_bytes(), 7)
    var got = List[UInt8](length=32, fill=0)
    assert_equal(file.read_at(Span(got), 0), 11)
    assert_equal(String(from_utf8_lossy=Span(got)[:11]), "hello, Tina")
    assert_equal(file.read(Span(got)), 0)  # At its end.
    var ready: List[PollFd] = [PollFd(file.fd, POLL_IN, 0)]
    assert_equal(poll(Span(ready), 0), 1)
    assert_true(ready[0].revents & POLL_IN != 0)
    _ = file^  # Open until here: a value ends at its last use.

    var failed = 0
    try:
        _ = File.open("/tmp/tina-no-such-directory/file", READ)
    except e:
        failed = e.errno
    assert_equal(failed, ENOENT)

    var opened = change("new 7 640 480 1 text 0 a title with spaces").value().copy()
    assert_equal(opened.kind, NEW)
    assert_equal(opened.id, 7)
    assert_equal(opened.width, 640)
    assert_true(opened.fill)
    assert_equal(opened.cursor, "text")
    assert_equal(opened.title, "a title with spaces")
    assert_equal(change("new 8 64 64 0 default 4294967297 surfaced").value().surface, 4294967297)
    var state = change("ctl 7 800 600 0 default 0 ").value().copy()
    assert_equal(state.kind, STATE)
    assert_false(state.fill)
    assert_equal(state.title, "")
    var damaged = change("damage 7 10 20 30 40").value().copy()
    assert_equal(damaged.kind, DAMAGE)
    assert_equal(damaged.x, 10)
    assert_equal(damaged.height, 40)
    assert_equal(change("gone 7").value().kind, GONE)
    assert_false(Bool(change("raise 7")))

    assert_equal(size_of[Record](), 128)
    var record = Record.of(6, 1, 3, 4)
    record.a = 2
    var words = Pointer(to=record).unsafe_bitcast[UInt32]()
    assert_equal(words[unsafe_offset=6], 2)  # The contact, input@0's reserved[0].

    # A canvas larger than the display's largest screen fits it, its shape and scale kept: an
    # iPhone's at scale 3 (393 by 852 CSS pixels), a tall one at scale 1; one that fits is kept.
    var phone = Record.of_resize(1179, 2556, 3000)
    fit(phone)
    assert_equal(phone.x, 1062)
    assert_equal(phone.y, 2304)
    assert_equal(phone.scale(), 2704)
    var tall = Record.of_resize(1000, 2600, 1000)
    fit(tall)
    assert_equal(tall.x, 886)
    assert_equal(tall.y, 2304)
    assert_equal(tall.scale(), 886)
    var wide = Record.of_resize(8192, 2000, 2000)
    fit(wide)
    assert_equal(wide.x, 4096)
    assert_equal(wide.y, 1000)
    assert_equal(wide.scale(), 1000)
    var fits = Record.of_resize(1082, 2202, 2625)
    fit(fits)
    assert_equal(fits.y, 2202)
    assert_equal(fits.scale(), 2625)
    print("tina bindings: checks passed")
