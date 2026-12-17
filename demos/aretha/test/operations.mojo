"""aretha's draws on the CPU against a scalar reference (a fill, an image copied and scaled, one over,
a mask, rectangles reaching past the edges, a BGRA premultiplied image copied and over), then a frame's median times of each on the CPU (1600 by
1000: a fill, two windows copied, one over, a thumbnail, twenty rows of glyphs), each drawn over its
own damage."""

from std.testing import assert_equal
from std.time import perf_counter_ns

from aretha import BGRA_PREMULTIPLIED, Compositor, Draw, Rect
from tina.device import Device
from tina.pixels import mask


def reference_over(source: UInt32, target: UInt32) -> UInt32:
    var alpha = source >> 24
    var result: UInt32 = 0
    for shift in range(0, 32, 8):
        var mixed = ((source >> UInt32(shift)) & 0xFF) * alpha + ((target >> UInt32(shift)) & 0xFF) * (255 - alpha) + 128
        result |= (((mixed + (mixed >> 8)) >> 8) & 0xFF) << UInt32(shift)
    return result


def reference_over_premultiplied(source: UInt32, target: UInt32) -> UInt32:
    var rest = 255 - (source >> 24)
    var result: UInt32 = 0
    for shift in range(0, 32, 8):
        var under = ((target >> UInt32(shift)) & 0xFF) * rest + 128
        result |= min(((source >> UInt32(shift)) & 0xFF) + ((under + (under >> 8)) >> 8), 255) << UInt32(shift)
    return result


def check() raises:
    var c = Compositor(64, 48, Device(cpu=True))
    var window = List[UInt32](length=16 * 8, fill_with=lambda (i: Int) -> UInt32: UInt32(0x80000000 + i * 0x010203))
    var glyphs = List[UInt8](length=16 * 4, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 16 % 256))
    var image = c.image(16, 8)
    c.write_rows(image, 0, 8, window.unsafe_ptr().as_imm())
    var glyph = c.mask(16, 4)
    c.write_mask(glyph, glyphs.unsafe_ptr().as_imm())
    # A browser's bitmap: blue in the low byte, red 0x40, green 0x20, blue 0x10, half covered.
    var bitmap = List[UInt32](length=4 * 2, fill=0x80402010)
    var browser = c.image(4, 2, BGRA_PREMULTIPLIED)
    c.write_rows(browser, 0, 2, bitmap.unsafe_ptr().as_imm())
    var draws: List[Draw] = [
        Draw.fill(Rect(0, 0, 64, 48), 0xFF102030),
        Draw.fill(Rect(2, 3, 21, 5), 0xFFAABBCC),
        Draw.image(Rect(30, 10, 16, 8), image),
        Draw.image(Rect(0, 30, 8, 4), image),
        Draw.image(Rect(40, 20, 16, 8), image, opaque=False),
        Draw.mask(Rect(10, 40, 16, 4), glyph, 0xFFF2D45C),
        # Reaching past the left and bottom edges, and the top and right ones.
        Draw.image(Rect(-4, 44, 16, 8), image),
        Draw.fill(Rect(60, -3, 10, 5), 0xFF00FF00),
        Draw.image(Rect(50, 40, 4, 2), browser),
        Draw.image(Rect(56, 40, 4, 2), browser, opaque=False),
    ]
    c.draw(draws, [Rect(0, 0, 64, 48)])
    var screen = List[UInt32](length=64 * 48, fill=0)
    c.read(Rect(0, 0, 64, 48), screen.unsafe_ptr(), 64)
    assert_equal(screen[3 * 64 + 2], 0xFFAABBCC)
    assert_equal(screen[7 * 64 + 22], 0xFFAABBCC)
    assert_equal(screen[7 * 64 + 23], 0xFF102030)
    assert_equal(screen[17 * 64 + 45], window[7 * 16 + 15])
    assert_equal(screen[33 * 64 + 7], window[6 * 16 + 14])
    assert_equal(screen[21 * 64 + 43], reference_over(window[1 * 16 + 3], 0xFF102030))
    assert_equal(screen[40 * 64 + 10], 0xFF102030)
    assert_equal(screen[41 * 64 + 10] & 0xFF, mask[1](SIMD[DType.uint8, 1](0), 0xFFF2D45C, 0xFF102030)[0] & 0xFF)
    assert_equal(screen[42 * 64 + 13], mask[1](SIMD[DType.uint8, 1](glyphs[2 * 16 + 3]), 0xFFF2D45C, 0xFF102030)[0])
    assert_equal(screen[44 * 64 + 0], window[0 * 16 + 4])
    assert_equal(screen[47 * 64 + 11], window[3 * 16 + 15])
    assert_equal(screen[0 * 64 + 63], 0xFF00FF00)
    assert_equal(screen[2 * 64 + 63], 0xFF102030)
    assert_equal(screen[41 * 64 + 53], 0x80102040)
    assert_equal(screen[41 * 64 + 59], reference_over_premultiplied(0x80102040, 0xFF102030))
    print("aretha operations: checks passed")


def median(mut times: List[Int]) -> Int:
    sort(times)
    return times[len(times) // 2]


def bench() raises:
    var c = Compositor(1600, 1000, Device(cpu=True))
    var window = List[UInt32](length=1280 * 800, fill=0x80406080)
    var glyph_bytes = List[UInt8](length=400 * 20, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 7 % 256))
    var image = c.image(1280, 800)
    c.write_rows(image, 0, 800, window.unsafe_ptr().as_imm())
    var glyphs = c.mask(400, 20)
    c.write_mask(glyphs, glyph_bytes.unsafe_ptr().as_imm())
    var background = Draw.fill(Rect(0, 0, 1600, 1000), 0xFF1C1C1C)
    var masks: List[Draw] = [background]
    for r in range(20):
        masks.append(Draw.mask(Rect(200, 300 + 20 * r, 400, 20), glyphs, 0xFFF2D45C))
    var copied: List[Draw] = [background, Draw.image(Rect(40, 62, 1280, 800), image), Draw.image(Rect(70, 92, 1280, 800), image)]
    var over: List[Draw] = [background, Draw.image(Rect(100, 122, 1280, 800), image, opaque=False)]
    var thumb: List[Draw] = [background, Draw.image(Rect(10, 10, 320, 200), image)]
    var frames: List[List[Draw]] = [[background], copied^, over^, thumb^, masks^]
    var damages: List[Rect] = [
        Rect(0, 0, 1600, 1000), Rect(40, 62, 1310, 830), Rect(100, 122, 1280, 800), Rect(10, 10, 320, 200), Rect(200, 300, 400, 400)
    ]
    var times = [List[Int]() for _ in range(5)]
    for frame in range(35):
        for which in range(5):
            var t0 = perf_counter_ns()
            c.draw(frames[which], [damages[which]])
            if frame >= 5:
                times[which].append(perf_counter_ns() - t0)
    var check = UInt32(0)
    c.read(Rect(101, 123, 1, 1), Pointer(to=check), 1)
    print(
        "aretha operations (us, median): fill", median(times[0]) // 1000, "copy2", median(times[1]) // 1000,
        "over", median(times[2]) // 1000, "thumb", median(times[3]) // 1000, "masks", median(times[4]) // 1000,
        "check", check,
    )


def main() raises:
    check()
    bench()
