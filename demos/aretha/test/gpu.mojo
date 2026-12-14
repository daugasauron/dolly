"""The GPU operations of aretha against its CPU ones: the same frame drawn by both, every pixel equal,
then the GPU frame's median time."""

from std.testing import assert_equal
from std.time import perf_counter_ns

from layout import TileTensor, row_major
from max.gpu.host import DeviceContext

import aretha.cpu as cpu
import aretha.gpu as gpu
from aretha import Rect

comptime screen_height = 1000
comptime screen_width = 1600
comptime window_height = 800
comptime window_width = 1280


def median(mut times: List[Int]) -> Int:
    sort(times)
    return times[len(times) // 2]


def main() raises:
    var ctx = DeviceContext()
    var window = List[UInt32](length=window_width * window_height, fill_with=lambda (i: Int) -> UInt32: UInt32(0x60000000 + i * 0x00010307))
    var glyph_bytes = List[UInt8](length=400 * 20, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 7 % 256))

    # The CPU's frame.
    var expected = List[UInt32](length=screen_width * screen_height, fill=0)
    var on_cpu = TileTensor(expected.unsafe_ptr(), row_major(screen_height, screen_width))
    var window_cpu = TileTensor(window.unsafe_ptr(), row_major(window_height, window_width)).as_imm()
    var glyphs_cpu = TileTensor(glyph_bytes.unsafe_ptr(), row_major(20, 400)).as_imm()
    cpu.fill(on_cpu, Rect(0, 0, screen_width, screen_height), 0xFF1C1C1C)
    cpu.blit(on_cpu, Rect(40, 62, window_width, window_height), window_cpu)
    cpu.over(on_cpu, Rect(100, 122, window_width, window_height), window_cpu)
    cpu.blit(on_cpu, Rect(10, 10, 320, 200), window_cpu)
    cpu.mask(on_cpu, Rect(200, 300, 400, 20), glyphs_cpu, 0xFFF2D45C)

    # The GPU's.
    var screen_buffer = ctx.enqueue_create_buffer[DType.uint32](screen_width * screen_height)
    var window_buffer = ctx.enqueue_create_buffer[DType.uint32](window_width * window_height)
    var glyph_buffer = ctx.enqueue_create_buffer[DType.uint8](400 * 20)
    ctx.enqueue_copy(window_buffer, window.unsafe_ptr())
    ctx.enqueue_copy(glyph_buffer, glyph_bytes.unsafe_ptr())
    var on_gpu = TileTensor(screen_buffer, row_major(screen_height, screen_width))
    var window_gpu = TileTensor(window_buffer, row_major(window_height, window_width)).as_imm()
    var glyphs_gpu = TileTensor(glyph_buffer, row_major(20, 400)).as_imm()
    var times = List[Int]()
    for frame in range(25):
        var start = perf_counter_ns()
        gpu.fill(ctx, on_gpu, Rect(0, 0, screen_width, screen_height), 0xFF1C1C1C)
        gpu.blit(ctx, on_gpu, Rect(40, 62, window_width, window_height), window_gpu)
        gpu.over(ctx, on_gpu, Rect(100, 122, window_width, window_height), window_gpu)
        gpu.blit(ctx, on_gpu, Rect(10, 10, 320, 200), window_gpu)
        gpu.mask(ctx, on_gpu, Rect(200, 300, 400, 20), glyphs_gpu, 0xFFF2D45C)
        ctx.synchronize()
        if frame >= 5:
            times.append(perf_counter_ns() - start)
    var drawn = List[UInt32](length=screen_width * screen_height, fill=0)
    ctx.enqueue_copy(drawn.unsafe_ptr(), screen_buffer)
    ctx.synchronize()
    for i in range(len(drawn)):
        if drawn[i] != expected[i]:
            raise Error("pixel ", i % screen_width, ",", i // screen_width, ": gpu ", drawn[i], " cpu ", expected[i])
    print("aretha gpu: every pixel as the cpu's;", ctx.name(), "frame", median(times) // 1000, "us (median)")
    _ = window^
    _ = glyph_bytes^
