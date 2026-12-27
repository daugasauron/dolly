"""How a window hangs, flies and bends: springs toward its place, a hand that pulls it by the point
it took it at, and its sheet, which lags behind its own movement and carries waves."""

from std.math import asin, cos, exp, pi, sin, sqrt

from sheet import GRID_X, GRID_Y
from space import Turn, Vec, cross, dot, length, unit, vec
from stage import Sheet

comptime STILL: Float32 = 0.35  # Pixels: a sheet that bends less is drawn flat.


struct Hung(Copyable, Movable):
    """A window's movement, beside its sheet."""

    var speed: Vec
    var spin: Vec
    var home: Vec  # Where it hangs when nothing holds it.
    var home_turn: Turn
    var held: Bool
    var pull: Vec  # Where the hand is.
    var by: Vec  # The point of the sheet it holds, the sheet's own measure.
    var rises: List[Float32]  # The bend's speeds.
    var soft: Float32  # How much it bends: 0 a board, 1 cloth.

    def __init__(out self):
        self.speed = vec(0, 0, 0)
        self.spin = vec(0, 0, 0)
        self.home = vec(0, 0, 0)
        self.home_turn = Turn.none()
        self.held = False
        self.pull = vec(0, 0, 0)
        self.by = vec(0, 0, 0)
        self.rises = List[Float32](length=GRID_X * GRID_Y, fill=0)
        self.soft = 1

    def move(mut self, mut sheet: Sheet, dt: Float32) -> Bool:
        """A step of DT seconds; whether it still moves."""
        var before = self.speed
        var stiff: Float32 = 300 if not self.held else 420
        var damp: Float32 = 29 if not self.held else 34
        var target = self.home
        var turn = self.home_turn
        if self.held:
            target = self.pull - sheet.turn.of_vec(self.by)
            # It leans into its flight: the side it is pulled by goes first.
            var lean_x = (self.speed[0] * 0.00032).clamp(-0.75, 0.75)
            var lean_y = (self.speed[1] * 0.00030).clamp(-0.6, 0.6)
            turn = Turn.of(lean_x, -lean_y, -lean_x * 0.12) * self.home_turn
        self.speed += ((target - sheet.at) * stiff - self.speed * damp) * dt
        sheet.at += self.speed * dt
        self.spin += (sheet.turn.toward(turn) * 260 - self.spin * 26) * dt
        var angle = length(self.spin) * dt
        if angle > 1e-6:
            sheet.turn = (Turn.about(unit(self.spin), angle) * sheet.turn).whole()
        var bends = self._bend(sheet, (self.speed - before) * (1 / dt), dt)
        return (
            bends or length(self.speed) > 1.5 or length(self.spin) > 0.004 or length(target - sheet.at) > 0.6
            or length(sheet.turn.toward(turn)) > 0.002
        )

    def _bend(mut self, mut sheet: Sheet, pushed: Vec, dt: Float32) -> Bool:
        """The sheet's waves a step on. What it lags by is the push along its face's normal, most at the
        edges far from the hand."""
        if self.soft == 0:
            sheet.heights.clear()
            return False
        var push = -dot(pushed, sheet.turn.of_vec(vec(0, 0, 1))) * 0.35 * self.soft
        # Turning throws the edges out as well: a flag's corner whips round.
        var whirl = sheet.turn.back().of_vec(self.spin)
        push -= 0
        var moving = abs(push) > 90 or length(self.spin) > 0.35
        if not sheet.heights:
            if not moving:
                return False
            sheet.heights = List[Float32](length=GRID_X * GRID_Y, fill=0)
        var hx = Float32(sheet.width) * sheet.scale / 2
        var hy = Float32(sheet.height) * sheet.scale / 2
        var hold_x = self.by[0] if self.held else Float32(0)
        var hold_y = self.by[1] if self.held else hy
        comptime STEPS = 3
        var step = min(dt, Float32(0.03)) / Float32(STEPS)
        var most: Float32 = 0
        for _ in range(STEPS):
            for j in range(GRID_Y):
                for i in range(GRID_X):
                    var at = j * GRID_X + i
                    var h = sheet.heights[at]
                    var left = sheet.heights[at - 1] if i > 0 else h
                    var right = sheet.heights[at + 1] if i < GRID_X - 1 else h
                    var above = sheet.heights[at - GRID_X] if j > 0 else h
                    var below = sheet.heights[at + GRID_X] if j < GRID_Y - 1 else h
                    var x = (Float32(i) / Float32(GRID_X - 1) * 2 - 1) * hx
                    var y = (1 - Float32(j) / Float32(GRID_Y - 1) * 2) * hy
                    var out = (abs(x - hold_x) / hx + abs(y - hold_y) / hy) * 0.5
                    var lag = push * out - (whirl[1] * -x + whirl[0] * y) * 2.2 * self.soft
                    self.rises[at] += ((left + right + above + below - 4 * h) * 1500 - h * (34 + 60 * (1 - out)) + lag) * step
                    self.rises[at] *= 1 - 4.6 * step
            for at in range(GRID_X * GRID_Y):
                sheet.heights[at] = (sheet.heights[at] + self.rises[at] * step).clamp(-260, 260)
        for at in range(GRID_X * GRID_Y):
            most = max(most, abs(sheet.heights[at]) + abs(self.rises[at]) * 0.05)
        if most < STILL and not moving:
            sheet.heights.clear()
            for at in range(GRID_X * GRID_Y):
                self.rises[at] = 0
            return False
        return True

    def poke(mut self, mut sheet: Sheet, x: Float32, y: Float32, force: Float32):
        """A finger's push at a point of the sheet: a dent whose waves run out to the edges."""
        if self.soft == 0:
            return
        if not sheet.heights:
            sheet.heights = List[Float32](length=GRID_X * GRID_Y, fill=0)
        var hx = Float32(sheet.width) * sheet.scale / 2
        var hy = Float32(sheet.height) * sheet.scale / 2
        for j in range(GRID_Y):
            for i in range(GRID_X):
                var dx = (Float32(i) / Float32(GRID_X - 1) * 2 - 1) * hx - x
                var dy = (1 - Float32(j) / Float32(GRID_Y - 1) * 2) * hy - y
                self.rises[j * GRID_X + i] -= force * exp(-(dx * dx + dy * dy) / (hx * hx * 0.035))


