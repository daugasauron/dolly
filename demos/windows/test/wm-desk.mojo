"""The desk of wm without its files: windows placed, focused, raised and minimized, a dock along
the bottom, a raise request, a window gone, and the desk drawn with a title's glyphs."""

from std.testing import assert_equal, assert_false, assert_true

from layout import TileTensor, row_major

from desk import ACCENT, DESKTOP, SHADE, TEXT, Desk
from win import CLOSE, FOCUS, POINTER, PRESS, SURFACE, Event


def sent(desk: Desk, id: UInt64, type: UInt32) -> Int:
    """How many events of the type the outbox holds for the window."""
    var count = 0
    for s in desk.outbox:
        count += Int(s.id == id and s.event.type == type)
    return count


def main() raises:
    var desk = Desk(800, 600)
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
    # Drawn: the desktop, the focused window's frame in the accent, the others' in the shade.
    for i in range(len(desk.windows)):
        for p in range(len(desk.windows[i].pixels)):
            desk.windows[i].pixels[p] = 0xFF000000 | UInt32(desk.windows[i].id * 40)
    # The third window's title glyphs, solid: its unfocused bar shows the text's colour there.
    var three = desk.find(4)
    desk.windows[three].title_mask = List[UInt8](length=(200 + 4) * 22, fill=255)
    var screen = List[UInt32](length=800 * 600, fill=0)
    desk.draw(TileTensor(screen.unsafe_ptr(), row_major(600, 800)))
    assert_equal(screen[105 * 800 + 280], TEXT)
    assert_equal(screen[5 * 800 + 5], DESKTOP)
    assert_equal(screen[(62 - 1) * 800 + 41], ACCENT)
    assert_equal(screen[(62 + 10) * 800 + 50], 0xFF000000 | 40)
    assert_equal(screen[140 * 800 + 300], SHADE)
    assert_equal(screen[(600 - 10) * 800 + 10], 0xFF000000 | 120)
    # Gone: the focus to the top window shown.
    desk.manage("gone 1")
    assert_equal(desk.focused, 4)
    print("desk: checks passed")
    _ = screen^
