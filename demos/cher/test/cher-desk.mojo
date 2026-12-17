"""The desk of cher without its files: windows placed, focused and raised, a window that asks to fill
(at once, and late), the pointer's shape over a window, a window gone, and the desk drawn with a
title's glyphs."""

from std.testing import assert_equal, assert_false, assert_true

from aretha import Rect
from desk import ACCENT, BORDER, DESKTOP, SHADE, TEXT, TITLE, Desk
from tina import CLOSE, FOCUS, MOVE, POINTER, PRESS, RESIZE, Record, change


def sent(desk: Desk, id: UInt64, type: UInt32) -> Int:
    """How many records of the type the outbox holds for the window."""
    var count = 0
    for s in desk.outbox:
        count += Int(s.id == id and s.record.type == type)
    return count


def last(desk: Desk, id: UInt64, type: UInt32) -> Record:
    """The outbox's last record of the type for the window."""
    for s in reversed(desk.outbox):
        if s.id == id and s.record.type == type:
            return s.record.copy()
    return Record.of(0)


def line(mut desk: Desk, text: StringSlice) raises:
    desk.manage(change(text).value())


def main() raises:
    var desk = Desk(800, 600, files=False)
    line(desk, "new 1 200 100 0 default 0 one")
    line(desk, "new 2 200 100 0 default 0 two words")
    line(desk, "new 4 200 100 0 default 0 three")
    assert_equal(desk.windows[0].x, 40)
    assert_equal(desk.windows[0].y, 62)
    assert_equal(desk.windows[1].x, 70)
    assert_equal(desk.windows[1].title, "two words")
    assert_equal(desk.windows[2].x, 100)
    assert_equal(desk.focused, 4)
    # A window that asks to fill: the screen below the bar (none here), without decorations.
    line(desk, "new 3 100 28 1 default 0 filler")
    assert_equal(desk.windows[3].x, 0)
    assert_equal(desk.windows[3].y, 0)
    assert_equal(sent(desk, 3, RESIZE), 1)
    assert_equal(last(desk, 3, RESIZE).x, 800)
    assert_equal(last(desk, 3, RESIZE).y, 600)
    # One that asks after its window is open.
    line(desk, "new 5 100 28 0 default 0 late")
    assert_equal(sent(desk, 5, RESIZE), 0)
    line(desk, "ctl 5 100 28 1 default 0 late")
    assert_equal(sent(desk, 5, RESIZE), 1)
    line(desk, "gone 5")
    assert_equal(desk.focused, 3)
    # The pointer over the second window's pixels takes its shape; over the desktop, the default.
    line(desk, "ctl 2 200 100 0 text 0 two words")
    desk.route(Record.of(POINTER, MOVE, 80, 150))  # Window two's pixels, the third's frame not over them.
    assert_equal(desk.cursor, "text")
    desk.route(Record.of(POINTER, MOVE, 700, 500))
    assert_equal(desk.cursor, "default")
    # A press in the first window's pixels raises and focuses it, and reaches it at its own point.
    desk.outbox.clear()
    desk.route(Record.of(POINTER, PRESS, 45, 70))
    assert_equal(desk.windows[len(desk.windows) - 1].id, 1)
    assert_equal(desk.focused, 1)
    assert_equal(sent(desk, 3, FOCUS), 1)
    assert_equal(desk.outbox[len(desk.outbox) - 1].record.x, 5)
    assert_equal(desk.outbox[len(desk.outbox) - 1].record.y, 8)
    var one = desk.windows[len(desk.windows) - 1].copy()
    # Its close box asks the program to close.
    desk.outbox.clear()
    desk.route(Record.of(POINTER, PRESS, Desk.close_left(one) + 2, Desk.box_top(one) + 2))
    assert_equal(sent(desk, 1, CLOSE), 1)
    # Drawn: the desktop, the focused window's frame in the accent, the others' in the shade, the
    # windows' pixels, and the third window's title glyphs (solid) in the text's colour.
    for i in range(len(desk.windows)):
        ref w = desk.windows[i]
        var pixels = List[UInt32](length=w.width * w.height, fill=0xFF000000 | UInt32(w.id * 40))
        desk.compositor.write_rows(w.image, 0, w.height, pixels.unsafe_ptr().as_imm())
    var three = desk.find(4)
    var glyphs = List[UInt8](length=(200 + 4) * 22, fill=255)
    desk.compositor.write_mask(desk.windows[three].title_mask, glyphs.unsafe_ptr().as_imm())
    var screen = List[UInt32](length=800 * 600, fill=0)
    _ = desk.draw()
    desk.compositor.read(Rect(0, 0, 800, 600), screen.unsafe_ptr(), 800)
    assert_equal(screen[105 * 800 + 280], TEXT)
    assert_equal(screen[500 * 800 + 700], DESKTOP)
    assert_equal(screen[(62 - 1) * 800 + 41], ACCENT)
    assert_equal(screen[(62 + 10) * 800 + 50], 0xFF000000 | 40)
    assert_equal(screen[140 * 800 + 300], SHADE)
    assert_equal(screen[10 * 800 + 10], 0xFF000000 | 120)  # The filler's pixels, at the top left.
    # Damage only: a row of the first window changed, drawn where damaged, then the whole screen
    # drawn again: the two equal.
    var row = List[UInt32](length=200, fill=0xFF0000FF)
    desk.compositor.write_rows(desk.windows[desk.find(1)].image, 30, 1, row.unsafe_ptr().as_imm())
    desk.damaged(1, 30, 1)
    desk.framed.clear()
    _ = desk.draw()
    desk.compositor.read(Rect(0, 0, 800, 600), screen.unsafe_ptr(), 800)
    # Told FRAME once the page shows the frame: the window drawn alone.
    assert_equal(len(desk.framed), 1)
    assert_equal(desk.framed[0], 1)
    var whole = List[UInt32](length=800 * 600, fill=0)
    desk.damage.append(Rect(0, 0, 800, 600))
    _ = desk.draw()
    desk.compositor.read(Rect(0, 0, 800, 600), whole.unsafe_ptr(), 800)
    for i in range(len(whole)):
        if whole[i] != screen[i]:
            raise Error("pixel ", i % 800, ",", i // 800, ": damage ", screen[i], " whole ", whole[i])
    _ = row^
    _ = whole^
    # Gone: the focus to the top window.
    line(desk, "gone 1")
    assert_equal(desk.focused, 3)
    # A window drawn into its own buffer on the device (a surface): its image named for the program to import, and
    # again when it returns to its file.
    var image = desk.windows[desk.find(3)].image
    line(desk, String("ctl 3 ", desk.windows[desk.find(3)].width, " ", desk.windows[desk.find(3)].height, " 0 default 77 three"))
    assert_equal(len(desk.surfaced), 1)
    assert_equal(desk.surfaced[0][0], image)
    assert_equal(desk.surfaced[0][1], 77)
    desk.surfaced.clear()
    line(desk, String("ctl 3 ", desk.windows[desk.find(3)].width, " ", desk.windows[desk.find(3)].height, " 0 default 0 three"))
    assert_equal(desk.surfaced[0][1], 0)
    # Workspaces: the next and the one before among those with windows, round from the last; the
    # first without any.
    var spaces = Desk(800, 600, files=False)
    for workspace in [1, 3, 4]:
        spaces.workspace = workspace
        line(spaces, String("new ", workspace, " 100 100 0 default 0 w", workspace))
    spaces.workspace = 1
    assert_equal(spaces.step(1), 3)
    assert_equal(spaces.step(-1), 4)
    spaces.workspace = 4
    assert_equal(spaces.step(1), 1)
    assert_equal(spaces.step(-1), 3)
    assert_equal(spaces.empty(), 2)
    print("desk: checks passed")
    _ = screen^
