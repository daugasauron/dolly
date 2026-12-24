"""The world's picture: a pixel is a ray that goes over the land's heights until it is under them. The sun's shadows are heights too: how high
above each point of the land it is dark. The air is lit where it is above them, and so the mist has beams."""

from std.math import cos, exp, floor, log2, sin, sqrt
from std.memory import bitcast

from bronze import of_small
from space import Vec, dot, unit, vec
from stone import _way, chance, mixed, number, put, scaled, tamed, vector, whole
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
comptime LEAP = 50  # Of its way, how much farther a ray may go at once: little where the land has walls, which it would leap over.
comptime CODE = 56  # Where the code stands: its middle, half its width and height.
comptime CENTRE = 52  # Of the land it is, then of the one it was.
comptime FROM = 64  # Each level's first point.
comptime LEVELS = 9
comptime ACROSS = 256
comptime POINTS = ACROSS * ACROSS
comptime FINEST: Float32 = 0.0015
comptime FAR: Float32 = 60
comptime CHASM: Float32 = -8  # Under it a point has no height; the ground is then at FLOOR.
comptime FLOOR: Float32 = -2
comptime ROUGH = 8  # The first, rough picture's pixels, of the picture's.


@always_inline
def step_of(level: Int) -> Float32:
    return FINEST * Float32(1 << level)


@always_inline
def level_at(head: ReadWords, before: Int, x: Float32, z: Float32, dice: Float32) -> Int:
    """The finest level that reaches there; where the next one begins, by chance either."""
    var d = max(abs(x - number(head, CENTRE + before * 2)), abs(z - number(head, CENTRE + 1 + before * 2)))
    return Int(floor(log2(max(d * Float32(1 / (FINEST * 112)), Float32(0.5))) + 1 + dice * 0.25)).clamp(0, LEVELS - 1)


@always_inline
def between(field: ReadWords, base: Int, u: Float32, v: Float32) -> Float32:
    """A field between four of its points; U and V count them."""
    var a = floor(u)
    var b = floor(v)
    var i = Int(a)
    var j = Int(b)
    var s = u - a
    var t = v - b
    var i0 = i & 255
    var i1 = (i + 1) & 255
    var j0 = base + ((j & 255) << 8)
    var j1 = base + (((j + 1) & 255) << 8)
    var p = number(field, j0 + i0)
    var q = number(field, j0 + i1)
    var r = number(field, j1 + i0)
    var l = number(field, j1 + i1)
    if min(min(p, q), min(r, l)) < CHASM:
        return FLOOR  # Its walls stand upright.
    return (p * (1 - s) + q * s) * (1 - t) + (r * (1 - s) + l * s) * t


@always_inline
def height(field: ReadWords, head: ReadWords, x: Float32, z: Float32, dice: Float32, coarser: Int = 0, least: Int = 0) -> Float32:
    var now = whole(head, NOW)
    var level = max(level_at(head, 0, x, z, dice) + coarser, least).clamp(0, LEVELS - 1)
    var by = 1 / step_of(level)
    var high = between(field, (now * LEVELS + level) * POINTS, x * by, z * by)
    var becomes = number(head, BECOMES)
    if becomes < 1:
        var other = max(level_at(head, 1, x, z, dice) + coarser, least).clamp(0, LEVELS - 1)
        by = 1 / step_of(other)
        var was = between(field, ((1 - now) * LEVELS + other) * POINTS, x * by, z * by)
        high = was + (high - was) * becomes
    return high


@always_inline
def dark_under(shadow: ReadWords, head: ReadWords, x: Float32, z: Float32, dice: Float32) -> Float32:
    """Under which height the sun does not reach."""
    var level = level_at(head, 0, x, z, dice)
    var by = 1 / step_of(level)
    return between(shadow, level * POINTS, x * by, z * by)


def darken[width: Int](x: Int, y: Int, shadow: Words, field: ReadWords, head: ReadWords, level: Int32):
    """The shadows' heights at a level's points: over each, the highest line toward the sun that something stands in."""
    var at = FROM + (whole(head, NOW) * LEVELS + Int(level)) * 2
    var from_x = Int(Int32(whole(head, at)))
    var from_z = Int(Int32(whole(head, at + 1)))
    var step = step_of(Int(level))
    var px = Float32(from_x + ((x - from_x) & 255)) * step
    var pz = Float32(from_z + ((y - from_z) & 255)) * step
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
    shadow.unsafe_offset((Int(level) << 16) + (y << 8) + x)[] = bitcast[DType.uint32](best)


