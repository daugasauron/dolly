"""The gong's picture: a wall of glowing code, lamps under the ceiling, a floor, and the plate, a height over 40 by 40 points as the
engine gave them, that mirrors them. A pixel is a ray; no triangle is drawn."""

from std.math import exp, floor, sqrt
from std.memory import bitcast

from space import Vec, cross, dot, unit, vec
from stone import FRAME, H, SCREEN_H, SCREEN_W, W, chance, number, put, vector, whole
from tina.device import ReadWords, Words

# The head: words.c's room, then
comptime FOOT = 0
comptime WALL = 1
comptime FOCAL = 2
comptime EYE = 3
comptime HORIZON = 4
comptime MIDDLE = 5
comptime BEFORE = 6
comptime AWAY = 7
comptime SWELL = 8  # How much larger than it is the plate's swing is drawn.
comptime TIME = 9
comptime COLUMN = 10  # Where a column of light stands to each side.
comptime ALARM = 11  # 1 as a plate bursts.
comptime THREAD = 12  # 1 with a thread between the halves' middles, then its ends' heights.
comptime THREAD_X: Float32 = 0.34  # As gong.h.
comptime THREAD_Z: Float32 = 0.08
comptime THREAD_BEFORE = 48  # In the picture before.
comptime SIDE = 40
comptime OUTLINE = 160
comptime OUTLINE_AT = SIDE * SIDE  # In the plate's words.
comptime PLATE = OUTLINE_AT + OUTLINE * OUTLINE
comptime UNDER: Float32 = -0.17  # The floor.
comptime CEILING: Float32 = 3.4
comptime LAST: Float32 = 0.15  # No swing is drawn higher.


@always_inline
def height(plate: ReadWords, x: Float32, z: Float32, swell: Float32) -> Vec:
    """How high the plate stands at a place, and how it slopes there."""
    var u = ((x + 1) * 0.5 * SIDE - 0.5).clamp(1, SIDE - 2.001)
    var v = ((z + 1) * 0.5 * SIDE - 0.5).clamp(1, SIDE - 2.001)
    var i = Int(u)
    var j = Int(v)
    var s = u - Float32(i)
    var t = v - Float32(j)
    var high: Float32 = 0
    var along: Float32 = 0
    var across: Float32 = 0
    comptime for b in range(4):
        var low: Float32 = 0
        var slope: Float32 = 0
        var row = (j + b - 1) * SIDE + i - 1
        comptime for a in range(4):
            var h = number(plate, row + a)
            low += h * _weight[a](s)
            slope += h * _slope[a](s)
        high += low * _weight[b](t)
        along += slope * _weight[b](t)
        across += low * _slope[b](t)
    high *= swell
    # Never through the floor: a large swing is bent over.
    var bend = 1 / sqrt(1 + high * high * Float32(1 / (LAST * LAST)))
    return vec(high * bend, along * swell * bend * Float32(SIDE / 2), across * swell * bend * Float32(SIDE / 2))


@always_inline
def _weight[a: Int](t: Float32) -> Float32:
    comptime if a == 0:
        return (1 - t) * (1 - t) * (1 - t) * Float32(1.0 / 6.0)
    elif a == 1:
        return (3 * t * t * t - 6 * t * t + 4) * Float32(1.0 / 6.0)
    elif a == 2:
        return (-3 * t * t * t + 3 * t * t + 3 * t + 1) * Float32(1.0 / 6.0)
    else:
        return t * t * t * Float32(1.0 / 6.0)


@always_inline
def _slope[a: Int](t: Float32) -> Float32:
    comptime if a == 0:
        return -(1 - t) * (1 - t) * 0.5
    elif a == 1:
        return (3 * t * t - 4 * t) * 0.5
    elif a == 2:
        return (-3 * t * t + 2 * t + 1) * 0.5
    else:
        return t * t * 0.5


@always_inline
def metal(plate: ReadWords, x: Float32, z: Float32) -> Float32:
    """How much of a place is metal."""
    var u = (x + 1) * 0.5 * OUTLINE - 0.5
    var v = (z + 1) * 0.5 * OUTLINE - 0.5
    if u < 0 or v < 0 or u >= OUTLINE - 1.001 or v >= OUTLINE - 1.001:
        return 0
    var i = Int(u)
    var j = Int(v)
    var s = u - Float32(i)
    var t = v - Float32(j)
    var at = OUTLINE_AT + j * OUTLINE + i
    return (number(plate, at) * (1 - s) + number(plate, at + 1) * s) * (1 - t) + (number(plate, at + OUTLINE) * (1 - s) + number(plate, at + OUTLINE + 1) * s) * t


