"""Where a program that fills its picture itself is seen, and what its user does there: a window of a manager's (DOLLY_WINDOWS
set), else the whole page."""

from std.os import getenv

from held import Leases
from pace import Pace
from tina import CLOSE, FRAME, POLL_IN, PollFd, Record, Window, poll, read_records
from tina.device import Buffer, Device
from tina.leases import Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import InWindow, OnDisplay
from tina.stage import _opened


struct _Page(Movable):
    var display: Display
    var shown: OnDisplay
    var leases: Leases
    var fingers: Optional[Fingers]
    var pace: Pace

    def __init__(out self) raises:
        self.display = Display()
        self.shown = OnDisplay()
        self.leases = Leases()
        self.pace = Pace()
        self.fingers = None
        try:
            self.fingers = Fingers()
        except:
            pass  # No fingers here.


struct _InManager(Movable):
    var window: Window
    var given: InWindow
    var waits: Bool  # For the manager's FRAME.

    def __init__(out self, title: StringSlice, width: Int, height: Int) raises:
        self.window = _opened(title, width, height)
        self.given = InWindow()
        self.waits = False


struct Place(Movable):
    var page: Optional[_Page]
    var window: Optional[_InManager]
    var width: Int
    var height: Int
    var records: List[Record]  # What came with the last `wait`.
    var touches: List[Touch]  # The page's fingers; a window's are among the records.

    def __init__(out self, title: StringSlice, width: Int, height: Int) raises:
        """A window of this size, or the page at its own."""
        self.page = None
        self.window = None
        self.records = List[Record]()
        self.touches = List[Touch]()
        if getenv("DOLLY_WINDOWS"):
            self.window = _InManager(title, width, height)
            self.width = width
            self.height = height
        else:
            self.page = _Page()
            self.width = Int(self.page.value().display.surface.width)
            self.height = Int(self.page.value().display.surface.height)

    def wait(mut self, still: Int) raises -> Bool:
        """What the user did since the last call, waited for up to `still` ms, by a window longer while its last picture is not seen; False once the
        program is to end."""
        self.records.clear()
        self.touches.clear()
        if self.window:
            ref here = self.window.value()
            var ready: List[PollFd] = [PollFd(here.window.events.fd, POLL_IN, 0)]
            _ = poll(Span(ready), 200 if here.waits else still)
            _ = read_records(here.window.events, self.records)
            for record in self.records:
                if record.type == CLOSE:
                    return False
                if record.type == FRAME:
                    here.waits = False
            return True
        ref here = self.page.value()
        var ready: List[PollFd] = [PollFd(here.leases.input.records.fd, POLL_IN, 0), PollFd(here.leases.ending.descriptor(), POLL_IN, 0)]
        if here.fingers:
            ready.append(PollFd(here.fingers.value().records.fd, POLL_IN, 0))
        _ = poll(Span(ready), still)
        if ready[1].revents & POLL_IN:
            return False
        if len(ready) > 2 and ready[2].revents & POLL_IN:
            _ = here.fingers.value().read(self.touches)
        if ready[0].revents & POLL_IN:
            _ = here.leases.input.read(self.records)
        _ = here.pace.ready(here.display)
        return True

    def on_its_way(self) -> Bool:
        """Whether the last picture is not on the screen yet."""
        return self.window.value().waits if self.window else self.page.value().pace.flying

    def owes(self) -> Bool:
        """Whether two are not: the page takes one while another is on its way, a window's manager none."""
        return self.window.value().waits if self.window else self.page.value().pace.owes()

    def resize(mut self, device: Device, width: Int, height: Int) raises:
        self.width = width
        self.height = height
        if self.window:
            self.window.value().given.resize(self.window.value().window, device, width, height)

    def show(mut self, device: Device, screen: Buffer) raises:
        """The screen, `height` rows of `width` pixels, shown whole."""
        var all: List[Rect] = [Rect(0, 0, self.width, self.height)]
        if self.window:
            ref here = self.window.value()
            here.given.show(here.window, device, screen, all)
            here.waits = True
            return
        ref here = self.page.value()
        _ = here.shown.show(here.display, device, screen, self.width, self.height, all)
        _ = here.pace.presented(here.display)
