"""The world's picture: a pixel is a ray that goes over the land's heights until it is under them, block by block of points, past those that
lie lower. What stands on the land follows from it: woods where it is low and not too steep, scree under the walls, snow above, houses'
windows where it is upright. The sun's shadows are heights too: how high above each point of the land it is dark. The clouds are worked out a
few at a time into a dome about the eye."""

from std.math import cos, exp, floor, log2, sin, sqrt
from std.memory import bitcast

from space import Vec, dot, unit, vec
from stone import GLOW, _way, chance, mixed, number, put, scaled, tamed, vector, whole
from tina.device import ReadWords, Words

# The head: the eye as stone.mojo's, now at 0 and before at 16, the picture's sizes from 32, then
comptime W = 32
comptime H = 33
comptime FRAME = 35
comptime SCREEN_W = 36
comptime SCREEN_H = 37
comptime JITTER = 38
comptime BECOMES = 40  # From the land it was, 0, to the one it is, 1.
comptime NOW = 41  # Which of the two it is.
comptime SUN = 42
comptime MIST = 45
comptime SNOW = 46
comptime GREEN = 47
comptime TOP = 48
comptime TIME = 49
comptime WALLS = 50  # Which lands have upright walls: 1 the one it is, 2 the one it was, 3 both.
comptime CLOUDS = 51
comptime CENTRE = 52  # Of the land it is, then of the one it was.
comptime DOME = 56  # Texels a side.
comptime CODE = 61  # How far right and down the code reaches.
comptime TAKES = 63  # How much of the screen a picture takes over from what stood there: less than 1 after the opening.
comptime LEAN = 57  # How far the squares lie before the eye, in halves of them, for either land.
comptime FROM = 64  # Each level's first point.
comptime LEVELS = 8
comptime ACROSS = 512
comptime POINTS = ACROSS * ACROSS
comptime HIGHS = 2 * LEVELS * POINTS  # In the field's words, after the heights: the highest of each 8 by 8.
comptime SIDE = ACROSS // 8
comptime FIELD = HIGHS + 2 * LEVELS * SIDE * SIDE
comptime LIES = LEVELS * POINTS  # In the shade's words, after the shadows: how the land lies.
comptime SHADE = 2 * LEVELS * POINTS
comptime FINEST: Float32 = 0.0015
comptime FAR: Float32 = 60
comptime CHASM: Float32 = -8  # Under it a point has no height; the ground is then at FLOOR.
comptime FLOOR: Float32 = -2
comptime ROUGH = 8  # The first, rough picture's pixels, of the picture's.
comptime REACH: Float32 = 0.92  # Of a half: what is left has time to be made anew.
comptime TREE: Float32 = 0.021  # The tallest, in km.
comptime TREES: Float32 = 128  # Places for one in a km.
comptime WOODS = 3  # The last level where trees stand; behind it they are a colour.


@always_inline
def step_of(level: Int) -> Float32:
    return FINEST * Float32(1 << level)


@always_inline
def stands_upright(head: ReadWords) -> Bool:
    """Whether the land it is has walls."""
    return number(head, WALLS) == 1 or number(head, WALLS) == 3


@always_inline
def level_at(head: ReadWords, before: Int, x: Float32, z: Float32, dice: Float32) -> Int:
    """The finest level that reaches there; where the next one begins, by chance either. The squares lie more before the eye than behind it."""
    var rx = x - number(head, CENTRE + before * 2)
    var rz = z - number(head, CENTRE + 1 + before * 2)
    var lx = number(head, LEAN + before * 2)
    var lz = number(head, LEAN + 1 + before * 2)
    var half = max(rx / (REACH + lx) if rx > 0 else rx / (lx - REACH), rz / (REACH + lz) if rz > 0 else rz / (lz - REACH))
    return Int(floor(log2(max(half * Float32(2 / (FINEST * ACROSS)), Float32(0.5))) + 1 + dice * 0.2)).clamp(0, LEVELS - 1)


@always_inline
def between(field: ReadWords, base: Int, u: Float32, v: Float32, wall: Float32) -> Float32:
    """A field between four of its points; U and V count them. Where they differ by more than WALL, the nearest: a wall stands upright."""
    var a = floor(u)
    var b = floor(v)
    var i = Int(a)
    var j = Int(b)
    var s = u - a
    var t = v - b
    var i0 = i & (ACROSS - 1)
    var i1 = (i + 1) & (ACROSS - 1)
    var j0 = base + (j & (ACROSS - 1)) * ACROSS
    var j1 = base + ((j + 1) & (ACROSS - 1)) * ACROSS
    var p = number(field, j0 + i0)
    var q = number(field, j0 + i1)
    var r = number(field, j1 + i0)
    var l = number(field, j1 + i1)
    var low = min(min(p, q), min(r, l))
    if low < CHASM:
        return FLOOR
    if max(max(p, q), max(r, l)) - low > wall:
        s = 0 if s < 0.5 else Float32(1)
        t = 0 if t < 0.5 else Float32(1)
    return (p * (1 - s) + q * s) * (1 - t) + (r * (1 - s) + l * s) * t


@always_inline
def height(field: ReadWords, head: ReadWords, x: Float32, z: Float32, dice: Float32, coarser: Int = 0, least: Int = 0) -> Float32:
    var now = whole(head, NOW)
    var level = max(level_at(head, 0, x, z, dice) + coarser, least).clamp(0, LEVELS - 1)
    var step = step_of(level)
    var by = 1 / step
    var walls = number(head, WALLS)
    var wall = step * 0.5 + 0.0006 if walls == 1 or walls == 3 else Float32(1e9)
    var high = between(field, (now * LEVELS + level) * POINTS, x * by, z * by, wall)
    var becomes = number(head, BECOMES)
    if becomes < 1:
        var other = max(level_at(head, 1, x, z, dice) + coarser, least).clamp(0, LEVELS - 1)
        step = step_of(other)
        by = 1 / step
        wall = step * 0.5 + 0.0006 if walls >= 2 else Float32(1e9)
        var was = between(field, ((1 - now) * LEVELS + other) * POINTS, x * by, z * by, wall)
        high = was + (high - was) * becomes
    return high


@always_inline
def dark_under(shade: ReadWords, head: ReadWords, x: Float32, z: Float32, dice: Float32) -> Float32:
    """Under which height the sun does not reach."""
    var level = level_at(head, 0, x, z, dice)
    var by = 1 / step_of(level)
    return between(shade, level * POINTS, x * by, z * by, 1e9)


@always_inline
def lies(shade: ReadWords, head: ReadWords, x: Float32, z: Float32, dice: Float32) -> Vec:
    """How the land lies there, each 0 to 1: how much wood stands, how rough it is, how much of the sky it sees."""
    var level = level_at(head, 0, x, z, dice)
    var by = 1 / step_of(level)
    var u = x * by
    var v = z * by
    var a = floor(u)
    var b = floor(v)
    var s = u - a
    var t = v - b
    var i = Int(a)
    var j = Int(b)
    var base = LIES + level * POINTS
    var out = vec(0, 0, 0)
    comptime for k in range(4):
        var word = shade.unsafe_offset(base + ((j + (k >> 1)) & (ACROSS - 1)) * ACROSS + ((i + (k & 1)) & (ACROSS - 1)))[]
        var much = (s if (k & 1) == 1 else 1 - s) * (t if (k >> 1) == 1 else 1 - t) * Float32(1.0 / 1023.0)
        out += vec(Float32(Int(word & 1023)), Float32(Int((word >> 10) & 1023)), Float32(Int((word >> 20) & 1023))) * much
    return out


comptime BESIDE: Float32 = 24  # How far from a point an upright step is looked for, in metres.


@always_inline
def fitting(shade: ReadWords, head: ReadWords, x: Float32, z: Float32, dice: Float32, beside: Float32, here: Float32) -> Vec:
    """What people put where they built, BESIDE (of it, 0 to 1) away from the nearest upright step: cars along a street, an edge and boxes on a
    roof. How high in km, by chance which, and 1 a car, 2 a box, 3 an edge."""
    var m = beside * BESIDE
    var level = level_at(head, 0, x, z, dice)
    if level > 1 or m > 20:
        return vec(0, 0, 0)
    var by = 1 / step_of(level)
    var word = shade.unsafe_offset(LIES + level * POINTS + (Int(floor(z * by + 0.5)) & (ACROSS - 1)) * ACROSS + (Int(floor(x * by + 0.5)) & (ACROSS - 1)))[]
    if (word >> 30) & 1 == 1:
        if m < 4.8 or m > 6.9 or here > 0.012:
            return vec(0, 0, 0)
        var along = (z if word >> 31 == 1 else x) * 1000
        var place = floor(along * Float32(1.0 / 6.0))
        var which = chance(key(place, floor((x if word >> 31 == 1 else z) * 25)) + 77)
        var a = abs(along - place * 6 - 3)
        if which > 0.62 or a > 2.15:
            return vec(0, 0, 0)
        return vec(0.00082 + 0.00062 * ((1.45 - a) * 2.2).clamp(0, 1), which * Float32(1.0 / 0.62), 1)
    if m < 1.05:
        return vec(0.0010, 0.5, 3)
    var i = floor(x * 90)
    var j = floor(z * 90)
    var which = chance(key(i, j) + 9)
    if m < 3.5 or which > 0.5 or abs(x * 90 - i - 0.5) > 0.10 + which * 0.4 or abs(z * 90 - j - 0.5) > 0.32 - which * 0.4:
        return vec(0, 0, 0)
    return vec(0.0016 + 0.003 * which, which, 2)