@always_inline
def light_of(ink: UInt32) -> Vec:
    """A letter's pixel as light."""
    var r = Float32(Int(ink & 255)) * Float32(1.0 / 255.0)
    var g = Float32(Int((ink >> 8) & 255)) * Float32(1.0 / 255.0)
    var b = Float32(Int((ink >> 16) & 255)) * Float32(1.0 / 255.0)
    return vec(r * r, g * g, b * b)


@always_inline
def thread_at(p: Vec, r: Vec, blur: Float32, head: ReadWords, at: Int) -> Float32:
    """How much of the thread, to 1, is along the ray from P towards R, over a cone of about BLUR."""
    if number(head, at) == 0:
        return 0
    var left = number(head, at + 1) + 0.045
    var right = number(head, at + 2) + 0.045
    var t = (((left + right) * 0.5 - p.y) * r.y + (THREAD_Z - p.z) * r.z) / max(r.y * r.y + r.z * r.z, Float32(1e-6))
    var x = (p.x + r.x * t).clamp(-THREAD_X, THREAD_X)
    var over = p.x + r.x * t - x
    var up = p.y + r.y * t - (left + (right - left) * (x + THREAD_X) * Float32(1 / (2 * THREAD_X)))
    var behind = p.z + r.z * t - THREAD_Z
    var wide = 0.0035 + blur * max(t, 0)
    if t <= 0:
        return 0
    return (exp(-(up * up + behind * behind + over * over) / (wide * wide)) * 0.0035 / wide)