@always_inline
def meets(field: ReadWords, head: ReadWords, o: Vec, d: Vec, begins: Float32, ends: Float32, steps: Int, wide: Float32, leap: Float32, dice: Float32) -> Float32:
    """How far along the ray the land is, or -1. A gap less than WIDE a unit of the way is none."""
    var t = begins
    var last = begins
    var gap_last: Float32 = 1
    var top = number(head, TOP)
    for _ in range(steps):
        var p = o + d * t
        if t > ends or (d.y > 0 and p.y > top):
            return -1
        var gap = p.y - height(field, head, p.x, p.z, dice)
        if gap < t * wide:
            if gap >= 0 or gap_last <= 0:
                return t
            # Between the last place over it and this one under it.
            var low = last
            var high = t
            for _ in range(5):
                var middle = (low + high) * 0.5
                var q = o + d * middle
                if q.y > height(field, head, q.x, q.z, dice):
                    low = middle
                else:
                    high = middle
            return high
        last = t
        gap_last = gap
        t += min(max(gap * 0.55, t * 0.0026 + 0.0008), t * leap + 0.012)
    # Out of steps: the rough ray has come so far, a mirrored one is taken for land; a fine one grazes something, near enough or not.
    return t if gap_last < t * (0.004 + wide * 40) or wide > 0.0009 else -1


@always_inline
def sunlight(head: ReadWords) -> Vec:
    """What is left of the sun's light on its long way through the air: red where it is low."""
    var thick = 1 / (number(head, SUN + 1) + 0.035)
    return vec(exp(-0.022 * thick), exp(-0.118 * thick), exp(-0.26 * thick)) * 4.3


@always_inline
def hills(x: Float32, y: Float32) -> Float32:
    """Smooth noise, 0 to 1."""
    var a = floor(x)
    var b = floor(y)
    var s = x - a
    var t = y - b
    s = s * s * (3 - 2 * s)
    t = t * t * (3 - 2 * t)
    var n = UInt32((Int(a) & 0xFFFF) + (Int(b) & 0xFFFF) * 65536)
    var e = UInt32(((Int(a) + 1) & 0xFFFF) + (Int(b) & 0xFFFF) * 65536)
    var f = UInt32((Int(a) & 0xFFFF) + ((Int(b) + 1) & 0xFFFF) * 65536)
    var g = UInt32(((Int(a) + 1) & 0xFFFF) + ((Int(b) + 1) & 0xFFFF) * 65536)
    return (chance(n) * (1 - s) + chance(e) * s) * (1 - t) + (chance(f) * (1 - s) + chance(g) * s) * t


@always_inline
def sky(head: ReadWords, d: Vec, clouds: Bool) -> Vec:
    var sun = vector(head, SUN)
    var light = sunlight(head)
    var up = max(d.y, Float32(0))
    var day = (sun.y * 1.6 + 0.10).clamp(0, 1)
    var toward = max(dot(d, sun), Float32(0))
    var low = exp(-up * 6)
    var out = vec(0.045, 0.105, 0.25) * (0.35 + 1.2 * day) * (0.16 + 0.84 * exp(-up * 3.4))
    # Light that came low through the air, the more the nearer to the sun.
    var t2 = toward * toward
    var t8 = t2 * t2 * t2 * t2
    out += light * (low * (0.018 + 0.045 * t2 + 0.10 * t8)) + vec(0.30, 0.13, 0.13) * (exp(-(up - 0.09) * (up - 0.09) * 90) * (0.35 + day)) + vec(0.06, 0.08, 0.12) * (low * (0.3 + day))
    var t64 = t8 * t8
    t64 = t64 * t64
    t64 = t64 * t64
    var disc = t64 * t64
    disc = disc * disc
    disc = disc * disc
    disc = disc * disc
    out += light * (t64 * 0.10 + (disc * 9).clamp(0, 6))
    if clouds and d.y > 0.015:
        var by = 5.5 / (d.y + 0.05)
        var x = d.x * by + number(head, TIME) * 0.004
        var z = d.z * by
        var bent = hills(x * 0.21 + 9, z * 0.21 + 40)
        var much: Float32 = 0
        var part: Float32 = 0.5
        var u = x * 0.10 + bent * 1.3 + 100
        var v = z * 0.30 + bent + 100
        comptime for _ in range(5):
            much += hills(u, v) * part
            part *= 0.5
            u = u * 2.13 + 3.1
            v = v * 2.07 + 7.7
        much = ((much - 0.50) * 3.6).clamp(0, 1)
        much = much * much * (3 - 2 * much) * (up * 14).clamp(0, 1) * (0.25 + 0.55 * exp(-up * 3))
        var lit = light * (0.055 + 0.10 * t2 + 0.30 * t8) + vec(0.05, 0.06, 0.10) * (0.4 + day)
        out = out * (1 - much) + lit * much
    return out