def fall(mut leans: List[Float32], mut falls: List[Float32], tall: List[Float32], gap: Float32, dt: Float32) -> Bool:
    """A row of boards on their lower edges GAP apart, the first nearest: a step of their falling, each
    an upside down pendulum that stands within a hair of upright, strikes the next and leans on it.
    LEANS are their angles, 0 upright, pi/2 on its back; whether any moves."""
    comptime STEPS = 8
    comptime STANDS: Float32 = 0.05  # Radians: a board this near upright rocks back.
    var step = min(dt, Float32(0.03)) / Float32(STEPS)
    var moves = False
    for _ in range(STEPS):
        for n in range(len(leans)):
            # Gravity as in a room 1.6 m high: 9.81 of its metres, for a board 3 g / (2 L).
            var pull: Float32 = 30 * gap / tall[n]
            falls[n] += (sin(leans[n]) * pull if leans[n] > STANDS else -leans[n] * 60 - falls[n] * 3) * step
            falls[n] *= 1 - 0.3 * step
        for n in range(len(leans)):
            leans[n] += falls[n] * step
            var most: Float32 = pi / 2 - 0.02
            if n + 1 < len(leans):
                # Its top or its face meets the next one's upper edge or face.
                var reach = min(tall[n], tall[n + 1])
                var next = leans[n + 1]
                var meets = next + asin((gap * cos(next) / reach).clamp(-1, 1))
                if leans[n] > meets:
                    if falls[n] > falls[n + 1]:
                        # Unlike boards share the blow by their weight; it is not given back.
                        var mine = tall[n] * tall[n]
                        var other = tall[n + 1] * tall[n + 1]
                        var shared = (falls[n] * mine + falls[n + 1] * other) / (mine + other)
                        falls[n] = shared * 0.92
                        falls[n + 1] = shared * 1.06
                    leans[n] = meets
            if leans[n] > most:
                leans[n] = most
                falls[n] = -falls[n] * 0.18 if falls[n] > 0.3 else Float32(0)
            moves = moves or abs(falls[n]) > 0.003
    return moves
