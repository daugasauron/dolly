"""When a manager presents and tells its windows FRAME: one present on its way at a time.

A present goes on its way to the page, which shows it with its next frame. The manager presents
nothing more until it is shown, and then tells the windows drawn into it FRAME (`ready`), so that each
frame the page shows was drawn after the one before it was on the screen: the newest input, one page
frame from the light, never a frame queued behind another (gpu@0 shows a surface's presents in turn).
A lone key's echo goes at once, nothing being on its way. Meanwhile the manager keeps routing input
(`timeout`, a millisecond at most).
"""

from tina.leases import Display


struct Pace(Movable):
    var flying: Bool  # A present on its way: the page has shown no frame since it.

    def __init__(out self):
        self.flying = False

    def presented(mut self, mut display: Display):
        """A present was made: nothing more until the page shows it."""
        _ = display.shown()  # The page's frames until now come before this present.
        self.flying = True

    def waits(self) -> Bool:
        """Whether a present is on its way: the manager draws nothing more until it is shown."""
        return self.flying

    def timeout(self) -> Int:
        """poll's timeout in ms: none while nothing is on its way, else a millisecond."""
        return 1 if self.flying else -1

    def ready(mut self, mut display: Display) -> Bool:
        """Whether what was on its way is on the page now: the windows drawn into it are told FRAME."""
        if not self.flying or not display.shown():
            return False
        self.flying = False
        return True
