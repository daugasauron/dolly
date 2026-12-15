"""When a manager tells its windows FRAME, and how long it may sleep meanwhile: backpressure.

A present goes on its way to the page, which shows it with its next frame. If nothing of the manager's
was on its way, its windows are told FRAME at once (`presented`): a lone key's echo goes straight
through. If something was, they are told when that is on the page (`ready`), with this present: a
flood of frames then goes at the page's own rate, whatever the screen's size, rate or device.
Meanwhile the manager keeps routing input (`timeout`, a millisecond at most).
"""

from tina.leases import Display


struct Pace(Movable):
    var flying: Bool  # A present on its way: the page has shown no frame since it.
    var owed: Bool  # The windows are told FRAME when it is on the page.

    def __init__(out self):
        self.flying = False
        self.owed = False

    def presented(mut self, mut display: Display) -> Bool:
        """A present was made: True when its windows are told FRAME now, nothing else being on its
        way; else they are told once that is on the page (`ready`)."""
        if self.flying:
            self.owed = True
            return False
        _ = display.shown()  # The page's frames until now come before this present.
        self.flying = True
        return True

    def owes(self) -> Bool:
        """Whether the windows wait for FRAME: the manager draws nothing more until it is told."""
        return self.owed

    def timeout(self) -> Int:
        """poll's timeout in ms: none while nothing is on its way, else a millisecond."""
        return 1 if self.flying else -1

    def ready(mut self, mut display: Display) -> Bool:
        """Whether the windows owed FRAME are told it now: what was on its way is on the page."""
        if not self.flying or not display.shown():
            return False
        self.flying = False
        var owed = self.owed
        self.owed = False
        return owed
