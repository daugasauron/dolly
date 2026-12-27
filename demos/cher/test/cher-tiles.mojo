"""cher's tiles, natively: windows that share the screen as they open, the focus by direction, a window
at a side, zoomed, let go, dragged onto another and out over the rest, and the edge between two moved.

  cher-tiles [OUT]    writes a picture of the desk after each step (RGBA, 1000 by 640)"""

from std.sys import argv
from std.testing import assert_equal, assert_false, assert_true

from aretha import Rect
from desk import Desk, Waiting
from tina import FOCUS, KEY, MOVE, POINTER, PRESS, RELEASE, RESIZE, SCROLL, Record, change

comptime COLOURS: List[UInt32] = [0xFF262626, 0xFF4A3A2A, 0xFF2A4A3A, 0xFF3A2A4A, 0xFF2A3A5A]


def frame(desk: Desk, id: UInt64) -> List[Int]:
    var f = desk.frame(desk.windows[desk.find(id)])
    return [f.x, f.y, f.width, f.height]


def answered(mut desk: Desk, but: UInt64 = 0) raises:
    """Every window but that one takes the last size it was asked."""
    var asked = List[Tuple[UInt64, Int, Int]]()
    for s in desk.outbox:
        if s.record.type == RESIZE:
            asked.append((s.id, Int(s.record.x), Int(s.record.y)))
    desk.outbox.clear()
    for one in asked:
        var at = desk.find(one[0])
        if at < 0 or one[0] == but:
            continue
        desk.manage(change(String("ctl ", one[0], " ", one[1], " ", one[2], " 0 default 0 ", desk.windows[at].title)).value())


def shown(mut desk: Desk, mut pictures: List[UInt32]) raises:
    answered(desk)
    for i in range(len(desk.windows)):
        ref w = desk.windows[i]
        var colour = materialize[COLOURS]()[Int(w.id) % 5]
        var pixels = List[UInt32](length=w.width * w.height, fill=colour)
        desk.compositor.write_rows(w.image, 0, w.height, pixels.unsafe_ptr().as_imm())
    var screen = List[UInt32](length=desk.width * desk.height, fill=0)
    desk.everything()
    _ = desk.draw()
    desk.compositor.read(Rect(0, 0, desk.width, desk.height), screen.unsafe_ptr(), desk.width)
    pictures += screen^


def pointer(mut desk: Desk, action: UInt32, x: Int, y: Int, now: Int) raises:
    desk.now = now
    desk.route(Record.of(POINTER, action, x, y))


def opened(mut desk: Desk, id: UInt64, title: String) raises:
    desk.manage(change(String("new ", id, " 1 1 0 default 0 ")).value())
    desk.manage(change(String("ctl ", id, " 300 200 0 default 0 ", title)).value())


def keeps(mut desk: Desk, id: UInt64, width: Int, height: Int) raises:
    """Every window but this one takes the size it was asked; it has its own, for longer than cher waits."""
    desk.manage(change(String("ctl ", id, " ", width, " ", height, " 0 default 0 two")).value())
    for _ in range(3):
        answered(desk, id)
        desk.now += 5000
        _ = desk.keeps()
    answered(desk, id)


def told(desk: Desk) -> List[Int]:
    """Where the last record that a window got says it was pressed."""
    ref record = desk.outbox[len(desk.outbox) - 1].record
    return [Int(record.x), Int(record.y)] if record.type == POINTER else [-1, -1]


