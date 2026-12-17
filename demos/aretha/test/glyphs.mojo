"""A terminal's frame on the program's device and the CPU: 200 by 60 cells of 10 by 20 pixels, a background, some cells'
own backgrounds and a glyph in each from one atlas. The two frames equal; then their times for the
whole redrawn and for a line changed."""

from std.time import perf_counter_ns

from aretha import Compositor, Draw, Rect
from tina.device import Device

comptime COLUMNS = 200
comptime ROWS = 60
comptime CELL_W = 10
comptime CELL_H = 20
comptime W = COLUMNS * CELL_W
comptime H = ROWS * CELL_H
comptime GLYPHS = 95  # Printable ASCII, side by side in the atlas.


def frame(shift: Int) -> List[Draw]:
    """The cells' draws, bottom to top; `shift` changes the glyphs of line 30."""
    var draws = List[Draw]()
    draws.append(Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C))
    for row in range(ROWS):
        for column in range(COLUMNS):
            var cell = Rect(column * CELL_W, row * CELL_H, CELL_W, CELL_H)
            if (row * COLUMNS + column) % 7 == 0:
                draws.append(Draw.fill(cell, 0xFF262626))
            var glyph = (row * 31 + column * 7 + (shift if row == 30 else 0)) % GLYPHS
            draws.append(Draw.mask(cell, 0, UInt32(0xFFF2D45C) if column % 3 else UInt32(0xFF5CD4F2), glyph * CELL_W, 0))
    return draws^


def made(gpu: Bool) raises -> Compositor:
    var c = Compositor(W, H, Device(cpu=not gpu))
    var atlas = List[UInt8](length=GLYPHS * CELL_W * CELL_H, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 37 % 256))
    _ = c.mask(GLYPHS * CELL_W, CELL_H)
    c.write_mask(0, atlas.unsafe_ptr().as_imm())
    return c^


def pixels(c: Compositor) raises -> List[UInt32]:
    var shown = List[UInt32](length=W * H, fill=0)
    c.read(Rect(0, 0, W, H), shown.unsafe_ptr(), W)
    return shown^


def median(mut times: List[Int]) -> Int:
    sort(times)
    return times[len(times) // 2]


def timed(mut c: Compositor, damage: List[Rect]) raises -> Int:
    var corner = UInt32(0)
    var times = List[Int]()
    for n in range(30):
        var draws = frame(n)
        var start = perf_counter_ns()
        c.draw(draws, damage)
        c.read(Rect(0, 0, 1, 1), Pointer(to=corner), 1)  # Until the device's frame is drawn.
        times.append(perf_counter_ns() - start)
    return median(times)


def main() raises:
    var cpu = made(False)
    var gpu = made(True)
    var whole: List[Rect] = [Rect(0, 0, W, H)]
    var line: List[Rect] = [Rect(0, 30 * CELL_H, W, CELL_H)]
    print("aretha glyphs:", len(frame(0)), "draws,", "on", gpu.device.name(), "and the CPU")
    cpu.draw(frame(0), whole)
    gpu.draw(frame(0), whole)
    cpu.draw(frame(5), line)
    gpu.draw(frame(5), line)
    var expected = pixels(cpu)
    var shown = pixels(gpu)
    for i in range(W * H):
        if shown[i] != expected[i]:
            raise Error("pixel ", i % W, ",", i // W, ": ", shown[i], " against the CPU's ", expected[i])
    print("aretha glyphs: both frames equal")
    print("aretha glyphs: the whole redrawn: CPU", timed(cpu, whole) // 1000, "us,", gpu.device.name(), timed(gpu, whole) // 1000, "us (median)")
    print("aretha glyphs: a line changed: CPU", timed(cpu, line) // 1000, "us,", gpu.device.name(), timed(gpu, line) // 1000, "us (median)")
