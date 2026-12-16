from max.gpu import global_idx
from max.gpu.host import DeviceBuffer, DeviceContext


def to_host[dtype: DType](ctx: DeviceContext, buffer: DeviceBuffer[dtype]) raises -> List[Scalar[dtype]]:
    var values = List[Scalar[dtype]](length=len(buffer), fill=0)
    ctx.enqueue_copy(values.unsafe_ptr(), buffer)
    ctx.synchronize()
    return values^


def report(values: Pointer[Float32, MutAnyOrigin], length: Int32):
    """What a kernel says: a line of each thread, and the message of the
    assertion that ends one of them."""
    var n = Int(length)
    var i = global_idx.x
    if i < n:
        print("thread", i, "of", n, "holds", values[unsafe_offset=i])
        debug_assert[assert_mode="safe"](i != 2, "thread 2 stops here")
        values[unsafe_offset=i] = -1


def main() raises:
    var ctx = DeviceContext()
    var values = ctx.enqueue_create_buffer[DType.float32](3)
    with values.map_to_host() as host:
        for i in range(3):
            host[i] = Float32(i) + 0.25
    ctx.enqueue_function[report](values, Int32(3), grid_dim=1, block_dim=4)
    print("MOJO-OUTPUT", to_host(ctx, values))