@always_inline
def aired(shadow: ReadWords, head: ReadWords, o: Vec, d: Vec, t: Float32, seen: Vec, dice: Float32) -> Vec:
    """What is SEEN from T away through the air and the mist, lit where the sun reaches."""
    var sun = vector(head, SUN)
    var light = sunlight(head)
    var toward = dot(d, sun)
    # Droplets throw the light forward.
    var g: Float32 = 0.72
    var under = 1 + g * g - 2 * g * toward
    var phase = 0.30 * (1 - g * g) / (under * sqrt(under)) * 0.26 + 0.050
    var above = vec(0.075, 0.115, 0.21) * (0.35 + 1.5 * sun.y) + light * 0.012
    var mist = number(head, MIST)
    var through: Float32 = 1
    var sum = vec(0, 0, 0)
    var last: Float32 = 0
    var far = min(t, Float32(45))
    comptime for k in range(10):
        var u = (Float32(k) + dice) * 0.1
        var here = far * u * u * u
        var next = (Float32(k) + 1) * 0.1
        var end = far * next * next * next
        var p = o + d * here
        var high = max(p.y, Float32(0))
        var thick = 0.018 * exp(-high * 0.8) + (mist * 0.36 * exp(-high * 11) if p.y > -0.01 else Float32(0))
        var deep = 1 - exp(-thick * (end - last))
        last = end
        var lit = ((p.y - dark_under(shadow, head, p.x, p.z, dice)) * 40 + 0.5).clamp(0, 1)
        sum += (light * (phase * lit) + above) * (through * deep)
        through *= 1 - deep
    return seen * through + sum


