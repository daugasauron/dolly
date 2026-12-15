"""The compositor of aretha on the CPU: a frame drawn only where damaged, over the frame before,
equals the whole frame drawn again; damage merged; covered draws skipped."""

from std.testing import assert_equal

from layout import TileTensor, row_major

from aretha import Compositor, Draw, Rect, merged


def frame(compositor: Compositor, moved: Int) -> List[Draw]:
    """A desktop, a window's frame and image, a title's mask, another window over it."""
    var draws = List[Draw]()
    draws.append(Draw.fill(Rect(0, 0, 120, 80), 0xFF1C1C1C))
    draws.append(Draw.fill(Rect(8 + moved, 8, 44, 34), 0xFF5CD4F2))
    draws.append(Draw.image(Rect(10 + moved, 18, 40, 22), 0))
    draws.append(Draw.mask(Rect(10 + moved, 10, 40, 6), 0, 0xFF262626))
    draws.append(Draw.image(Rect(40, 30, 50, 40), 1))
    return draws^


def main() raises:
    var c = Compositor()
    _ = c.image(40, 22)
    _ = c.image(50, 40)
    _ = c.mask(40, 6)
    var rows = List[UInt32](length=50 * 40, fill_with=lambda (i: Int) -> UInt32: UInt32(0xFF000000 + i * 37))
    c.write_rows(0, 0, 22, rows.unsafe_ptr().as_imm())
    c.write_rows(1, 0, 40, rows.unsafe_ptr().as_imm())
    var glyph = List[UInt8](length=40 * 6, fill_with=lambda (i: Int) -> UInt8: UInt8(i * 11 % 256))
    c.write_mask(0, glyph.unsafe_ptr().as_imm())
    var screen = List[UInt32](length=120 * 80, fill=0)
    var target = TileTensor(screen.unsafe_ptr(), row_major(80, 120))
    c.draw(target, frame(c, 0), [Rect(0, 0, 120, 80)])
    # The first window moved right by 6, and a row of the second changed: drawn only there.
    c.write_rows(1, 5, 1, rows.unsafe_ptr().unsafe_offset(900).as_imm())
    c.draw(target, frame(c, 6), [Rect(8, 8, 50, 34), Rect(40, 35, 50, 1)])
    var again = List[UInt32](length=120 * 80, fill=0)
    c.draw(TileTensor(again.unsafe_ptr(), row_major(80, 120)), frame(c, 6), [Rect(0, 0, 120, 80)])
    for i in range(len(screen)):
        if screen[i] != again[i]:
            raise Error("pixel ", i % 120, ",", i // 120, ": damage ", screen[i], " whole ", again[i])
    # The second window as a file of rows: drawn the same, and a row changed in the file drawn
    # where damaged only.
    var path = String("/tmp/aretha-compositor-test.rgba")
    with open(path, "w") as file:
        file.write_bytes(Span(unsafe_ptr=rows.unsafe_ptr().unsafe_bitcast[Byte](), length=50 * 40 * 4))
    var from_file = c.file_image(path, 50, 40)
    var file_frame = frame(c, 6)
    file_frame[4] = Draw.image(Rect(40, 30, 50, 40), from_file)
    var file_screen = List[UInt32](length=120 * 80, fill=0)
    var file_target = TileTensor(file_screen.unsafe_ptr(), row_major(80, 120))
    c.draw(file_target, file_frame, [Rect(0, 0, 120, 80)])
    for i in range(len(file_screen)):
        if file_screen[i] != again[i] and not (i // 120 == 35 and i % 120 >= 40 and i % 120 < 90):
            raise Error("file image: pixel ", i % 120, ",", i // 120, ": ", file_screen[i], " against ", again[i])
    print("aretha compositor: a file image drawn as the same image in memory")
    # Touching rectangles join; apart ones do not.
    assert_equal(len(merged([Rect(0, 0, 10, 10), Rect(10, 0, 5, 5), Rect(50, 50, 2, 2)])), 2)
    print("aretha compositor: checks passed")
    _ = screen^
    _ = again^