@always_inline
def key(a: Float32, b: Float32) -> UInt32:
    return UInt32((Int(a) & 0xFFFF) + (Int(b) & 0xFFFF) * 65536)


@always_inline
def hills(x: Float32, y: Float32) -> Float32:
    """Smooth noise, 0 to 1."""
    var a = floor(x)
    var b = floor(y)
    var s = x - a
    var t = y - b
    s = s * s * (3 - 2 * s)
    t = t * t * (3 - 2 * t)
    return (chance(key(a, b)) * (1 - s) + chance(key(a + 1, b)) * s) * (1 - t) + (chance(key(a, b + 1)) * (1 - s) + chance(key(a + 1, b + 1)) * s) * t


@always_inline
def ridges(x: Float32, y: Float32) -> Float32:
    """0 to 1, with edges."""
    return 1 - abs(hills(x, y) * 2 - 1)


@always_inline
def relief(x: Float32, z: Float32, high: Float32, step: Float32, pixel: Float32) -> Float32:
    """What is finer than the points, -0.5 to 0.5 of a step: the land's own way carried on, as far down as a pixel shows it."""
    var by = 0.62 / step
    var part: Float32 = 0.5
    var out: Float32 = 0
    var u = (x + high * 0.55) * by
    var v = (z - high * 0.45) * by
    for _ in range(5):
        var near = (1.6 - pixel * by * 2.2).clamp(0, 1)
        if near > 0:
            out += (ridges(u, v) - 0.5) * part * near
        var w = u * 1.74 + v * 1.21 + 5.3
        v = v * 1.74 - u * 1.21 + 9.1
        u = w
        by *= 2.12
        part *= 0.60
    return out


@always_inline
def canopy(x: Float32, z: Float32, wood: Float32, fine: Bool = False) -> Float32:
    """How high a tree stands there over the ground: firs, one in a place where the wood is thick enough for it."""
    var u = x * TREES
    var v = z * TREES
    var a = floor(u - 0.5)
    var b = floor(v - 0.5)
    var best: Float32 = 0
    var ragged: Float32 = 1
    if fine:
        # Near by, branches: the outline is torn, and goes down in steps.
        ragged = 0.72 + 0.62 * hills(u * 7.3, v * 7.3)
    for k in range(4):
        var i = a + Float32(k & 1)
        var j = b + Float32(k >> 1)
        var n = mixed(key(i, j))
        if Float32(Int(n & 255)) * Float32(1.0 / 255.0) < wood * 1.02:
            var dx = u - i - 0.5 - (Float32(Int((n >> 8) & 255)) * Float32(1.0 / 255.0) - 0.5) * 0.6
            var dz = v - j - 0.5 - (Float32(Int((n >> 16) & 255)) * Float32(1.0 / 255.0) - 0.5) * 0.6
            var tall = (0.55 + 0.45 * Float32(Int(n >> 24)) * Float32(1.0 / 255.0)) * (0.55 + 0.45 * wood)
            var up = 1 - sqrt(dx * dx + dz * dz) / (0.13 + 0.25 * tall) * ragged
            if fine and up > 0:
                var tier = up * 7
                up = (floor(tier) + min((tier - floor(tier)) * 2.2, Float32(1))) * Float32(1.0 / 7.0)
            best = max(best, tall * up)
    return best * TREE


@always_inline
def smooth(low: Float32, high: Float32, x: Float32) -> Float32:
    var t = ((x - low) / (high - low)).clamp(0, 1)
    return t * t * (3 - 2 * t)


