"""The operations of aretha on a GPU: one pixel a thread, the same functions as the CPU's at width 1.

Each launcher enqueues its kernel over the rectangle in blocks of 16 by 16 threads; a thread whose
pixel is past the target's edges draws nothing. The tensors are device buffers'
(`TileTensor(buffer, row_major(height, width))`).
"""

from std.math import ceildiv

from layout import ImmTileTensor, MutTileTensor, TensorLayout
from max.gpu import global_idx
from max.gpu.host import DeviceContext

from .pixels import Pixels, Rect, mask as mask_pixels, over as over_pixels

comptime _block = 16


def _grid(rect: Rect) -> Tuple[Int, Int]:
    return (ceildiv(rect.width, _block), ceildiv(rect.height, _block))


@always_inline
def _inside[LT: TensorLayout](target: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin], row: Int, column: Int) -> Bool:
    comptime assert target.flat_rank == 2
    return row >= 0 and column >= 0 and row < Int(target.dim[0]()) and column < Int(target.dim[1]())


def _fill_kernel[
    LT: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin],
    x: Int32,
    y: Int32,
    width: Int32,
    height: Int32,
    colour: UInt32,
):
    comptime assert target.flat_rank == 2
    var column = global_idx.x
    var row = global_idx.y
    if column < Int(width) and row < Int(height) and _inside(target, Int(y) + row, Int(x) + column):
        target[Int(y) + row, Int(x) + column] = rebind[target.ElementType](colour)


def _blit_kernel[
    LT: TensorLayout, SL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin],
    x: Int32,
    y: Int32,
    width: Int32,
    height: Int32,
    source: ImmTileTensor[DType.uint32, SL, ImmUntrackedOrigin],
):
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    var column = global_idx.x
    var row = global_idx.y
    if column < Int(width) and row < Int(height) and _inside(target, Int(y) + row, Int(x) + column):
        var from_row = row * Int(source.dim[0]()) // Int(height)
        var from_column = column * Int(source.dim[1]()) // Int(width)
        target[Int(y) + row, Int(x) + column] = rebind[target.ElementType](source[from_row, from_column])


def _over_kernel[
    LT: TensorLayout, SL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin],
    x: Int32,
    y: Int32,
    width: Int32,
    height: Int32,
    source: ImmTileTensor[DType.uint32, SL, ImmUntrackedOrigin],
):
    comptime assert target.flat_rank == 2 and source.flat_rank == 2
    var column = global_idx.x
    var row = global_idx.y
    if column < Int(width) and row < Int(height) and _inside(target, Int(y) + row, Int(x) + column):
        var at_row = Int(y) + row
        var at_column = Int(x) + column
        var mixed = over_pixels[1](
            rebind[Pixels[1]](source[row, column]), rebind[Pixels[1]](target[at_row, at_column])
        )
        target[at_row, at_column] = rebind[target.ElementType](mixed)


def _mask_kernel[
    LT: TensorLayout, CL: TensorLayout
](
    target: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin],
    x: Int32,
    y: Int32,
    width: Int32,
    height: Int32,
    coverage: ImmTileTensor[DType.uint8, CL, ImmUntrackedOrigin],
    colour: UInt32,
):
    comptime assert target.flat_rank == 2 and coverage.flat_rank == 2
    var column = global_idx.x
    var row = global_idx.y
    if column < Int(width) and row < Int(height) and _inside(target, Int(y) + row, Int(x) + column):
        var at_row = Int(y) + row
        var at_column = Int(x) + column
        var painted = mask_pixels[1](
            rebind[SIMD[DType.uint8, 1]](coverage[row, column]), colour, rebind[Pixels[1]](target[at_row, at_column])
        )
        target[at_row, at_column] = rebind[target.ElementType](painted)


def fill[
    LT: TensorLayout
](
    ctx: DeviceContext,
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    colour: UInt32,
) raises:
    """The rectangle in one colour."""
    comptime kernel = _fill_kernel[LT]
    ctx.enqueue_function[kernel](
        target, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), colour,
        grid_dim=_grid(rect), block_dim=(_block, _block),
    )


def blit[
    LT: TensorLayout, SL: TensorLayout
](
    ctx: DeviceContext,
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    source: ImmTileTensor[DType.uint32, SL, _],
) raises:
    """The source scaled into the rectangle, each pixel the nearest."""
    comptime kernel = _blit_kernel[LT, SL]
    ctx.enqueue_function[kernel](
        target, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), source,
        grid_dim=_grid(rect), block_dim=(_block, _block),
    )


def over[
    LT: TensorLayout, SL: TensorLayout
](
    ctx: DeviceContext,
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    source: ImmTileTensor[DType.uint32, SL, _],
) raises:
    """The source, of the rectangle's size, over the target by its alpha."""
    comptime kernel = _over_kernel[LT, SL]
    ctx.enqueue_function[kernel](
        target, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), source,
        grid_dim=_grid(rect), block_dim=(_block, _block),
    )


def mask[
    LT: TensorLayout, CL: TensorLayout
](
    ctx: DeviceContext,
    target: MutTileTensor[DType.uint32, LT, _],
    rect: Rect,
    coverage: ImmTileTensor[DType.uint8, CL, _],
    colour: UInt32,
) raises:
    """The colour over the target as far as the coverage, of the rectangle's size, covers it."""
    comptime kernel = _mask_kernel[LT, CL]
    ctx.enqueue_function[kernel](
        target, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), coverage, colour,
        grid_dim=_grid(rect), block_dim=(_block, _block),
    )