def main() raises:
    var desk = Desk(1000, 640, files=False, space="/none")
    desk.open_tiled = True
    desk.popups.append("enya")
    desk.route(Record.of_resize(1000, 640, 1000))
    var pictures = List[UInt32]()
    opened(desk, 9, "bar")
    desk.manage(change("ctl 9 1000 40 0 default 0 bar").value())
    shown(desk, pictures)
    # One alone has it all, bare; the next takes the right half, the one after half of that.
    opened(desk, 1, "one")
    shown(desk, pictures)
    assert_equal(frame(desk, 1), [0, 40, 1000, 600])
    assert_true(desk.windows[desk.find(1)].full)
    opened(desk, 2, "two")
    shown(desk, pictures)
    assert_equal(frame(desk, 1), [0, 40, 500, 600])
    assert_equal(frame(desk, 2), [500, 40, 500, 600])
    opened(desk, 3, "three")
    shown(desk, pictures)
    assert_equal(frame(desk, 2), [500, 40, 500, 300])
    assert_equal(frame(desk, 3), [500, 340, 500, 300])
    assert_equal(desk.focused, 3)
    # The focus by direction, and none where there is no window.
    desk.go("top")
    assert_equal(desk.focused, 2)
    desk.go("left")
    assert_equal(desk.focused, 1)
    desk.go("left")
    assert_equal(desk.focused, 1)
    # A popup is over them and takes no part.
    opened(desk, 4, "enya")
    shown(desk, pictures)
    assert_equal(frame(desk, 1), [0, 40, 500, 600])
    desk.manage(change("gone 4").value())
    # The whole of a side.
    desk.go("right")
    desk.align("bottom")
    shown(desk, pictures)
    assert_equal(frame(desk, 2), [0, 340, 1000, 300])
    assert_equal(frame(desk, 1), [0, 40, 500, 300])
    # Over the rest for a while, and by direction out of that again.
    desk.toggle_full()
    shown(desk, pictures)
    assert_equal(frame(desk, 2), [0, 40, 1000, 600])
    desk.go("top")
    shown(desk, pictures)
    assert_equal(desk.focused, 1)
    assert_equal(frame(desk, 2), [0, 340, 1000, 300])
    # Out of the tiles, over them also once a tile is clicked; and in again.
    desk.float()
    shown(desk, pictures)
    assert_false(desk.tiles.holds(1))
    assert_equal(frame(desk, 3), [0, 40, 1000, 300])
    pointer(desk, PRESS, 20, 600, 10)
    pointer(desk, RELEASE, 20, 600, 11)
    assert_equal(desk.focused, 2)
    assert_equal(desk.windows[len(desk.windows) - 1].id, 1)
    shown(desk, pictures)
    pointer(desk, PRESS, 500, 300, 20)
    pointer(desk, RELEASE, 500, 300, 21)
    desk.float()
    shown(desk, pictures)
    assert_true(desk.tiles.holds(1))
    # Dragged by the title onto another's middle they change places, onto its right it stands there.
    var one = frame(desk, 1)
    var three = frame(desk, 3)
    pointer(desk, PRESS, one[0] + 30, one[1] + 8, 1000)
    pointer(desk, MOVE, three[0] + three[2] // 2, three[1] + three[3] // 2, 1010)
    shown(desk, pictures)
    pointer(desk, RELEASE, three[0] + three[2] // 2, three[1] + three[3] // 2, 1020)
    shown(desk, pictures)
    assert_equal(frame(desk, 1), three)
    assert_equal(frame(desk, 3), one)
    # The edge between two moved: both answer, and the rest keeps its place.
    for tile in desk.tiles.frames(1, desk.area()):
        print(tile.id, tile.frame.x, tile.frame.y, tile.frame.width, tile.frame.height)
    # A window gone leaves its place.
    desk.manage(change("gone 3").value())
    desk.manage(change("gone 1").value())
    shown(desk, pictures)
    assert_equal(frame(desk, 2), [0, 40, 1000, 600])
    opened(desk, 5, "five")
    answered(desk)
    pointer(desk, PRESS, 500, 300, 2000)
    pointer(desk, MOVE, 600, 300, 2010)
    pointer(desk, RELEASE, 600, 300, 2020)
    shown(desk, pictures)
    assert_equal(frame(desk, 2), [0, 40, 600, 600])
    assert_equal(frame(desk, 5), [600, 40, 400, 600])
    desk.focus(5)
    # The border goes where the key points, whichever of its two windows has the keys.
    desk.push("left")
    shown(desk, pictures)
    assert_equal(frame(desk, 5), [550, 40, 450, 600])
    desk.focus(2)
    desk.push("right")
    shown(desk, pictures)
    assert_equal(frame(desk, 2), [0, 40, 600, 600])
    desk.focus(5)
    desk.push("left")
    shown(desk, pictures)
    # Put away, moved to another workspace and back.
    desk.minimize(desk.find(5))
    shown(desk, pictures)
    assert_true(desk.windows[desk.find(2)].full)
    desk.show_window(5)
    desk.move(2)
    answered(desk)
    assert_true(desk.windows[desk.find(2)].full)
    desk.switch(2)
    shown(desk, pictures)
    assert_true(desk.windows[desk.find(5)].full)
    # A program waits on 3 and on 4: begun when that is shown, once; its window goes there from wherever
    # the user is by then; one that failed is begun again.
    desk.waits = [Waiting(3, "web", "run web", False, False), Waiting(4, "demo", "run demo", False, False)]
    assert_equal(desk.workspaces(), [1, 2, 3, 4])
    assert_equal(desk.empty(), 5)
    desk.switch(desk.step(1))
    assert_equal(desk.starts, ["run web"])
    assert_equal(desk.ground_says(), "web opens here in a moment.")
    assert_equal(desk.ground_says("webby 3 of 12 MB"), "web is fetched and opens here: 3 of 12 MB")
    assert_equal(desk.ground_share, 250)
    assert_equal(desk.ground_says("webby 0 of 12 MB"), "web is fetched and opens here: 12 MB")
    assert_equal(desk.ground_says("webby unpacking 4 s"), "web has come and is being unpacked: 4 s")
    assert_equal(desk.ground_says("webby starting 21 s"), "web has come and is starting: 21 s")
    assert_equal(desk.ground_share, -1)
    desk.not_started("web")
    desk.switch(1)
    desk.switch(3)
    assert_equal(desk.starts, ["run web", "run web"])
    desk.switch(1)
    assert_equal(desk.name(3), "web")
    opened(desk, 6, "web page")
    desk.windows[desk.find(6)].title = "another page"
    assert_equal(desk.name(3), "web page")
    assert_equal(desk.windows[desk.find(6)].workspace, 3)
    assert_equal(desk.ground_says(), "")
    # An X server's window has the program's name until that has one of its own; what starts there is said until it has drawn.
    desk.switch(3)
    desk.windows[desk.find(6)].title = "page"
    desk.look_for("page opening 2 s")
    assert_equal(desk.ground_says(), "")
    desk.blank.append(6)
    desk.look_for("other opening 2 s")
    assert_equal(desk.ground_says(), "")
    desk.look_for("page opening 2 s")
    assert_equal(desk.ground_says(), "page starts")
    desk.windows[desk.find(6)].title = "web page"
    desk.look_for("")
    assert_equal(desk.ground_says(), "page starts")
    desk.damaged(6, 0, 1)
    assert_equal(desk.ground_says(), "")
    desk.switch(1)
    # One opened before its workspace was shown stays where the user is.
    opened(desk, 7, "demo")
    assert_equal(desk.windows[desk.find(7)].workspace, 1)
    assert_equal(desk.workspaces(), [1, 2, 3])
    # A program that another opens for the shown workspace is said there until it is over.
    desk.switch(9)
    desk.await_program("tool")
    assert_equal(desk.ground_says("tool 3 of 12 MB"), "tool is fetched and opens here: 3 of 12 MB")
    desk.ended("tool")
    assert_false(desk.awaits())
    desk.switch(1)
    # One that keeps its size gets the room its neighbour can spare, else its picture is scaled into
    # its tile; its controls are on the screen in any case.
    var other = Desk(1000, 640, files=False, space="/none")
    other.open_tiled = True
    opened(other, 1, "one")
    answered(other)
    assert_equal(other.opens_at(), (1000 // 2 - 2, 640 - other.title - 2))
    opened(other, 2, "two")
    keeps(other, 2, 700, 400)
    assert_equal(frame(other, 2), [298, 0, 702, 640])
    var middle = Desk.picture(other.windows[other.find(2)])
    assert_equal([middle.width, middle.height], [700, 400])
    assert_equal(other.controls_left(other.windows[other.find(2)]), 1000 - 4 * other.control)
    keeps(other, 2, 900, 400)
    assert_true(other.tiles.holds(2))
    ref w = other.windows[other.find(2)]
    assert_equal(Desk.picture(w).width, w.width)
    assert_equal(Desk.picture(w).height, 400 * w.width // 900)
    assert_equal(other.controls_left(w), 1000 - 4 * other.control)
    # Out of the tiles it has its own size; and one of that size at last is not scaled.
    other.focus(2)
    other.float()
    assert_equal(other.windows[other.find(2)].width, 900)
    # A press at a corner of a scaled picture is one at the window's own; beside the picture it is none.
    var game = Desk(948, 626, files=False, space="/none")
    game.open_tiled = True
    opened(game, 1, "game")
    keeps(game, 1, 1024, 768)
    var at = Desk.picture(game.windows[0])
    assert_equal([at.x, at.y, at.width, at.height], [57, 0, 834, 626])
    pointer(game, PRESS, 890, 625, 1)
    assert_equal(told(game), [1022, 766])
    pointer(game, MOVE, 947, 625, 2)  # Held, it goes on outside.
    assert_true(told(game)[0] > 1024)
    pointer(game, RELEASE, 57, 0, 3)
    assert_equal(told(game), [0, 0])
    game.outbox.clear()
    pointer(game, PRESS, 20, 300, 4)
    pointer(game, RELEASE, 20, 300, 5)
    for sent in game.outbox:
        assert_true(sent.record.type != POINTER)
    # The wheel says how far, whatever the size.
    var wheel = Record.of(SCROLL, 0, 0, 3000)
    game.route(wheel^)
    assert_equal(Int(game.outbox[len(game.outbox) - 1].record.y), 3000)
    # A size it takes at last ends that; one a few pixels less, whole letters, never began it.
    game.manage(change("ctl 1 948 626 0 default 0 game").value())
    assert_false(game.windows[0].scaled)
    keeps(game, 1, 940, 610)
    assert_false(game.windows[0].scaled)
    # One with a surface says its size with its next frame: until it has shown one it is not refusing.
    var third = Desk(1000, 640, files=False, space="/none")
    third.open_tiled = True
    opened(third, 1, "one")
    answered(third)
    opened(third, 2, "two")
    answered(third)
    third.manage(change("ctl 2 700 400 0 default 7 two").value())
    third.lay(1)
    third.outbox.clear()
    third.now += 5000
    assert_equal(third.keeps(), -1)
    assert_true(third.tiles.holds(2))
    assert_equal(frame(third, 2)[0], 500)
    third.damaged(2, 0, 400)
    assert_true(third.keeps() > 0)
    third.now += 5000
    _ = third.keeps()
    assert_equal(frame(third, 2)[0], 298)
    # One that opened at its tile's size and is halved by the next has its tile back: that halves another.
    var fourth = Desk(1600, 900, files=False, space="/none")
    fourth.open_tiled = True
    opened(fourth, 1, "one")
    answered(fourth)
    opened(fourth, 2, "two")
    answered(fourth)
    var whole = frame(fourth, 2)
    var own = (fourth.windows[fourth.find(2)].width, fourth.windows[fourth.find(2)].height)
    opened(fourth, 3, "three")
    keeps(fourth, 2, own[0], own[1])
    assert_true(fourth.tiles.holds(2))
    assert_equal(frame(fourth, 2), whole)
    assert_equal(frame(fourth, 1)[2], whole[2])
    assert_equal(frame(fourth, 3)[0], 0)
    # Keys typed before there is a window are the first one's, after its focus and in their order; later ones without one are nobody's.
    var fifth = Desk(1600, 900, files=False, space="/none")
    fifth.route(Record.of(KEY, PRESS, 1, 0))
    fifth.route(Record.of(KEY, RELEASE, 2, 0))
    opened(fifth, 1, "bar")
    opened(fifth, 2, "one")
    var told = List[Int]()
    for sent in fifth.outbox:
        if sent.id == 2 and (sent.record.type == KEY or (sent.record.type == FOCUS and sent.record.action == 1)):
            told.append(Int(sent.record.x))
        assert_false(sent.id == 1 and sent.record.type == KEY)
    assert_equal(told, [0, 1, 2])
    fifth.manage(change("gone 2").value())
    fifth.outbox.clear()
    fifth.route(Record.of(KEY, PRESS, 3, 0))
    opened(fifth, 3, "two")
    for sent in fifth.outbox:
        assert_false(sent.record.type == KEY)
    print("tiles: passed")
    if len(argv()) > 1:
        var bytes = List[UInt8](capacity=len(pictures) * 4)
        for pixel in pictures:
            for shift in range(0, 32, 8):
                bytes.append(UInt8((pixel >> UInt32(shift)) & 0xFF))
        with open(String(argv()[1]), "w") as f:
            f.write_bytes(bytes)
