"""whitney's text on the CPU and the program's device: lines through the glyph atlas draw the same frame, each
glyph drawn into the atlas once, a clipped line only inside its clip; then a terminal's screen of
text, 60 lines of 200 characters, timed whole and a line changed. Usage: text [FONT], IosevkaTerm by
default."""

from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from aretha import Compositor, Draw, Rect
from tina.device import Device
from whitney import Atlas, DrawList, Font

comptime W = 1800
comptime H = 1200
comptime COLUMNS = 200
comptime LINES = 60


def screen(mut atlas: Atlas, mut c: Compositor, shift: Int, only: Int = -1) raises -> List[Draw]:
    """A background and 60 lines of 200 printable characters, or only line `only` (what reaches its
    damage); `shift` changes line 30."""
    var draws: List[Draw] = [Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C)]
    for line in range(LINES):
        if only >= 0 and line != only:
            continue
        var text = String()
        for column in range(COLUMNS):
            text += chr(32 + (line * 31 + column * 7 + (shift if line == 30 else 0)) % 95)
        _ = atlas.line(c, text, 0, line * 20 + 15, 0xFFF2D45C, draws)
    return draws^


def pixels(c: Compositor) raises -> List[UInt32]:
    var shown = List[UInt32](length=W * H, fill=0)
    c.read(Rect(0, 0, W, H), shown.unsafe_ptr(), W)
    return shown^


def timed(mut atlas: Atlas, mut c: Compositor, damage: List[Rect], only: Int = -1) raises -> Int:
    var corner = UInt32(0)
    var times = List[Int]()
    for n in range(30):
        var start = perf_counter_ns()
        c.draw(screen(atlas, c, n, only), damage)
        c.read(Rect(0, 0, 1, 1), Pointer(to=corner), 1)  # Until the device has drawn the frame.
        times.append(perf_counter_ns() - start)
    sort(times)
    return times[15]


def main() raises:
    var path = String(argv()[1]) if len(argv()) > 1 else String("/usr/share/fonts/IosevkaTerm-SemiBold.ttf")
    var cpu = Compositor(W, H, Device(cpu=True))
    var gpu = Compositor(W, H)
    var on_cpu = Atlas(Font(path, 20), cpu)
    var on_device = Atlas(Font(path, 20), gpu)
    print("whitney text: on", gpu.device.name(), "and the CPU")
    var whole: List[Rect] = [Rect(0, 0, W, H)]
    for c in [0, 1]:
        ref compositor = cpu if c == 0 else gpu
        ref atlas = on_cpu if c == 0 else on_device
        var draws: List[Draw] = [Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C)]
        var end = atlas.line(compositor, "Hello, whitney: glyphs from an atlas.", 10, 40, 0xFFF2D45C, draws)
        _ = atlas.line(compositor, "Hello again", end + 10, 40, 0xFF5CD4F2, draws)
        compositor.draw(draws, whole)
    # "Hello, whitney: glyphs from an atlas." and "Hello again" have 21 different characters, a space one.
    assert_equal(len(on_cpu.glyphs), 21)
    var expected = pixels(cpu)
    var shown = pixels(gpu)
    var inked = 0
    for i in range(W * H):
        if shown[i] != expected[i]:
            raise Error("pixel ", i % W, ",", i // W, ": ", shown[i], " against the CPU's ", expected[i])
        inked += Int(expected[i] != 0xFF1C1C1C)
    assert_true(inked > 1000, "the text has ink")
    print("whitney text: both frames equal,", inked, "pixels inked")
    # Clipped to the left half of its first word: ink there, none right of it, on both.
    for c in [0, 1]:
        ref compositor = cpu if c == 0 else gpu
        ref atlas = on_cpu if c == 0 else on_device
        var list = DrawList()
        list.rect(Rect(0, 0, W, H), 0xFF1C1C1C)
        list.clip(Rect(10, 20, 25, 30))
        _ = list.text(atlas, compositor, "Hello, whitney", 10, 40, 0xFFF2D45C)
        list.unclip()
        compositor.draw(list.draws, whole)
        var clipped = pixels(compositor)
        var inside = 0
        var outside = 0
        for i in range(W * H):
            if clipped[i] != 0xFF1C1C1C:
                var x = i % W
                var y = i // W
                if x >= 10 and x < 35 and y >= 20 and y < 50:
                    inside += 1
                else:
                    outside += 1
        assert_true(inside > 50, "ink inside the clip")
        assert_equal(outside, 0)
    print("whitney text: a clipped line inked only inside its clip")
    var line: List[Rect] = [Rect(0, 30 * 20, W, 20)]
    print("whitney text: 60 lines of 200 redrawn: CPU", timed(on_cpu, cpu, whole) // 1000, "us,", gpu.device.name(), timed(on_device, gpu, whole) // 1000, "us (median)")
    print("whitney text: a line changed: CPU", timed(on_cpu, cpu, line, 30) // 1000, "us,", gpu.device.name(), timed(on_device, gpu, line, 30) // 1000, "us (median)")
