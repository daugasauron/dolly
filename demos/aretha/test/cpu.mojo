"""The CPU operations of aretha against a scalar reference, then a frame's median times (1600 by 1000:
a fill, two windows copied, one over, a thumbnail, twenty rows of glyphs)."""

from std.testing import assert_equal
from std.time import perf_counter_ns

from layout import TileTensor, row_major

import aretha.cpu as cpu
from aretha import Rect
from aretha.pixels import mask, over


def reference_over(source: UInt32, target: UInt32) -> UInt32:
    var alpha = source >> 24
    var result: UInt32 = 0
    for shift in range(0, 32, 8):
        var mixed = ((source >> UInt32(shift)) & 0xFF) * alpha + ((target >> UInt32(shift)) & 0xFF) * (255 - alpha) + 128
        result |= (((mixed + (mixed >> 8)) >> 8) & 0xFF) << UInt32(shift)
    return result


def check() raises:
    var screen = List[UInt32](length=64 * 48, fill=0xFF102030)
    var target = TileTensor(screen.unsafe_ptr(), row_major(48, 64))
    var window = List[UInt32](length=16 * 8, fill_with=lambda (i: Int) -> UInt32: UInt32(0x80000000 + i * 0x010203))
    var source = TileTensor(window.unsafe_ptr(), row_major(8, 16)).as_imm()
    cpu.fill(target, Rect(2, 3, 21, 5), 0xFFAABBCC)
    assert_equal(screen[3 * 64 + 2], 0xFFAABBCC)
    assert_equal(screen[7 * 64 + 22], 0xFFAABBCC)
    assert_equal(screen[7 * 64 + 23], 0xFF102030)
    cpu.blit(target, Rect(30, 10, 16, 8), source)
    assert_equal(screen[17 * 64 + 45], window[7 * 16 + 15])
    cpu.blit(target, Rect(0, 30, 8, 4), source)
    assert_equal(screen[33 * 64 + 7], window[6 * 16 + 14])
    cpu.over(target, Rect(40, 20, 16, 8), source)
    assert_equal(screen[21 * 64 + 43], reference_over(window[1 * 16 + 3], 0xFF102030))
    var glyphs = List[UInt8](length=16 * 4, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 16 % 256))
    cpu.mask(target, Rect(10, 40, 16, 4), TileTensor(glyphs.unsafe_ptr(), row_major(4, 16)).as_imm(), 0xFFF2D45C)
    assert_equal(screen[40 * 64 + 10], 0xFF102030)
    assert_equal(screen[41 * 64 + 10] & 0xFF, mask[1](SIMD[DType.uint8, 1](0), 0xFFF2D45C, 0xFF102030)[0] & 0xFF)
    # Reaching past the left and bottom edges: the rows and columns inside, from the source's match.
    cpu.blit(target, Rect(-4, 44, 16, 8), source)
    assert_equal(screen[44 * 64 + 0], window[0 * 16 + 4])
    assert_equal(screen[47 * 64 + 11], window[3 * 16 + 15])
    cpu.fill(target, Rect(60, -3, 10, 5), 0xFF00FF00)
    assert_equal(screen[0 * 64 + 63], 0xFF00FF00)
    assert_equal(screen[2 * 64 + 63], 0xFF102030)
    print("aretha cpu: checks passed")


def median(mut times: List[Int]) -> Int:
    sort(times)
    return times[len(times) // 2]


def bench():
    var screen = List[UInt32](length=1600 * 1000, fill=0)
    var target = TileTensor(screen.unsafe_ptr(), row_major(1000, 1600))
    var window = List[UInt32](length=1280 * 800, fill=0x80406080)
    var source = TileTensor(window.unsafe_ptr(), row_major(800, 1280)).as_imm()
    var glyph_bytes = List[UInt8](length=400 * 20, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 7 % 256))
    var glyphs = TileTensor(glyph_bytes.unsafe_ptr(), row_major(20, 400)).as_imm()
    var times = [List[Int]() for _ in range(5)]
    for frame in range(35):
        var t0 = perf_counter_ns()
        cpu.fill(target, Rect(0, 0, 1600, 1000), 0xFF1C1C1C)
        var t1 = perf_counter_ns()
        for w in range(2):
            cpu.blit(target, Rect(40 + 30 * w, 62 + 30 * w, 1280, 800), source)
        var t2 = perf_counter_ns()
        cpu.over(target, Rect(100, 122, 1280, 800), source)
        var t3 = perf_counter_ns()
        cpu.blit(target, Rect(10, 10, 320, 200), source)
        var t4 = perf_counter_ns()
        for r in range(20):
            cpu.mask(target, Rect(200, 300 + 20 * r, 400, 20), glyphs, 0xFFF2D45C)
        var t5 = perf_counter_ns()
        if frame >= 5:
            times[0].append(t1 - t0)
            times[1].append(t2 - t1)
            times[2].append(t3 - t2)
            times[3].append(t4 - t3)
            times[4].append(t5 - t4)
    print(
        "aretha cpu (us, median): fill", median(times[0]) // 1000, "copy2", median(times[1]) // 1000,
        "over", median(times[2]) // 1000, "thumb", median(times[3]) // 1000, "masks", median(times[4]) // 1000,
        "check", screen[123 * 1600 + 101],
    )
    _ = screen^
    _ = window^
    _ = glyph_bytes^


def main() raises:
    check()
    bench()
