from std.math import ceildiv
from max.gpu import global_idx
from max.gpu.host import DeviceContext
from layout import TileTensor, ImmTileTensor, MutTileTensor, row_major

comptime N = 1024
comptime layout = row_major[N]()


def twice(
    a: ImmTileTensor[DType.float32, type_of(layout), ImmUntrackedOrigin],
    c: MutTileTensor[DType.float32, type_of(layout), MutUntrackedOrigin],
    size: Int32,
):
    var tid = global_idx.x
    if tid < Int(size):
        c[tid] = a[tid] * 2


def run(ctx: DeviceContext) raises:
    var a_buf = ctx.enqueue_create_buffer[DType.float32](N)
    a_buf.enqueue_fill(1.5)
    var c_buf = ctx.enqueue_create_buffer[DType.float32](N)
    ctx.enqueue_function[twice](
        TileTensor(a_buf, layout).as_imm(), TileTensor(c_buf, layout), Int32(N),
        grid_dim=ceildiv(N, 256), block_dim=256,
    )
    with c_buf.map_to_host() as host:
        print(ctx.name(), ctx.api(), host[0], host[N - 1])


def main() raises:
    run(DeviceContext())
    run(DeviceContext(api="cpu"))
