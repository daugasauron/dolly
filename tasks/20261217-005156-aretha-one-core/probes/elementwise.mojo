from max.algorithm import elementwise
from max.gpu.host import DeviceContext
from layout import Coord
from std.time import perf_counter_ns

comptime N = 1 << 22


def run[target: StaticString](ctx: DeviceContext) raises:
    var buf = ctx.enqueue_create_buffer[DType.float32](N)
    buf.enqueue_fill(1.5)
    var out = ctx.enqueue_create_buffer[DType.float32](N)
    var a = buf.unsafe_ptr()
    var c = out.unsafe_ptr()

    def twice[width: Int, alignment: Int = 1](idx: Coord) {imm a, imm c}:
        var i = Int(idx[0])
        c.unsafe_offset(i).unsafe_store[width=width](a.unsafe_offset(i).unsafe_load[width=width]() * 2)

    for round in range(3):
        var started = perf_counter_ns()
        elementwise[8, target=target](twice, Coord(N), ctx)
        ctx.synchronize()
        print(target, ctx.name(), "round", round, (perf_counter_ns() - started) / 1000, "us")
    with out.map_to_host() as host:
        print(target, "values", host[0], host[N - 1])


def main() raises:
    run["gpu"](DeviceContext())
    run["cpu"](DeviceContext(api="cpu"))
