"""How far a view scrolls, in whole pixels a frame: from the wheel, a touchpad, a finger and its fling.

The program tells a `Scroller` what came (`wheel`, `press`, `drag`, `lift`) and asks before each frame how far to go (`step`);
it moves its view so far, and says `stop` where the view is at its end. `moving` says whether another frame is due: at rest
nothing is. Positive is toward the end of the page, as a wheel's delta. Times are perf_counter_ns's.

- A finger and a touchpad are followed one to one; what is less than a pixel waits for the next.
- A finger that lifts in motion lets the view run out: its speed is that of its last 100 ms, and falls by the clock, not by the
  frame. A touchpad sends its own run-out.
- A wheel's notch goes a part of its way at once and the rest over a few frames.
"""

from std.math import exp

comptime PIXELS: UInt32 = 0  # A SCROLL record's unit; else lines,
comptime PAGES: UInt32 = 2  # or pages.
comptime _MS = 1_000_000.0
comptime _WINDOW = 100.0  # ms: the finger's last way, which gives the speed.
comptime _RESTED = 50.0  # ms without a move before it lifts: it stood still.
comptime _SHORTEST = 8.0  # ms: moves read together have no time of their own.
comptime _RUN = 325.0  # ms in which a fling's speed falls to 37 %.
comptime _SLOWEST = 0.05  # CSS pixels a ms, below which a finger that lifts just lets go,
comptime _FASTEST = 8.0  # and the most.
comptime _AT_ONCE = 0.4  # Of a notch,
comptime _GLIDE = 30.0  # ms in which its rest falls to 37 %.
comptime _NOTCH = 50.0  # CSS pixels: what a wheel's step is at least.
comptime _APART = 40.0  # ms: a touchpad's deltas come closer together.


struct Scroller(Movable):
    var owed: Float64  # Pixels to go with the next frame.
    var notch: Float64  # What is left of the wheel's notches,
    var stepped: Int  # and when it was last taken from.
    var speed: Float64  # The fling's at its start, in pixels a ms; 0 none.
    var flung: Int  # When it began,
    var gone: Float64  # and how far it has gone.
    var way: List[Tuple[Int, Int]]  # The finger's last places: when, where.
    var wheeled: Int  # When the last wheel record came,
    var delta: Float64  # and its delta.

    def __init__(out self):
        self.owed = 0
        self.notch = 0
        self.stepped = 0
        self.speed = 0
        self.flung = 0
        self.gone = 0
        self.way = List[Tuple[Int, Int]]()
        self.wheeled = 0
        self.delta = 0

    def moving(self) -> Bool:
        """Whether there is a way to go."""
        return abs(self.owed) >= 1 or self.notch != 0 or self.speed != 0

    def stop(mut self):
        """The view is at its end, or something else moved it."""
        self.owed = 0
        self.notch = 0
        self.speed = 0

    def wheel(mut self, thousandths: Int, unit: UInt32, line: Int, page: Int, scale: Int, now: Int):
        """A SCROLL record's delta, whose pixels are CSS's; LINE and PAGE in the window's, SCALE the screen's in thousandths."""
        var css = Float64(max(scale, 1000)) / 1000
        var delta = Float64(thousandths) / 1000 * (css if unit == PIXELS else Float64(page if unit == PAGES else line))
        # A touchpad's deltas follow each other with every frame and differ; a wheel's are its notch's.
        var alone = Float64(now - self.wheeled) / _MS >= _APART or delta == self.delta
        self.wheeled = now
        self.delta = delta
        self.speed = 0
        if unit == PIXELS and not (abs(delta) >= _NOTCH * css and alone):
            self.owed += delta
            return
        if self.notch * delta <= 0:  # The first, or the other way: from here.
            self.notch = 0
            self.stepped = now
        self.owed += delta * _AT_ONCE
        self.notch += delta * (1 - _AT_ONCE)

    def press(mut self, y: Int, now: Int):
        """A finger comes down: what runs, stops."""
        self.stop()
        self.way = [(now, y)]

    def drag(mut self, y: Int, now: Int):
        """It moves: the page goes with it."""
        if self.way:
            if self.way[len(self.way) - 1][1] == y:
                return
            self.owed += Float64(self.way[len(self.way) - 1][1] - y)
        self.way.append((now, y))
        while len(self.way) > 2 and Float64(now - self.way[0][0]) / _MS > _WINDOW:
            _ = self.way.pop(0)

    def lift(mut self, scale: Int, now: Int):
        """It lifts: a fling, if it was moving."""
        var way = self.way^
        self.way = List[Tuple[Int, Int]]()
        if len(way) < 2 or Float64(now - way[len(way) - 1][0]) / _MS > _RESTED:
            return
        var took = max(Float64(way[len(way) - 1][0] - way[0][0]) / _MS, _SHORTEST)
        var css = Float64(max(scale, 1000)) / 1000
        var speed = Float64(way[0][1] - way[len(way) - 1][1]) / took
        if abs(speed) < _SLOWEST * css:
            return
        self.speed = max(min(speed, _FASTEST * css), -_FASTEST * css)
        self.flung = now
        self.gone = 0

    def step(mut self, now: Int) -> Int:
        """How far to go for the frame that is drawn now."""
        if self.notch != 0:
            var left = self.notch * exp(-max(Float64(now - self.stepped), 0) / _MS / _GLIDE)
            self.stepped = now
            left = 0 if abs(left) < 0.5 else left
            self.owed += self.notch - left
            self.notch = left
        if self.speed != 0:
            var all = self.speed * _RUN
            var gone = all * (1 - exp(-max(Float64(now - self.flung), 0) / _MS / _RUN))
            if abs(all - gone) < 0.5:
                gone = all
                self.speed = 0
            self.owed += gone - self.gone
            self.gone = gone
        var whole = Int(self.owed + (1e-6 if self.owed > 0 else -1e-6))  # Toward zero, but for what adding left.
        self.owed -= Float64(whole)
        return whole
