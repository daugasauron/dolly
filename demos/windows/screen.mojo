"""A manager's screen: the display's lease (tina's), shown from aretha's compositor, its pointer's
shape, and how long its frames took."""

from aretha import Compositor, Rect, merged
from tina.leases import Clipboard, Display, Input


struct Leases(Movable):
    """A manager's input lease, and the clipboard's where it may hold it: while it does, a user's
    paste comes as its chord's keys, which the focused window takes and reads /dev/clip for. Held
    together, for as long as the manager uses its input."""

    var input: Input
    var clipboard: Optional[Clipboard]

    def __init__(out self) raises:
        self.input = Input()
        self.clipboard = None
        try:
            self.clipboard = Clipboard()
        except:
            pass  # Only the foreground's: the manager runs without it otherwise.


struct Screen(Movable):
    """The display's lease and what of the compositor's screen it has not shown yet."""

    var display: Display
    var pending: List[Rect]  # Drawn, not yet shown.
    var previous: List[Rect]  # What the frame before showed anew: the display's other buffer lacks it.
    var cursor: String  # The pointer's shape, as last set.

    def __init__(out self) raises:
        self.display = Display()
        self.pending = List[Rect]()
        self.previous = List[Rect]()
        self.cursor = "default"

    def width(self) -> Int:
        return Int(self.display.surface.width)

    def height(self) -> Int:
        return Int(self.display.surface.height)

    def behind(self) -> Bool:
        """Whether the screen has changes the display has not shown."""
        return len(self.pending) != 0

    def show(mut self, mut compositor: Compositor, damage: List[Rect]) raises -> Bool:
        """The screen shown, returning once the page has shown it: on the GPU's path its present; on
        the CPU's, where it changed, in a display's frame (the damage since the frame before and that
        frame's, as the display's two buffers take turns). False when the display has no frame."""
        if compositor.on_gpu():
            compositor.present()
            return True
        self.pending.extend(damage.copy())
        var resized = compositor.width != self.width() or compositor.height != self.height()
        var frame = self.display.frame(compositor.width, compositor.height)
        if frame.pixels == 0:
            return False
        if resized:
            # New buffers at another size: all of the screen in each.
            self.previous = [Rect(0, 0, compositor.width, compositor.height)]
        var region = self.pending.copy()
        region.extend(self.previous.copy())
        var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=frame.pixels)
        for rect in merged(region):
            compositor.read(rect, pixels, Int(frame.stride) // 4)
        self.display.present(frame)
        self.display.wait()
        self.previous = self.pending^
        self.pending = List[Rect]()
        return True

    def point(mut self, cursor: StringSlice):
        """The pointer's shape, set where it changed."""
        if cursor != self.cursor:
            self.display.set_cursor(cursor)
            self.cursor = String(cursor)


def report(name: StaticString, took: List[Int], drawn: List[Int]):
    """How long frames took, with the wait for the page's frame and their drawing alone, in
    microseconds: the median and the 95th percentile."""
    var frames = took.copy()
    var draws = drawn.copy()
    sort(frames)
    sort(draws)
    print(
        name + ":", len(frames), "frames, composing took", frames[len(frames) // 2] // 1000, "us (median),",
        frames[len(frames) * 95 // 100] // 1000, "us (95th percentile); drawing", draws[len(draws) // 2] // 1000,
        "us (median),", draws[len(draws) * 95 // 100] // 1000, "us (95th percentile)",
    )
