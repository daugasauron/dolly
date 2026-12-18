"""A manager's screen: the display's lease (tina's), shown from aretha's compositor, its pointer's
shape, and how long its frames took."""

from aretha import Compositor, Rect
from tina.leases import Display
from tina.shown import OnDisplay


struct Screen(Movable):
    """The display's lease and what of the compositor's screen it has not shown yet."""

    var display: Display
    var on_display: OnDisplay
    var cursor: String  # The pointer's shape, as last set.

    def __init__(out self) raises:
        self.display = Display()
        self.on_display = OnDisplay()
        self.cursor = "default"

    def width(self) -> Int:
        return Int(self.display.surface.width)

    def height(self) -> Int:
        return Int(self.display.surface.height)

    def behind(self) -> Bool:
        """Whether the screen has changes the display has not shown."""
        return self.on_display.behind()

    def show(mut self, mut compositor: Compositor, damage: List[Rect]) raises -> Bool:
        """The screen shown, not waiting for the page (the manager paces its presents by the page's
        frames, pace.mojo; tina's `OnDisplay`). False when the display has no frame."""
        return self.on_display.show(self.display, compositor.device, compositor.screen, compositor.width, compositor.height, damage)

    def point(mut self, cursor: StringSlice):
        """The pointer's shape, set where it changed."""
        if cursor != self.cursor:
            self.display.set_cursor(cursor)
            self.cursor = String(cursor)


def report(name: StaticString, took: List[Int], drawn: List[Int]):
    """How long frames took, drawn and presented, and their drawing alone, in microseconds: the
    median and the 95th percentile."""
    var frames = took.copy()
    var draws = drawn.copy()
    sort(frames)
    sort(draws)
    print(
        name + ":", len(frames), "frames, composing took", frames[len(frames) // 2] // 1000, "us (median),",
        frames[len(frames) * 95 // 100] // 1000, "us (95th percentile); drawing", draws[len(draws) // 2] // 1000,
        "us (median),", draws[len(draws) * 95 // 100] // 1000, "us (95th percentile)",
    )
