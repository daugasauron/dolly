"""A window whose program has ended breaks: its last picture in SHARDS pieces, each a plane of its own
that flies from where it was struck, falls, bounces on the floor and lies there until it fades."""

from std.math import exp, sin

from sheet import SHARD, SHARDS
from space import Turn, Vec, cross, dot, length, unit, vec
from stage import Sheet

comptime LIES: Float32 = 2  # Seconds on the floor, all of them at rest, then one to fade.
comptime CRACK: Float32 = 3  # Screens' heights a second the crack runs from the blow.


struct Broken(Movable):
    var sheet: Sheet
    var seeds: List[Vec]  # Each piece's middle in the sheet's own measure: a point is of the nearest one's piece.
    var at: List[Vec]
    var turns: List[Turn]
    var speeds: List[Vec]
    var spins: List[Vec]
    var wide: Float32  # A piece's half width, about.
    var age: Float32
    var waits: List[Float32]  # Until the crack has come to it.
    var rest: Float32  # Since all of them lie.

    def __init__(out self, var sheet: Sheet, x: Float32, y: Float32, height: Float32):
        """The sheet struck at X, Y of its own measure, in a room HEIGHT pixels high."""
        self.sheet = sheet^
        self.seeds = List[Vec]()
        self.at = List[Vec]()
        self.turns = List[Turn]()
        self.speeds = List[Vec]()
        self.spins = List[Vec]()
        self.age = 0
        self.waits = List[Float32]()
        self.rest = 0
        ref s = self.sheet
        var w = Float32(s.width) * s.scale
        var h = Float32(s.height + s.strip) * s.scale
        self.wide = min(w, h) * 0.12
        comptime COLUMNS = 6
        for n in range(SHARDS):
            # A crooked net, finer about the blow.
            var wild_x = sin(Float32(n) * 12.9898) * 0.42
            var wild_y = sin(Float32(n) * 78.233 + 1) * 0.42
            var seed = vec(
                ((Float32(n % COLUMNS) + 0.5 + wild_x) / Float32(COLUMNS) - 0.5) * w,
                ((Float32(n // COLUMNS) + 0.5 + wild_y) / Float32(SHARDS // COLUMNS) - 0.5) * h + Float32(s.strip) * s.scale / 2,
                0,
            )
            var away = vec(seed[0] - x, seed[1] - y, 0)
            var near = exp(-length(away) / (0.5 * w))
            seed = vec(x, y, 0) + away * (1 - 0.35 * near)
            var out = unit(away) * (0.25 + 0.5 * near)
            # Struck from the front: most fly back, some toward the eye.
            var into: Float32 = -0.8 * near + 0.30 * sin(Float32(n) * 3.7)
            self.waits.append(length(seed - vec(x, y, 0)) / (CRACK * height))
            self.seeds.append(seed)
            self.at.append(s.world(seed[0], seed[1]))
            self.turns.append(s.turn)
            self.speeds.append(s.turn.of_vec(vec(out[0], out[1] + 0.12, into)) * height)
            self.spins.append(s.turn.of_vec(vec(-out[1], out[0], 0.5 * sin(Float32(n) * 5.1)) * (3 + 6 * near)))

    def step(mut self, dt: Float32, floor: Float32, height: Float32) -> Bool:
        """A step on; False when it is over."""
        self.age += dt
        var fall = height / 1.6 * 9.81
        var step = min(dt, Float32(0.033))
        var fast: Float32 = 0
        for n in range(SHARDS):
            if self.age < self.waits[n]:
                fast = height
                continue
            self.speeds[n][1] -= fall * step
            self.at[n] += self.speeds[n] * step
            var turned = length(self.spins[n]) * step
            if turned > 1e-6:
                self.turns[n] = (Turn.about(unit(self.spins[n]), turned) * self.turns[n]).whole()
            # The lowest of its corners over the floor.
            var normal = self.turns[n].of_vec(vec(0, 0, 1))
            var reach = self.wide * max(1 - normal[1] * normal[1], Float32(0)) ** 0.5
            var under = floor + reach + 1 - self.at[n][1]
            if under > 0:
                self.at[n][1] += under
                if self.speeds[n][1] < 0:
                    self.speeds[n][1] *= -0.28
                self.speeds[n][0] *= 1 - 4 * step
                self.speeds[n][2] *= 1 - 4 * step
                # It tips over onto its face or its back.
                var up = vec(0, Float32(1) if normal[1] > 0 else Float32(-1), 0)
                self.spins[n] = self.spins[n] * (1 - 5 * step) + cross(normal, up) * (45 * step)
            fast = max(fast, length(self.spins[n]) * self.wide + (length(self.speeds[n]) if under <= 0 else Float32(0)))
        # At rest, or as good as it gets: what still rocks after six seconds is left to.
        if fast < height * 0.05 or self.age > 6:
            self.rest += dt
        self.sheet.seen = (LIES + 1 - self.rest).clamp(0, 1)
        self.sheet.shards.clear()
        var middle = vec(0, 0, 0)
        for n in range(SHARDS):
            middle += self.at[n] * (1 / Float32(SHARDS))
        var far: Float32 = 0
        for n in range(SHARDS):
            far = max(far, length(self.at[n] - middle))
            var right = self.turns[n].of_vec(vec(1, 0, 0))
            var up = self.turns[n].of_vec(vec(0, 1, 0))
            for v in [self.seeds[n], self.at[n], right, up]:
                self.sheet.shards.extend([v[0], v[1], v[2]])
        self.sheet.at = middle
        self.sheet.reach = far + self.wide * 3
        return self.rest < LIES + 1
