"""The desk of cher without its files: windows placed, focused and raised, a window that asks to fill
(at once, and late), the pointer's shape over a window, a window gone, and the desk drawn with a
title's glyphs; the decorations at the screen's scale; the title bar's controls (minimize, window,
fullscreen, close) and a window shown again; windows framed and a desktop; a phone's swipe between
workspaces by the clock the test sets: held until it has a way, followed one to one, settled by
distance and by speed, a press during the settle, a vertical drag the window's."""

from std.os import makedirs, remove, rmdir
from std.tempfile import mkdtemp
from std.testing import assert_equal, assert_false, assert_true

from aretha import Rect
from desk import ACCENT, DARK, DESKTOP, SHADE, Desk
from tina import CLOSE, FOCUS, KEY, MOVE, POINTER, PRESS, RELEASE, RESIZE, SHOWN, Record, change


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


def pointer(mut desk: Desk, action: UInt32, x: Int, y: Int, now: Int) raises:
    desk.now = now
    desk.route(Record.of(POINTER, action, x, y))


def painted(mut desk: Desk, id: UInt64, colour: UInt32) raises:
    """The window's pixels all of one colour."""
    ref w = desk.windows[desk.find(id)]
    var pixels = List[UInt32](length=w.width * w.height, fill=colour)
    desk.compositor.write_rows(w.image, 0, w.height, pixels.unsafe_ptr().as_imm())


def pixel(mut desk: Desk, x: Int, y: Int) raises -> UInt32:
    """The screen's pixel once the desk is drawn whole."""
    var screen = List[UInt32](length=desk.width * desk.height, fill=0)
    desk.everything()
    _ = desk.draw()
    desk.compositor.read(Rect(0, 0, desk.width, desk.height), screen.unsafe_ptr(), desk.width)
    return screen[y * desk.width + x]


def control(desk: Desk, id: UInt64, which: Int) -> Tuple[Int, Int]:
    """A point of the window's control (0 minimize, 1 window, 2 fullscreen, 3 close)."""
    ref w = desk.windows[desk.find(id)]
    return (desk.controls_left(w) + which * desk.control + 2, desk.title_top(w) + 2)


def windows() raises:
    var desk = Desk(800, 600, files=False)
    line(desk, "new 1 200 100 0 default 0 one")
    line(desk, "new 2 200 100 0 default 0 two words")
    line(desk, "new 4 200 100 0 default 0 three")
    assert_equal(desk.windows[0].x, 40)
    assert_equal(desk.windows[0].y, 64)
    assert_equal(desk.windows[1].x, 72)
    assert_equal(desk.windows[1].title, "two words")
    assert_equal(desk.windows[2].x, 104)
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
    desk.route(Record.of(POINTER, PRESS, 45, 72))
    assert_equal(desk.windows[len(desk.windows) - 1].id, 1)
    assert_equal(desk.focused, 1)
    assert_equal(sent(desk, 3, FOCUS), 1)
    assert_equal(desk.outbox[len(desk.outbox) - 1].record.x, 5)
    assert_equal(desk.outbox[len(desk.outbox) - 1].record.y, 8)
    desk.route(Record.of(POINTER, RELEASE, 45, 72))
    # Its close control asks the program to close; the release after it is cher's.
    desk.outbox.clear()
    var close = control(desk, 1, 3)
    desk.route(Record.of(POINTER, PRESS, close[0], close[1]))
    desk.route(Record.of(POINTER, RELEASE, close[0], close[1]))
    assert_equal(sent(desk, 1, CLOSE), 1)
    assert_equal(sent(desk, 1, POINTER), 0)
    # Drawn: the desktop, the focused window's frame in the accent with its title and controls in
    # the dark, the others' frames in the shade, the windows' pixels.
    for i in range(len(desk.windows)):
        var id = desk.windows[i].id
        painted(desk, id, 0xFF000000 | UInt32(id * 40))
    var one = desk.find(1)
    var glyphs = List[UInt8](length=(200 + 2) * 24, fill=255)
    desk.compositor.write_mask(desk.windows[one].title_mask, glyphs.unsafe_ptr().as_imm())
    var screen = List[UInt32](length=800 * 600, fill=0)
    _ = desk.draw()
    desk.compositor.read(Rect(0, 0, 800, 600), screen.unsafe_ptr(), 800)
    assert_equal(screen[50 * 800 + 80], DARK)  # Window one's title.
    assert_equal(screen[51 * 800 + close[0] + 12], DARK)  # Its close control's X, at its middle.
    assert_equal(screen[41 * 800 + desk.controls_left(desk.windows[one]) + 2], ACCENT)  # Beside a glyph.
    assert_equal(screen[500 * 800 + 700], DESKTOP)
    assert_equal(screen[63 * 800 + 41], ACCENT)
    assert_equal(screen[74 * 800 + 50], 0xFF000000 | 40)
    assert_equal(screen[140 * 800 + 304], SHADE)  # Window three's right border.
    assert_equal(screen[80 * 800 + 250], SHADE)  # Window two's title bar, beside its close control's glyph.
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
    assert_equal(desk.surfaced[image], 77)
    line(desk, String("ctl 3 ", desk.windows[desk.find(3)].width, " ", desk.windows[desk.find(3)].height, " 0 default 0 three"))
    assert_equal(desk.surfaced[image], 0)
    # Two sizes before the next picture: the last one's buffer alone, as the first is not of the image's size any more.
    line(desk, "ctl 3 320 200 0 default 78 three")
    line(desk, "ctl 3 330 210 0 default 79 three")
    assert_equal(len(desk.surfaced), 1)
    assert_equal(desk.surfaced[image], 79)
    # A window that closed first: none.
    line(desk, "gone 3")
    assert_equal(len(desk.surfaced), 0)
    _ = screen^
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


