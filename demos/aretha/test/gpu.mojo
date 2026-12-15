"""The compositor's GPU path against its CPU path: the same frames, whole and then damaged only, every
pixel equal; then each path's frame times, whole and a row of a window."""

from std.time import perf_counter_ns

from layout import TileTensor, row_major
from max.gpu.host import DeviceContext

from aretha import Compositor, Draw, Rect

comptime W = 1600
comptime H = 1000
comptime path = "/tmp/aretha-gpu-test.rgba"


def scene(moved: Int) -> List[Draw]:
    """A desktop; a window off the left edge, with its title; one from a file; a glass over both; and
    a thumbnail."""
    var draws = List[Draw]()
    draws.append(Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C))
    draws.append(Draw.fill(Rect(-40 + moved, 40, 1284, 830), 0xFF5CD4F2))
    draws.append(Draw.image(Rect(-38 + moved, 68, 1280, 800), 0))
    draws.append(Draw.mask(Rect(-30 + moved, 46, 400, 20), 0, 0xFF262626))
    draws.append(Draw.image(Rect(900, 500, 480, 320), 1))
    draws.append(Draw.image(Rect(700, 300, 480, 320), 2, opaque=False))
    draws.append(Draw.image(Rect(1300, 20, 256, 160), 0))
    return draws^


def setup(mut c: Compositor, window: List[UInt32], glass: List[UInt32], glyphs: List[UInt8]) raises:
    _ = c.image(1280, 800)
    _ = c.file_image(path, 480, 320)
    _ = c.image(480, 320)
    _ = c.mask(400, 20)
    c.write_rows(0, 0, 800, window.unsafe_ptr().as_imm())
    c.write_rows(2, 0, 320, glass.unsafe_ptr().as_imm())
    c.write_mask(0, glyphs.unsafe_ptr().as_imm())


def write_file(pixels: List[UInt32]) raises:
    with open(path, "w") as file:
        file.write_bytes(Span(unsafe_ptr=pixels.unsafe_ptr().unsafe_bitcast[Byte](), length=len(pixels) * 4))


def compare(ctx: DeviceContext, gpu: Compositor, expected: List[UInt32], what: StaticString) raises:
    var shown = List[UInt32](length=W * H, fill=0)
    ctx.enqueue_copy(shown.unsafe_ptr(), gpu.screen())
    ctx.synchronize()
    for i in range(W * H):
        if shown[i] != expected[i]:
            raise Error(what, ": pixel ", i % W, ",", i // W, ": GPU ", shown[i], ", CPU ", expected[i])
    print("aretha gpu:", what, "equal to the CPU's")


def time_frames(
    ctx: DeviceContext, mut cpu: Compositor, mut gpu: Compositor, mut screen: List[UInt32], damage: List[Rect], what: StaticString
) raises:
    var target = TileTensor(screen.unsafe_ptr(), row_major(H, W))
    var cpu_times = List[Int]()
    var gpu_times = List[Int]()
    for _ in range(50):
        var start = perf_counter_ns()
        cpu.rows_changed(1, 10, 1)
        cpu.draw(target, scene(6), damage)
        cpu_times.append(perf_counter_ns() - start)
        start = perf_counter_ns()
        gpu.rows_changed(1, 10, 1)
        gpu.draw_on_gpu(scene(6), damage)
        ctx.synchronize()
        gpu_times.append(perf_counter_ns() - start)
    print("aretha gpu: a frame,", what, "damaged: CPU", median(cpu_times) // 1000, "us, GPU", median(gpu_times) // 1000, "us (median)")


def median(mut times: List[Int]) -> Int:
    sort(times)
    return times[len(times) // 2]


def main() raises:
    var ctx = DeviceContext()
    var window = List[UInt32](length=1280 * 800, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF000000 + i * 0x00010307))
    var glass = List[UInt32](length=480 * 320, fill_with=lambda (i: Int) -> UInt32: UInt32(0x60000000 + i * 0x00030105))
    var from_file = List[UInt32](length=480 * 320, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF400000 + i * 7))
    var glyphs = List[UInt8](length=400 * 20, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 7 % 256))
    write_file(from_file)
    var cpu = Compositor()
    var gpu = Compositor.on_gpu(ctx.copy(), W, H)
    setup(cpu, window, glass, glyphs)
    setup(gpu, window, glass, glyphs)
    var screen = List[UInt32](length=W * H, fill=0)
    var target = TileTensor(screen.unsafe_ptr(), row_major(H, W))
    var whole: List[Rect] = [Rect(0, 0, W, H)]

    cpu.draw(target, scene(0), whole)
    gpu.draw_on_gpu(scene(0), whole)
    compare(ctx, gpu, screen, "a whole frame")

    # The first window moved right by 6 with a row changed, so its thumbnail too; the file's window
    # with rows changed. A damage covers what changed: the GPU draws whole tiles.
    cpu.write_rows(0, 100, 1, window.unsafe_ptr().unsafe_offset(5000).as_imm())
    gpu.write_rows(0, 100, 1, window.unsafe_ptr().unsafe_offset(5000).as_imm())
    for i in range(480 * 10, 480 * 13):
        from_file[i] = 0xFF00FF00
    write_file(from_file)
    cpu.rows_changed(1, 10, 3)
    gpu.rows_changed(1, 10, 3)
    var damage: List[Rect] = [Rect(-40, 40, 1290, 830), Rect(900, 510, 480, 3), Rect(1300, 20, 256, 160)]
    cpu.draw(target, scene(6), damage)
    gpu.draw_on_gpu(scene(6), damage)
    compare(ctx, gpu, screen, "a damaged frame")

    # The same frame times on each path: the whole screen, then a row of the file's window.
    time_frames(ctx, cpu, gpu, screen, whole, "whole")
    time_frames(ctx, cpu, gpu, screen, [Rect(900, 510, 480, 1)], "a row")