def darken[width: Int](x: Int, y: Int, shade: Words, field: ReadWords, head: ReadWords, level: Int32):
    """At a level's points the shadows' heights (over each, the highest line toward the sun that something stands in) and how the land lies."""
    var at = FROM + (whole(head, NOW) * LEVELS + Int(level)) * 2
    var from_x = Int(Int32(whole(head, at)))
    var from_z = Int(Int32(whole(head, at + 1)))
    var step = step_of(Int(level))
    var px = Float32(from_x + ((x - from_x) & (ACROSS - 1))) * step
    var pz = Float32(from_z + ((y - from_z) & (ACROSS - 1))) * step
    var sun = vector(head, SUN)
    var flat = 1 / sqrt(max(sun.x * sun.x + sun.z * sun.z, Float32(1e-6)))
    var rises = sun.y * flat
    var top = number(head, TOP)
    var best = Float32(-20)
    var far = step * 2
    for _ in range(96):
        # Far out it strides: there the coarser squares, or neighbours would not agree.
        var wide = Int(log2(max(far * Float32(0.06 / FINEST), Float32(1))))
        var high = height(field, head, px + sun.x * flat * far, pz + sun.z * flat * far, 0, 0, wide)
        best = max(best, high - far * rises)
        far += max(step * 0.9, far * 0.11)
        if top - far * rises < best:
            break
    var place = (Int(level) * ACROSS + y) * ACROSS + x
    shade.unsafe_offset(place)[] = bitcast[DType.uint32](best)
    # How it lies.
    var here = height(field, head, px, pz, 0, 0, Int(level))
    var open: Float32 = 0
    var mean: Float32 = 0
    var wide_mean: Float32 = 0
    for k in range(8):
        var ax = Float32(0) if k & 3 == 2 else (Float32(1) if k & 3 == 0 else Float32(0.7071)) * (Float32(-1) if k >= 3 and k <= 5 else Float32(1))
        var az = Float32(0) if k & 3 == 0 else (Float32(1) if k & 3 == 2 else Float32(0.7071)) * (Float32(-1) if k > 4 else Float32(1))
        var steep: Float32 = 0
        var away = step * 1.5
        for m in range(5):
            var there = height(field, head, px + ax * away, pz + az * away, 0, 0, Int(level) + m // 2)
            steep = max(steep, (there - here) / away)
            if m == 0:
                mean += there * 0.125
            if m == 2:
                wide_mean += there * 0.125
            away *= 2.3
        open += (1 - steep / sqrt(1 + steep * steep)) * 0.125
    var sx = height(field, head, px + step, pz, 0, 0, Int(level)) - height(field, head, px - step, pz, 0, 0, Int(level))
    var sz = height(field, head, px, pz + step, 0, 0, Int(level)) - height(field, head, px, pz - step, 0, 0, Int(level))
    var slope = sqrt(sx * sx + sz * sz) / (2 * step)
    var rough = (abs(mean - here) / step * 2.2 + slope * 0.35).clamp(0, 1)
    # Trees: not on the shore, not on walls, not near the snow; more of them where the water runs together; in woods, with clearings.
    var green = number(head, GREEN)
    var snow = number(head, SNOW)
    var line = min(snow * 0.66, Float32(1.5)) + (hills(px * 2.1, pz * 2.1) - 0.5) * 0.22
    var often = hills(px * 2.7 + 3, pz * 2.7) * 0.5 + hills(px * 9, pz * 9 + 5) * 0.32 + hills(px * 31, pz * 31) * 0.18
    var wood = smooth(1.9, 1.0, slope) * smooth(line, line - 0.16, here) * smooth(0.0035, 0.009, here)
    wood *= ((often - 0.70 + green * 0.62 + (wide_mean - here) / step * 0.25) * 9).clamp(0, 1)
    wood *= smooth(0.0, 0.25, green)
    var marks: UInt32 = 0
    if stands_upright(head):
        # What people built is flat; where the ground is not, and no roof's edge is near, there is a park.
        wood = smooth(0.001, 0.006, slope) * smooth(0.3, 0.15, slope) * smooth(0.0, 0.5, green) * smooth(0.003, 0.006, here) * 0.7
        for k in range(8):
            var ax = Float32(0) if k & 3 == 2 else (Float32(1) if k >= 3 and k <= 5 else Float32(-1))
            var az = Float32(0) if k & 3 == 0 else (Float32(1) if k > 4 else Float32(-1))
            wood *= 1 if here - height(field, head, px + ax * 0.024, pz + az * 0.024, 0, 0, Int(level)) < 0.006 else Float32(0)
        # How far the next upright step is, whether it goes up (or into a chasm, where nothing is put either), and along which way it lies.
        var near = BESIDE * 0.001
        for k in range(4):
            var away = step
            for _ in range(16):
                if away - step * 0.5 >= near:
                    break
                var by = away if k < 2 else -away
                var there = height(field, head, px + (by if k & 1 == 0 else Float32(0)), pz + (by if k & 1 == 1 else Float32(0)), 0, 0, Int(level)) - here
                if there > 0.0025 or there < -0.008:
                    near = away - step * 0.5
                    marks = (UInt32(1) if there > 0 or there + here < FLOOR * 0.98 else UInt32(0)) | (UInt32(2) if k & 1 == 0 else UInt32(0))
                    break
                away += step
        rough = near * (1000 / BESIDE)
    shade.unsafe_offset(LIES + place)[] = UInt32(Int(wood * 1023)) | (UInt32(Int(rough * 1023)) << 10) | (UInt32(Int(open.clamp(0, 1) * 1023)) << 20) | (marks << 30)


@always_inline
def highest(field: ReadWords, head: ReadWords, level: Int, bx: Float32, bz: Float32, before: Int) -> Float32:
    var land = whole(head, NOW) if before == 0 else 1 - whole(head, NOW)
    return number(field, HIGHS + ((land * LEVELS + level) * SIDE + (Int(bz) & (SIDE - 1))) * SIDE + (Int(bx) & (SIDE - 1)))


@always_inline
def surface(field: ReadWords, shade: ReadWords, head: ReadWords, x: Float32, z: Float32, y: Float32, dice: Float32, pixel: Float32) -> Float32:
    """The land with what stands on it, as far as it matters for a ray at the height Y."""
    var high = height(field, head, x, z, dice)
    if y - high > TREE + 0.02 or high < 0:
        return high
    var level = level_at(head, 0, x, z, dice)
    var walls = stands_upright(head)
    var lie = lies(shade, head, x, z, dice)
    if level > 0 and not walls:
        var step = step_of(level)
        high += relief(x, z, high, step, pixel) * step * lie.y * 0.85
    if level <= WOODS and lie.x > 0.02:
        high += canopy(x, z, lie.x, pixel < 0.0022)
    elif walls and y - high < 0.0035 and high > 0.002:
        high += fitting(shade, head, x, z, dice, lie.y, high).x
    return high


@always_inline
def meets(field: ReadWords, shade: ReadWords, head: ReadWords, o: Vec, d: Vec, begins: Float32, ends: Float32, steps: Int, wide: Float32, margin: Float32, dice: Float32) -> Float32:
    """How far along the ray the land is, or -1. A gap less than WIDE a unit of the way is none. With a MARGIN: how far it surely goes, that far
    over the bare land."""
    var t = begins
    var last = begins
    var gap_last: Float32 = 1
    var top = number(head, TOP) + TREE
    var walls = number(head, WALLS) > 0
    var becomes = number(head, BECOMES) < 1
    var ix = 1 / (d.x if abs(d.x) > 1e-6 else Float32(1e-6))
    var iz = 1 / (d.z if abs(d.z) > 1e-6 else Float32(1e-6))
    for _ in range(steps):
        var p = o + d * t
        if t > ends or (d.y > 0 and p.y > top):
            return -1
        # Past a block of points that is all lower.
        var level = level_at(head, 0, p.x, p.z, dice)
        var step = step_of(level)
        var block = step * 8
        var bx = floor(p.x / block)
        var bz = floor(p.z / block)
        var leaves = min(((bx + (Float32(1) if d.x > 0 else Float32(0))) * block - p.x) * ix, ((bz + (Float32(1) if d.z > 0 else Float32(0))) * block - p.z) * iz)
        leaves = max(leaves, Float32(0)) + step * 0.02
        var high = highest(field, head, level, bx, bz, 0)
        if becomes:
            var other = level_at(head, 1, p.x, p.z, dice)
            var by = 1 / (step_of(other) * 8)
            # The other land's block may lie otherwise: the highest of those the way touches.
            high = max(high, max(highest(field, head, other, floor(p.x * by), floor(p.z * by), 1), highest(field, head, other, floor((p.x + d.x * leaves) * by), floor((p.z + d.z * leaves) * by), 1)))
        if min(p.y, p.y + d.y * leaves) > high + TREE + step * 0.3:
            t += leaves
            last = t
            gap_last = 1
            continue
        var gap: Float32
        if margin > 0:
            gap = p.y - height(field, head, p.x, p.z, dice) - margin - (0 if walls else step * 0.3)
        else:
            gap = p.y - surface(field, shade, head, p.x, p.z, p.y, dice, t * wide * 3)
        if gap < t * wide:
            if margin > 0 or gap >= 0 or gap_last <= 0:
                return t
            # Between the last place over it and this one under it.
            var low = last
            var over = t
            for _ in range(6):
                var middle = (low + over) * 0.5
                var q = o + d * middle
                if q.y > surface(field, shade, head, q.x, q.z, q.y, dice, middle * wide * 3):
                    low = middle
                else:
                    over = middle
            return over
        last = t
        gap_last = gap
        if walls:
            t += min(max(min(gap * 0.6, step * 0.45), t * 0.0012 + 0.0005), leaves)
        else:
            t += min(max(gap * 0.5, t * 0.0011 + 0.0007), leaves)
    # Out of steps: the rough ray has come so far; a fine one grazes something, near enough or not.
    return t if gap_last < t * 0.004 or margin > 0 else -1


@always_inline
def sunlight(head: ReadWords) -> Vec:
    """What is left of the sun's light on its long way through the air: red where it is low."""
    var thick = 1 / (number(head, SUN + 1) + 0.045)
    return vec(exp(-0.026 * thick), exp(-0.094 * thick), exp(-0.215 * thick)) * 5.6


@always_inline
def day(head: ReadWords) -> Float32:
    return (number(head, SUN + 1) * 2.2 + 0.18).clamp(0, 1)


@always_inline
def from_sky(head: ReadWords) -> Vec:
    """The light of all the sky on what lies open."""
    return vec(0.115, 0.165, 0.27) * (0.35 + 1.5 * day(head)) + sunlight(head) * 0.030


@always_inline
def clear_sky(head: ReadWords, d: Vec) -> Vec:
    var sun = vector(head, SUN)
    var light = sunlight(head)
    var up = max(d.y, Float32(0))
    var toward = max(dot(d, sun), Float32(0))
    var t2 = toward * toward
    var t8 = t2 * t2 * t2 * t2
    var low = exp(-up * 5.5)
    var much = day(head)
    var out = vec(0.060, 0.135, 0.31) * ((0.25 + 1.1 * much) * (0.45 + 0.55 * exp(-up * 2.2)))
    out = out * (1 - low * 0.55) + (light * (0.055 + 0.03 * t2 + 0.10 * t8) + vec(0.10, 0.13, 0.17) * much) * low
    var t64 = t8 * t8
    t64 = t64 * t64
    t64 = t64 * t64
    out += light * (t64 * 0.16)
    t64 = t64 * t64
    t64 = t64 * t64
    t64 = t64 * t64
    t64 = t64 * t64
    return out + light * (t64 * 8).clamp(0, 5)


@always_inline
def puffs(x: Float32, y: Float32, z: Float32) -> Float32:
    """Smooth noise in the air, 0 to 1."""
    var b = floor(y)
    var t = y - b
    t = t * t * (3 - 2 * t)
    return hills(x + b * 37.3, z + b * 17.7) * (1 - t) + hills(x + (b + 1) * 37.3, z + (b + 1) * 17.7) * t


comptime LOW_CLOUD: Float32 = 2.1
comptime HIGH_CLOUD: Float32 = 3.9


@always_inline
def cloud(head: ReadWords, p: Vec, fine: Bool) -> Float32:
    """How thick a cloud is at P, 0 where there is none: flat below, heaped above."""
    var up = ((p.y - LOW_CLOUD) * Float32(1 / (HIGH_CLOUD - LOW_CLOUD))).clamp(0, 1)
    var x = p.x + number(head, TIME) * 0.006
    var where_ = hills(x * 0.11 + 31, p.z * 0.11 + 7) * 0.62 + hills(x * 0.29, p.z * 0.29) * 0.38
    var much = (where_ - 1 + number(head, CLOUDS)) * 2.6 - up * 0.75 + 0.30
    much = much * smooth(0, 0.10, up)
    if much <= 0:
        return 0
    var shape = puffs(x * 0.9, p.y * 1.3, p.z * 0.9) * 0.55 + puffs(x * 2.1 + 5, p.y * 2.7, p.z * 2.1) * 0.28
    if fine:
        shape += puffs(x * 5.1, p.y * 6, p.z * 5.1) * 0.13 + puffs(x * 12, p.y * 13, p.z * 12) * 0.07
    else:
        shape += 0.10
    return ((much * 0.9 + shape - 0.98) * 3.4).clamp(0, 1)


def dome[width: Int](x: Int, y: Int, into: Words, head: ReadWords, phase: Int32):
    """The sky with its clouds, one of 128 texels a time. Its square is half an octahedron's."""
    var side = whole(head, DOME)
    var n = Int(phase) * 37 & 127
    var px = x * 16 + ((n & 15) * 7 + (n >> 4) * 3 & 15)
    var py = y * 8 + (n >> 4)
    if px >= side or py >= side:
        return
    var u = (Float32(px) + 0.5) * 2 / Float32(side) - 1
    var v = (Float32(py) + 0.5) * 2 / Float32(side) - 1
    var a = (u + v) * 0.5
    var b = (u - v) * 0.5
    var d = unit(vec(a, max(1 - abs(a) - abs(b), Float32(0.0005)), b))
    var out = clear_sky(head, d)
    var sun = vector(head, SUN)
    var light = sunlight(head)
    var toward = dot(d, sun)
    var clouds = number(head, CLOUDS)
    # Far above, thin ice drawn out by the wind.
    if clouds > 0.01 and d.y > 0.01:
        var by = 7 / (d.y + 0.03)
        var cx = d.x * by
        var cz = d.z * by
        var bent = hills(cx * 0.13 + 9, cz * 0.13 + 40)
        var much: Float32 = 0
        var part: Float32 = 0.5
        var p = cx * 0.07 + bent * 1.4 + 100
        var q = cz * 0.25 + bent * 0.8 + 100
        for _ in range(5):
            much += hills(p, q) * part
            part *= 0.5
            p = p * 2.13 + 3.1
            q = q * 2.07 + 7.7
        much = smooth(0.50, 0.85, much) * (0.30 + 0.5 * clouds) * smooth(0.01, 0.10, d.y) * (1 - 0.8 * smooth(0.42, 0.75, d.y))
        var lit = light * (0.16 + 0.22 * max(toward, Float32(0)) * max(toward, Float32(0))) + from_sky(head) * 0.35
        out = out * (1 - much) + lit * much
    if clouds > 0.01 and d.y > 0.02:
        var g: Float32 = 0.55
        var under = 1 + g * g - 2 * g * toward
        var phase_ = 0.22 * (1 - g * g) / (under * sqrt(under)) + 0.13
        var from_ = LOW_CLOUD / d.y
        var to = min(HIGH_CLOUD / d.y, from_ + 9)
        var through: Float32 = 1
        var sum = vec(0, 0, 0)
        var dice = chance(UInt32(py * side + px))
        var stride = (to - from_) * Float32(1.0 / 40.0)
        for k in range(40):
            var t = from_ + (Float32(k) + dice) * stride
            var p = d * t
            var thick = cloud(head, p, True)
            if thick <= 0:
                continue
            # Toward the sun: how much of the cloud its light has come through.
            var deep: Float32 = 0
            var far: Float32 = 0.10
            for _ in range(4):
                deep += cloud(head, p + sun * far, False) * far
                far *= 1.9
            var up = ((p.y - LOW_CLOUD) * Float32(1 / (HIGH_CLOUD - LOW_CLOUD))).clamp(0, 1)
            var bright = exp(-deep * 5.5) + 0.32 * exp(-deep * 1.3)
            var glow = light * (bright * phase_ * 0.95) + from_sky(head) * (0.30 + 0.45 * up)
            var take = 1 - exp(-thick * stride * 7)
            # Far ones are behind the air.
            var clear = exp(-t * 0.028)
            sum += (glow * clear + out * (1 - clear)) * (through * take)
            through *= 1 - take
            if through < 0.03:
                break
        out = out * through + sum
    # A shared power of two, nine bits each.
    var most = max(max(out.x, out.y), max(out.z, Float32(1e-4)))
    var power = floor(log2(most)) + 1
    var by = 511 * exp(-power * 0.6931472)
    var word = UInt32(Int(power) + 16) << 27
    comptime for k in range(3):
        word |= UInt32(Int((out[k] * by + 0.5).clamp(0, 511))) << UInt32(9 * k)
    into.unsafe_offset(py * side + px)[] = word


@always_inline
def sky(dome: ReadWords, head: ReadWords, d: Vec) -> Vec:
    var side = whole(head, DOME)
    var s = 1 / (abs(d.x) + max(d.y, Float32(0)) + abs(d.z))
    var fx = ((d.x * s + d.z * s + 1) * 0.5 * Float32(side) - 0.5).clamp(0, Float32(side) - 1.001)
    var fy = ((d.x * s - d.z * s + 1) * 0.5 * Float32(side) - 0.5).clamp(0, Float32(side) - 1.001)
    var tx = fx - floor(fx)
    var ty = fy - floor(fy)
    var out = vec(0, 0, 0)
    comptime for k in range(4):
        var word = dome.unsafe_offset((Int(fy) + (k >> 1)) * side + Int(fx) + (k & 1))[]
        var by = exp((Float32(Int(word >> 27)) - 16) * 0.6931472) * Float32(1.0 / 511.0)
        var much = (tx if (k & 1) == 1 else 1 - tx) * (ty if (k >> 1) == 1 else 1 - ty)
        out += vec(Float32(Int(word & 511)), Float32(Int((word >> 9) & 511)), Float32(Int((word >> 18) & 511))) * (by * much)
    return out


@always_inline
def under_clouds(head: ReadWords, p: Vec) -> Float32:
    """How much of the sun comes past the clouds to P."""
    var clouds = number(head, CLOUDS)
    if clouds < 0.01:
        return 1
    var x = p.x * 0.16 + number(head, TIME) * 0.003 + 3.7
    var z = p.z * 0.16 + p.y * 0.1
    var much = hills(x, z) * 0.65 + hills(x * 2.7, z * 2.7) * 0.35
    return 1 - 0.85 * smooth(1.02 - clouds, 1.22 - clouds, much)


@always_inline
def aired(shade: ReadWords, head: ReadWords, o: Vec, d: Vec, t: Float32, seen: Vec, dice: Float32) -> Vec:
    """What is SEEN from T away through the air and the mist, lit where the sun reaches."""
    var sun = vector(head, SUN)
    var light = sunlight(head)
    var toward = dot(d, sun)
    # Droplets throw the light forward.
    var g: Float32 = 0.70
    var under = 1 + g * g - 2 * g * toward
    var phase = 0.075 * (1 - g * g) / (under * sqrt(under)) + 0.045
    var above = from_sky(head)
    var mist = number(head, MIST)
    var through = vec(1, 1, 1)
    var sum = vec(0, 0, 0)
    var last: Float32 = 0
    var far = min(t, Float32(45))
    for k in range(10):
        var u = (Float32(k) + dice) * 0.1
        var here = far * u * u * u
        var next = (Float32(k) + 1) * 0.1
        var end = far * next * next * next
        var p = o + d * here
        var high = max(p.y, Float32(0))
        var long = end - last
        last = end
        var air = exp(-high * 0.55) * long
        var wet = mist * 0.30 * exp(-high * 13) * long if p.y > -0.01 else Float32(0)
        var gone = vec(exp(-0.014 * air - wet), exp(-0.026 * air - wet), exp(-0.052 * air - wet))
        var lit = ((p.y - dark_under(shade, head, p.x, p.z, dice)) * 40 + 0.5).clamp(0, 1)
        var there = light * (phase * lit) + above * 0.55
        sum += scaled(scaled(through, vec(1, 1, 1) - gone), there)
        through = scaled(through, gone)
    return scaled(seen, through) + sum


@always_inline
def facade(shade: ReadWords, dome: ReadWords, head: ReadWords, p: Vec, d: Vec, n: Vec, roof: Float32, foot: Float32, pixel: Float32, dice: Float32) -> Vec:
    """An upright wall is a house's: shops on the street, storeys and windows over them, some lit as the sun goes; what house it is its height says."""
    var house = mixed(UInt32(Int(roof * 200000) & 0xFFFFFF))
    var one = Float32(Int(house & 255)) * Float32(1.0 / 255.0)
    var two = Float32(Int((house >> 8) & 255)) * Float32(1.0 / 255.0)
    var along = (p.z if abs(n.x) > 0.5 else p.x) * 1000
    var up = (p.y - foot) * 1000
    var shop = up < 4.4 and roof - foot > 0.009
    var bay = 2.2 + 2.2 * two
    var storey: Float32 = 3.4
    if shop:
        bay = 5.2 + 2 * one
        storey = 4.4
    var a = along / bay
    var b = up / storey if shop else (up - 4.4) / storey + 1
    var i = floor(a)
    var j = floor(b)
    var u = a - i
    var v = b - j
    var tall = roof > 0.07
    var edge_u: Float32 = 0.10 if tall and one > 0.4 else 0.24
    var edge_v: Float32 = 0.14 if tall and one > 0.4 else 0.26
    if shop:
        edge_u = 0.07
        edge_v = 0.17
    # Windows as sharp as a pixel lets them be, and their mean where they are smaller.
    var soft_u = max(pixel * 1000 / bay, Float32(0.03))
    var soft_v = max(pixel * 1000 / storey, Float32(0.03))
    var glass = ((min(u, 1 - u) - edge_u) / soft_u + 0.5).clamp(0, 1) * ((min(v, 1 - v) - edge_v) / soft_v + 0.5).clamp(0, 1)
    # Set back into the wall: from the side one sees the opening's edge; frames across the glass.
    var opening = glass
    var close = (1 - pixel * 2500).clamp(0, 1)
    var back = 0.24 / max(-dot(d, n), Float32(0.12))
    var bu = u + (d.z if abs(n.x) > 0.5 else d.x) * back / bay
    var bv = v + d.y * back / storey
    glass *= ((min(bu, 1 - bu) - edge_u) / soft_u + 0.5).clamp(0, 1) * ((min(bv, 1 - bv) - edge_v) / soft_v + 0.5).clamp(0, 1) * close + 1 - close
    var frame = max(((0.045 - abs(bu - 0.5) * bay) / 0.03 + 0.5).clamp(0, 1), ((0.045 - abs(bv - 0.62) * storey) / 0.03 + 0.5).clamp(0, 1)) * close
    var mean = (1 - 2 * edge_u) * (1 - 2 * edge_v)
    var blurred = smooth(0.35, 0.9, max(soft_u, soft_v))
    glass = glass * (1 - blurred) + mean * blurred
    if p.y > roof - 0.0012:
        glass = 0
        opening = 0
    var stone = vec(0.42, 0.35, 0.27) * (1 - one) + vec(0.24, 0.23, 0.23) * one
    if two > 0.7 and not tall:
        stone = vec(0.235, 0.120, 0.085)
    stone = stone * (0.82 + 0.25 * hills(along * 0.25, up * 0.05 + two * 50))
    # A course at each floor, courses of stone, a sign over a shop.
    stone = stone * (1 + close * (0.22 * smooth(0.075, 0.055, v) - 0.30 * smooth(0.10, 0.085, v) + 0.10 * (hills(along * 1.6 + floor(up * 2.5) * 7.3, floor(up * 2.5)) - 0.5) - 0.55 * max(opening - glass, Float32(0))))
    if shop and v > 0.845:
        var paint = mixed(house + UInt32(Int(i) & 0xFFF))
        stone = vec(Float32(Int(paint & 255)), Float32(Int((paint >> 8) & 255)), Float32(Int((paint >> 16) & 255))) * Float32(0.30 / 255.0) + vec(0.03, 0.03, 0.03)
    var sun = vector(head, SUN)
    var out_of = p + n * 0.0012
    var lit = ((p.y + 0.001 - dark_under(shade, head, out_of.x, out_of.z, dice)) * 260 + 0.5).clamp(0, 1) * under_clouds(head, p)
    var open = lies(shade, head, out_of.x + n.x * 0.002, out_of.z + n.z * 0.002, dice).z
    open = 0.25 + 0.75 * max(open, (p.y / max(roof, Float32(0.01))).clamp(0, 1) * 0.7)
    var light = sunlight(head)
    var fall = light * (max(dot(n, sun), Float32(0)) * lit) + from_sky(head) * (open * 0.62)
    # The lamps in the streets.
    var night = (1.35 - number(head, SUN + 1) * 8).clamp(0, 1)
    fall += vec(1.0, 0.52, 0.20) * (night * 0.55 * exp(-max(up, Float32(0)) * 0.11))
    var wall = scaled(stone, fall)
    var r = d - n * (2 * dot(d, n))
    r.y = max(r.y, Float32(0.02))
    var facing = 1 - abs(dot(d, n))
    var mirrored = sky(dome, head, unit(r)) * ((0.10 + 0.75 * facing * facing * facing) * (0.35 + 0.65 * open)) + vec(0.006, 0.008, 0.011)
    var room = mixed(UInt32(Int(i) & 0xFFF) + UInt32(Int(j) & 0xFFF) * 4096 + house)
    var warm = Float32(Int(room & 255)) * Float32(1.0 / 255.0)
    var on = Float32(Int((room >> 8) & 255)) * Float32(1.0 / 255.0)
    var share = night * (0.08 + 0.20 * two)
    var shines = (1 if on < share else Float32(0)) * (1 - blurred) + share * blurred
    if shop:
        shines = night * (0.8 if on < 0.75 else Float32(0.1))
    mirrored += (vec(1.0, 0.56, 0.22) * (1 - warm * 0.5) + vec(0.75, 0.80, 0.85) * (warm * 0.35)) * (shines * (0.35 + 0.75 * warm) * (1.15 - 0.6 * v + 0.35 * hills(bu * 5 + one * 90, bv * 3)))
    mirrored = mirrored * (1 - frame) + wall * (frame * 0.6)
    return wall * (1 - glass) + mirrored * glass


@always_inline
def _stone(kind: Float32, bed: Float32) -> Vec:
    """Pale limestone and dark slate lie over each other; either has two tints."""
    var pale = vec(0.158, 0.146, 0.134) * (1 - kind) + vec(0.122, 0.122, 0.122) * kind
    var dark = vec(0.068, 0.072, 0.080) * (1 - kind) + vec(0.066, 0.063, 0.060) * kind
    return pale * (1 - bed) + dark * bed


@always_inline
def ground(field: ReadWords, shade: ReadWords, dome: ReadWords, head: ReadWords, p: Vec, d: Vec, t: Float32, pixel: Float32, dice: Float32) -> Vec:
    """The land's own light at P."""
    var level = level_at(head, 0, p.x, p.z, dice)
    var step = step_of(level)
    var here = height(field, head, p.x, p.z, dice)
    if here < FLOOR * 0.98:
        return vec(0.55, 0.045, 0.012) * (0.35 + 1.2 * hills(p.x * 3, p.z * 3))
    var walls = stands_upright(head) and number(head, BECOMES) > 0.5  # Before that it is still more the other.
    var sun = vector(head, SUN)
    var light = sunlight(head)
    if walls and here > p.y + 0.0012:
        # Which side of its cell the ray came through.
        var u = p.x / step + 0.5
        var v = p.z / step + 0.5
        u -= floor(u)
        v -= floor(v)
        var by_x = (u if d.x > 0 else 1 - u) / max(abs(d.x), Float32(1e-5))
        var by_z = (v if d.z > 0 else 1 - v) / max(abs(d.z), Float32(1e-5))
        var n = vec(-1 if d.x > 0 else Float32(1), 0, 0) if by_x < by_z else vec(0, 0, -1 if d.z > 0 else Float32(1))
        var foot = height(field, head, p.x + n.x * step, p.z + n.z * step, dice)
        if foot > FLOOR * 0.98 and height(field, head, p.x - d.x * step, p.z - d.z * step, dice) > FLOOR * 0.98:
            return facade(shade, dome, head, p, d, n, here, foot, pixel, dice)
        # Over a chasm nobody builds: bedded stone, the glow from below on it. It ends where a cell does.
        u = u + 0.5 - floor(u + 0.5)
        v = v + 0.5 - floor(v + 0.5)
        by_x = min(u, 1 - u) / max(abs(d.x), Float32(1e-5))
        by_z = min(v, 1 - v) / max(abs(d.z), Float32(1e-5))
        n = vec(-1 if d.x > 0 else Float32(1), 0, 0) if by_x < by_z else vec(0, 0, -1 if d.z > 0 else Float32(1))
        var bed = p.y + hills(p.x * 3, p.z * 3) * 0.10
        var along = (p.z if abs(n.x) > 0.5 else p.x) * 60
        var layer = hills(bed * 38, 3.5) * 0.5 + hills(bed * 150, along * 0.2) * 0.3 + hills(along, p.y * 25) * 0.4
        var lit = ((p.y + 0.0015 - dark_under(shade, head, p.x + n.x * step, p.z + n.z * step, dice)) * 260 + 0.5).clamp(0, 1) * under_clouds(head, p)
        var fall = light * (max(dot(n, sun), Float32(0)) * lit) + from_sky(head) * (0.12 + 0.5 * exp((p.y - here) * 3))
        return scaled(_stone(0.5, smooth(0.35, 0.62, hills(bed * 7, 1.5))) * (0.35 + 1.1 * layer), fall) + vec(0.55, 0.045, 0.012) * (0.5 * (1 - exp(min(p.y - 0.1, Float32(0)) * 1.2)))
    var lie = lies(shade, head, p.x, p.z, dice)
    var e = max(step * 0.8, pixel * 0.7)
    var sx = (height(field, head, p.x - e, p.z, dice) - height(field, head, p.x + e, p.z, dice)) / (2 * e)
    var sz = (height(field, head, p.x, p.z - e, dice) - height(field, head, p.x, p.z + e, dice)) / (2 * e)
    if walls:
        sx = sx.clamp(-0.05, 0.05)
        sz = sz.clamp(-0.05, 0.05)
    var land = unit(vec(sx, 1, sz))
    # What is finer than the points.
    var fine = max(pixel * 0.8, Float32(0.00012))
    var strong = step * (0.08 + 0.95 * (0.02 if walls else lie.y)) / fine
    var bump: Float32 = 0
    var bx: Float32 = 0
    var bz: Float32 = 0
    for k in range(3):
        var ax = fine if k == 1 else Float32(0)
        var az = fine if k == 2 else Float32(0)
        var there = relief(p.x + ax, p.z + az, here - sx * ax - sz * az, step, pixel)
        if k == 0:
            bump = there
        elif k == 1:
            bx = (bump - there) * strong
        else:
            bz = (bump - there) * strong
    var n = unit(vec(sx + bx.clamp(-1.3, 1.3), 1, sz + bz.clamp(-1.3, 1.3)))
    var under = here + (bump * step * lie.y * 0.85 if level > 0 and not walls else Float32(0))
    var patch = hills(p.x * 11, p.z * 11) * 0.5 + hills(p.x * 47, p.z * 47) * 0.3 + hills(p.x * 210, p.z * 210) * 0.2
    var dark = dark_under(shade, head, p.x, p.z, dice)
    var past = under_clouds(head, p)
    var lit = ((p.y + 0.0015 + step * 0.4 - dark) * (0.5 / (0.0015 + step * 0.35)) + 0.35).clamp(0, 1) * past
    var green = number(head, GREEN)
    var snow = number(head, SNOW)
    var above = from_sky(head)
    if walls and p.y > here + 0.0002 and lie.x < 0.02:
        var what = fitting(shade, head, p.x, p.z, dice, lie.y, here)
        if what.z > 0:
            var upper = p.y > here + what.x - 0.00012
            var side = vec(0, 1, 0) if upper else (vec(-1 if d.x > 0 else Float32(1), 0, 0) if abs(d.x) > abs(d.z) else vec(0, 0, -1 if d.z > 0 else Float32(1)))
            var over = (p.y - here) * 1000
            var own = vec(0.34, 0.33, 0.31) * (0.7 + 0.6 * what.y)
            if what.z < 1.5:
                own = vec(0.42, 0.42, 0.43) if what.y < 0.3 else (vec(0.035, 0.037, 0.042) if what.y < 0.62 else (vec(0.30, 0.030, 0.022) if what.y < 0.78 else vec(0.045, 0.085, 0.20)))
                if over < 0.32 or (over > 0.86 and over < 1.34):
                    own = vec(0.012, 0.013, 0.016)
            var falls = light * (max(dot(side, sun), Float32(0)) * lit) + above * (0.45 + 0.45 * side.y * lie.z) + light * (0.05 * past)
            var shine = 1 - abs(dot(d, side))
            return scaled(own, falls) + above * (0.5 * shine * shine * shine if what.z < 1.5 else Float32(0))
    # A fir: dark within, its tip in the light.
    var tree: Float32 = 0
    if lie.x > 0.02 and level <= WOODS:
        var near = pixel < 0.0007
        tree = canopy(p.x, p.z, lie.x, near)
        var over = (p.y - under) / TREE
        if tree > 0.0010 and over > 0.03:
            var w = max(pixel, Float32(0.0004))
            var tx = (tree - canopy(p.x + w, p.z, lie.x, near)) / w
            var tz = (tree - canopy(p.x, p.z + w, lie.x, near)) / w
            var leaf = unit(vec(tx.clamp(-3, 3) * 0.45, 1, tz.clamp(-3, 3) * 0.45))
            var kind = chance(key(floor(p.x * TREES), floor(p.z * TREES)) + 5)
            var own = vec(0.012, 0.022, 0.011) * (0.7 + 0.8 * kind) + vec(0.012, 0.008, 0.002) * kind
            own = own * (0.55 + 0.9 * hills((p.x + p.y * 0.7) * 1500, (p.z - p.y * 0.6) * 1500))
            var white = smooth(snow - 0.30, snow, p.y) * 0.8 * leaf.y
            own = own * (1 - white) + vec(0.62, 0.66, 0.74) * white
            var deep = 0.22 + 0.78 * over.clamp(0, 1)
            # The next trees' shade.
            var far = 0.006 + 0.012 * dice
            var beside = canopy(p.x + sun.x * far, p.z + sun.z * far, lie.x) - (p.y - under) - sun.y * far
            var free = 1 - 0.85 * (beside * 300).clamp(0, 1)
            var facing = (dot(leaf, sun) * 0.75 + 0.25).clamp(0, 1)
            return scaled(own, light * (facing * lit * free) + above * (deep * lie.z * (0.4 + 0.6 * leaf.y)))
    # Rock, bedded; rubble under the walls; grass where it is flat; snow above; sand by the water and where nothing grows.
    var about = height(field, head, p.x, p.z, dice, 2)
    var hollow = ((about - here) / step_of(min(level + 2, LEVELS - 1))).clamp(-1, 1)
    var ragged = (patch - 0.5) * 0.5 + bump * 0.5
    var flat = land.y + ragged * 0.22
    var white = smooth(-0.07, 0.07, p.y - snow + ragged * 0.26 + hollow * 0.32) * smooth(0.54, 0.68, flat + hollow * 0.22 + 0.24 * ((p.y - snow) * 2).clamp(0, 1))
    var line = min(snow * 0.86, Float32(2.2))
    var grows = smooth(0.0035, 0.008, p.y + ragged * 0.004) * smooth(line, line - 0.22, p.y + ragged * 0.25) * min(green * 1.6, Float32(1)) * smooth(0.60, 0.78, flat + hollow * 0.12)
    var sandy = max(smooth(0.35, 0.05, green), smooth(0.009, 0.004, p.y + ragged * 0.004)) * smooth(0.66, 0.80, flat)
    var rubble = smooth(0.66, 0.76, flat + hollow * 0.10)
    var bed = p.y * 1.0 + (p.x * 0.23 + p.z * 0.11) + hills(p.x * 3, p.z * 3) * 0.10 + ragged * 0.012
    var layer = hills(bed * 38, 3.5) * 0.6 + hills(bed * 150, 8.5) * 0.4 * (1.4 - pixel * 260).clamp(0, 1)
    var kind = smooth(0.35, 0.65, hills(p.x * 1.7 + 7, p.z * 1.7 + p.y * 2) * 0.7 + patch * 0.3)
    var own = _stone(kind, smooth(0.35, 0.62, hills(bed * 7, 1.5 + p.x * 0.3))) * (0.40 + 0.75 * layer + 1.15 * (bump + 0.30)).clamp(0.12, 1.8) * (0.60 + 0.8 * patch)
    own = own * (1 - rubble * 0.7) + vec(0.135, 0.126, 0.116) * ((0.70 + 0.6 * patch + bump * 0.5) * rubble * 0.7)
    var grass = vec(0.062, 0.078, 0.026) * (0.55 + 0.8 * patch) + vec(0.055, 0.040, 0.014) * smooth(0.45, 0.75, hills(p.x * 23, p.z * 23 + 9))
    grass = grass * (0.8 + bump * 0.7)
    var soft = vec(0.44, 0.32, 0.205) * (0.86 + 0.22 * patch + bump * 0.15)
    # On steep ground it holds in tufts.
    var tufts = smooth(0.42, 0.62, flat) * smooth(line, line - 0.25, p.y) * min(green * 1.3, Float32(1)) * smooth(0.40, 0.62, hills(p.x * 75, p.z * 75) * 0.55 + hills(p.x * 310, p.z * 310) * 0.45) * 0.75
    own = own * (1 - tufts) + grass * (0.8 * tufts)
    own = own * (1 - sandy) + soft * sandy
    own = own * (1 - grows) + grass * grows
    # Woods too far for their trees.
    if level > WOODS:
        var woods = lie.x * (0.75 + 0.25 * patch)
        own = own * (1 - woods) + vec(0.020, 0.032, 0.014) * woods
    if walls and p.y > 0.002:
        var paved = 1 - smooth(0.02, 0.2, lie.x)
        var roof = chance(UInt32(Int(here * 200000) & 0xFFFFFF)) if here > 0.012 else Float32(0)
        var laid = vec(0.070, 0.069, 0.070) * (1 - roof) + vec(0.27, 0.25, 0.225) * roof
        var m = lie.y * BESIDE
        if here <= 0.012 and level < 3:
            # A pavement of slabs along the houses, its kerb, and dashes down the middle of the street.
            var fades = (1 - pixel * 1500).clamp(0, 1)
            var su = p.x * 900 - floor(p.x * 900)
            var sv = p.z * 900 - floor(p.z * 900)
            var slab = vec(0.150, 0.143, 0.133) * (1 - fades * 0.35 * smooth(0.045, 0.025, min(su, sv)))
            var kerb = smooth(4.45, 4.35, m)
            laid = laid * (1 - kerb) + slab * kerb + vec(0.12, 0.12, 0.115) * (smooth(4.1, 4.2, m) * kerb)
            var dash = smooth(10.35, 10.6, m) * smooth(11.9, 11.6, m) * (1 if (p.x + p.z) * 110 - floor((p.x + p.z) * 110) < 0.45 else Float32(0))
            laid += vec(0.30, 0.30, 0.28) * (dash * fades * 0.8)
        own = own * (1 - paved) + laid * ((0.8 + 0.4 * patch) * paved)
    own = own * (1 - white) + vec(0.50, 0.54, 0.62) * white
    n = unit(n * (1 - white * 0.55) + land * (white * 0.55))
    # Wet where the water was.
    var wet = smooth(0.0035, 0.0012, p.y)
    own = own * (1 - 0.55 * wet)
    var facing = max(dot(n, sun), Float32(0)) * smooth(-0.05, 0.08, dot(land, sun))
    if lie.x > 0.02 and level <= WOODS:
        # The trees' long shadows.
        var free: Float32 = 1
        var far = 0.010 + 0.012 * dice
        for _ in range(3):
            var qx = p.x + sun.x * far
            var qz = p.z + sun.z * far
            free = min(free, 1 - ((height(field, head, qx, qz, dice) + canopy(qx, qz, lie.x) - p.y - sun.y * far) * 260).clamp(0, 1))
            far *= 2.3
        lit *= 0.12 + 0.88 * free
    var open = lie.z * (1 - (hollow * 0.35).clamp(0, 0.35)) * (0.75 + bump * 0.6).clamp(0.45, 1)
    var fall = light * (facing * lit) + above * (open * (0.9 + 0.7 * n.y)) + light * ((1 - n.y * 0.6) * open * 0.035 * past)
    if walls:
        var night = (1.35 - sun.y * 8).clamp(0, 1)
        fall += vec(1.0, 0.50, 0.18) * (night * 1.3 * smooth(0.92, 0.6, lie.z))
    var out = scaled(own, fall)
    # Under the sea there is only a chasm's wall: its ground glows.
    if p.y < 0:
        out = out * exp(p.y * 2) + vec(0.55, 0.045, 0.012) * (min(-p.y * 0.45, Float32(0.8)) * (0.5 + 0.9 * patch))
    # Snow and wet sand shine against the sun.
    var gloss = max(dot(n, unit(sun - d)), Float32(0))
    gloss = gloss * gloss * gloss * gloss
    gloss = gloss * gloss * gloss
    out += light * (gloss * lit * facing * (0.03 + 0.25 * white + 0.4 * wet))
    return out


@always_inline
def broken(v: Vec) -> Bool:
    """No number: asked of the bits, since a graphics card's compiler may take every number for one."""
    var most: UInt32 = 0x7F800000
    return bitcast[DType.uint32](v.x) & most == most or bitcast[DType.uint32](v.y) & most == most or bitcast[DType.uint32](v.z) & most == most


def rough[width: Int](x: Int, y: Int, into: Words, field: ReadWords, shade: ReadWords, head: ReadWords):
    """How far every eighth ray goes at least before it nears the land."""
    var w = (whole(head, W) + ROUGH - 1) // ROUGH
    var h = (whole(head, H) + ROUGH - 1) // ROUGH
    if x >= w or y >= h:
        return
    var o = vector(head, 0)
    var d = _way(head, (Float32(x) + 0.5) * ROUGH, (Float32(y) + 0.5) * ROUGH, 0)
    var t = meets(field, shade, head, o, d, 0.002, FAR, 220, Float32(ROUGH) * 1.1 / number(head, 11), TREE, 0.5)
    into.unsafe_offset(y * w + x)[] = bitcast[DType.uint32](t if t >= 0 else FAR)


def look[width: Int](x: Int, y: Int, into: Words, field: ReadWords, shade: ReadWords, rough_far: ReadWords, dome: ReadWords, head: ReadWords):
    """A pixel's light, and how far it is seen."""
    var w = whole(head, W)
    var h = whole(head, H)
    if x >= w or y >= h:
        return
    var seed = mixed(UInt32(y * w + x) + UInt32(whole(head, FRAME)) * 1973931)
    var dice = chance(seed)
    var o = vector(head, 0)
    var d = _way(head, Float32(x) + number(head, JITTER), Float32(y) + number(head, JITTER + 1), 0)
    var rw = (w + ROUGH - 1) // ROUGH
    var rh = (h + ROUGH - 1) // ROUGH
    var begins = FAR
    for v in range(-1, 2):
        for u in range(-1, 2):
            begins = min(begins, number(rough_far, (y // ROUGH + v).clamp(0, rh - 1) * rw + (x // ROUGH + u).clamp(0, rw - 1)))
    var pixel = 1 / number(head, 11)
    var sea = -o.y / d.y if d.y < -1e-5 else FAR
    var over_sea = height(field, head, o.x + d.x * sea, o.z + d.z * sea, dice) if sea < FAR else Float32(0)
    # The eye's ray, and where it meets water the mirrored one: one loop, so that the kernel holds each part once.
    var from_here = o
    var way = d
    var gone: Float32 = 0
    var much: Float32 = 1
    var water = vec(0, 0, 0)
    var out = vec(0, 0, 0)
    var far = FAR
    for bounce in range(2):
        var first = bounce == 0
        var ends: Float32 = 30
        if first:
            ends = FAR if over_sea < FLOOR * 0.98 else min(FAR, sea + 0.01)
        var t: Float32 = -1
        if not first or begins < FAR:
            t = meets(field, shade, head, from_here, way, begins * 0.96 if first else 0.004 + gone * 0.002, ends, 190 if first or number(head, WALLS) > 0 else 90, pixel * 0.35 if first else Float32(0.0008), 0, dice)
        if first and t < 0 and over_sea > 0:
            t = sea
        var light: Vec
        var until: Float32 = 0
        var clear: Float32 = 0
        if t >= 0 and (not first or t <= sea or over_sea < FLOOR * 0.98):
            light = ground(field, shade, dome, head, from_here + way * t, way, gone + t, (gone + t) * pixel * (1 if first else Float32(4)), dice)
            until = t
            if first:
                far = t
        elif first and sea < FAR:
            far = sea
            gone = sea
            var p = o + d * sea
            # Waves: slopes of a few that run across each other, less from afar, where a pixel holds many; still water in places.
            var time = number(head, TIME)
            var calm = 1 / (1 + sea * pixel * 260)
            var wind = 0.35 + 0.95 * smooth(0.35, 0.75, hills(p.x * 1.3 + time * 0.01, p.z * 4))
            var a = hills(p.x * 70 + time * 0.5, p.z * 70 - time * 0.3) - hills(p.x * 70 + time * 0.5 + 0.5, p.z * 70 - time * 0.3)
            var b = hills(p.x * 70 - time * 0.4 + 31, p.z * 70 + time * 0.2) - hills(p.x * 70 - time * 0.4 + 31, p.z * 70 + time * 0.2 + 0.5)
            var c = hills(p.x * 260 - time, p.z * 210) - hills(p.x * 260 - time + 0.5, p.z * 210)
            var e = hills(p.x * 220, p.z * 250 + time) - hills(p.x * 220, p.z * 250 + time + 0.5)
            var rest = (1 - calm) * 0.022
            var n = unit(vec(((a * 0.030 + c * 0.028) * calm + (chance(seed + 1) - 0.5) * rest) * wind, 1, ((b * 0.030 + e * 0.028) * calm + (chance(seed + 2) - 0.5) * rest * 1.6) * wind))
            var r = d - n * (2 * dot(d, n))
            r.y = max(r.y, Float32(0.004))
            r = unit(r)
            var facing = max(-dot(d, n), Float32(0))
            much = 1 - facing
            much = 0.02 + 0.98 * much * much * much * much * much
            var deep = max(-height(field, head, p.x, p.z, dice), Float32(0))
            var lit = ((0.002 - dark_under(shade, head, p.x, p.z, dice)) * 200 + 0.5).clamp(0, 1) * under_clouds(head, p)
            var falls = sunlight(head) * (lit * 0.22) + from_sky(head)
            # The ground under it, its red gone first; what the water itself throws back.
            var path = deep * (1 + 1 / max(facing, Float32(0.25)))
            var bottom = scaled(vec(0.24, 0.20, 0.13), vec(exp(-path * 260), exp(-path * 75), exp(-path * 95)))
            var own = scaled(falls, vec(0.004, 0.022, 0.026) * (1 - exp(-path * 60)) + bottom * 0.8)
            # Foam where it runs out.
            var foam = smooth(0.0011, 0.0002, deep) * (hills(p.x * 420 + time * 0.6, p.z * 420) * 1.5 - 0.35 + 0.3 * sin(time * 1.1 + deep * 5200)).clamp(0, 1)
            own += falls * (foam * 0.5)
            water = own * (1 - much)
            from_here = p + vec(0, 0.0004, 0)
            way = r
            continue
        else:
            light = sky(dome, head, way)
            if first and way.y < 0.35:
                # The sky holds its own air; the mist lies before it.
                until = 12
                clear = 1 - smooth(0.0, 0.05, 0.03 - way.y)
        if until > 0:
            light = aired(shade, head, from_here, way, until, light, dice) * (1 - clear) + light * clear
        out = water + light * much
        break
    if gone > 0:
        out = aired(shade, head, o, d, gone, out, dice)
    if broken(out):  # One would become a hole in the glow and stay in the mean.
        out = from_sky(head) * 0.3
    put(into, (y * w + x) * 4, out)
    into.unsafe_offset((y * w + x) * 4 + 3)[] = bitcast[DType.uint32](far)


def steady[width: Int](x: Int, y: Int, into: Words, colours: ReadWords, before: ReadWords, head: ReadWords):
    """The mean with the pictures before, each a part of a pixel beside the other, where the same is still to be seen."""
    var w = whole(head, W)
    var h = whole(head, H)
    if x >= w or y >= h:
        return
    var now = tamed(vector(colours, (y * w + x) * 4))
    var low = now
    var high = now
    var mean = vec(0, 0, 0)
    var far = number(colours, (y * w + x) * 4 + 3)
    comptime for v in range(-1, 2):
        comptime for u in range(-1, 2):
            var j = ((y + v).clamp(0, h - 1) * w + (x + u).clamp(0, w - 1)) * 4
            var c = tamed(vector(colours, j))
            low = vec(min(low.x, c.x), min(low.y, c.y), min(low.z, c.z))
            high = vec(max(high.x, c.x), max(high.y, c.y), max(high.z, c.z))
            mean += c
            far = min(far, number(colours, j + 3))
    var p = vector(head, 0) + _way(head, Float32(x) + 0.5, Float32(y) + 0.5, 0) * far
    var from_eye = p - vector(head, 16)
    var deep = dot(from_eye, vector(head, 28))
    var by = number(head, 27) / max(deep, Float32(1e-4))
    var fx = dot(from_eye, vector(head, 20)) * by + Float32(w) * 0.5 + number(head, 19) - 0.5
    var fy = Float32(h) * 0.5 - number(head, 23) - dot(from_eye, vector(head, 24)) * by - 0.5
    var at = (y * w + x) * 3
    if whole(head, FRAME) == 0 or deep <= 0 or fx < 0 or fy < 0 or fx >= Float32(w - 1) or fy >= Float32(h - 1):
        put(into, at, mean * Float32(1.0 / 9.0))
        return
    var a = Int(fx)
    var b = Int(fy)
    var tx = fx - Float32(a)
    var ty = fy - Float32(b)
    var j = (b * w + a) * 3
    var old = (vector(before, j) * (1 - tx) + vector(before, j + 3) * tx) * (1 - ty) + (vector(before, j + w * 3) * (1 - tx) + vector(before, j + w * 3 + 3) * tx) * ty
    old = vec(old.x.clamp(low.x, high.x), old.y.clamp(low.y, high.y), old.z.clamp(low.z, high.z))
    put(into, at, old + (now - old) * 0.12)


def covered[width: Int](x: Int, y: Int, into: Words, letters: ReadWords, head: ReadWords):
    """How much of each eight by eight of the screen's pixels the words take."""
    var w = whole(head, SCREEN_W)
    var h = whole(head, SCREEN_H)
    var sum = 0
    comptime for j in range(8):
        comptime for i in range(8):
            sum += Int(letters.unsafe_offset(min(y * 8 + j, h - 1) * w + min(x * 8 + i, w - 1))[] >> 24)
    into.unsafe_offset(y * ((w + 7) // 8) + x)[] = bitcast[DType.uint32](Float32(sum) * Float32(1.0 / 16320.0) if sum < 6000 else Float32(0))  # A button has a ground of its own


def halo[width: Int](x: Int, y: Int, into: Words, cover: ReadWords, head: ReadWords, across: Int32):
    """The words' cover, spread softly."""
    var w = (whole(head, SCREEN_W) + 7) // 8
    var h = (whole(head, SCREEN_H) + 7) // 8
    if x >= w or y >= h:
        return
    var sum: Float32 = 0
    for k in range(-7, 8):
        var a = (x + (k if across == 1 else 0)).clamp(0, w - 1)
        var b = (y + (k if across == 0 else 0)).clamp(0, h - 1)
        sum += number(cover, b * w + a) * exp(-Float32(k * k) * 0.09)
    into.unsafe_offset(y * w + x)[] = bitcast[DType.uint32](sum * 0.169)


def show[width: Int](x: Int, y: Int, screen: Words, colours: ReadWords, glow: ReadWords, letters: ReadWords, shaded: ReadWords, head: ReadWords):
    """On the screen: as large as it, the glow about what is bright, a film's curve, darker behind the words, and they."""
    var sw = whole(head, SCREEN_W)
    var sh = whole(head, SCREEN_H)
    if x >= sw or y >= sh:
        return
    var w = whole(head, W)
    var h = whole(head, H)
    var u = (Float32(x) + 0.5) / Float32(sw)
    var v = (Float32(y) + 0.5) / Float32(sh)

    @always_inline
    def mixed_of(words: ReadWords, w: Int, h: Int) {imm} -> Vec:
        var fx = (u * Float32(w) - 0.5).clamp(0, Float32(w) - 1.001)
        var fy = (v * Float32(h) - 0.5).clamp(0, Float32(h) - 1.001)
        var tx = fx - floor(fx)
        var ty = fy - floor(fy)
        var at = (Int(fy) * w + Int(fx)) * 3
        return (vector(words, at) * (1 - tx) + vector(words, at + 3) * tx) * (1 - ty) + (vector(words, at + w * 3) * (1 - tx) + vector(words, at + w * 3 + 3) * tx) * ty

    var c = mixed_of(colours, w, h)
    if w == sw and x > 0 and y > 0 and x < sw - 1 and y < sh - 1:
        # The mean of many pictures is soft: its edges are drawn after.
        var i = y * sw + x
        var about = (vector(colours, (i - 1) * 3) + vector(colours, (i + 1) * 3) + vector(colours, (i - sw) * 3) + vector(colours, (i + sw) * 3)) * 0.25
        var over = (c - about) * 0.55
        c = vec(max(c.x + over.x, Float32(0)), max(c.y + over.y, Float32(0)), max(c.z + over.z, Float32(0)))
    c = c * (1 / max(1 - max(max(c.x, c.y), c.z), Float32(0.02)))
    c = c * 0.92 + mixed_of(glow, (w + GLOW - 1) // GLOW, (h + GLOW - 1) // GLOW) * 0.10
    var cw = (sw + 7) // 8
    var ch = (sh + 7) // 8
    var fx = (Float32(x) * 0.125 - 0.4375).clamp(0, Float32(cw) - 1.001)
    var fy = (Float32(y) * 0.125 - 0.4375).clamp(0, Float32(ch) - 1.001)
    var at = Int(fy) * cw + Int(fx)
    var tx = fx - floor(fx)
    var ty = fy - floor(fy)
    var under = (number(shaded, at) * (1 - tx) + number(shaded, at + 1) * tx) * (1 - ty) + (number(shaded, at + cw) * (1 - tx) + number(shaded, at + cw + 1) * tx) * ty
    var side = Float32(x) / (number(head, CODE) * 1.5 + 1)
    var shadow = (1 - 0.50 * smooth(0.0, 0.10, under)) * (1 - 0.48 * smooth(1.0, 0.25, side) * smooth(1.25, 0.8, Float32(y) / (number(head, CODE + 1) + 1)))
    c = c * (shadow * 1.25)
    # Never so bright that the words are lost on it.
    var most = max(max(c.x, c.y), c.z)
    # Over the whole text a soft one as wide as it, over the letters' own ground a closer one.
    var veil = 0.85 * smooth(1.3, 0.8, Float32(x) / (number(head, CODE) + 1)) * smooth(1.2, 0.95, Float32(y) / (number(head, CODE + 1) + 1))
    var dims = 1 - veil + veil * min(Float32(0.2) / max(most, Float32(1e-3)), Float32(1))
    c = c * dims
    most *= dims
    var words = smooth(0.0, 0.07, under) * 0.95
    c = c * (1 - words + words * min(Float32(0.15) / max(most, Float32(1e-3)), Float32(1)))
    var ink = letters.unsafe_offset(y * sw + x)[]
    var clear = 255 - Int(ink >> 24)
    var out: UInt32 = 0xFF000000
    var stood = screen.unsafe_offset(y * sw + x)[]
    var takes = number(head, TAKES)
    var grain = chance(UInt32(y * sw + x))
    comptime for i in range(3):
        var a = c[i]
        a = a * (2.51 * a + 0.03) / (a * (2.43 * a + 0.59) + 0.14)
        var byte = Int((sqrt(a.clamp(0, 1)) * 254.0 + grain).clamp(0, 255))
        byte = min(byte * clear // 255 + Int((ink >> UInt32(8 * i)) & 255), 255)
        if takes < 1:
            byte = Int(Float32(Int((stood >> UInt32(8 * i)) & 255)) * (1 - takes) + Float32(byte) * takes + 0.5)
        out |= UInt32(byte) << UInt32(8 * i)
    screen.unsafe_offset(y * sw + x)[] = out