def controls() raises:
    # The decorations follow the screen's scale: a title bar of 24 CSS pixels is 48 at twice.
    var scaled = Desk(1600, 1200, files=False)
    line(scaled, "new 1 200 100 0 default 0 one")
    scaled.route(Record.of_resize(1600, 1200, 2000))
    assert_equal(scaled.title, 48)
    assert_equal(scaled.border, 2)
    assert_equal(scaled.control, 56)
    assert_equal(scaled.compositor.mask_sizes[scaled.windows[0].title_mask][1], 48)
    assert_true(scaled.windows[0].relabel)
    # Window: maximized over the screen, framed; again: where it was.
    var desk = Desk(800, 600, files=False)
    line(desk, "new 10 300 200 0 default 0 ten")
    var before = desk.frame(desk.windows[0])
    var window = control(desk, 10, 1)
    pointer(desk, PRESS, window[0], window[1], 0)
    pointer(desk, RELEASE, window[0], window[1], 0)
    assert_true(desk.windows[0].maximized)
    assert_equal(last(desk, 10, RESIZE).x, 798)
    assert_equal(last(desk, 10, RESIZE).y, 574)
    assert_equal(desk.windows[0].x, 1)
    assert_equal(desk.windows[0].y, 25)
    line(desk, "ctl 10 798 574 0 default 0 ten")
    assert_equal(Desk.glyph(desk.windows[0], 1), 2)  # The restore glyph.
    window = control(desk, 10, 1)
    pointer(desk, PRESS, window[0], window[1], 0)
    assert_false(desk.windows[0].maximized)
    assert_equal(last(desk, 10, RESIZE).x, 300)
    assert_equal(desk.windows[0].x, before.x + 1)
    line(desk, "ctl 10 300 200 0 default 0 ten")
    # Minimize: hidden and told so, the focus gone; shown again by its tab (show_window); its tab
    # pressed while it is focused minimizes it.
    line(desk, "new 11 300 200 0 default 0 eleven")
    assert_equal(desk.focused, 11)
    desk.outbox.clear()
    var minimize = control(desk, 11, 0)
    pointer(desk, PRESS, minimize[0], minimize[1], 0)
    assert_true(desk.windows[desk.find(11)].minimized)
    assert_equal(last(desk, 11, SHOWN).action, 0)
    assert_equal(desk.focused, 10)
    assert_equal(desk.window_at(minimize[0], minimize[1] + 40), 0)  # Window ten under it.
    desk.show_window(11)
    assert_false(desk.windows[desk.find(11)].minimized)
    assert_equal(last(desk, 11, SHOWN).action, 1)
    assert_equal(desk.focused, 11)
    desk.show_window(11)
    assert_true(desk.windows[desk.find(11)].minimized)
    assert_equal(desk.flags(desk.windows[desk.find(11)]), "minimized")
    # Fullscreen: bare over the screen; again: framed where it was.
    desk.show_window(11)
    var full = control(desk, 11, 2)
    pointer(desk, PRESS, full[0], full[1], 0)
    assert_true(desk.windows[desk.find(11)].full)
    assert_equal(desk.flags(desk.windows[desk.find(11)]), "focused,full")
    assert_equal(last(desk, 11, RESIZE).x, 800)
    desk.toggle_full()
    assert_false(desk.windows[desk.find(11)].full)
    assert_equal(last(desk, 11, RESIZE).x, 300)
    # A window larger than the screen opens maximized; restored, in the middle.
    line(desk, "new 12 900 700 0 default 0 big")
    assert_true(desk.windows[desk.find(12)].maximized)
    assert_equal(last(desk, 12, RESIZE).x, 798)
    assert_equal(desk.windows[desk.find(12)].restore.width, 533)


