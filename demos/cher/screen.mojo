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

    def lost(mut self, width: Int, height: Int):
        """Another program has drawn into the display's frames: neither holds this screen any more."""
        self.on_display.previous = [Rect(0, 0, width, height)]

    def show(mut self, mut compositor: Compositor, damage: List[Rect]) raises -> Bool:
        """The screen shown, not waiting for the page (the manager paces its presents by the page's
        frames, pace.mojo; tina's `OnDisplay`). False when the display has no frame."""
        return self.on_display.show(self.display, compositor.device, compositor.screen, compositor.width, compositor.height, damage)

    def point(mut self, cursor: StringSlice):
        """The pointer's shape, set where it changed."""
        if cursor != self.cursor:
            self.display.set_cursor(cursor)
            self.cursor = String(cursor)


struct FrameTimes(Movable):
    """Times of successful frames since the previous report. Keep only the current batch."""

    var count: Int
    var frames: List[Int]
    var draws: List[Int]

    def __init__(out self):
        self.count = 0
        self.frames = List[Int]()
        self.draws = List[Int]()

    def shown(mut self, name: StaticString, frame: Int, draw: Int):
        self.frames.append(frame)
        self.draws.append(draw)
        self.count += 1
        if len(self.frames) == 100:
            self.report(name)

    def report(mut self, name: StaticString):
        var n = len(self.frames)
        if n == 0:
            return
        sort(self.frames)
        sort(self.draws)
        print(
            name + ":", self.count, "frames, last", n, "composing took", self.frames[n // 2] // 1000, "us (median),",
            self.frames[n * 95 // 100] // 1000, "us (95th percentile); drawing", self.draws[n // 2] // 1000,
            "us (median),", self.draws[n * 95 // 100] // 1000, "us (95th percentile)",
        )
        self.frames.clear()
        self.draws.clear()
