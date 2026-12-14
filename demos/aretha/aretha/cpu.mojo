"""The operations of aretha on the CPU: each row a SIMD vector at a time, in one thread.

A rectangle may reach past the target's edges: only the part inside it is drawn, from the matching
part of the source.
"""

from std.algorithm import vectorize
from std.memory import unsafe_memcpy
from std.sys import simd_width_of

from layout import Coord, ImmTileTensor, MutTileTensor, TensorLayout

from .pixels import Pixels, Rect, mask as mask_pixels, over as over_pixels

comptime _width = simd_width_of[DType.uint32]()


def visible[LT: TensorLayout](target: MutTileTensor[DType.uint32, LT, _], rect: Rect) -> Rect:
    """The part of the rectangle inside the target."""
    comptime assert target.flat_rank == 2
    var left = max(rect.x, 0)
    var top = max(rect.y, 0)
    var right = min(rect.x + rect.width, Int(target.dim[1]()))
    var bottom = min(rect.y + rect.height, Int(target.dim[0]()))
    return Rect(left, top, max(right - left, 0), max(bottom - top, 0))


def fill[
    LT: TensorLayout
](target: MutTileTensor[DType.uint32, LT, _], rect: Rect, colour: UInt32):
    """The rectangle in one colour."""
    comptime assert target.flat_rank == 2
    var shown = visible(target, rect)
    for y in range(shown.y, shown.y + shown.height):

        def column[width: Int](x: Int) {imm target, imm shown, imm y, imm colour}:
            target.store[width=width](Coord(y, shown.x + x), Pixels[width](colour))

        vectorize[_width](shown.width, column)


def blit[
    LT: TensorLayout, SL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    source: ImmTileTensor[DType.uint32, SL, _],
):
    """The source scaled into the rectangle, each pixel the nearest; copied where of its size."""
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    var source_height = Int(source.dim[0]())
    var source_width = Int(source.dim[1]())
    var shown = visible(target, rect)
    var skipped = shown.x - rect.x
    for y in range(shown.y, shown.y + shown.height):
        var from_y = (y - rect.y) * source_height // rect.height
        if rect.width == source_width:
            unsafe_memcpy(
                dest=target.ptr_at_offset(Coord(y, shown.x)),
                src=source.ptr_at_offset(Coord(from_y, skipped)),
                count=shown.width,
            )
            continue

        def scale[width: Int](x: Int) {imm target, imm source, imm rect, imm shown, imm y, imm from_y, imm skipped, imm source_width}:
            var pixels = Pixels[width](0)
            comptime for lane in range(width):
                pixels[lane] = rebind[UInt32](source[from_y, (skipped + x + lane) * source_width // rect.width])
            target.store[width=width](Coord(y, shown.x + x), pixels)

        vectorize[_width](shown.width, scale)


def over[
    LT: TensorLayout, SL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    source: ImmTileTensor[DType.uint32, SL, _],
):
    """The source, of the rectangle's size, over the target by its alpha."""
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    var shown = visible(target, rect)
    for y in range(shown.y, shown.y + shown.height):

        def blend[width: Int](x: Int) {imm target, imm source, imm rect, imm shown, imm y}:
            var at = Coord(y, shown.x + x)
            var from_at = Coord(y - rect.y, shown.x - rect.x + x)
            target.store[width=width](
                at, over_pixels(source.load[width=width](from_at), target.load[width=width](at))
            )

        vectorize[_width](shown.width, blend)


def mask[
    LT: TensorLayout, CL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    coverage: ImmTileTensor[DType.uint8, CL, _],
    colour: UInt32,
):
    """The colour over the target as far as the coverage, of the rectangle's size, covers it."""
    comptime assert target.flat_rank == 2 and coverage.flat_rank == 2
    var shown = visible(target, rect)
    for y in range(shown.y, shown.y + shown.height):

        def paint[width: Int](x: Int) {imm target, imm coverage, imm rect, imm shown, imm y, imm colour}:
            var at = Coord(y, shown.x + x)
            var from_at = Coord(y - rect.y, shown.x - rect.x + x)
            target.store[width=width](
                at, mask_pixels(coverage.load[width=width](from_at), colour, target.load[width=width](at))
            )

        vectorize[_width](shown.width, paint)