def silent() raises:
    # A window that has only opened leaves the keyboard where it is; its first line takes it, a size with
    # no title too, unless it is the bar's title.
    var desk = Desk(800, 600, files=False)
    line(desk, "new 1 200 100 0 default 0 home")
    line(desk, "new 2 1 1 0 default 0 ")
    assert_equal(desk.focused, 1)
    line(desk, "ctl 2 800 30 0 default 0 bar")
    assert_equal(desk.focused, 1)
    assert_equal(desk.windows[desk.find(2)].workspace, 0)
    line(desk, "new 3 1 1 0 default 0 ")
    line(desk, "ctl 3 300 200 0 default 0 ")
    assert_equal(desk.focused, 3)
    # A size with no title already in its first line, where the program wrote it before it was read.
    line(desk, "new 6 300 200 0 default 0 ")
    assert_equal(desk.focused, 6)
    # Once only: a line of a window behind another does not take it again.
    line(desk, "new 4 200 100 0 default 0 four")
    line(desk, "ctl 3 320 200 0 default 0 late")
    assert_equal(desk.focused, 4)
    # One that opened on a workspace left since does not take the keyboard of the one shown.
    line(desk, "new 5 1 1 0 default 0 ")
    desk.switch(2)
    line(desk, "ctl 5 200 100 0 default 0 five")
    assert_true(desk.focused != 5)


def fits() raises:
    # A window that the screen holds opens wholly on it, wherever the cascade is; and a window dragged
    # off it keeps its title bar in reach.
    var desk = Desk(1280, 770, files=False)
    line(desk, "new 9 1280 30 0 default 0 bar")
    for id in range(1, 12):
        line(desk, String("new ", id + 20, " 1180 700 0 default 0 w"))
        var frame = desk.frame(desk.windows[desk.find(UInt64(id + 20))])
        assert_true(frame.x >= 0 and frame.x + frame.width <= 1280)
        assert_true(frame.y >= 30 and frame.y + frame.height <= 770)
    line(desk, "new 40 300 200 0 default 0 dragged")
    var at = desk.find(40)
    var x = desk.windows[at].x + 20
    var y = desk.title_top(desk.windows[at]) + 5
    pointer(desk, PRESS, x, y, 0)
    pointer(desk, MOVE, x - 1000, -50, 0)
    assert_equal(desk.title_top(desk.windows[desk.find(40)]), 30)  # Under the bar, never behind it.
    assert_equal(desk.windows[desk.find(40)].x + 300, 60 + 4 * 28)
    pointer(desk, MOVE, 1279, 769, 0)
    assert_equal(desk.windows[desk.find(40)].x, 1280 - 60)
    assert_equal(desk.title_top(desk.windows[desk.find(40)]), 770 - 24 - 1)
    pointer(desk, RELEASE, 1279, 769, 0)
    assert_equal(desk.dragged, 0)


def answer(mut desk: Desk, id: UInt64) raises:
    """The window takes the size it was asked last."""
    var asked = last(desk, id, RESIZE)
    line(desk, String("ctl ", id, " ", asked.x, " ", asked.y, " 0 default 0 w"))


