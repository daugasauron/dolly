# Frames a kernel draws into a device buffer, shown on the page with Dolly's enqueue_present.
from std.math import ceildiv
from max.gpu import global_idx
from max.gpu.host import DeviceContext
from layout import MutTileTensor, TensorLayout, TileTensor, row_major


def gradient[LT: TensorLayout](pixels: MutTileTensor[DType.uint32, LT, MutUntrackedOrigin], frame: UInt32):
    comptime assert pixels.flat_rank == 2
    var x = global_idx.x
    var y = global_idx.y
    if y < Int(pixels.dim[0]()) and x < Int(pixels.dim[1]()):
        pixels[y, x] = rebind[pixels.ElementType](UInt32(0xFF000000) | (UInt32(y) % 256 << 8) | ((UInt32(x) + frame) % 256))


def main() raises:
    comptime width = 640
    comptime height = 400
    comptime frames = 60
    var ctx = DeviceContext()
    var screen = ctx.enqueue_create_buffer[DType.uint32](width * height)
    var pixels = TileTensor(screen, row_major(height, width))
    for frame in range(frames):
        ctx.enqueue_function[gradient[type_of(pixels).LayoutType]](
            pixels, UInt32(frame * 4), grid_dim=(ceildiv(width, 16), ceildiv(height, 16)), block_dim=(16, 16)
        )
        ctx.enqueue_present(screen, width, height)
        ctx.synchronize()
    var host = ctx.enqueue_create_host_buffer[DType.uint32](width * height)
    screen.enqueue_copy_to(host)
    ctx.synchronize()
    print("MOJO-PRESENT", frames, hex(host[20 * width + 10]))
