"""The phone shell's desk without its files: the home screen, by its title, until an app opens, an
app in front at the screen's size and scale, a finger's contact, a short swipe up home, a long one to the
switcher, a card tapped and one swiped up, an edge's swipe the app's back (the key BrowserBack), the
bar's Back, the browser's Back closing the switcher, an app gone."""

from std.testing import assert_equal, assert_false, assert_true

from aretha import Rect
from shell import BAR, Shell
from tina import CLOSE, KEY, POINTER, PRESS, PRIMARY, RESIZE, Record, change
from tina.leases import BUTTON, DOWN, MOVE, UP, Touch


def sent(shell: Shell, id: UInt64, type: UInt32) -> Int:
    var count = 0
    for s in shell.outbox:
        count += Int(s.id == id and s.record.type == type)
    return count


def backs(shell: Shell, id: UInt64) -> Int:
    """The window's BrowserBack presses in the outbox."""
    var count = 0
    for s in shell.outbox:
        count += Int(s.id == id and s.record.type == KEY and s.record.action == PRESS and s.record.key() == "BrowserBack")
    return count


def line(mut shell: Shell, text: StringSlice) raises:
    shell.manage(change(text).value())


def swipe(mut shell: Shell, x0: Int, y0: Int, x1: Int, y1: Int):
    shell.touch(Touch(7, DOWN, Int32(x0), Int32(y0), 1000, 0, 0, 0))
    shell.touch(Touch(7, MOVE, Int32((x0 + x1) // 2), Int32((y0 + y1) // 2), 1000, 0, 0, 0))
    shell.touch(Touch(7, UP, Int32(x1), Int32(y1), 1000, 0, 0, 0))


def main() raises:
    comptime W = 400
    comptime H = 800
    var shell = Shell(W, H, home="launcher", files=False)
    shell.key(Record.of_resize(W, H, 2625))  # The page's screen, its scale 2.625.
    # The launcher's title comes after its window: from an app it becomes the home screen.
    line(shell, "new 1 400 800 0 default 0 ")
    assert_equal(shell.front, 1)
    line(shell, "ctl 1 400 800 0 default 0 launcher")
    assert_equal(shell.target(), 1)
    assert_equal(shell.front, 0)
    assert_equal(sent(shell, 1, RESIZE), 1)
    for s in shell.outbox:
        if s.record.type == RESIZE:
            assert_equal(s.record.scale(), 2625)
    # A finger on the home screen reaches the launcher: its press, its move, its release, its
    # contact the finger's (from 1), primary.
    shell.outbox.clear()
    swipe(shell, 100, 200, 100, 200)
    assert_equal(sent(shell, 1, POINTER), 3)
    assert_equal(shell.outbox[0].record.contact(), 8)
    assert_equal(shell.outbox[0].record.flags, PRIMARY)
    # The launcher's apps open, each in front.
    line(shell, "new 2 64 64 0 default 0 one")
    line(shell, "new 3 64 64 0 default 0 two")
    assert_equal(shell.front, 3)
    assert_false(shell.home[0].shown)
    # A short swipe up from the bottom: home; a long one: the switcher.
    swipe(shell, W // 2, H - 10, W // 2, H - 100)
    assert_equal(shell.front, 0)
    assert_equal(shell.target(), 1)
    swipe(shell, W // 2, H - 10, W // 2, H // 3)
    assert_true(shell.switcher)
    # A card tapped is shown; the most recent first.
    var first = shell.card(0)
    swipe(shell, first.x + 5, first.y + 5, first.x + 5, first.y + 5)
    assert_equal(shell.front, 3)
    # An edge's swipe: the app's back; the bar's Back too.
    shell.outbox.clear()
    swipe(shell, 5, 300, 120, 300)
    shell.touch(Touch(0, BUTTON, 0, 0, 0, 0, 0, 0))
    assert_equal(backs(shell, 3), 2)
    # Along the bottom: the app used before.
    swipe(shell, 100, H - 10, 300, H - 12)
    assert_equal(shell.front, 2)
    # And again: the other.
    swipe(shell, 100, H - 10, 300, H - 12)
    assert_equal(shell.front, 3)
    # The browser's Back closes the switcher; home.
    swipe(shell, W // 2, H - 10, W // 2, H // 3)
    shell.key(Record.of_key("BrowserBack", PRESS))
    assert_false(shell.switcher)
    assert_equal(shell.front, 0)
    # In the switcher a card swiped up asks its app to close.
    swipe(shell, W // 2, H - 10, W // 2, H // 3)
    shell.outbox.clear()
    var card = shell.card(1)
    swipe(shell, card.x + 5, card.y + card.height - 5, card.x + 5, card.y - 200)
    assert_equal(sent(shell, 2, CLOSE), 1)
    # Gone: one app left.
    line(shell, "gone 2")
    assert_equal(len(shell.apps), 1)
    # Drawn: the bar's handle over the switcher.
    var screen = List[UInt32](length=W * H, fill=0)
    _ = shell.draw()
    shell.compositor.read(Rect(0, 0, W, H), screen.unsafe_ptr(), W)
    assert_equal(screen[(H - BAR // 2) * W + W // 2], 0xFFD7E3E8)
    print("phone desk: checks passed")
    _ = screen^
