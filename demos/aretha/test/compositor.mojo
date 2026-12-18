"""The compositor of aretha on the CPU (its device the same code as any other): a frame drawn only where damaged, over the frame before,
equals the whole frame drawn again; a file image draws as the same image in memory; a mask's
sub-rectangle (a glyph of an atlas) as a mask of just that part; rows moved within the screen;
damage merged."""

from std.testing import assert_equal

from aretha import Compositor, Draw, Rect, merged
from tina.device import Device

comptime W = 120
comptime H = 80


def frame(moved: Int, second: Int = 1) -> List[Draw]:
    """A desktop, a window's frame and image, a title's mask, another window over it."""
    var draws = List[Draw]()
    draws.append(Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C))
    draws.append(Draw.fill(Rect(8 + moved, 8, 44, 34), 0xFF5CD4F2))
    draws.append(Draw.image(Rect(10 + moved, 18, 40, 22), 0))
    draws.append(Draw.mask(Rect(10 + moved, 10, 40, 6), 0, 0xFF262626))
    draws.append(Draw.image(Rect(40, 30, 50, 40), second))
    return draws^


def made(rows: List[UInt32], glyph: List[UInt8]) raises -> Compositor:
    var c = Compositor(W, H, Device(cpu=True))
    _ = c.image(40, 22)
    _ = c.image(50, 40)
    _ = c.mask(40, 6)
    c.write_rows(0, 0, 22, rows.unsafe_ptr().as_imm())
    c.write_rows(1, 0, 40, rows.unsafe_ptr().as_imm())
    c.write_mask(0, glyph.unsafe_ptr().as_imm())
    return c^


def pixels(c: Compositor) raises -> List[UInt32]:
    var shown = List[UInt32](length=W * H, fill=0)
    c.read(Rect(0, 0, W, H), shown.unsafe_ptr(), W)
    return shown^


def main() raises:
    var rows = List[UInt32](length=50 * 40, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF000000 + i * 37))
    var glyph = List[UInt8](length=40 * 6, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 11 % 256))
    var whole: List[Rect] = [Rect(0, 0, W, H)]
    var c = made(rows, glyph)
    c.draw(frame(0), whole)
    # The first window moved right by 6, and a row of the second changed: drawn only there.
    c.write_rows(1, 5, 1, rows.unsafe_ptr().unsafe_offset(900).as_imm())
    c.draw(frame(6), [Rect(8, 8, 50, 34), Rect(40, 35, 50, 1)])
    var again = made(rows, glyph)
    again.write_rows(1, 5, 1, rows.unsafe_ptr().unsafe_offset(900).as_imm())
    again.draw(frame(6), whole)
    var damaged = pixels(c)
    var expected = pixels(again)
    for i in range(W * H):
        if damaged[i] != expected[i]:
            raise Error("pixel ", i % W, ",", i // W, ": damage ", damaged[i], " whole ", expected[i])
    # Rows moved up 10 within the screen: each now shows what the row 10 below it showed.
    var before = pixels(c)
    c.move(30, 40, 20)
    var after = pixels(c)
    for y in range(H):
        var source = y + 10 if y >= 20 and y < 60 else y
        for x in range(W):
            assert_equal(after[y * W + x], before[source * W + x])
    c.draw(frame(6), whole)
    # The second window as a file of rows: drawn the same.
    var path = String("/tmp/aretha-compositor-test.rgba")
    with open(path, "w") as file:
        file.write_bytes(Span(unsafe_ptr=rows.unsafe_ptr().unsafe_bitcast[Byte](), length=50 * 40 * 4))
    var from_file = made(rows, glyph)
    from_file.draw(frame(6, from_file.file_image(path, 50, 40)), whole)
    var file_pixels = pixels(from_file)
    for i in range(W * H):
        if file_pixels[i] != expected[i] and not (i // W == 35 and i % W >= 40 and i % W < 90):
            raise Error("file image: pixel ", i % W, ",", i // W, ": ", file_pixels[i], " against ", expected[i])
    # A glyph of an atlas: the mask's 20 by 3 pixels from (10, 2), as a mask of just those.
    var glyph_only = List[UInt8](length=20 * 3, fill=0)
    for y in range(3):
        for x in range(20):
            glyph_only[y * 20 + x] = glyph[(2 + y) * 40 + 10 + x]
    var atlas = made(rows, glyph)
    var alone = made(rows, glyph)
    var part = alone.mask(20, 3)
    alone.write_mask(part, glyph_only.unsafe_ptr().as_imm())
    atlas.draw([Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C), Draw.mask(Rect(70, 5, 20, 3), 0, 0xFFF2D45C, 10, 2)], whole)
    alone.draw([Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C), Draw.mask(Rect(70, 5, 20, 3), part, 0xFFF2D45C)], whole)
    var from_atlas = pixels(atlas)
    var from_alone = pixels(alone)
    for i in range(W * H):
        if from_atlas[i] != from_alone[i]:
            raise Error("atlas: pixel ", i % W, ",", i // W, ": ", from_atlas[i], " against ", from_alone[i])
    # A clip shows the draw's part inside it, as a damage of that part would: the window's image
    # scaled, clipped to its middle.
    var scaled = Draw.image(Rect(10, 10, 100, 60), 1)
    var clipped = made(rows, glyph)
    var cut = made(rows, glyph)
    clipped.draw([Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C), scaled.clipped(Rect(30, 20, 50, 30))], whole)
    cut.draw([Draw.fill(Rect(0, 0, W, H), 0xFF1C1C1C)], whole)
    cut.draw([scaled], [Rect(30, 20, 50, 30)])
    var from_clip = pixels(clipped)
    var from_damage = pixels(cut)
    for i in range(W * H):
        if from_clip[i] != from_damage[i]:
            raise Error("clip: pixel ", i % W, ",", i // W, ": ", from_clip[i], " against ", from_damage[i])
    # Touching rectangles join; apart ones do not.
    assert_equal(len(merged([Rect(0, 0, 10, 10), Rect(10, 0, 5, 5), Rect(50, 50, 2, 2)])), 2)
    print("aretha compositor: checks passed")
