"""The windows' past: copies of their pictures on the device, one whenever a window changed and a while has gone by.
The late ones lie close together, the early ones far apart, and a window's first stays. Asked for, a window's stand
behind it like cards, the oldest farthest, and one may be pulled forward; before the house all windows go back together."""

from std.math import exp

from space import Turn, vec
from stage import Sheet, Stage

comptime MOMENTS = 12
comptime CARDS = 6  # So many stand behind the window at once.
comptime EVERY = 3000  # ms
comptime EMPTY = 2500  # ms in which a new window may have drawn nothing yet: its first moment is its picture after them.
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
    var still: Bool  # Its last moment is what it shows now, so that one stands for the window itself and is not seen.
    var pulled: Int  # Which moment is before it, 1 the last; 0 the window itself.
    var words: Int  # What the moments take on the device.
    var whole: Bool  # The house's past is seen,
    var ago: Int  # as it was so many ms before
    var since: Int  # this time.

    def __init__(out self):
        self.moments = List[Moment]()
        self.open = 0
        self.still = False
        self.pulled = 0
        self.words = 0
        self.whole = False
        self.ago = 0
        self.since = 0

    def keep(mut self, mut stage: Stage, id: UInt64, sheet: Sheet, now: Int, starting: Bool = False) raises -> Bool:
        """The window's picture as it is, if its last was long enough ago; whether its past has it now.
        While the house is STARTING a program may take long to its first picture."""
        if self.whole or self.open == id:
            return False
        var count = 0
        for n in range(len(self.moments)):
            if self.moments[n].id != id:
                continue
            count += 1
            if (starting or now - self.moments[n].at < EMPTY) and n == self.first(id):
                ref first = self.moments[n].sheet
                if first.width == sheet.width and first.height == sheet.height and first.strip == sheet.strip:
                    stage.device.move(stage.pixels, sheet.place, first.place, sheet.taken)
                    return True
                self.drop(stage, n)
                count = 0
                break
            if now - self.moments[n].at < EVERY:
                return False
        if count >= MOMENTS:
            self.drop(stage, self.spare(id, now))
        var kept = Sheet(sheet.width, sheet.height, sheet.strip)
        stage.room_for(kept)
        stage.device.move(stage.pixels, sheet.place, kept.place, sheet.taken)
        kept.seen = 0
        self.words += kept.taken
        while self.words > MOST:
            var least = self.spare(0, now)
            if least < 0:
                break
            self.drop(stage, least)
        self.moments.append(Moment(id, now, kept^))
        return True

    def first(self, id: UInt64) -> Int:
        for n in range(len(self.moments)):
            if self.moments[n].id == id:
                return n
        return -1

    def spare(self, id: UInt64, now: Int) -> Int:
        """The moment of the window (0: of any) that is missed least: its neighbours are close for how long ago it is; -1 none."""
        var least: Float32 = 1e30
        var found = -1
        for n in range(len(self.moments)):
            var own = self.moments[n].id
            if (id != 0 and own != id) or own == self.open:  # Those looked at stay.
                continue
            var before = -1
            for m in range(n):
                if self.moments[m].id == own:
                    before = self.moments[m].at
            if before < 0:
                continue
            var after = now
            for m in reversed(range(n + 1, len(self.moments))):
                if self.moments[m].id == own:
                    after = self.moments[m].at
            var missed = Float32(after - before) / Float32(max(now - self.moments[n].at, 1))
            if missed < least:
                least = missed
                found = n
        return found

    def look(mut self, now: Int):
        """The whole house as it was a moment ago, or as it is again."""
        self.whole = not self.whole and len(self.moments) > 0
        self.since = now
        self.ago = 0
        if self.whole:
            self.back_to(EVERY * 2)

    def reach(self) -> Int:
        """How long ago the first moment is."""
        return self.since - self.moments[0].at if len(self.moments) > 0 else 0

    def back_to(mut self, ago: Int):
        self.ago = ago.clamp(0, self.reach())

    def then(self, id: UInt64) -> Int:
        """The moment that shows the window at the time looked at; -1 where it was not open yet."""
        var found = -1
        for n in range(len(self.moments)):
            if self.moments[n].id == id and self.moments[n].at <= self.since - self.ago:
                found = n
        return found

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

    def show(mut self, id: UInt64, sheet: Sheet, still: Bool):
        """Its past behind the window, or away again; STILL if it drew nothing since its last moment."""
        self.still = still
        self.open = 0 if self.open == id else id
        self.pulled = 0
        for n in range(len(self.moments)):
            if self.moments[n].id == self.open:
                self.moments[n].sheet.at = sheet.at
                self.moments[n].sheet.turn = sheet.turn

    def drew(mut self, id: UInt64):
        """The window has a new picture: what was its present is its last moment."""
        if self.open == id and self.still:
            self.still = False
            self.pulled += 1 if self.pulled > 0 else 0

    def back(self, n: Int) -> Int:
        """How many moments ago: 1 the last, 0 the one that is still so."""
        var k = 0 if self.still and self.moments[n].id == self.open else 1
        for m in range(n + 1, len(self.moments)):
            k += 1 if self.moments[m].id == self.moments[n].id else 0
        return k

    def before(self) -> Int:
        """The moment pulled before the window; -1 the window itself."""
        for n in range(len(self.moments)):
            if self.pulled > 0 and self.moments[n].id == self.open and self.back(n) == self.pulled:
                return n
        return -1

    def when(self, now: Int) -> Int:
        """How many ms ago the picture before the window is; 0 the window itself."""
        var n = self.before()
        return now - self.moments[n].at if n >= 0 else 0

    def count(self) -> Int:
        """How many moments of the open window differ from what it shows."""
        var first = self.first(self.open)
        return self.back(first) if first >= 0 else 0

    def pull(mut self, by: Int):
        self.pulled = (self.pulled + by).clamp(0, self.count())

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
                seen = 1 if k > 0 and k >= self.pulled and k <= self.pulled + CARDS else 0
            var place = sheet.world(to[0], to[1], to[2])
            var part = 1 - exp(-dt * 13)
            var way = place - s.at
            s.at += way * part
            s.turn = sheet.turn
            s.room = sheet.room
            s.scale = sheet.scale
            s.lit = here and k > 0 and k == self.pulled
            if abs(seen - s.seen) > 0.003:
                s.seen += (seen - s.seen) * part
                moves = True
            else:
                s.seen = seen
            moves = moves or (here and abs(way[0]) + abs(way[1]) + abs(way[2]) > 0.5)
        return moves
