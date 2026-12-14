"""The operations of aretha on the CPU: each row a SIMD vector at a time, in one thread."""

from std.algorithm import vectorize
from std.memory import unsafe_memcpy
from std.sys import simd_width_of

from layout import Coord, ImmTileTensor, MutTileTensor, TensorLayout

from .pixels import Pixels, Rect, mask as mask_pixels, over as over_pixels

comptime _width = simd_width_of[DType.uint32]()


def fill[
    LT: TensorLayout
](target: MutTileTensor[DType.uint32, LT, _], rect: Rect, colour: UInt32):
    """The rectangle in one colour."""
    comptime assert target.flat_rank == 2
    for y in range(rect.y, rect.y + rect.height):

        def column[width: Int](x: Int) {imm target, imm rect, imm y, imm colour}:
            target.store[width=width](Coord(y, rect.x + x), Pixels[width](colour))

        vectorize[_width](rect.width, column)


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
    for y in range(rect.height):
        var from_y = y * source_height // rect.height
        if rect.width == source_width:
            unsafe_memcpy(
                dest=target.ptr_at_offset(Coord(rect.y + y, rect.x)),
                src=source.ptr_at_offset(Coord(from_y, 0)),
                count=rect.width,
            )
            continue

        def scale[width: Int](x: Int) {imm target, imm source, imm rect, imm y, imm from_y, imm source_width}:
            var pixels = Pixels[width](0)
            comptime for lane in range(width):
                pixels[lane] = rebind[UInt32](source[from_y, (x + lane) * source_width // rect.width])
            target.store[width=width](Coord(rect.y + y, rect.x + x), pixels)

        vectorize[_width](rect.width, scale)


def over[
    LT: TensorLayout, SL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    source: ImmTileTensor[DType.uint32, SL, _],
):
    """The source, of the rectangle's size, over the target by its alpha."""
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    for y in range(rect.height):

        def blend[width: Int](x: Int) {imm target, imm source, imm rect, imm y}:
            var at = Coord(rect.y + y, rect.x + x)
            target.store[width=width](
                at, over_pixels(source.load[width=width](Coord(y, x)), target.load[width=width](at))
            )

        vectorize[_width](rect.width, blend)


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
    for y in range(rect.height):

        def paint[width: Int](x: Int) {imm target, imm coverage, imm rect, imm y, imm colour}:
            var at = Coord(rect.y + y, rect.x + x)
            target.store[width=width](
                at,
                mask_pixels(coverage.load[width=width](Coord(y, x)), colour, target.load[width=width](at)),
            )

        vectorize[_width](rect.width, paint)
