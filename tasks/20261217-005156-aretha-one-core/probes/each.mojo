# One function, `twice[width](i, a, c)`, launched on a GPU-like device as a kernel (enqueue_function)
# and on the CPU by vectorize: the launcher is the device's, the function is the core's.
from std.algorithm import vectorize
from std.math import ceildiv
from std.time import perf_counter_ns
from max.gpu import global_idx
from max.gpu.host import DeviceContext

comptime N = 1 << 20
comptime Fn = def[width: Int](Int, Pointer[Float32, ImmUntrackedOrigin], Pointer[Float32, MutUntrackedOrigin]) thin -> None


def twice[width: Int](i: Int, a: Pointer[Float32, ImmUntrackedOrigin], c: Pointer[Float32, MutUntrackedOrigin]):
    c.unsafe_offset(i).unsafe_store[width=width](a.unsafe_offset(i).unsafe_load[width=width]() * 2)


def each_kernel[func: Fn](n: Int32, a: Pointer[Float32, ImmUntrackedOrigin], c: Pointer[Float32, MutUntrackedOrigin]):
    var i = global_idx.x
    if i < Int(n):
        func[1](i, a, c)


def on_gpu(ctx: DeviceContext) raises:
    var a_buf = ctx.enqueue_create_buffer[DType.float32](N)
    a_buf.enqueue_fill(1.5)
    var c_buf = ctx.enqueue_create_buffer[DType.float32](N)
    var started = perf_counter_ns()
    comptime kernel = each_kernel[twice]
    ctx.enqueue_function[kernel](Int32(N), a_buf.unsafe_ptr().as_imm().unsafe_origin_cast[ImmUntrackedOrigin](),
        c_buf.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](), grid_dim=ceildiv(N, 256), block_dim=256)
    ctx.synchronize()
    var took = (perf_counter_ns() - started) // 1000
    with c_buf.map_to_host() as host:
        print("gpu", ctx.name(), took, "us", host[0], host[N - 1])
    # The kernel read them through pointers: kept alive until it is done.
    _ = a_buf^


def on_cpu() raises:
    var a = List[Float32](length=N, fill=1.5)
    var c = List[Float32](length=N, fill=0)
    var pa = a.unsafe_ptr().as_imm().unsafe_origin_cast[ImmUntrackedOrigin]()
    var pc = c.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var started = perf_counter_ns()

    def step[width: Int](i: Int) {imm pa, imm pc}:
        twice[width](i, pa, pc)

    vectorize[8](N, step)
    print("cpu", (perf_counter_ns() - started) // 1000, "us", c[0], c[N - 1])
    # The steps used them through pointers: kept alive until they are done.
    _ = a^


def main() raises:
    on_cpu()
    if DeviceContext.number_of_devices() > 0:
        on_gpu(DeviceContext())