def first_small[width: Int](x: Int, y: Int, into: Words, letters: ReadWords, head: ReadWords):
    """The wall at a quarter, for what mirrors it from afar or is rough."""
    var w = whole(head, SCREEN_W)
    var h = whole(head, SCREEN_H)
    var sum = vec(0, 0, 0)
    comptime for j in range(4):
        comptime for i in range(4):
            sum += light_of(letters.unsafe_offset(min(y * 4 + j, h - 1) * w + min(x * 4 + i, w - 1))[])
    put(into, (y * ((w + 3) // 4) + x) * 3, sum * Float32(1.0 / 16.0))


def next_small[width: Int](x: Int, y: Int, into: Words, larger: ReadWords, head: ReadWords):
    var w = (whole(head, SCREEN_W) + 3) // 4
    var h = (whole(head, SCREEN_H) + 3) // 4
    var sum = vec(0, 0, 0)
    comptime for j in range(6):
        comptime for i in range(6):
            sum += vector(larger, ((y * 4 + j - 1).clamp(0, h - 1) * w + (x * 4 + i - 1).clamp(0, w - 1)) * 3)
    put(into, (y * ((w + 3) // 4) + x) * 3, sum * Float32(1.0 / 36.0))


@always_inline
def of_small(words: ReadWords, w: Int, h: Int, u: Float32, v: Float32) -> Vec:
    var fx = (u - 0.5).clamp(0, Float32(w) - 1.001)
    var fy = (v - 0.5).clamp(0, Float32(h) - 1.001)
    var tx = fx - floor(fx)
    var ty = fy - floor(fy)
    var at = (Int(fy) * w + Int(fx)) * 3
    return (vector(words, at) * (1 - tx) + vector(words, at + 3) * tx) * (1 - ty) + (vector(words, at + w * 3) * (1 - tx) + vector(words, at + w * 3 + 3) * tx) * ty


@always_inline
def wall_light(px: Float32, py: Float32, blur: Float32, letters: ReadWords, quarter: ReadWords, small: ReadWords, head: ReadWords, bright: Float32 = 1.9) -> Vec:
    """The wall's light at a pixel of the screen it stands behind, over about BLUR pixels."""
    var w = whole(head, SCREEN_W)
    var h = whole(head, SCREEN_H)
    var foot = number(head, FOOT)
    var up = (foot - py) / number(head, WALL)
    var along = (px - number(head, MIDDLE)) / number(head, WALL)
    var base = vec(0.006, 0.011, 0.021) * (1 + 1.6 * exp(-max(up, 0) * 1.5))
    # Two columns of warm light, red as a plate bursts, and what they cast on the wall.
    var alarm = number(head, ALARM)
    var ink = vec(15.0, 8.2 - 7.4 * alarm, 2.7 - 2.3 * alarm)
    var wide = 0.016 + blur / number(head, WALL) * 0.7
    comptime for k in range(2):
        var off = along - number(head, COLUMN) * Float32(2 * k - 1)
        var over = max(max(up - 2.35, 0.22 - up), Float32(0))
        var core = exp(-(off * off + over * over) / (wide * wide)) * 0.016 / wide
        var cast = 1 / (1 + 16 * (off * off + over * over))
        base += ink * core + ink * (0.0145 * cast)
    if px < 0 or py < 0 or px >= Float32(w) or py >= foot:
        return base
    var qw = (w + 3) // 4
    var qh = (h + 3) // 4
    var a = of_small(quarter, qw, qh, px * 0.25, py * 0.25)
    var text = a
    if blur < 4:
        var sharp = light_of(letters.unsafe_offset(Int(py) * w + Int(px))[])
        var part = (blur * 0.25).clamp(0, 1)
        text = sharp * (1 - part) + a * part
    else:
        var b = of_small(small, (qw + 3) // 4, (qh + 3) // 4, px * 0.0625, py * 0.0625)
        var part = ((blur - 4) * Float32(1.0 / 14.0)).clamp(0, 1)
        text = a * (1 - part) + b * part
    return base + text * bright


@always_inline
def lamps(x: Float32, z: Float32, soft: Float32) -> Vec:
    """Under the ceiling three long lamps, warm, and one cold beside them."""
    var sum = vec(0.012, 0.011, 0.012)
    comptime for k in range(3):
        var middle = Float32(k) * 1.35 - 0.5
        var off = max(abs(z - middle) - 0.07, Float32(0)) / soft
        var end = max(abs(x) - 2.4, Float32(0)) / soft
        var bright = exp(-(off * off + end * end))
        sum += vec(5.2, 3.7, 2.1) * (bright * 0.10 / (0.07 + soft * 0.55))
    var side = max(abs(x - 3.6) - 0.10, Float32(0)) / soft
    return sum + vec(1.0, 2.0, 3.6) * (exp(-side * side) * 0.12 / (0.10 + soft * 0.55))


def look[width: Int](x: Int, y: Int, colours: Words, before: ReadWords, plate: ReadWords, letters: ReadWords, quarter: ReadWords, small: ReadWords, head: ReadWords):
    var w = whole(head, W)
    var h = whole(head, H)
    if x >= w or y >= h:
        return
    var frame = UInt32(whole(head, FRAME))
    var part = Float32(whole(head, SCREEN_W)) / Float32(w)
    var seed = (UInt32(y * w + x) * 4 + 1) ^ (frame * 7919)
    var px = (Float32(x) + chance(seed)) * part
    var py = (Float32(y) + chance(seed + 77773)) * part
    var focal = number(head, FOCAL)
    var eye = number(head, EYE)
    var away = number(head, AWAY)
    var ez = number(head, BEFORE)
    var wall_z = ez - away
    var scale = number(head, WALL)
    var foot = number(head, FOOT)
    var middle = number(head, MIDDLE)
    var swell = number(head, SWELL)
    # Along -z one unit a unit of t.
    var dx = (px - middle) / focal
    var dy = (number(head, HORIZON) - py) / focal
    var out = vec(0, 0, 0)

    @always_inline
    def around(p: Vec, r: Vec, blur: Float32) {imm} -> Vec:
        """What comes to P out of the direction R, over a cone of about BLUR."""
        if r.y <= 0:
            return vec(0.010, 0.007, 0.005)
        var up = (CEILING - p.y) / r.y
        if r.z < -1e-4:
            var t = (wall_z - p.z) / r.z
            if t < up:
                var wx = p.x + r.x * t
                var wy = p.y + r.y * t
                return wall_light(middle + wx * scale, foot - wy * scale, blur * t * scale, letters, quarter, small, head)
        return lamps(p.x + r.x * up, p.z + r.z * up, 0.05 + blur * up)

    # Behind the plate: the floor or the wall.
    var fall = (UNDER - eye) / min(dy, Float32(-1e-5))
    if dy < 0 and fall < away:
        var p = vec(dx * fall, UNDER, ez - fall)
        var r = unit(vec(dx, -dy, -1))
        var weight = 0.10 + 0.5 * exp(-r.y * 7)
        out = around(p, unit(vec(r.x + (chance(seed + 5) - 0.5) * 0.02, r.y + (chance(seed + 6) - 0.5) * 0.09, r.z)), 0.02) * weight
        # The plate keeps the lamps from the floor, and its own warm light falls beside it.
        var shade: Float32 = 0
        comptime for k in range(6):
            var a = Float32(k % 3 - 1) * 0.13
            var b = Float32(k // 3) * 0.16 - 0.10
            shade += metal(plate, p.x + a, p.z + b)
        var near = p.x * p.x + p.z * p.z
        out = out * (1 - shade * 0.13) + vec(0.020, 0.013, 0.008) * ((1 - shade * Float32(1.0 / 6.0)) * exp(-near * 0.25))
    else:
        var wy = eye + dy * away
        out = wall_light(px, py, 9, letters, quarter, small, head, 0.5) * 0.42  # Little about the letters themselves: they are read.
        if wy < 0.004:
            out = out * 0.3

    if dy < 0:
        # Down through where the plate swings.
        var first = max((LAST - eye) / dy, Float32(0))
        var last = (-LAST - eye) / dy
        var step = (last - first) * Float32(1.0 / 14.0)
        var t = first + step * chance(seed + 991) * 0.3
        var hit: Float32 = 0
        var over: Float32 = LAST
        var met = False
        for _ in range(15):
            var stands = eye + dy * t - height(plate, dx * t, ez - t, swell).x
            if stands < 0 and not met:
                hit = t - step * (-stands) / max(over - stands, Float32(1e-5))
                met = True
            if not met:
                over = stands
                t += step
        if met:
            # Once more, nearer.
            var gone = eye + dy * hit - height(plate, dx * hit, ez - hit, swell).x
            hit -= gone / (dy - 0.0001) * 0.7
            var p = vec(dx * hit, eye + dy * hit, ez - hit)
            var there = metal(plate, p.x, p.z)
            # Its rim is as thick as a finger.
            var deeper = hit + (-0.030) / dy
            var rim = metal(plate, dx * deeper, ez - deeper)
            if rim > 0.5 and there <= 0.5:
                var glint = 0.5 + 0.5 * p.x
                out = vec(0.30, 0.17, 0.065) * (0.25 + 0.9 * glint * glint)
            if there > 0.02:
                var s = height(plate, p.x, p.z, swell)
                var n = unit(vec(-s.y, 1, -s.z))
                var e = hit / focal * part
                var beside = height(plate, p.x + e, p.z, swell)
                var behind = height(plate, p.x, p.z - e * 2.4, swell)
                var curved = abs(beside.y - s.y) + abs(behind.z - s.z) + abs(beside.z - s.z)
                var d = unit(vec(dx, dy, -1))
                var from_middle = sqrt(p.x * p.x + p.z * p.z)
                var ox = p.x / max(from_middle, Float32(0.001))
                var oz = p.z / max(from_middle, Float32(0.001))
                # Turned on a lathe: fine rings, each a little different.
                var ring = chance(UInt32(Int(from_middle * 420)) * 31 + 7) - 0.5
                var sum = vec(0, 0, 0)
                comptime for k in range(8):
                    var lean = ring * 0.007 + (chance(seed + UInt32(k * 5237 + 3)) - 0.5) * 0.018
                    var m = unit(vec(n.x + ox * lean, n.y, n.z + oz * lean))
                    var r = d - m * (2 * dot(d, m))
                    sum += around(p, r, 0.0016 + curved * 1.4) + vec(0.9, 4.6, 5.4) * thread_at(p, r, 0.006 + curved, head, THREAD)
                var facing = (-dot(d, n)).clamp(0, 1)
                var f = (1 - facing) * (1 - facing)
                f = f * f * (1 - facing)
                var tint = vec(0.94 + 0.06 * f, 0.66 + 0.34 * f, 0.33 + 0.67 * f)
                var colour = sum * tint * 0.125
                # The turned-up edge, and a boss in the middle as gongs have.
                var edge = metal(plate, p.x * 1.035, p.z * 1.035)
                colour = colour * (0.72 + 0.28 * edge) + vec(0.020, 0.011, 0.004)
                var covers = ((there - 0.25) * 2).clamp(0, 1)
                out = out * (1 - covers) + colour * covers
    # As light that can be kept as a number under one (stone.show turns it back).
    out = out * (1 / (1 + max(max(out.x, out.y), out.z)))
    var at = (y * w + x) * 3
    # The thread swings too fast to be a mean of pictures: it is laid over the mean, and taken off the one before.
    var thin = part / focal * 0.7
    var ray = vec(((Float32(x) + 0.5) * part - middle) / focal, (number(head, HORIZON) - (Float32(y) + 0.5) * part) / focal, -1)
    var cyan = vec(0.20, 0.74, 0.82)
    if frame > 0:
        var was = min(thread_at(vec(0, eye, ez), ray, thin, head, THREAD_BEFORE), Float32(0.9))
        out = out * 0.42 + (vector(before, at) - cyan * was) * (0.58 / (1 - was))
    var lies = min(thread_at(vec(0, eye, ez), ray, thin, head, THREAD), Float32(0.9))
    out = out * (1 - lies) + cyan * lies
    put(colours, at, out)