def tiles() raises:
    """The edge between two halves: both follow it, neither past its least; with a half and two quarters,
    all three; a window that lies against none keeps its size."""
    var desk = Desk(1000, 800, files=False)
    for id in [1, 2, 3, 4]:
        line(desk, String("new ", id, " 300 200 0 default 0 w"))
    for place in [(1, "left"), (2, "right"), (2, "top"), (3, "right"), (3, "bottom")]:
        desk.focus(UInt64(place[0]))
        desk.align(place[1])
        answer(desk, UInt64(place[0]))
    desk.minimize(desk.find(4))
    desk.focus(1)
    var wide = desk.windows[desk.find(1)].width
    var beside = desk.windows[desk.find(2)].width
    var right = desk.windows[desk.find(2)].x + beside
    var edge = desk.frame(desk.windows[desk.find(1)]).x + desk.frame(desk.windows[desk.find(1)]).width
    desk.outbox.clear()
    pointer(desk, PRESS, edge, 200, 1000)
    pointer(desk, MOVE, edge + 100, 200, 1010)
    for id in [1, 2, 3]:
        answer(desk, UInt64(id))
    assert_equal(desk.windows[desk.find(1)].width, wide + 100)
    for id in [2, 3]:
        assert_equal(desk.windows[desk.find(UInt64(id))].width, beside - 100)
        assert_equal(desk.windows[desk.find(UInt64(id))].x + beside - 100, right)
    assert_equal(sent(desk, 4, RESIZE), 0)
    pointer(desk, RELEASE, 990, 200, 1020)
    for id in [1, 2, 3]:
        answer(desk, UInt64(id))
    assert_equal(desk.windows[desk.find(2)].width, 160)
    assert_equal(desk.windows[desk.find(1)].width, wide + beside - 160)
    # The edge between the quarters is theirs alone.
    var under = desk.frame(desk.windows[desk.find(3)])
    var tall = desk.windows[desk.find(1)].height
    var low = desk.windows[desk.find(3)].height
    pointer(desk, PRESS, under.x + under.width // 2, under.y - 1, 2000)
    pointer(desk, RELEASE, under.x + under.width // 2, under.y - 51, 2010)
    answer(desk, 2)
    answer(desk, 3)
    assert_equal(desk.windows[desk.find(3)].height, low + 50)
    assert_equal(desk.windows[desk.find(1)].height, tall)


def edges() raises:
    var desk = Desk(1000, 800, files=False)
    line(desk, "new 1 300 200 0 text 0 w")  # Its pixels from 40, 64; its frame from 39, 39 to 341, 265.
    # The pointer over the band around it, a corner, and its pixels.
    pointer(desk, MOVE, 343, 150, 0)
    assert_equal(desk.cursor, "ew-resize")
    pointer(desk, MOVE, 200, 268, 0)
    assert_equal(desk.cursor, "ns-resize")
    pointer(desk, MOVE, 343, 268, 0)
    assert_equal(desk.cursor, "nwse-resize")
    pointer(desk, MOVE, 36, 260, 0)
    assert_equal(desk.cursor, "nesw-resize")
    pointer(desk, MOVE, 200, 150, 0)
    assert_equal(desk.cursor, "text")
    # The right edge: one size asked at a time, the newest once the window answered.
    desk.outbox.clear()
    pointer(desk, PRESS, 343, 150, 1000)
    assert_equal(sent(desk, 1, POINTER), 0)
    pointer(desk, MOVE, 353, 150, 1010)
    pointer(desk, MOVE, 363, 150, 1020)
    pointer(desk, MOVE, 443, 150, 1030)
    assert_equal(sent(desk, 1, RESIZE), 1)
    assert_equal(last(desk, 1, RESIZE).x, 310)
    answer(desk, 1)
    assert_equal(sent(desk, 1, RESIZE), 2)
    assert_equal(last(desk, 1, RESIZE).x, 400)
    assert_equal(last(desk, 1, RESIZE).y, 200)
    # One that does not answer is asked again after a while, and at the release in any case.
    pointer(desk, MOVE, 453, 150, 1300)
    assert_equal(last(desk, 1, RESIZE).x, 410)
    pointer(desk, RELEASE, 463, 150, 1310)
    assert_equal(last(desk, 1, RESIZE).x, 420)
    answer(desk, 1)
    assert_equal(desk.windows[0].x, 40)
    assert_equal(desk.windows[0].width, 420)
    # The left edge and the top: the right and the bottom ones stay, also where the answer comes after
    # the release; the size has a least.
    pointer(desk, PRESS, 36, 36, 2000)
    assert_equal(desk.cursor, "nwse-resize")
    pointer(desk, MOVE, 136, 66, 2010)
    answer(desk, 1)
    assert_equal(desk.windows[0].x, 140)
    assert_equal(desk.windows[0].y, 94)
    assert_equal(desk.windows[0].width, 320)
    assert_equal(desk.windows[0].height, 170)
    pointer(desk, RELEASE, 900, 700, 2020)
    answer(desk, 1)
    assert_equal(desk.windows[0].x + desk.windows[0].width, 460)
    assert_equal(desk.windows[0].y + desk.windows[0].height, 264)
    assert_equal(desk.windows[0].width, 160)
    assert_equal(desk.windows[0].height, 80)
    # A size of the program's own keeps its top left corner.
    line(desk, "ctl 1 300 200 0 default 0 w")
    assert_equal(desk.windows[0].x, 300)
    # A window over it has its own pixels, and a maximized one no edges.
    line(desk, "new 2 300 300 0 default 0 over")
    pointer(desk, MOVE, 299, 200, 3000)
    assert_equal(desk.cursor, "default")
    # One that answers another size than it was asked keeps the edge that is not held where it was.
    line(desk, "new 3 300 200 0 default 0 stubborn")
    var right = desk.windows[2].x + 300
    var side = desk.windows[2].y + 100
    pointer(desk, PRESS, right - 303, side, 4000)
    pointer(desk, MOVE, right - 203, side, 4010)
    line(desk, "ctl 3 280 200 0 default 0 stubborn")
    assert_equal(desk.windows[2].x + 280, right)
    pointer(desk, RELEASE, right - 203, side, 4020)
    # A full window has no edges, and those of the windows under it are not to be had through it.
    line(desk, "new 4 1000 800 1 default 0 game")
    desk.windows[0].x = 0
    pointer(desk, MOVE, 0, desk.windows[0].y + 40, 4100)
    assert_equal(desk.cursor, "default")
    line(desk, "gone 4")
    line(desk, "gone 3")
    # A press soon after a drag is not a double press.
    var grip = desk.windows[1].x + 20
    var bar = desk.title_top(desk.windows[1]) + 5
    pointer(desk, PRESS, grip, bar, 5000)
    pointer(desk, RELEASE, grip + 40, bar, 5100)
    pointer(desk, PRESS, grip + 40, bar, 5200)
    pointer(desk, RELEASE, grip + 40, bar, 5210)
    assert_false(desk.windows[1].maximized)
    # Two presses on the title bar maximize it, and two again put it back.
    var x = desk.windows[1].x + 20
    var y = desk.title_top(desk.windows[1]) + 5
    for at in [4000, 4100]:
        pointer(desk, PRESS, x, y, at)
        pointer(desk, RELEASE, x, y, at + 20)
    assert_true(desk.windows[1].maximized)
    answer(desk, 2)
    pointer(desk, MOVE, 0, 400, 4200)
    assert_equal(desk.cursor, "default")
    for at in [5000, 5100]:
        pointer(desk, PRESS, 200, 5, at)
        pointer(desk, RELEASE, 200, 5, at + 20)
    assert_false(desk.windows[1].maximized)
    # Two presses apart are none: the window may be dragged by each.
    for at in [6000, 6500]:
        pointer(desk, PRESS, x, y, at)
        pointer(desk, RELEASE, x, y, at + 20)
    assert_false(desk.windows[1].maximized)


def snaps() raises:
    # A window dragged to the screen's edge: the frame it will have outlined, taken as it is let go.
    var desk = Desk(1000, 800, files=False)
    line(desk, "new 1 300 200 0 default 0 w")
    painted(desk, 1, 0xFF0000AA)
    var x = desk.windows[0].x + 20
    var y = desk.title_top(desk.windows[0]) + 5
    pointer(desk, PRESS, x, y, 1000)
    pointer(desk, MOVE, 2, 400, 1100)
    assert_equal(desk.snap.width, 500)
    assert_equal(pixel(desk, 498, 600), ACCENT)
    pointer(desk, MOVE, 300, 400, 1200)
    assert_equal(desk.snap.width, 0)
    assert_equal(pixel(desk, 498, 700), DESKTOP)
    pointer(desk, MOVE, 999, 400, 1300)
    pointer(desk, RELEASE, 999, 400, 1400)
    assert_equal(desk.dragged, 0)
    assert_equal(desk.snap.width, 0)
    assert_equal(desk.windows[0].x, 501)
    answer(desk, 1)
    assert_equal(desk.frame(desk.windows[0]).width, 500)
    assert_equal(desk.frame(desk.windows[0]).height, 800)
    # A click on its title bar, which is at the screen's top now, leaves it as it is.
    pointer(desk, PRESS, 600, 2, 2000)
    pointer(desk, RELEASE, 601, 2, 2050)
    assert_false(desk.windows[0].maximized)
    # At the top: maximized; dragged from there, a window of the size it had, under the pointer.
    pointer(desk, PRESS, 600, 10, 3000)
    pointer(desk, MOVE, 500, 200, 3100)
    pointer(desk, RELEASE, 500, 0, 3200)
    assert_true(desk.windows[0].maximized)
    answer(desk, 1)
    assert_equal(desk.windows[0].width, 998)
    pointer(desk, PRESS, 500, 10, 5000)
    pointer(desk, MOVE, 503, 12, 5010)
    assert_true(desk.windows[0].maximized)  # Not yet a drag.
    pointer(desk, MOVE, 500, 300, 5100)
    assert_false(desk.windows[0].maximized)
    answer(desk, 1)
    pointer(desk, RELEASE, 500, 300, 5200)
    var frame = desk.frame(desk.windows[0])
    assert_equal(frame.width, 500)
    assert_true(frame.x < 500 and frame.x + frame.width > 500 and frame.y <= 300 and frame.y + 24 > 300)


def popups() raises:
    # A popup is centred at its size, in CSS pixels: twice as many on a screen of scale 2, and centred
    # again once it has them; on a phone's no wider than the screen.
    var desk = Desk(1600, 1200, files=False)
    desk.popups.append("enya")
    line(desk, "new 1 560 360 0 default 0 enya")
    assert_equal(desk.windows[0].x, 520)
    assert_equal(sent(desk, 1, RESIZE), 0)
    line(desk, "gone 1")
    desk.route(Record.of_resize(1600, 1200, 2000))
    line(desk, "new 2 560 360 0 default 0 enya")
    assert_equal(last(desk, 2, RESIZE).x, 1120)
    assert_equal(last(desk, 2, RESIZE).y, 720)
    assert_equal(last(desk, 2, RESIZE).scale(), 2000)
    line(desk, "ctl 2 1120 720 0 default 0 enya")
    assert_equal(desk.windows[0].x, 240)
    assert_equal(desk.windows[0].y, 160)
    assert_equal(desk.focused, 2)
    line(desk, "gone 2")
    desk.route(Record.of_resize(1000, 2000, 2625))
    line(desk, "new 3 560 360 0 default 0 enya")
    assert_equal(last(desk, 3, RESIZE).x, 1000)


def framed() raises:
    # Windows framed: home is the desktop, full and at the bottom; a window that asks to fill opens
    # framed in the middle, the next a title bar further; a press on home focuses it, under them.
    var desk = Desk(800, 600, files=False)
    desk.open_framed = True
    desk.desktops.append("home")
    line(desk, "new 20 800 600 1 default 0 home")
    line(desk, "new 21 640 400 1 default 0 terminal")
    line(desk, "new 22 640 400 1 default 0 terminal")
    assert_equal(desk.windows[0].id, 20)
    assert_true(desk.windows[0].full and desk.windows[0].desktop)
    assert_false(desk.windows[1].full)
    assert_equal(last(desk, 21, RESIZE).x, 533 - 2)
    assert_equal(last(desk, 21, RESIZE).y, 400 - 24 - 2)
    assert_equal(desk.windows[1].x, 133 + 1)
    assert_equal(desk.windows[2].x, 133 + 24 + 1)
    pointer(desk, PRESS, 20, 580, 0)
    assert_equal(desk.focused, 20)
    assert_equal(desk.windows[0].id, 20)
    assert_equal(desk.flags(desk.windows[0]), "focused,full,desktop")
    # The desktop alone: the others minimized. A tab shows one again over it.
    desk.show_window(22)
    desk.show_desktop()
    assert_true(desk.windows[1].minimized and desk.windows[2].minimized)
    assert_equal(desk.focused, 20)
    desk.show_window(21)
    assert_equal(desk.focused, 21)
    assert_false(desk.windows[desk.find(21)].minimized)
    # A narrow screen: windows full, a workspace each as a phone's.
    desk.route(Record.of_resize(400, 800, 1000))
    assert_true(desk.narrow())
    assert_false(desk.frames())
    assert_true(desk.windows[desk.find(21)].full)


def phone() raises -> Desk:
    """A phone's desk: home on workspace 1, an application on 2, the shown one 1, each painted."""
    var desk = Desk(400, 800, files=False)
    desk.route(Record.of_resize(400, 800, 1000))
    desk.desktops.append("home")
    desk.places.append((String("app"), 2))
    line(desk, "new 20 400 800 1 default 0 home")
    line(desk, "new 31 400 800 1 default 0 app")
    painted(desk, 20, 0xFF0000AA)
    painted(desk, 31, 0xFF00BB00)
    assert_equal(desk.workspace, 1)
    assert_equal(desk.workspaces()[1], 2)
    return desk^


def swipes() raises:
    var desk = phone()
    # A press is held until the pointer has a way: sideways, the swipe's; nothing reaches home.
    desk.outbox.clear()
    pointer(desk, PRESS, 300, 400, 1000)
    pointer(desk, MOVE, 296, 402, 1008)  # Under SLOP: no way yet.
    assert_equal(desk.slide, 0)
    pointer(desk, MOVE, 290, 402, 1016)
    assert_true(desk.swipe.sliding)
    assert_equal(desk.slide, -10)
    assert_equal(sent(desk, 20, POINTER), 0)
    # It follows one to one: at the middle, half of each workspace.
    pointer(desk, MOVE, 100, 400, 1100)
    assert_equal(desk.slide, -200)
    assert_equal(pixel(desk, 100, 400), 0xFF0000AA)
    assert_equal(pixel(desk, 300, 400), 0xFF00BB00)
    # Lifted past the middle and still: on to the neighbour, eased, shown at the settle's end.
    pointer(desk, MOVE, 80, 400, 1200)
    pointer(desk, RELEASE, 80, 400, 1400)
    assert_true(desk.swipe.settling)
    assert_equal(desk.swipe.end_slide, -400)
    assert_equal(desk.swipe.length, 250)
    desk.now = 1400 + 125
    assert_true(desk.animate())
    assert_true(desk.slide < -220 and desk.slide > -400)
    desk.now = 1400 + 250
    assert_false(desk.animate())
    assert_equal(desk.workspace, 2)
    assert_equal(desk.slide, 0)
    assert_equal(desk.focused, 31)
    assert_equal(pixel(desk, 200, 400), 0xFF00BB00)
    # Back, short but flung: home again. A press during the settle ends it at once; its tap is the
    # window's.
    pointer(desk, PRESS, 100, 400, 2000)
    pointer(desk, MOVE, 112, 400, 2016)
    pointer(desk, MOVE, 160, 400, 2032)
    pointer(desk, RELEASE, 170, 400, 2040)
    assert_equal(desk.slide, 70)
    assert_true(desk.swipe.settling)
    assert_equal(desk.swipe.end_slide, 400)
    desk.outbox.clear()
    pointer(desk, PRESS, 200, 300, 2050)
    assert_equal(desk.workspace, 1)
    assert_equal(desk.slide, 0)
    pointer(desk, RELEASE, 200, 300, 2060)
    assert_equal(sent(desk, 20, POINTER), 2)
    assert_equal(last(desk, 20, POINTER).action, RELEASE)
    # A vertical drag is the window's: its press, then its moves.
    desk.outbox.clear()
    pointer(desk, PRESS, 200, 400, 3000)
    pointer(desk, MOVE, 202, 420, 3016)
    assert_false(desk.swipe.sliding)
    assert_equal(sent(desk, 20, POINTER), 2)
    assert_equal(desk.outbox[0].record.action, PRESS)
    pointer(desk, RELEASE, 202, 440, 3032)
    # One that rests is the window's while it still rests, from where it went down; then a drag sideways is the window's too.
    desk.outbox.clear()
    pointer(desk, PRESS, 200, 400, 3100)
    pointer(desk, MOVE, 203, 401, 3400)
    desk.now = 3599
    desk.rested()
    assert_equal(sent(desk, 20, POINTER), 0)
    assert_equal(desk.rests(), 1)
    desk.now = 3600
    desk.rested()
    assert_equal(sent(desk, 20, POINTER), 1)
    assert_equal(last(desk, 20, POINTER).action, PRESS)
    assert_equal(Int(last(desk, 20, POINTER).x), 200)
    assert_equal(desk.rests(), -1)
    pointer(desk, MOVE, 100, 400, 3700)
    assert_equal(sent(desk, 20, POINTER), 2)
    assert_equal(desk.slide, 0)
    pointer(desk, RELEASE, 100, 400, 3800)
    assert_equal(sent(desk, 20, POINTER), 3)
    assert_equal(desk.workspace, 1)
    # Toward no workspace: a third as far, and back.
    pointer(desk, PRESS, 100, 400, 4000)
    pointer(desk, MOVE, 190, 400, 4016)
    assert_equal(desk.slide, 30)
    pointer(desk, RELEASE, 190, 400, 4100)
    desk.now = 5000
    _ = desk.animate()
    assert_equal(desk.workspace, 1)
    assert_equal(desk.slide, 0)
    # Lifted before the middle, slowly: back where it was.
    pointer(desk, PRESS, 300, 400, 6000)
    pointer(desk, MOVE, 250, 400, 6016)
    pointer(desk, MOVE, 240, 400, 6200)
    pointer(desk, RELEASE, 240, 400, 6400)
    assert_equal(desk.swipe.end_slide, 0)
    desk.now = 7000
    _ = desk.animate()
    assert_equal(desk.workspace, 1)
    # Flung, and lifted where the last move was a moment later: its speed is the moves', still a fling.
    pointer(desk, PRESS, 300, 400, 8000)
    pointer(desk, MOVE, 283, 400, 8033)
    pointer(desk, MOVE, 266, 400, 8066)
    pointer(desk, RELEASE, 266, 400, 8100)
    assert_equal(desk.swipe.end_slide, -400)
    desk.now = 9000
    _ = desk.animate()
    assert_equal(desk.workspace, 2)


def scales() raises:
    """On a screen of scale 2 a window that does not fill is told the scale as it opens, once, at the size
    it has; and again when the scale changes. At scale 1 it is told nothing."""
    var desk = Desk(1600, 1200, files=False)
    desk.route(Record.of_resize(1600, 1200, 1000))
    line(desk, "new 1 8 8 0 default 0 one")
    assert_equal(sent(desk, 1, RESIZE), 0)
    desk.route(Record.of_resize(1600, 1200, 2000))
    assert_equal(sent(desk, 1, RESIZE), 1)
    line(desk, "new 2 200 100 0 default 0 two")
    line(desk, "ctl 2 200 100 0 text 0 two")
    assert_equal(sent(desk, 2, RESIZE), 1)
    assert_equal(Int(last(desk, 2, RESIZE).x), 200)
    assert_equal(Int(last(desk, 2, RESIZE).y), 100)
    assert_equal(Int(last(desk, 2, RESIZE).scale()), 2000)
    # One that fills was told with the size it was asked to take.
    line(desk, "new 3 100 28 1 default 0 filler")
    assert_equal(sent(desk, 3, RESIZE), 1)
    desk.route(Record.of_resize(1600, 1200, 1000))
    assert_equal(sent(desk, 2, RESIZE), 2)
    assert_equal(Int(last(desk, 2, RESIZE).scale()), 1000)


def first() raises:
    # Nothing to look at until a program has drawn; the bar alone is nothing. What the ground says of one on its way is something.
    var desk = Desk(800, 600, files=False)
    assert_true(desk.unseen(""))
    assert_false(desk.unseen("page starting 2 s"))
    line(desk, "new 2 320 200 0 default 0 page")
    desk.blank.append(2)
    assert_true(desk.unseen(""))
    painted(desk, 2, 0xFF445566)
    desk.damaged(2, 0, 200)
    assert_false(desk.unseen(""))
    desk = Desk(800, 600, files=False)
    desk.await_program("page")
    assert_false(desk.unseen(""))
    # A new size damages all of a window whose program has not drawn: its file is zeros yet.
    var space = mkdtemp()
    makedirs(space + "/2")
    with open(space + "/2/frame", "w") as file:
        file.write_bytes(List[UInt8](length=320 * 200 * 4, fill=0))
    desk = Desk(800, 600, space=space)
    line(desk, "new 2 320 200 0 default 0 page")
    desk.damaged(2, 0, 200)
    assert_true(desk.unseen(""))
    with open(space + "/2/frame", "w") as file:
        file.write_bytes(List[UInt8](length=320 * 200 * 4, fill=90))
    desk.damaged(2, 0, 200)
    assert_false(desk.unseen(""))
    remove(space + "/2/frame")
    rmdir(space + "/2")
    rmdir(space)


def installed() raises:
    """A window that opens because an install ended: the keys are its where nobody typed meanwhile, else it opens beside."""
    for typed in [False, True]:
        for phone in [False, True]:
            var desk = Desk(390, 844, files=False) if phone else Desk(800, 600, files=False)
            line(desk, "new 1 200 100 0 default 0 shell")
            desk.now = 1000
            desk.installs_now("editor")
            desk.route(Record.of(KEY, RELEASE))  # The Enter that asked for it.
            if typed:
                desk.route(Record.of(KEY, PRESS))
            desk.now = 60_000
            desk.opens_now("editor")
            line(desk, "new 2 1 1 0 default 0 ")
            line(desk, "ctl 2 200 100 0 default 0 an editor")
            assert_equal(desk.focused, UInt64(1 if typed else 2))
            assert_equal(desk.windows[len(desk.windows) - 1].id, UInt64(1 if typed else 2))
            assert_equal("beside" in desk.flags(desk.windows[desk.find(2)]), typed)
            line(desk, "new 3 200 100 0 default 0 another")
            assert_equal(desk.focused, 3)
            desk.show_window(2)
            assert_equal(desk.focused, 2)
            assert_false("beside" in desk.flags(desk.windows[desk.find(2)]))


def main() raises:
    first()
    installed()
    windows()
    scales()
    controls()
    silent()
    fits()
    edges()
    tiles()
    snaps()
    popups()
    framed()
    swipes()
    print("desk: checks passed")
