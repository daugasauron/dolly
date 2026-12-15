"""The operations of aretha on the CPU: each row a SIMD vector at a time, in one thread.

A rectangle may reach past the target's edges, and past a clip (a compositor's damage): only the
part inside both is drawn, from the matching part of the source.
"""

from std.algorithm import vectorize
from std.memory import unsafe_memcpy
from std.sys import simd_width_of

from layout import Coord, ImmTileTensor, MutTileTensor, TensorLayout

from .pixels import Pixels, Rect, mask as mask_pixels, over as over_pixels
from .triangles import Triangle, covered, shade

comptime _width = simd_width_of[DType.uint32]()
comptime everywhere = Rect(-(1 << 30), -(1 << 30), 1 << 31, 1 << 31)


def visible[
    LT: TensorLayout
](target: MutTileTensor[DType.uint32, LT, _], rect: Rect, clip: Rect = everywhere) -> Rect:
    """The part of the rectangle inside the target and the clip."""
    comptime assert target.flat_rank == 2
    var left = max(rect.x, 0, clip.x)
    var top = max(rect.y, 0, clip.y)
    var right = min(rect.x + rect.width, Int(target.dim[1]()), clip.x + clip.width)
    var bottom = min(rect.y + rect.height, Int(target.dim[0]()), clip.y + clip.height)
    return Rect(left, top, max(right - left, 0), max(bottom - top, 0))


def fill[
    LT: TensorLayout
](target: MutTileTensor[DType.uint32, LT, _], rect: Rect, colour: UInt32, clip: Rect = everywhere):
    """The rectangle in one colour."""
    comptime assert target.flat_rank == 2
    var shown = visible(target, rect, clip)
    if shown.width == 0 or shown.height == 0:
        return

    def column[width: Int](x: Int) {imm target, imm shown, imm colour}:
        target.store[width=width](Coord(shown.y, shown.x + x), Pixels[width](colour))

    # The first row a vector at a time, the others copies of it: a bulk copy outruns the stores.
    vectorize[_width](shown.width, column)
    # SAFETY: the first row and each other row are apart in the target, so the copies never overlap.
    var first = Pointer[UInt32, ImmUntrackedOrigin](unsafe_from_address=Int(target.ptr_at_offset(Coord(shown.y, shown.x))))
    for y in range(shown.y + 1, shown.y + shown.height):
        unsafe_memcpy(dest=target.ptr_at_offset(Coord(y, shown.x)), src=first, count=shown.width)


def blit[
    LT: TensorLayout, SL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    source: ImmTileTensor[DType.uint32, SL, _],
    clip: Rect = everywhere,
):
    """The source scaled into the rectangle, each pixel the nearest; copied where of its size."""
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    var source_height = Int(source.dim[0]())
    var source_width = Int(source.dim[1]())
    var shown = visible(target, rect, clip)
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
    clip: Rect = everywhere,
):
    """The source, of the rectangle's size, over the target by its alpha."""
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    var shown = visible(target, rect, clip)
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
    clip: Rect = everywhere,
    from_x: Int = 0,
    from_y: Int = 0,
):
    """The colour over the target as far as the coverage covers it: the rectangle's size of it from
    (from_x, from_y)."""
    comptime assert target.flat_rank == 2 and coverage.flat_rank == 2
    var shown = visible(target, rect, clip)
    for y in range(shown.y, shown.y + shown.height):

        def paint[width: Int](x: Int) {imm target, imm coverage, imm rect, imm shown, imm y, imm colour, imm from_x, imm from_y}:
            var at = Coord(y, shown.x + x)
            var from_at = Coord(y - rect.y + from_y, shown.x - rect.x + x + from_x)
            target.store[width=width](
                at, mask_pixels(coverage.load[width=width](from_at), colour, target.load[width=width](at))
            )

        vectorize[_width](shown.width, paint)


def triangle[
    LT: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, _],
    t: Triangle,
    rect: Rect,
    texture: ImmPointer[UInt32, _],
    texture_width: Int,
    texture_height: Int,
    clip: Rect = everywhere,
):
    """The triangle over the target inside its bounds (`rect`), its texture's nearest pixels where it
    has one (`texture_width` 0 where not)."""
    comptime assert target.flat_rank == 2
    var shown = visible(target, rect, clip)
    for y in range(shown.y, shown.y + shown.height):

        def paint[width: Int](x: Int) {imm target, imm t, imm shown, imm y, imm texture, imm texture_width, imm texture_height}:
            var at = Coord(y, shown.x + x)
            var columns = SIMD[DType.int32, width](Int32(shown.x + x))
            comptime for lane in range(width):
                columns[lane] += Int32(lane)
            var c = covered[width](t, columns, Int32(y))
            if not c.inside.reduce_or():
                return
            var texel = Pixels[width](0xFFFFFFFF)
            if texture_width > 0:
                var u = c.u(t)
                var v = c.v(t)
                comptime for lane in range(width):
                    var tx = min(max(Int(u[lane]), 0), texture_width - 1)
                    var ty = min(max(Int(v[lane]), 0), texture_height - 1)
                    texel[lane] = texture.unsafe_offset(ty * texture_width + tx)[]
            target.store[width=width](at, shade[width](t, c, texel, target.load[width=width](at)))

        vectorize[_width](shown.width, paint)
