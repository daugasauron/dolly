"""The phone shell's desk without its files: the home screen until an app opens, an app in front
at the screen's size, a short swipe up home, a long one to the switcher, a card tapped and one
swiped up, an edge's swipe the app's back, the bar's Back, a raise request, an app gone."""

from std.testing import assert_equal, assert_false, assert_true


from aretha import Rect
from shell import BAR, Shell
from win import BACK, BUTTON, CLOSE, DOWN, FOCUS, MOVE, POINTER, SHOWN, SURFACE, UP, Touch


def sent(shell: Shell, id: UInt64, type: UInt32) -> Int:
    var count = 0
    for s in shell.outbox:
        count += Int(s.id == id and s.event.type == type)
    return count


def swipe(mut shell: Shell, x0: Int, y0: Int, x1: Int, y1: Int):
    shell.touch(Touch(7, DOWN, Int32(x0), Int32(y0), 1000, 0, 0, 0))
    shell.touch(Touch(7, MOVE, Int32((x0 + x1) // 2), Int32((y0 + y1) // 2), 1000, 0, 0, 0))
    shell.touch(Touch(7, UP, Int32(x1), Int32(y1), 1000, 0, 0, 0))


def main() raises:
    comptime W = 400
    comptime H = 800
    var shell = Shell(W, H, files=False)
    # The launcher's kind comes after its window: from an app it becomes the home screen.
    shell.manage("new 1 400 800 normal launcher")
    assert_equal(shell.front, 1)
    shell.manage("ctl 1 400 800 home launcher")
    assert_equal(shell.target(), 1)
    assert_equal(shell.front, 0)
    assert_equal(sent(shell, 1, SURFACE), 1)
    # A finger on the home screen reaches the launcher: its press, its move, its release.
    shell.outbox.clear()
    swipe(shell, 100, 200, 100, 200)
    assert_equal(sent(shell, 1, POINTER), 3)
    # The launcher's apps open, each in front.
    shell.manage("new 2 64 64 normal one")
    shell.manage("new 3 64 64 normal two")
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
    assert_equal(sent(shell, 3, BACK), 2)
    # Along the bottom: the app used before.
    swipe(shell, 100, H - 10, 300, H - 12)
    assert_equal(shell.front, 2)
    # A raise request brings the other back.
    shell.manage("raise 3")
    assert_equal(shell.front, 3)
    # In the switcher a card swiped up asks its app to close.
    swipe(shell, W // 2, H - 10, W // 2, H // 3)
    shell.outbox.clear()
    var card = shell.card(1)
    swipe(shell, card.x + 5, card.y + card.height - 5, card.x + 5, card.y - 200)
    assert_equal(sent(shell, 2, CLOSE), 1)
    # Gone: one app left.
    shell.manage("gone 2")
    assert_equal(len(shell.apps), 1)
    # Drawn: the bar's handle over the switcher.
    var screen = List[UInt32](length=W * H, fill=0)
    _ = shell.draw()
    shell.compositor.read(Rect(0, 0, W, H), screen.unsafe_ptr(), W)
    assert_equal(screen[(H - BAR // 2) * W + W // 2], 0xFFD7E3E8)
    print("phone desk: checks passed")
    _ = screen^
