"""Pixels, `width` of them at once: what a kernel does to them, and the rectangles they lie in.

A pixel is 32-bit RGBA: red in the low byte, straight alpha in the high one. A kernel's call on a
row's `width` neighbours (`tina.device`) works on them as one SIMD vector: the CPU's lanes, or one
pixel a thread (width 1) on an accelerator. Some of a call's lanes may lie outside what it draws
(`Lanes`, which do): `load`, `gather` and `store` touch only those that do.
"""

from std.math import iota
from std.sys.intrinsics import masked_load, masked_store


@fieldwise_init
struct Rect(TrivialRegisterPassable, Writable):
    """A rectangle of pixels: its left, top, width and height."""

    var x: Int
    var y: Int
    var width: Int
    var height: Int


comptime Pixels[width: Int] = SIMD[DType.uint32, width]
comptime Lanes[width: Int] = SIMD[DType.bool, width]
"""Which of a call's lanes a step applies to."""
comptime Columns[width: Int] = SIMD[DType.int32, width]
"""A call's lanes' columns (or any position along a row)."""


@always_inline
def columns[width: Int](first: Int) -> Columns[width]:
    """The lanes' columns from `first`: first, first + 1, ..."""
    return iota[DType.int32, width](Int32(first))


@always_inline
def load[width: Int](words: Pointer[UInt32, _], at: Int, inside: Lanes[width]) -> Pixels[width]:
    """The words from `at` on where `inside`, 0 elsewhere (never read)."""
    comptime if width == 1:
        return words.unsafe_offset(at)[] if inside[0] else 0
    else:
        # Whole where every lane is inside: WebAssembly has no masked loads, each lane a branch.
        if inside.reduce_and():
            return words.unsafe_offset(at).unsafe_load[width=width]()
        return masked_load[width](words.unsafe_offset(at), inside, Pixels[width](0))


@always_inline
def gather[width: Int](words: Pointer[UInt32, _], at: Columns[width], inside: Lanes[width]) -> Pixels[width]:
    """Each lane's word at its own place where `inside`, 0 elsewhere (never read)."""
    comptime if width == 1:
        return words.unsafe_offset(Int(at[0]))[] if inside[0] else 0
    else:
        return words.unsafe_gather(at, inside, Pixels[width](0))


@always_inline
def load_bytes[width: Int](words: Pointer[UInt32, _], at: Int, inside: Lanes[width]) -> SIMD[DType.uint8, width]:
    """The bytes from byte `at` on where `inside`, 0 elsewhere; bytes kept four a word, the first in
    the low byte (an accelerator may load no single bytes). The `width` bytes are read in one load,
    the lanes outside too: the words keep `width` bytes readable either side of what lies inside."""
    comptime if width == 1:
        return ((words.unsafe_offset(at >> 2)[] >> UInt32((at & 3) * 8)) & 0xFF).cast[DType.uint8]() if inside[0] else 0
    else:
        return inside.select(words.unsafe_bitcast[UInt8]().unsafe_offset(at).unsafe_load[width=width](), SIMD[DType.uint8, width](0))


@always_inline
def store[width: Int](words: MutPointer[UInt32, _], at: Int, value: Pixels[width], inside: Lanes[width]):
    """The value's lanes into the words from `at` on, where `inside` only."""
    comptime if width == 1:
        if inside[0]:
            words.unsafe_offset(at)[] = value[0]
    else:
        if inside.reduce_and():
            words.unsafe_offset(at).unsafe_store[width=width](value)
        else:
            masked_store[width](value, words.unsafe_offset(at), inside)


@inline(.always)
def mix[
    width: Int
](source: Pixels[width], target: Pixels[width], alpha: Pixels[width]) -> Pixels[width]:
    """Each channel of the source by alpha (0 to 255) and of the target by the rest."""
    var rest = 255 - alpha
    var result = Pixels[width](0)
    comptime for shift in range(0, 32, 8):
        comptime by = Pixels[width](shift)
        var mixed = ((source >> by) & 0xFF) * alpha + ((target >> by) & 0xFF) * rest + 128
        result |= (((mixed + (mixed >> 8)) >> 8) & 0xFF) << by
    return result


@inline(.always)
def over[width: Int](source: Pixels[width], target: Pixels[width]) -> Pixels[width]:
    """The source over the target, by the source's alpha."""
    return mix(source, target, source >> 24)


@inline(.always)
def over_premultiplied[width: Int](source: Pixels[width], target: Pixels[width]) -> Pixels[width]:
    """The source, its channels already times its alpha, over the target: each channel the source's
    plus the target's by the rest of the alpha."""
    var rest = 255 - (source >> 24)
    var result = Pixels[width](0)
    comptime for shift in range(0, 32, 8):
        comptime by = Pixels[width](shift)
        var under = ((target >> by) & 0xFF) * rest + 128
        var channel = ((source >> by) & 0xFF) + ((under + (under >> 8)) >> 8)
        result |= min(channel, Pixels[width](255)) << by
    return result


@inline(.always)
def swap_red_blue[width: Int](pixels: Pixels[width]) -> Pixels[width]:
    """BGRA as RGBA, or RGBA as BGRA: the first and third bytes swapped."""
    return (pixels & 0xFF00FF00) | ((pixels & 0xFF) << 16) | ((pixels >> 16) & 0xFF)


@inline(.always)
def mask[
    width: Int
](coverage: SIMD[DType.uint8, width], colour: UInt32, target: Pixels[width]) -> Pixels[width]:
    """The colour over the target as far as each pixel is covered (a glyph, an edge)."""
    var alpha = coverage.cast[DType.uint32]() * (colour >> 24) + 128
    return mix(Pixels[width](colour | 0xFF000000), target, (alpha + (alpha >> 8)) >> 8)


def intersect(a: Rect, b: Rect) -> Rect:
    var left = max(a.x, b.x)
    var top = max(a.y, b.y)
    var right = min(a.x + a.width, b.x + b.width)
    var bottom = min(a.y + a.height, b.y + b.height)
    return Rect(left, top, max(right - left, 0), max(bottom - top, 0))


def contains(outer: Rect, inner: Rect) -> Bool:
    return (
        inner.x >= outer.x and inner.y >= outer.y
        and inner.x + inner.width <= outer.x + outer.width
        and inner.y + inner.height <= outer.y + outer.height
    )


def merged(rects: List[Rect]) -> List[Rect]:
    """The rectangles, each that overlaps or touches another joined with it into their bounds."""
    var out = List[Rect]()
    for r in rects:
        if r.width > 0 and r.height > 0:
            out.append(r)
    var joined = True
    while joined:
        joined = False
        for i in range(len(out)):
            for j in range(i + 1, len(out)):
                ref a = out[i]
                ref b = out[j]
                if a.x <= b.x + b.width and b.x <= a.x + a.width and a.y <= b.y + b.height and b.y <= a.y + a.height:
                    var left = min(a.x, b.x)
                    var top = min(a.y, b.y)
                    out[i] = Rect(left, top, max(a.x + a.width, b.x + b.width) - left, max(a.y + a.height, b.y + b.height) - top)
                    _ = out.pop(j)
                    joined = True
                    break
            if joined:
                break
    return out^
