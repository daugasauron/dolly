"""How a view scrolls (scroll.mojo), at times the test gives: a touchpad and a finger one to one, a wheel's notch at once in part and
then the rest, a fling that is the same however many frames show it, and rest after each."""

from std.testing import assert_equal, assert_true

from whitney.scroll import Scroller

comptime MS = 1_000_000


def run(mut view: Scroller, start: Int, frame: Int) raises -> Int:
    """Its whole way from START, a step each FRAME ms."""
    var now = start
    var gone = 0
    while view.moving():
        now += frame * MS
        gone += view.step(now)
        assert_true(now - start < 5000 * MS, "it never rests")
    return gone


def flick(way: List[Int], scale: Int = 1000) -> Scroller:
    """A finger at each place 10 ms after the one before, lifted at the last: 1 ms after 1000 ms."""
    var view = Scroller()
    var now = (1000 - 10 * len(way)) * MS
    view.press(way[0], now)
    for y in way:
        now += 10 * MS
        view.drag(y, now)
    _ = view.step(now)
    view.lift(scale, now + MS)
    return view^


def main() raises:
    # A touchpad's deltas, one to one, their fractions kept, and CSS pixels on a screen of twice the scale.
    var view = Scroller()
    view.wheel(-2500, 0, 20, 400, 1000, 1000 * MS)
    assert_equal(view.step(1000 * MS), -2)
    assert_equal(view.moving(), False)
    view.wheel(-2500, 0, 20, 400, 1000, 1016 * MS)
    assert_equal(view.step(1016 * MS), -3)
    view.wheel(90000, 0, 20, 400, 1000, 1024 * MS)  # A quick one, next to another: still one to one.
    assert_equal(view.step(1024 * MS), 90)
    view.wheel(3000, 0, 20, 400, 2000, 1032 * MS)
    assert_equal(view.step(1032 * MS), 6)
    assert_equal(view.moving(), False)

    # A wheel's notch: 40 % with the first frame, the whole in a few, exactly; the other way at once.
    for frame in [4, 16, 33]:
        view = Scroller()
        view.wheel(120000, 0, 20, 400, 1000, 1000 * MS)
        assert_equal(view.step(1000 * MS), 48)
        assert_equal(view.moving(), True)
        assert_equal(run(view, 1000 * MS, frame), 72)
    view = Scroller()
    view.wheel(3000, 1, 20, 400, 1000, 1000 * MS)
    assert_equal(view.step(1000 * MS) + run(view, 1000 * MS, 16), 60)
    view.wheel(3000, 1, 20, 400, 1000, 2000 * MS)
    _ = view.step(2000 * MS)
    view.wheel(-3000, 1, 20, 400, 1000, 2010 * MS)
    assert_true(view.step(2010 * MS) <= -23)

    # A finger: the page follows it; lifted in motion, it runs on, no less with fewer frames.
    var far = List[Int]()
    for frame in [4, 16, 50]:
        view = flick([500, 480, 460, 440, 420])
        assert_equal(view.moving(), True)
        far.append(run(view, 1000 * MS, frame))
    assert_true(far[0] > 400 and far[0] < 800, String("a fling of 2 pixels a ms goes ", far[0]))
    assert_true(abs(far[0] - far[1]) <= 1 and abs(far[0] - far[2]) <= 1)
    view = flick([420, 440, 460, 480, 500])
    assert_true(run(view, 1000 * MS, 16) < -400)
    # Rested before it lifted, or hardly moved: none. A touch or the page's end stops one.
    view = Scroller()
    view.press(500, 1000 * MS)
    view.drag(400, 1010 * MS)
    assert_equal(view.step(1010 * MS), 100)
    view.drag(400, 1100 * MS)
    view.lift(1000, 1101 * MS)
    assert_equal(view.moving(), False)
    view = flick([500, 480, 460])
    view.press(300, 1020 * MS)
    assert_equal(view.moving(), False)
    view = flick([500, 480, 460])
    view.stop()
    assert_equal(view.moving(), False)
    assert_equal(view.step(1100 * MS), 0)
    print("scroll: checks passed")
