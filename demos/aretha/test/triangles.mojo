"""The triangles of aretha on the CPU and the program's device: a translucent quad of two triangles covers each of its pixels once
(the shared edge too); a textured quad whose texture's points match its pixels shows the image; a
clipped triangle shows only inside its clip; both frames are equal; then a user interface's
thousands of triangles, timed on each."""

from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from aretha import TRIANGLE, Compositor, Draw, Rect, Triangle, Vertex
from tina.device import Device

comptime W = 200
comptime H = 120
comptime HALF_WHITE: UInt32 = 0x80FFFFFF


def quad(x: Float32, y: Float32, w: Float32, h: Float32, colour: UInt32, u: Float32 = 0, v: Float32 = 0) -> List[Triangle]:
    """Two triangles sharing the diagonal from top left to bottom right, as Dear ImGui draws a box."""
    var a = Vertex(x, y, u, v, colour)
    var b = Vertex(x + w, y, u + w, v, colour)
    var c = Vertex(x + w, y + h, u + w, v + h, colour)
    var d = Vertex(x, y + h, u, v + h, colour)
    return [Triangle.of(a, b, c), Triangle.of(a, c, d)]


def pixels(c: Compositor) raises -> List[UInt32]:
    var shown = List[UInt32](length=W * H, fill=0)
    c.read(Rect(0, 0, W, H), shown.unsafe_ptr(), W)
    return shown^


def scene(mut c: Compositor, image: Int) raises -> List[UInt32]:
    """A black screen; a translucent quad; a textured one; a gradient triangle clipped."""
    var triangles = quad(10, 10, 40, 30, HALF_WHITE)
    triangles += quad(80, 20, 32, 32, 0xFFFFFFFF)
    triangles.append(Triangle.of(Vertex(130, 10, 0, 0, 0xFF0000FF), Vertex(190, 40, 0, 0, 0xFF00FF00), Vertex(140, 110, 0, 0, 0xFFFF0000)))
    var draws: List[Draw] = [Draw.fill(Rect(0, 0, W, H), 0xFF000000)]
    draws.append(Draw.triangle(0, triangles[0]))
    draws.append(Draw.triangle(1, triangles[1]))
    draws.append(Draw.triangle(2, triangles[2], image))
    draws.append(Draw.triangle(3, triangles[3], image))
    draws.append(Draw.triangle(4, triangles[4]).clipped(Rect(130, 10, 60, 50)))
    c.draw(draws, [Rect(0, 0, W, H)], triangles)
    return pixels(c)


def timed(mut c: Compositor, draws: List[Draw], triangles: List[Triangle]) raises:
    var times = List[Int]()
    for _ in range(10):
        var start = perf_counter_ns()
        c.draw(draws, [Rect(0, 0, W, H)], triangles)
        _ = pixels(c)  # Until the device has drawn it.
        times.append(Int(perf_counter_ns() - start))
    sort(times)
    print("aretha triangles:", c.device.name(), len(triangles), "triangles,", times[5] // 1000, "us a frame (median)")


def made(gpu: Bool, texture: List[UInt32]) raises -> Tuple[Compositor, Int]:
    var c = Compositor(W, H, Device(cpu=not gpu))
    var image = c.image(32, 32)
    c.write_rows(image, 0, 32, texture.unsafe_ptr().as_imm())
    return (c^, image)


def main() raises:
    var texture = List[UInt32](length=32 * 32, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF000000 | (i * 0x00030507 & 0xFFFFFF)))
    var cpu = made(False, texture)
    var shown = scene(cpu[0], cpu[1])
    # The translucent quad: each pixel half white over black, once, the diagonal's too; nothing around it.
    var half = shown[20 * W + 20]
    for y in range(10, 40):
        for x in range(10, 50):
            assert_equal(shown[y * W + x], half, String("the quad at ", x, ",", y))
    assert_equal(shown[9 * W + 20], 0xFF000000)
    assert_equal(shown[20 * W + 50], 0xFF000000)
    assert_true(half != 0xFF000000 and half != 0xFFFFFFFF)
    # The textured quad: the image, pixel for pixel.
    for y in range(32):
        for x in range(32):
            assert_equal(shown[(20 + y) * W + 80 + x], texture[y * 32 + x], String("the texture at ", x, ",", y))
    # The clipped triangle: none of it below its clip.
    for y in range(60, H):
        for x in range(130, 190):
            assert_equal(shown[y * W + x], 0xFF000000, String("below the clip at ", x, ",", y))
    # A triangle with no area draws nothing.
    var flat = Triangle.of(Vertex(10, 50, 0, 0, 0xFFFFFFFF), Vertex(60, 50, 0, 0, 0xFFFFFFFF), Vertex(110, 50, 0, 0, 0xFFFFFFFF))
    var line = Compositor(W, H, Device(cpu=True))
    line.draw([Draw.fill(Rect(0, 0, W, H), 0xFF000000), Draw.triangle(0, flat)], [Rect(0, 0, W, H)], [flat])
    for value in pixels(line):
        assert_equal(value, 0xFF000000)
    print("aretha triangles: a quad's pixels once, a texture's exactly, a clip kept, a line nothing")

    var gpu = made(True, texture)
    print("aretha triangles: on", gpu[0].device.name())
    var other = scene(gpu[0], gpu[1])
    for i in range(W * H):
        if other[i] != shown[i]:
            raise Error("pixel ", i % W, ",", i // W, ": ", other[i], " against the CPU's ", shown[i])
    print("aretha triangles: both frames equal")

    # A user interface's frame: 4,000 boxes of two triangles each, drawn whole, on each.
    var many = List[Triangle]()
    var draws: List[Draw] = [Draw.fill(Rect(0, 0, W, H), 0xFF101010)]
    for i in range(4000):
        var x = Float32(i * 37 % (W - 12))
        var y = Float32(i * 53 % (H - 12))
        for t in quad(x, y, 12, 9, 0xC0000000 | UInt32(i * 2654435761 % 0xFFFFFF)):
            draws.append(Draw.triangle(len(many), t))
            many.append(t)
    timed(cpu[0], draws, many)
    timed(gpu[0], draws, many)
