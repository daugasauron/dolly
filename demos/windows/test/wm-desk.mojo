"""The desk of wm without its files: windows placed, focused, raised and minimized, a dock along
the bottom, a raise request, a window gone, and the desk drawn with a title's glyphs."""

from std.testing import assert_equal, assert_false, assert_true

from layout import TileTensor, row_major

from desk import ACCENT, DESKTOP, SHADE, TEXT, Desk
from aretha import Rect
from win import CLOSE, FOCUS, FRAME, POINTER, PRESS, SURFACE, Event


def sent(desk: Desk, id: UInt64, type: UInt32) -> Int:
    """How many events of the type the outbox holds for the window."""
    var count = 0
    for s in desk.outbox:
        count += Int(s.id == id and s.event.type == type)
    return count


def main() raises:
    var desk = Desk(800, 600, files=False)
    desk.manage("new 1 200 100 normal one")
    desk.manage("new 2 200 100 normal two words")
    assert_equal(desk.windows[0].x, 40)
    assert_equal(desk.windows[0].y, 62)
    assert_equal(desk.windows[1].x, 70)
    assert_equal(desk.windows[1].title, "two words")
    assert_equal(desk.focused, 2)
    # A dock: along the bottom, asked for the screen's width, not focused, not cascaded.
    desk.manage("new 3 100 28 dock taskbar")
    assert_equal(desk.windows[2].y, 600 - 28)
    assert_equal(sent(desk, 3, SURFACE), 1)
    assert_equal(desk.focused, 2)
    # A dock whose kind comes after its window: it gives up the focus it was given.
    desk.manage("new 5 100 28 normal late")
    desk.manage("ctl 5 100 28 dock late")
    assert_equal(desk.focused, 2)
    desk.manage("gone 5")
    desk.manage("new 4 200 100 normal three")
    assert_equal(desk.windows[3].x, 100)
    # A press in the first window's pixels raises and focuses it, and reaches it at its own point.
    desk.outbox.clear()
    desk.route(Event.simple(POINTER, PRESS, 45, 70))
    assert_equal(desk.windows[len(desk.windows) - 1].id, 1)
    assert_equal(desk.focused, 1)
    assert_equal(sent(desk, 4, FOCUS), 1)
    assert_equal(desk.outbox[len(desk.outbox) - 1].event.x, 5)
    assert_equal(desk.outbox[len(desk.outbox) - 1].event.y, 8)
    # Its minimize box: minimized, the focus to the top window shown.
    var one = desk.windows[len(desk.windows) - 1].copy()
    desk.route(Event.simple(POINTER, PRESS, Desk.minimize_left(one) + 2, Desk.box_top(one) + 2))
    assert_true(desk.windows[len(desk.windows) - 1].minimized)
    assert_equal(desk.focused, 4)
    # A raise request brings it back on top, focused.
    desk.manage("raise 1")
    assert_false(desk.windows[len(desk.windows) - 1].minimized)
    assert_equal(desk.focused, 1)
    # Its close box asks the program to close.
    desk.outbox.clear()
    desk.route(Event.simple(POINTER, PRESS, Desk.close_left(one) + 2, Desk.box_top(one) + 2))
    assert_equal(sent(desk, 1, CLOSE), 1)
    # Drawn: the desktop, the focused window's frame in the accent, the others' in the shade, a
    # window's pixels, the dock's, and the third window's title glyphs (solid) in the text's colour.
    for i in range(len(desk.windows)):
        ref w = desk.windows[i]
        var pixels = List[UInt32](length=w.width * w.height, fill=0xFF000000 | UInt32(w.id * 40))
        desk.compositor.write_rows(w.image, 0, w.height, pixels.unsafe_ptr().as_imm())
    var three = desk.find(4)
    var glyphs = List[UInt8](length=(200 + 4) * 22, fill=255)
    desk.compositor.write_mask(desk.windows[three].title_mask, glyphs.unsafe_ptr().as_imm())
    var screen = List[UInt32](length=800 * 600, fill=0)
    desk.draw(TileTensor(screen.unsafe_ptr(), row_major(600, 800)))
    assert_equal(screen[105 * 800 + 280], TEXT)
    assert_equal(screen[5 * 800 + 5], DESKTOP)
    assert_equal(screen[(62 - 1) * 800 + 41], ACCENT)
    assert_equal(screen[(62 + 10) * 800 + 50], 0xFF000000 | 40)
    assert_equal(screen[140 * 800 + 300], SHADE)
    assert_equal(screen[(600 - 10) * 800 + 10], 0xFF000000 | 120)
    # Damage only: a row of the first window changed, then drawn into the same frame and into one
    # drawn whole: the two equal (the frame before's damage is drawn again too, as on the display).
    var row = List[UInt32](length=200, fill=0xFF0000FF)
    desk.compositor.write_rows(desk.windows[desk.find(1)].image, 30, 1, row.unsafe_ptr().as_imm())
    desk.damaged(1, 30, 1)
    desk.outbox.clear()
    desk.draw(TileTensor(screen.unsafe_ptr(), row_major(600, 800)))
    assert_equal(sent(desk, 1, FRAME), 1)
    assert_equal(sent(desk, 4, FRAME), 0)
    var whole = List[UInt32](length=800 * 600, fill=0)
    desk.damage.append(Rect(0, 0, 800, 600))
    desk.draw(TileTensor(whole.unsafe_ptr(), row_major(600, 800)))
    for i in range(len(whole)):
        if whole[i] != screen[i]:
            raise Error("pixel ", i % 800, ",", i // 800, ": damage ", screen[i], " whole ", whole[i])
    _ = row^
    _ = whole^
    # Gone: the focus to the top window shown.
    desk.manage("gone 1")
    assert_equal(desk.focused, 4)
    print("desk: checks passed")
    _ = screen^