@always_inline
def ground(field: ReadWords, shadow: ReadWords, head: ReadWords, p: Vec, d: Vec, t: Float32, pixel: Float32, dice: Float32) -> Vec:
    """The land's own light at P."""
    var level = level_at(head, 0, p.x, p.z, dice)
    var e = max(step_of(level) * 0.8, pixel * 0.7)
    var here = height(field, head, p.x, p.z, dice)
    var nx = height(field, head, p.x - e, p.z, dice) - height(field, head, p.x + e, p.z, dice)
    var nz = height(field, head, p.x, p.z - e, dice) - height(field, head, p.x, p.z + e, dice)
    if here < FLOOR * 0.98:
        return vec(0.55, 0.045, 0.012) * (0.35 + 1.2 * hills(p.x * 3, p.z * 3))
    # What is finer than the points: stones, by chance.
    var grain: Float32 = 0.5
    # What it is painted with lies on the side it faces most, by chance where it faces two.
    var face = unit(vec(nx, 2 * e, nz))
    var on_x = face.x * face.x
    var on_z = face.z * face.z
    var side_dice = chance(UInt32(Int(dice * 65535)) + 77)
    var pu = p.x
    var pv = p.z
    if side_dice < on_x:
        pu = p.y * 1.7
    elif side_dice < on_x + on_z:
        pv = p.y * 1.7
    var often: Float32 = 130
    var hard = e * (0.8 + 2.6 * (1 - face.y))
    comptime for _ in range(4):
        var near = (1.3 - pixel * often * 2).clamp(0, 1)
        if near > 0:
            var u = pu * often
            var v = pv * often
            var a = hills(u, v)
            nx += (abs(hills(u + 0.4, v) - 0.5) - abs(a - 0.5)) * hard * near
            nz += (abs(hills(u, v + 0.4) - 0.5) - abs(a - 0.5)) * hard * near
            grain += (a - 0.5) * 0.45 * near
        often *= 3.1
    grain = grain.clamp(0, 1)
    var n = unit(vec(nx, 2 * e, nz))
    var patch = hills(p.x * 14, p.z * 14) * 0.5 + hills(p.x * 60, p.z * 60) * 0.3 + hills(p.x * 290, p.z * 290) * 0.2
    var green = number(head, GREEN)
    # Rock, in layers; sand by the water and where nothing grows; grass where it is flat; snow above.
    # Only what is to be seen there is worked out.
    var flat = ((n.y - 0.50 - patch * 0.25) * 5).clamp(0, 1)
    var grows = ((p.y - 0.010 - patch * 0.012) * 90).clamp(0, 1) * ((number(head, SNOW) * 0.85 - p.y + patch * 0.3) * 4).clamp(0, 1) * min(green * 1.5, Float32(1))
    var bare = max(1 - green * 1.6, ((0.02 + patch * 0.012 - p.y) * 90).clamp(0, 1))
    var covered = flat * max(grows, bare)
    var white = ((p.y - number(head, SNOW) + (patch - 0.5) * 0.35) * 7).clamp(0, 1) * ((n.y - 0.50 - patch * 0.12) * 6).clamp(0, 1)
    var own = vec(0, 0, 0)
    if covered < 1 and white < 1:
        var bed = p.y + (p.x + p.z * 0.6) * 0.14 + patch * 0.02
        var layer = hills(bed * 60, 3.5) * 0.55
        var fine = (1.4 - pixel * 500).clamp(0, 1)
        if fine > 0:
            layer += hills(bed * 330, 8.5) * 0.45 * fine
        # Two kinds of stone, and what the water left running down them.
        var kind = ((hills(p.x * 4.3 + 7, p.z * 4.3 + bed * 9) + patch * 0.4 - 0.62) * 4).clamp(0, 1)
        var along = (p.x + p.z) * 150
        var stain = 1 - 0.42 * (1 - face.y) * ((hills(along, p.y * 9) + hills(along * 2.7, p.y * 14) * 0.6 - 0.75) * 3).clamp(0, 1)
        own = (vec(0.120, 0.095, 0.077) * (1 - kind) + vec(0.082, 0.086, 0.096) * kind) * stain * ((0.35 + 0.85 * layer) * (0.55 + 0.9 * grain))
    if covered > 0 and white < 1:
        var soft = vec(0.40, 0.265, 0.150) * (0.72 + 0.3 * grain + 0.12 * patch)
        if grows > 0:
            var grass = (vec(0.034, 0.066, 0.016) * (0.5 + 0.9 * patch) + vec(0.045, 0.028, 0.006) * grain) * (0.6 + 0.8 * grain)
            # Trees, dark, in woods: the lower the denser.
            var crowns = hills(p.x * 420, p.z * 420)
            var wood = ((hills(p.x * 3.1, p.z * 3.1) * 0.7 + patch * 0.6 - 0.32 - max(p.y / max(number(head, SNOW), Float32(0.2)), Float32(0)) * 0.5) * 7).clamp(0, 1) * min(green * 1.3, Float32(1))
            grass = grass * (1 - wood) + vec(0.010, 0.022, 0.009) * (wood * (0.35 + 1.9 * crowns * crowns))
            soft = soft * (1 - grows) + grass * grows
        own = own * (1 - covered) + soft * covered
    own = own * (1 - white) + vec(0.60, 0.64, 0.72) * white
    # Wet where the water was.
    var wet = ((0.006 - p.y) * 200).clamp(0, 1)
    own = own * (1 - 0.55 * wet)
    var sun = vector(head, SUN)
    var lit = ((p.y + 0.0015 + step_of(level) * 0.5 - dark_under(shadow, head, p.x, p.z, dice)) * (0.5 / (0.0015 + step_of(level) * 0.35)) + 0.35).clamp(0, 1)
    var facing = max(dot(n, sun), Float32(0))
    # How much of the sky it sees: a valley less than what is about it.
    var about = height(field, head, p.x, p.z, dice, 3)
    var wider = height(field, head, p.x, p.z, dice, 5)
    var open = (0.62 + (p.y - about) * (0.35 / step_of(min(level + 3, 7))) + (p.y - wider) * (0.2 / step_of(min(level + 5, 7)))).clamp(0.18, 1)
    var light = sunlight(head)
    var above = vec(0.095, 0.125, 0.21) * (1.3 + 2.4 * sun.y) + light * 0.022
    var fall = light * (facing * lit) + above * (open * (0.55 + 0.45 * n.y)) + scaled(light, vec(0.030, 0.026, 0.022)) * (open * (1 - n.y * 0.5))
    var out = scaled(own, fall)
    # Under the sea there is only a chasm's wall: its ground glows.
    if p.y < 0:
        out = out * exp(p.y * 2) + vec(0.55, 0.045, 0.012) * (min(-p.y * 0.45, Float32(0.8)) * (0.4 + grain))
    # Snow and wet sand shine against the sun.
    var back = unit(sun - d)
    var gloss = max(dot(n, back), Float32(0))
    gloss = gloss * gloss * gloss * gloss
    gloss = gloss * gloss * gloss
    out += light * (gloss * lit * facing * (0.06 + 0.35 * white + 0.5 * wet))
    return out


