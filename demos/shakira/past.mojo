"""A window's past: copies of its picture on the device, one whenever it changed and a while has gone by,
the oldest given up for the newest. Asked for, they stand behind the window like cards, the oldest
farthest, and one may be pulled forward."""

from std.math import exp

from space import Turn, vec
from stage import Sheet, Stage

comptime MOMENTS = 6
comptime EVERY = 3000  # ms
comptime MOST = 40_000_000  # Pixels that all windows' moments may take together.


struct Moment(Movable):
    var id: UInt64
    var at: Int  # ms
    var sheet: Sheet

    def __init__(out self, id: UInt64, at: Int, var sheet: Sheet):
        self.id = id
        self.at = at
        self.sheet = sheet^


struct Past(Movable):
    var moments: List[Moment]  # The oldest first.
    var open: UInt64  # The window whose past stands behind it, 0 none.
    var pulled: Int  # Which moment is before it, 1 the last; 0 the window itself.
    var words: Int  # What the moments take on the device.

    def __init__(out self):
        self.moments = List[Moment]()
        self.open = 0
        self.pulled = 0
        self.words = 0

    def keep(mut self, mut stage: Stage, id: UInt64, sheet: Sheet, now: Int) raises:
        """The window's picture as it is, if its last was long enough ago."""
        if self.open == id:
            return
        var count = 0
        var oldest = -1
        for n in range(len(self.moments)):
            if self.moments[n].id != id:
                continue
            count += 1
            if oldest < 0:
                oldest = n
            if now - self.moments[n].at < EVERY:
                return
        if count >= MOMENTS:
            self.drop(stage, oldest)
        var kept = Sheet(sheet.width, sheet.height, sheet.strip)
        stage.room_for(kept)
        stage.device.move(stage.pixels, sheet.place, kept.place, sheet.taken)
        kept.seen = 0
        self.words += kept.taken
        while self.words > MOST and len(self.moments) > 0:
            self.drop(stage, 0)
        self.moments.append(Moment(id, now, kept^))

    def drop(mut self, mut stage: Stage, n: Int):
        self.words -= self.moments[n].sheet.taken
        stage.release(self.moments[n].sheet)
        _ = self.moments.pop(n)

    def forget(mut self, mut stage: Stage, id: UInt64):
        for n in reversed(range(len(self.moments))):
            if self.moments[n].id == id:
                self.drop(stage, n)
        if self.open == id:
            self.open = 0

    def show(mut self, id: UInt64, sheet: Sheet):
        """Its past behind the window, or away again."""
        self.open = 0 if self.open == id else id
        self.pulled = 0
        for n in range(len(self.moments)):
            if self.moments[n].id == self.open:
                self.moments[n].sheet.at = sheet.at
                self.moments[n].sheet.turn = sheet.turn

    def back(self, n: Int) -> Int:
        """How many moments ago: 1 the last."""
        var k = 1
        for m in range(n + 1, len(self.moments)):
            k += 1 if self.moments[m].id == self.moments[n].id else 0
        return k

    def pull(mut self, by: Int):
        var count = 0
        for n in range(len(self.moments)):
            count += 1 if self.moments[n].id == self.open else 0
        self.pulled = (self.pulled + by).clamp(0, count)

    def step(mut self, sheet: Sheet, dt: Float32) -> Bool:
        """The moments of the window on SHEET a step on; whether any moves."""
        var moves = False
        for n in range(len(self.moments)):
            var k = self.back(n)
            var here = self.moments[n].id == self.open
            ref s = self.moments[n].sheet
            var h = Float32(sheet.height) * sheet.scale
            var to = vec(0, 0, 0)
            if here and k > self.pulled:
                var behind = Float32(k - self.pulled)
                to = vec(0, behind * h * 0.26, -behind * h * 0.42)
            elif here:
                # Those later than the one pulled are laid down before the window, out of its way.
                var before = Float32(self.pulled - k)
                to = vec(0, -before * h * 0.55, 6 + before * h * 0.42)
            var seen: Float32 = 0
            if here:
                seen = 1 if k >= self.pulled else 0
            var place = sheet.world(to[0], to[1], to[2])
            var part = 1 - exp(-dt * 13)
            var way = place - s.at
            s.at += way * part
            s.turn = sheet.turn
            s.room = sheet.room
            s.scale = sheet.scale
            s.lit = here and k == self.pulled
            if abs(seen - s.seen) > 0.003:
                s.seen += (seen - s.seen) * part
                moves = True
            else:
                s.seen = seen
            moves = moves or (here and abs(way[0]) + abs(way[1]) + abs(way[2]) > 0.5)
        return moves
