"""The phone shell in Mojo: a phone's window manager over /dev/win, its files around its desk
(shell.mojo).

It holds the display's lease, input@0's and touch@0's (their records read from /dev/input and
/dev/touch), shows Back on the page's bar, reads /dev/win/wm, keeps each window's pixels from its
frame file's damaged rows, draws with aretha into the display's frames, and writes each window's
events to its events file. Usage: phone-shell, until SIGTERM ends it.
"""

from std.ffi import external_call
from std.memory import Pointer
from std.sys import size_of
from std.time import perf_counter_ns

from layout import TileTensor, row_major

from io import O_CLOEXEC, O_NONBLOCK, O_RDONLY, Display, Files, on_signals, open_file, read_rows, report, wait
from shell import Shell
from win import Event, Touch, fields


def main() raises:
    comptime assert size_of[Event]() == 128, "an input@0 record is 128 bytes"
    comptime assert size_of[Touch]() == 32, "a touch@0 record is 32 bytes"
    on_signals()
    var manager = open_file("/dev/win/wm", O_RDONLY | O_NONBLOCK | O_CLOEXEC)
    var display = Display()
    var input: UInt64 = 0
    var fingers: UInt64 = 0
    if (
        manager < 0
        or external_call["dolly_input_acquire", Int32](Pointer(to=input)) != 0
        or external_call["dolly_touch_acquire", Int32](Pointer(to=fingers)) != 0
    ):
        raise Error("phone-shell: /dev/win/wm and the input's and touch's leases")
    var keys = open_file("/dev/input", O_RDONLY | O_CLOEXEC)
    var touches = open_file("/dev/touch", O_RDONLY | O_CLOEXEC)
    # Back on the page's bar, beside its Keyboard, for a phone whose own back gesture is the browser's.
    var back = String("Back\0")
    var labels = [back.unsafe_ptr()]
    _ = external_call["dolly_touch_buttons", Int32](fingers, labels.unsafe_ptr(), Int(1))
    var shell = Shell(Int(display.surface.width), Int(display.surface.height))
    var files = Files()
    var lines = List[UInt8](length=65536, fill=0)
    var records = List[UInt8](length=64 * 128, fill=0)
    var rows = List[UInt32]()
    var took = List[Int]()  # Each frame, with its wait for the page's frame, in nanoseconds.
    var drawn = List[Int]()  # Each frame's drawing alone.
    var sequence: UInt32 = 0
    print("phone-shell:", display.surface.width, "x", display.surface.height)
    while True:
        # Idle, it waits for a window's change, a key or a finger.
        var ready = wait(manager, keys, touches, shell.dirty())
        if ready[1]:
            var n = external_call["read", Int](touches, records.unsafe_ptr(), len(records))
            for i in range(max(n, 0) // 32):
                shell.touch(records.unsafe_ptr().unsafe_offset(i * 32).unsafe_bitcast[Touch]()[].copy())
        if ready[0]:
            var n = external_call["read", Int](keys, records.unsafe_ptr(), len(records))
            for i in range(max(n, 0) // 128):
                shell.key(records.unsafe_ptr().unsafe_offset(i * 128).unsafe_bitcast[Event]()[].copy())
        while True:
            var n = external_call["read", Int](manager, lines.unsafe_ptr(), len(lines))
            if n <= 0:
                break
            for line in StringSlice(unsafe_from_utf8=Span(lines)[:n]).split("\n"):
                if line.byte_length() == 0:
                    continue
                var id = UInt64(atol(fields(line, 2)[0][1]))
                if line.startswith("damage "):
                    var at = shell.find(id)
                    var image = shell.apps[at].image if at >= 0 else -1
                    var width = shell.apps[at].width if at >= 0 else 0
                    if at < 0 and len(shell.home) != 0 and shell.home[0].id == id:
                        image = shell.home[0].image
                        width = shell.home[0].width
                    if image >= 0:
                        var got = read_rows(id, width, line, rows)
                        shell.compositor.write_rows(image, got[0], got[1], rows.unsafe_ptr().as_imm())
                        shell.damaged(id, got[0], got[1])
                    continue
                if line.startswith("gone "):
                    files.forget(id)
                shell.manage(line)
        if shell.dirty():
            var start = perf_counter_ns()
            var frame = display.frame(shell.width, shell.height)
            if frame.pixels != 0:
                var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=frame.pixels)
                shell.draw(TileTensor(pixels, row_major(Int(frame.height), Int(frame.stride) // 4)))
                drawn.append(perf_counter_ns() - start)
                display.present(frame)
                # The windows are told FRAME once the page has shown it.
                display.wait(sequence)
                took.append(perf_counter_ns() - start)
                if len(took) % 100 == 0:
                    report("phone-shell", took, drawn)
        files.deliver(shell.outbox)
