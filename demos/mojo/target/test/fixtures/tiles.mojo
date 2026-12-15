# Kernels over layout's TileTensor, as Modular's GPU examples write them: a vector add over a
# comptime layout, a tiled matmul through shared memory and barriers, and a fill over a runtime
# layout of two dimensions.
from std.math import ceildiv
from std.sys import has_accelerator
from max.gpu import block_idx, global_idx, thread_idx
from max.gpu.host import DeviceContext
from max.gpu.memory import AddressSpace
from max.gpu.sync import barrier
from layout import ImmTileTensor, MutTileTensor, TensorLayout, TileTensor, row_major, stack_allocation

comptime dtype = DType.float32
comptime N = 1024
comptime layout = row_major[N]()
comptime M = 48
comptime TILE = 16
comptime square = row_major[M, M]()


def add(
    a: ImmTileTensor[dtype, type_of(layout), ImmUntrackedOrigin],
    b: ImmTileTensor[dtype, type_of(layout), ImmUntrackedOrigin],
    c: MutTileTensor[dtype, type_of(layout), MutUntrackedOrigin],
    size: Int32,
):
    var i = global_idx.x
    if i < Int(size):
        c[i] = a[i] + b[i]


def matmul[
    L: TensorLayout
](
    A: ImmTileTensor[dtype, L, ImmUntrackedOrigin],
    B: ImmTileTensor[dtype, L, ImmUntrackedOrigin],
    C: MutTileTensor[dtype, L, MutUntrackedOrigin],
):
    comptime assert A.flat_rank == 2 and B.flat_rank == 2 and C.flat_rank == 2
    var tx = thread_idx.x
    var ty = thread_idx.y
    var row = block_idx.y * TILE + ty
    var col = block_idx.x * TILE + tx
    var sa = stack_allocation[dtype, address_space=AddressSpace.SHARED](row_major[TILE, TILE]())
    var sb = stack_allocation[dtype, address_space=AddressSpace.SHARED](row_major[TILE, TILE]())
    var acc: C.ElementType = 0.0
    comptime for k_tile in range(0, M, TILE):
        sa[ty, tx] = A[row, k_tile + tx]
        sb[ty, tx] = B[k_tile + ty, col]
        barrier()
        comptime for k in range(TILE):
            acc += sa[ty, k] * sb[k, tx]
        barrier()
    C[row, col] = acc


def fill[LT: TensorLayout](pixels: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin], colour: UInt32):
    comptime assert pixels.flat_rank == 2
    var x = global_idx.x
    var y = global_idx.y
    if y < Int(pixels.dim[0]()) and x < Int(pixels.dim[1]()):
        pixels[y, x] = rebind[pixels.ElementType](colour + UInt32(y * 1000 + x))


def main() raises:
    comptime assert has_accelerator(), "Requires a GPU"
    var ctx = DeviceContext()
    var a = ctx.enqueue_create_buffer[dtype](N)
    var b = ctx.enqueue_create_buffer[dtype](N)
    var c = ctx.enqueue_create_buffer[dtype](N)
    a.enqueue_fill(1.0)
    b.enqueue_fill(2.0)
    ctx.enqueue_function[add](
        TileTensor(a, layout).as_imm(), TileTensor(b, layout).as_imm(), TileTensor(c, layout), Int32(N),
        grid_dim=ceildiv(N, 256), block_dim=256,
    )
    var sum: Float32 = 0
    with c.map_to_host() as host:
        for i in range(N):
            sum += host[i]

    var host_a = ctx.enqueue_create_host_buffer[dtype](M * M)
    var host_b = ctx.enqueue_create_host_buffer[dtype](M * M)
    var host_c = ctx.enqueue_create_host_buffer[dtype](M * M)
    for i in range(M * M):
        host_a[i] = Float32(i % 7) - 3.0
        host_b[i] = Float32(i % 5) * 0.5
    var ma = ctx.enqueue_create_buffer[dtype](M * M)
    var mb = ctx.enqueue_create_buffer[dtype](M * M)
    var mc = ctx.enqueue_create_buffer[dtype](M * M)
    ma.enqueue_copy_from(host_a)
    mb.enqueue_copy_from(host_b)
    ctx.enqueue_function[matmul[type_of(square)]](
        TileTensor(ma, square).as_imm(), TileTensor(mb, square).as_imm(), TileTensor(mc, square),
        grid_dim=(M // TILE, M // TILE), block_dim=(TILE, TILE),
    )
    mc.enqueue_copy_to(host_c)
    ctx.synchronize()
    var wrong = 0
    for row in range(M):
        for col in range(M):
            var expected: Float32 = 0
            for k in range(M):
                expected += host_a[row * M + k] * host_b[k * M + col]
            if abs(host_c[row * M + col] - expected) > 1e-3:
                wrong += 1

    comptime height = 30
    comptime width = 50
    var screen = ctx.enqueue_create_buffer[DType.uint32](height * width)
    var pixels = TileTensor(screen, row_major(height, width))
    ctx.enqueue_function[fill[type_of(pixels).LayoutType]](
        pixels, UInt32(7), grid_dim=(ceildiv(width, 16), ceildiv(height, 16)), block_dim=(16, 16)
    )
    var shown = ctx.enqueue_create_host_buffer[DType.uint32](height * width)
    screen.enqueue_copy_to(shown)
    ctx.synchronize()
    print("MOJO-TILES", sum, "wrong:", wrong, shown[29 * width + 49])
