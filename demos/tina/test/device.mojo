"""tina.device: one kernel run on the GPU's context (where there is one) and the CPU's over a grid of
70 by 5 (a row's end is a narrower SIMD call on the CPU), the results equal; and a kernel of eight
arguments. Natively: `mojo run -I .. test/device.mojo` from demos/tina."""

from std.testing import assert_equal, assert_true
from max.gpu.host import DeviceContext

from tina.device import default_context, on_cpu, submit

comptime COLUMNS = 70
comptime ROWS = 5


def scaled[width: Int](x: Int, y: Int, source: Pointer[UInt32, ImmUntrackedOrigin], target: Pointer[UInt32, MutUntrackedOrigin],
    stride: Int32, factor: UInt32):
    var at = y * Int(stride) + x
    target.unsafe_offset(at).unsafe_store[width=width](source.unsafe_offset(at).unsafe_load[width=width]() * factor + UInt32(y))


def eight[width: Int](x: Int, y: Int, target: Pointer[UInt32, MutUntrackedOrigin], a: UInt32, b: UInt32, c: UInt32, d: UInt32,
    e: UInt32, f: UInt32, g: UInt32):
    target.unsafe_offset(y * COLUMNS + x).unsafe_store[width=width](SIMD[DType.uint32, width](a + b + c + d + e + f + g))


def run(ctx: DeviceContext) raises -> List[UInt32]:
    var source = ctx.enqueue_create_buffer[DType.uint32](COLUMNS * ROWS)
    var target = ctx.enqueue_create_buffer[DType.uint32](COLUMNS * ROWS)
    with source.map_to_host() as host:
        for i in range(COLUMNS * ROWS):
            host[i] = UInt32(i)
    submit[scaled](ctx, COLUMNS, ROWS, source.unsafe_ptr().as_imm().unsafe_origin_cast[ImmUntrackedOrigin](),
        target.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](), Int32(COLUMNS), UInt32(3))
    ctx.synchronize()
    var result = List[UInt32](length=COLUMNS * ROWS, fill=0)
    with target.map_to_host() as host:
        for i in range(COLUMNS * ROWS):
            result[i] = host[i]
    # The kernel read and wrote them through pointers: kept until it is done.
    _ = source^
    return result^


def main() raises:
    var cpu = run(DeviceContext(api="cpu"))
    for y in range(ROWS):
        for x in range(COLUMNS):
            assert_equal(cpu[y * COLUMNS + x], UInt32(y * COLUMNS + x) * 3 + UInt32(y))
    var ctx = default_context()
    if not on_cpu(ctx):
        var gpu = run(ctx)
        for i in range(COLUMNS * ROWS):
            assert_equal(gpu[i], cpu[i])
    var cpu_ctx = DeviceContext(api="cpu")
    var target = cpu_ctx.enqueue_create_buffer[DType.uint32](COLUMNS * ROWS)
    submit[eight](cpu_ctx, COLUMNS, ROWS, target.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](), UInt32(1), UInt32(2),
        UInt32(3), UInt32(4), UInt32(5), UInt32(6), UInt32(7))
    with target.map_to_host() as host:
        assert_equal(host[COLUMNS * ROWS - 1], UInt32(28))
    print("device: checks passed on", ctx.api(), "and the CPU")
