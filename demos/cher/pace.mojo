"""When a manager tells its windows FRAME, and how long it may sleep meanwhile.

After a present the manager keeps routing input (`timeout`, a millisecond at most) until the page has
shown a frame, then tells its windows FRAME a third of the page's frame period later (`ready`): a
window's next present then holds what changed in that third and still reaches the page's next frame.
The period is measured, the shortest time seen between two of the page's frames, so 60 Hz and
120 Hz screens are both paced; until it is, FRAME follows the page's frame at once.
"""

from std.time import perf_counter_ns

from tina.leases import Display


struct Pace(Movable):
    var awaiting: Bool  # A present awaits the page's frame.
    var frame_at: Int  # The page's last frame seen: when (ns) and its number.
    var frame_number: UInt32
    var period: Int  # The shortest time between two of the page's frames (ns), 0 until seen.
    var due: Int  # When the windows are told FRAME (ns), 0 while the page's frame is awaited.

    def __init__(out self):
        self.awaiting = False
        self.frame_at = 0
        self.frame_number = 0
        self.period = 0
        self.due = 0

    def presented(mut self):
        """A present was made: its windows are told FRAME after the page's next frame."""
        self.awaiting = True

    def timeout(self) -> Int:
        """poll's timeout in ms: none while nothing is awaited, else until FRAME is due."""
        if self.due != 0:
            return max(0, (self.due - Int(perf_counter_ns())) // 1_000_000)
        return 1 if self.awaiting else -1

    def ready(mut self, mut display: Display) -> Bool:
        """Whether the windows are told FRAME now; then nothing is awaited."""
        if self.awaiting and self.due == 0 and display.shown():
            var now = Int(perf_counter_ns())
            if self.frame_at != 0 and display.sequence == self.frame_number + 1:
                self.period = now - self.frame_at if self.period == 0 else min(self.period, now - self.frame_at)
            self.frame_at = now
            self.frame_number = display.sequence
            self.due = now + self.period // 3
        if self.due == 0 or Int(perf_counter_ns()) < self.due:
            return False
        self.awaiting = False
        self.due = 0
        return True
