"""The window manager wm in Mojo: a desktop's, over /dev/win, its files around the desk (desk.mojo).

It holds the display's lease for the screen and input@0's for its records (read from /dev/input),
reads /dev/win/wm, keeps each window's pixels from its frame file's damaged rows, draws the desk
with aretha into the display's frames, and writes each window's events to its events file. A
title's glyphs come from text.c (stb_truetype), linked in. Usage: wm, until SIGTERM ends it.
"""

from std.ffi import external_call
from std.memory import Pointer
from std.sys import size_of
from std.time import perf_counter_ns

from layout import TileTensor, row_major

from desk import BORDER, TITLE, Desk
from io import O_CLOEXEC, O_NONBLOCK, O_RDONLY, Display, Files, on_signals, open_file, read_rows, wait
from win import Event, fields


def _relabel(mut desk: Desk, index: Int, font: Bool):
    """The window's title glyphs as coverage over its bar: 14 pixels tall, 8 in from the left."""
    ref w = desk.windows[index]
    var width = w.width + 2 * BORDER
    var glyphs = List[UInt8](length=width * TITLE, fill=0)
    if font:
        var title = w.title + "\0"  # A C string.
        external_call["text_coverage", NoneType](
            glyphs.unsafe_ptr(), UInt32(width), UInt32(TITLE), Int32(8), Int32(4), Float32(14), title.unsafe_ptr()
        )
    desk.compositor.write_mask(w.title_mask, glyphs.unsafe_ptr().as_imm())
    w.relabel = False
    desk.touch(index)


def _report(took: List[Int], drawn: List[Int]):
    """How long frames took, and their drawing alone, as the C managers say it when they end."""
    var frames = took.copy()
    var draws = drawn.copy()
    sort(frames)
    sort(draws)
    print(
        "wm:", len(frames), "frames, composing took", Float64(frames[len(frames) // 2]) / 1e6, "ms (median),",
        Float64(frames[len(frames) * 95 // 100]) / 1e6, "ms (95th percentile); drawing", Float64(draws[len(draws) // 2]) / 1e6,
        "ms (median),", Float64(draws[len(draws) * 95 // 100]) / 1e6, "ms (95th percentile)",
    )


def main() raises:
    comptime assert size_of[Event]() == 128, "an input@0 record is 128 bytes"
    on_signals()
    var manager = open_file("/dev/win/wm", O_RDONLY | O_NONBLOCK | O_CLOEXEC)
    var display = Display()
    var input: UInt64 = 0
    if manager < 0 or external_call["dolly_input_acquire", Int32](Pointer(to=input)) != 0:
        raise Error("wm: /dev/win/wm and the input's lease")
    var keys = open_file("/dev/input", O_RDONLY | O_CLOEXEC)
    var desk = Desk(Int(display.surface.width), Int(display.surface.height))
    var files = Files()
    var lines = List[UInt8](length=65536, fill=0)
    var records = List[UInt8](length=64 * 128, fill=0)
    var rows = List[UInt32]()
    var took = List[Int]()  # Each frame, with its wait for the page's frame, in nanoseconds.
    var drawn = List[Int]()  # Each frame's drawing alone.
    var sequence: UInt32 = 0
    var font = external_call["text_open", Int32]() == 0
    if not font:
        print("wm: no font: titles go without text")
    print("wm:", display.surface.width, "x", display.surface.height)
    while True:
        # Idle, it waits for a window's change or a record.
        if wait(manager, keys, -1, desk.dirty())[0]:
            var n = external_call["read", Int](keys, records.unsafe_ptr(), len(records))
            for i in range(max(n, 0) // 128):
                desk.route(records.unsafe_ptr().unsafe_offset(i * 128).unsafe_bitcast[Event]()[].copy())
        while True:
            var n = external_call["read", Int](manager, lines.unsafe_ptr(), len(lines))
            if n <= 0:
                break
            for line in StringSlice(unsafe_from_utf8=Span(lines)[:n]).split("\n"):
                if line.byte_length() == 0:
                    continue
                var id = UInt64(atol(fields(line, 2)[0][1]))
                if line.startswith("damage "):
                    var at = desk.find(id)
                    if at >= 0:
                        var got = read_rows(id, desk.windows[at].width, line, rows)
                        desk.compositor.write_rows(desk.windows[at].image, got[0], got[1], rows.unsafe_ptr().as_imm())
                        desk.damaged(id, got[0], got[1])
                    continue
                if line.startswith("gone "):
                    files.forget(id)
                desk.manage(line)
        for i in range(len(desk.windows)):
            if desk.windows[i].relabel:
                _relabel(desk, i, font)
        if desk.dirty():
            var start = perf_counter_ns()
            var frame = display.frame(desk.width, desk.height)
            if frame.pixels != 0:
                var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=frame.pixels)
                desk.draw(TileTensor(pixels, row_major(Int(frame.height), Int(frame.stride) // 4)))
                drawn.append(perf_counter_ns() - start)
                display.present(frame)
                # The windows are told FRAME once the page has shown it.
                display.wait(sequence)
                took.append(perf_counter_ns() - start)
                if len(took) % 100 == 0:
                    _report(took, drawn)
        files.deliver(desk.outbox)