@always_inline
def written(quarter: ReadWords, small: ReadWords, head: ReadWords, d: Vec, blur: Float32) -> Vec:
    """The code's light out of the direction D: it stands in the sky, as far as the sky, where the screen shows it."""
    var ahead = dot(d, vector(head, 12))
    if ahead < 0.05:
        return vec(0, 0, 0)
    var by = number(head, 11) / ahead
    var x = dot(d, vector(head, 4)) * by + Float32(whole(head, W)) * 0.5 + number(head, 3)
    var y = Float32(whole(head, H)) * 0.5 - number(head, 7) - dot(d, vector(head, 8)) * by
    if x < 0 or y < 0 or x >= Float32(whole(head, W)) or y >= Float32(whole(head, H)):
        return vec(0, 0, 0)
    var sw = whole(head, SCREEN_W)
    var sh = whole(head, SCREEN_H)
    var large = Float32(sw) / Float32(whole(head, W))
    var qw = (sw + 3) // 4
    var qh = (sh + 3) // 4
    var a = of_small(quarter, qw, qh, x * large * 0.25, y * large * 0.25)
    var b = of_small(small, (qw + 3) // 4, (qh + 3) // 4, x * large * 0.0625, y * large * 0.0625)
    return a * (1 - blur) + b * blur


def rough[width: Int](x: Int, y: Int, into: Words, field: ReadWords, head: ReadWords):
    """How far every eighth ray goes at least before it nears the land."""
    var w = (whole(head, W) + ROUGH - 1) // ROUGH
    var h = (whole(head, H) + ROUGH - 1) // ROUGH
    if x >= w or y >= h:
        return
    var o = vector(head, 0)
    var d = _way(head, (Float32(x) + 0.5) * ROUGH, (Float32(y) + 0.5) * ROUGH, 0)
    var ends = FAR
    var t = meets(field, head, o, d, 0.002, ends, 150, Float32(ROUGH) * 1.1 / number(head, 11), number(head, LEAP), 0.5)
    into.unsafe_offset(y * w + x)[] = bitcast[DType.uint32](t if t >= 0 else FAR)


def look[width: Int](x: Int, y: Int, into: Words, field: ReadWords, shadow: ReadWords, rough_far: ReadWords, quarter: ReadWords, small: ReadWords, head: ReadWords):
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
    comptime for v in range(-1, 2):
        comptime for u in range(-1, 2):
            begins = min(begins, number(rough_far, (y // ROUGH + v).clamp(0, rh - 1) * rw + (x // ROUGH + u).clamp(0, rw - 1)))
    var pixel = 1 / number(head, 11)
    var sea = -o.y / d.y if d.y < -1e-5 else FAR
    var t: Float32 = -1
    if begins < FAR:
        t = meets(field, head, o, d, begins * 0.97, FAR, 170, pixel * 0.3, number(head, LEAP), dice)
    var over_sea = height(field, head, o.x + d.x * sea, o.z + d.z * sea, dice) if sea < FAR else Float32(0)
    if t < 0 and over_sea > 0:
        t = sea
    var out: Vec
    var far = FAR
    if t >= 0 and (t <= sea or over_sea < FLOOR * 0.98):
        far = t
        out = ground(field, shadow, head, o + d * t, d, t, t * pixel, dice)
    elif sea < FAR:
        far = sea
        var p = o + d * sea
        # Waves: slopes of a few that run across each other, less from afar, where a pixel holds many.
        var time = number(head, TIME)
        var calm = 1 / (1 + sea * pixel * 260)
        var a = hills(p.x * 70 + time * 0.5, p.z * 70 - time * 0.3) - hills(p.x * 70 + time * 0.5 + 0.5, p.z * 70 - time * 0.3)
        var b = hills(p.x * 70 - time * 0.4 + 31, p.z * 70 + time * 0.2) - hills(p.x * 70 - time * 0.4 + 31, p.z * 70 + time * 0.2 + 0.5)
        var c = hills(p.x * 260 - time, p.z * 210) - hills(p.x * 260 - time + 0.5, p.z * 210)
        var e = hills(p.x * 220, p.z * 250 + time) - hills(p.x * 220, p.z * 250 + time + 0.5)
        var rest = (1 - calm) * 0.03
        var n = unit(vec((a * 0.034 + c * 0.032) * calm + (chance(seed + 1) - 0.5) * rest, 1, (b * 0.034 + e * 0.032) * calm + (chance(seed + 2) - 0.5) * rest * 1.6))
        var r = d - n * (2 * dot(d, n))
        r.y = max(r.y, Float32(0.004))
        r = unit(r)
        var facing = max(-dot(d, n), Float32(0))
        var much = 1 - facing
        much = 0.02 + 0.98 * much * much * much * much * much
        var over = p + vec(0, 0.0004, 0)
        var far_too = meets(field, head, over, r, 0.004 + sea * 0.002, 30, 64, 0.001, 9, dice)
        var mirrored: Vec
        if far_too >= 0:
            mirrored = ground(field, shadow, head, over + r * far_too, r, sea + far_too, (sea + far_too) * pixel * 5, dice)
            mirrored = aired(shadow, head, over, r, far_too, mirrored, dice)
        else:
            mirrored = sky(head, r, True)
        var deep = max(-height(field, head, p.x, p.z, dice), Float32(0))
        var light = sunlight(head)
        var lit = ((0.002 - dark_under(shadow, head, p.x, p.z, dice)) * 200 + 0.5).clamp(0, 1)
        var falls = light * (lit * 0.25) + vec(0.075, 0.115, 0.21)
        var own = scaled(falls, vec(0.004, 0.020, 0.026) + scaled(vec(0.30, 0.22, 0.13), vec(exp(-deep * 160), exp(-deep * 60), exp(-deep * 75))) * 0.4)
        # Foam where it runs out.
        var foam = ((0.0022 - deep) * 700).clamp(0, 1) * (hills(p.x * 500 + time, p.z * 500) * 1.6 - 0.35 + 0.3 * sin(time * 1.3 + deep * 2600)).clamp(0, 1)
        own += falls * (foam * 0.55)
        out = own * (1 - much) + mirrored * much
        if far_too < 0:
            out += written(quarter, small, head, r, 0.1) * (0.18 + 1.6 * much)
    else:
        out = sky(head, d, True)
    out = aired(shadow, head, o, d, far, out, dice)
    # Dark behind the code.
    var side = max(abs(Float32(x) - number(head, CODE)) - number(head, CODE + 2), Float32(0)) / Float32(w)
    var over = max(abs(Float32(y) - number(head, CODE + 1)) - number(head, CODE + 3), Float32(0)) / Float32(h)
    out = out * (1 - 0.8 * exp(-side * side * 40 - over * over * 60))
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
