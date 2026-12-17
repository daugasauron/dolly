"""The compositor on the program's device (an accelerator where there is one) against the CPU: the same
frames, whole and then damaged only, and rows moved within the screen, every pixel equal; then each
one's frame times, whole and a row of a window. Without an accelerator (`CUDA_VISIBLE_DEVICES=`
natively) both are the CPU, and the test says so."""

from std.time import perf_counter_ns

from aretha import BGRA_PREMULTIPLIED, Compositor, Draw, Rect
from tina.device import Device

comptime W = 1600
comptime H = 1000
comptime path = "/tmp/aretha-devices-test.rgba"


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
    # A browser's bitmap, BGRA premultiplied: copied, scaled, and over.
    draws.append(Draw.image(Rect(1500, 600, 64, 64), 3))
    draws.append(Draw.image(Rect(1500, 680, 90, 40), 3))
    draws.append(Draw.image(Rect(1480, 740, 64, 64), 3, opaque=False))
    # Glyphs of the title's mask as an atlas: its 40 by 20 pixels from (120, 0), 30 by 10 from (200, 5).
    draws.append(Draw.mask(Rect(600, 900, 40, 20), 0, 0xFFF2D45C, 120, 0))
    draws.append(Draw.mask(Rect(650, 940, 30, 10), 0, 0xFF5CD4F2, 200, 5))
    # Clipped: the thumbnail scaled again, shown only in its middle; a glyph cut in half.
    draws.append(Draw.image(Rect(40, 900, 256, 90), 0).clipped(Rect(100, 920, 100, 40)))
    draws.append(Draw.mask(Rect(400, 900, 40, 20), 0, 0xFFF2D45C, 120, 0).clipped(Rect(400, 900, 20, 20)))
    return draws^


def setup(mut c: Compositor, window: List[UInt32], glass: List[UInt32], glyphs: List[UInt8]) raises:
    _ = c.image(1280, 800)
    _ = c.file_image(path, 480, 320)
    _ = c.image(480, 320)
    _ = c.mask(400, 20)
    var bitmap = List[UInt32](length=64 * 64, fill_with=lambda (i: Int) -> UInt32: UInt32(0x80000000 + (i * 0x00010203) % 0x00808080))
    _ = c.image(64, 64, BGRA_PREMULTIPLIED)
    c.write_rows(3, 0, 64, bitmap.unsafe_ptr().as_imm())
    c.write_rows(0, 0, 800, window.unsafe_ptr().as_imm())
    c.write_rows(2, 0, 320, glass.unsafe_ptr().as_imm())
    c.write_mask(0, glyphs.unsafe_ptr().as_imm())


def write_file(pixels: List[UInt32]) raises:
    with open(path, "w") as file:
        file.write_bytes(Span(unsafe_ptr=pixels.unsafe_ptr().unsafe_bitcast[Byte](), length=len(pixels) * 4))


def compare(gpu: Compositor, cpu: Compositor, what: StaticString) raises:
    var shown = List[UInt32](length=W * H, fill=0)
    var expected = List[UInt32](length=W * H, fill=0)
    gpu.read(Rect(0, 0, W, H), shown.unsafe_ptr(), W)
    cpu.read(Rect(0, 0, W, H), expected.unsafe_ptr(), W)
    for i in range(W * H):
        if shown[i] != expected[i]:
            raise Error(what, ": pixel ", i % W, ",", i // W, ": ", shown[i], " against the CPU's ", expected[i])
    print("aretha gpu:", what, "equal to the CPU's")


def time_frames(mut cpu: Compositor, mut gpu: Compositor, damage: List[Rect], what: StaticString) raises:
    var corner = UInt32(0)
    var cpu_times = List[Int]()
    var gpu_times = List[Int]()
    for _ in range(50):
        var start = perf_counter_ns()
        cpu.rows_changed(1, 10, 1)
        cpu.draw(scene(6), damage)
        cpu_times.append(perf_counter_ns() - start)
        start = perf_counter_ns()
        gpu.rows_changed(1, 10, 1)
        gpu.draw(scene(6), damage)
        gpu.read(Rect(0, 0, 1, 1), Pointer(to=corner), 1)  # Until the frame is drawn.
        gpu_times.append(perf_counter_ns() - start)
    print("aretha devices: a frame,", what, "damaged: CPU", median(cpu_times) // 1000, "us,", gpu.device.name(), median(gpu_times) // 1000, "us (median)")


def median(mut times: List[Int]) -> Int:
    sort(times)
    return times[len(times) // 2]


def main() raises:
    var window = List[UInt32](length=1280 * 800, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF000000 + i * 0x00010307))
    var glass = List[UInt32](length=480 * 320, fill_with=lambda (i: Int) -> UInt32: UInt32(0x60000000 + i * 0x00030105))
    var from_file = List[UInt32](length=480 * 320, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF400000 + i * 7))
    var glyphs = List[UInt8](length=400 * 20, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 7 % 256))
    write_file(from_file)
    var cpu = Compositor(W, H, Device(cpu=True))
    var gpu = Compositor(W, H)
    print("aretha devices:", gpu.device.name(), "and the CPU")
    setup(cpu, window, glass, glyphs)
    setup(gpu, window, glass, glyphs)
    var whole: List[Rect] = [Rect(0, 0, W, H)]

    cpu.draw(scene(0), whole)
    gpu.draw(scene(0), whole)
    compare(gpu, cpu, "a whole frame")

    # The first window moved right by 6 with a row changed, so its thumbnail too; the file's window
    # with rows changed.
    cpu.write_rows(0, 100, 1, window.unsafe_ptr().unsafe_offset(5000).as_imm())
    gpu.write_rows(0, 100, 1, window.unsafe_ptr().unsafe_offset(5000).as_imm())
    for i in range(480 * 10, 480 * 13):
        from_file[i] = 0xFF00FF00
    write_file(from_file)
    cpu.rows_changed(1, 10, 3)
    gpu.rows_changed(1, 10, 3)
    var damage: List[Rect] = [Rect(-40, 40, 1290, 830), Rect(900, 510, 480, 3), Rect(1300, 20, 256, 160)]
    cpu.draw(scene(6), damage)
    gpu.draw(scene(6), damage)
    compare(gpu, cpu, "a damaged frame")

    # A scroll: rows moved up, then down, overlapping themselves, and the rows they left drawn over.
    for which in [0, 1]:
        ref c = cpu if which == 0 else gpu
        c.move(100, 700, 40)
        c.move(10, 600, 300)
        c.draw(scene(6), [Rect(0, 0, W, 10)])
    compare(gpu, cpu, "rows moved")

    # The same frame times on each: the whole screen, then a row of the file's window.
    time_frames(cpu, gpu, whole, "whole")
    time_frames(cpu, gpu, [Rect(900, 510, 480, 1)], "a row")
