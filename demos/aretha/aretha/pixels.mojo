"""What the operations of aretha do to `width` pixels at once.

A pixel is 32-bit RGBA: red in the low byte, straight alpha in the high one. The CPU launcher calls
these a SIMD vector at a time, the GPU's kernels one pixel a thread (width 1).
"""


@fieldwise_init
struct Rect(TrivialRegisterPassable, Writable):
    """A rectangle of pixels: its left, top, width and height."""

    var x: Int
    var y: Int
    var width: Int
    var height: Int


comptime Pixels[width: Int] = SIMD[DType.uint32, width]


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
def mask[
    width: Int
](coverage: SIMD[DType.uint8, width], colour: UInt32, target: Pixels[width]) -> Pixels[width]:
    """The colour over the target as far as each pixel is covered (a glyph, an edge)."""
    var alpha = coverage.cast[DType.uint32]() * (colour >> 24) + 128
    return mix(Pixels[width](colour | 0xFF000000), target, (alpha + (alpha >> 8)) >> 8)
