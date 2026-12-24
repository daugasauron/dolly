"""The city's kernels. A pixel is a ray through a grid of heights, met cell by cell through the heights' halves
(`trace`, which the program finds the file under the pointer with too). What a file shines with is its state in the
search; `gather` sums that over the ground, `halve` spreads it, and the streets, the walls and the haze are lit by it."""

from std.math import exp, floor, sqrt
from std.memory import bitcast

from space import Vec, cross, dot, unit, vec
from tina.device import ReadWords, Words

comptime FILE_MASK: UInt32 = 0xFFFFF
comptime GLOW_SIDE = 256  # The ground's light: a cell of it is SIDE / 256 of the grid's.
comptime NOWHERE: Float32 = 1e9

# The head's words, floats but where said.
comptime EYE = 0  # The eye's place, right, up and forward, four words each, the fourth:
comptime ASIDE = 3  # the screen's pixels from its middle to the point straight before the eye, right,
comptime ABOVE = 7  # and up;
comptime ALONE = 11  # integer: 1 where the city stands in another's room: nothing about it, not even ground.
comptime WIDTH = 16  # Integer, as SIDE, LEVELS, FRAME, CHOSEN and LABELS.
comptime HEIGHT = 17
comptime FOCAL = 18
comptime SIDE = 19
comptime LEVELS = 20
comptime NOW = 21  # Seconds since the search began.
comptime FRAME = 22
comptime KEEP = 23  # Of the pictures before, how much stays.
comptime CHOSEN = 24  # A file's number plus one.
comptime LABELS = 25
comptime SHADOWS = 26  # Integer: 1 the lamp's shadows and the mirrored street, 0 a device that is slow.
comptime STRETCH = 27  # How many times slower the search is shown; of others at work, how fast their light goes.
comptime OVER = 28  # Integer: the rows of words over the picture's top, and over its foot; they begin the letters.
comptime UNDER = 29
comptime OPEN = 30  # Integer: 1 while a file is open at the foot, the picture dark under it.
comptime BEAMS = 31  # Integer: how many are at work in the city; then what is lit is what they read and wrote.
comptime BEAM = 8  # One's words: its place, its column's height, its colour, its strength.
comptime MOST_BEAMS = 16
comptime BEAMS_AT = 32
comptime BAR_HIGH = 160  # Integer: the rows at the very foot that are the time's, 0 none; what is after
comptime BAR_AT = 161  # this column has not been.
comptime MAP = 162  # Integers: the small map's side in pixels (0: none), and its left and top.
comptime MAP_X = 163
comptime MAP_Y = 164
comptime TRAILS = 165  # Integer: 1 while there are trails, from TRAILS_AT on: a word for each tile of the screen, the place of
# its list in the head shifted by 8 and the trails' pieces in it; the lists, each a piece's place; the pieces.
comptime MAP_AT = 166  # Where the eye looks at on the map, across and along, and how far it sees, of 1.
comptime TILE = 32
comptime BAR_WORDS = 169  # Integer: of the time's rows the last, its hours: as light before as after.
comptime PIECE = 10  # A straight piece of a trail: both its ends on the screen and one through their depth, its light, and how thin it is.
comptime LIST = 170  # Integers: a list's left, top, width and height, dark under its words.
comptime MARKS = 174  # Integer: how many files stay lit from MARKS_AT on, each its number plus one: those opened for an answer, in
comptime MARK_INK = 176  # this colour.
comptime CALM = 179  # How bright a flash is, of 1: less while many are.
comptime MARKS_AT = 180
comptime MOST_MARKS = 12
comptime HEAD = 192
comptime MOST_SIGNS = 32
comptime TRAILS_AT = HEAD + MOST_SIGNS * 8
comptime LABEL = 8  # A sign's words, integers of the screen: left, top, width, height, its letters' place, its pole's foot, its strength of 255, its colour (0: yellow).


@fieldwise_init
struct Hit(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var t: Float32
    var word: UInt32  # The grid's: its file and its height.
    var side: Int32  # 0 a roof, 1 a wall across x, 2 one across z.


@always_inline
def number(words: ReadWords, at: Int) -> Float32:
    return bitcast[DType.float32](words.unsafe_offset(at)[])


@always_inline
def whole(words: ReadWords, at: Int) -> Int:
    return Int(words.unsafe_offset(at)[])


@always_inline
def vector(words: ReadWords, at: Int) -> Vec:
    return vec(number(words, at), number(words, at + 1), number(words, at + 2))


@always_inline
def level_at(side: Int, level: Int) -> Int:
    """Where the heights' halves of a level begin."""
    var w = side >> level
    return 4 * (side * side - w * w) // 3


@always_inline
def trace(grid: ReadWords, side: Int, levels: Int, o: Vec, d: Vec, far: Float32, steps: Int) -> Hit:
    """Where the ray from O along D first meets the city, t NOWHERE when it does not before FAR."""
    var n = Float32(side)
    var ix = 1 / (d.x if abs(d.x) > 1e-7 else Float32(1e-7))
    var iz = 1 / (d.z if abs(d.z) > 1e-7 else Float32(1e-7))
    var x0 = min((0 - o.x) * ix, (n - o.x) * ix)
    var x1 = max((0 - o.x) * ix, (n - o.x) * ix)
    var z0 = min((0 - o.z) * iz, (n - o.z) * iz)
    var z1 = max((0 - o.z) * iz, (n - o.z) * iz)
    var t = max(max(x0, z0), Float32(0))
    var end = min(min(x1, z1), far)
    var side_met: Int32 = 1 if x0 > z0 else 2
    var level = min(levels, 6)
    for _ in range(steps):
        if t >= end:
            break
        var wide = Float32(1 << level)
        var inside = t + 0.0008 * wide + 0.0004 + t * 2e-7
        var px = o.x + d.x * inside
        var pz = o.z + d.z * inside
        var cx = Int(floor(px / wide))
        var cz = Int(floor(pz / wide))
        var w = side >> level
        if cx < 0 or cz < 0 or cx >= w or cz >= w:
            break
        var tx = (Float32(cx + (1 if ix > 0 else 0)) * wide - o.x) * ix
        var tz = (Float32(cz + (1 if iz > 0 else 0)) * wide - o.z) * iz
        var leave = max(min(tx, tz), inside)
        var word = grid.unsafe_offset(level_at(side, level) + cz * w + cx)[]
        var tall = Float32(Int(word >> 20 if level == 0 else word)) * (1.0 / 16.0)
        var here = o.y + d.y * t
        if min(here, o.y + d.y * leave) > tall:
            t = leave
            side_met = 1 if tx < tz else 2
            if level < 6 and level < levels:
                level += 1
        elif level > 0:
            level -= 1
        elif here <= tall + 0.0005:
            return Hit(t, word, side_met)
        else:
            return Hit((tall - o.y) / d.y, word, 0)
    return Hit(NOWHERE, 0, 0)


@always_inline
def _hash(n: UInt32) -> Float32:
    var x = n * 747796405 + 2891336453
    x = ((x >> ((x >> 28) + 4)) ^ x) * 277803737
    return Float32(Int((x >> 22) ^ x) & 0xFFFFFF) * (1.0 / 16777216.0)


@always_inline
def worked(states: ReadWords, file: Int, now: Float32, haste: Float32, calm: Float32) -> Vec:
    """What a file shines with where others work: cool as it was read, warm where it was written. It flashes for a few seconds, the
    less the more do; what stays is dim, so that what has just come is what shines."""
    var at = number(states, file * 2)
    if at <= 0 or at > now:
        return vec(0, 0, 0)
    var age = now - at
    if whole(states, file * 2 + 1) > 0:
        return vec(1.0, 0.60, 0.09) * (0.04 + 0.26 * exp(-age * haste * 0.045) + 1.5 * calm * exp(-age * 0.9))
    return vec(0.35, 0.68, 1.0) * (0.13 * exp(-age * haste * 0.05) + 1.2 * calm * exp(-age * 1.1))


def shine(states: ReadWords, file: Int, now: Float32, stretch: Float32) -> Vec:
    """What a file shines with: a flash as it is read, embers after, and its own light if the text is in it."""
    var read = number(states, file * 2)
    if read <= 0 or read > now:
        return vec(0, 0, 0)
    var age = (now - read) * stretch
    var light = vec(0.42, 0.72, 1.0) * (0.34 * exp(-age * 12)) + vec(0.95, 0.30, 0.055) * (0.13 * exp(-age * 1.1))
    var count = whole(states, file * 2 + 1)
    if count > 0:
        var much = min(1 + 0.35 * sqrt(Float32(count)), Float32(4))
        light += vec(1.0, 0.66, 0.10) * (much * (1.9 + 2.6 * exp(-age * 3)))
    return light


@always_inline
def marked(head: ReadWords, file: Int) -> Vec:
    """What a file shines with for having been opened for an answer; FILE its number plus one."""
    for i in range(whole(head, MARKS)):
        if whole(head, MARKS_AT + i) == file:
            return vector(head, MARK_INK) * 0.42
    return vec(0, 0, 0)


def gather[width: Int](x: Int, y: Int, glow: Words, grid: ReadWords, states: ReadWords, head: ReadWords):
    """The light over a patch of the ground: three floats a patch."""
    var side = whole(head, SIDE)
    var now = number(head, NOW)
    var each = side // GLOW_SIDE
    var sum = vec(0, 0, 0)
    var step = max(each // 4, 1)
    var count = 0
    for v in range(0, each, step):
        for u in range(0, each, step):
            var file = grid.unsafe_offset((y * each + v) * side + x * each + u)[] & FILE_MASK
            count += 1
            if file != 0:
                var one = shine(states, Int(file) - 1, now, number(head, STRETCH)) if whole(head, BEAMS) == 0 else worked(states, Int(file) - 1, now, number(head, STRETCH), number(head, CALM)) + marked(head, Int(file))
                sum += one * (1 + 1.6 * max(one.x - one.z, Float32(0)))  # What is found lights more than its roof.
    # Whoever works there lights the streets about.
    var ground = vec(0, 0, 0)
    for i in range(whole(head, BEAMS)):
        var beam = BEAMS_AT + i * BEAM
        var dx = number(head, beam) - (Float32(x) + 0.5) * Float32(each)
        var dz = number(head, beam + 2) - (Float32(y) + 0.5) * Float32(each)
        ground += vector(head, beam + 4) * (number(head, beam + 7) * 3.0 * exp(-(dx * dx + dz * dz) * 0.004))
    var at = (y * GLOW_SIDE + x) * 3
    comptime for i in range(3):
        glow.unsafe_offset(at + i)[] = bitcast[DType.uint32](min(sum[i] / Float32(count), Float32(0.9)) + ground[i])


@always_inline
def glow_at(level: Int) -> Int:
    var w = GLOW_SIDE >> level
    return 4 * (GLOW_SIDE * GLOW_SIDE - w * w) // 3


def halve[width: Int](x: Int, y: Int, glow: Words, level: Int32):
    """A level of the light from the one under it, each patch from the sixteen about it: smooth."""
    var wide = GLOW_SIDE >> (Int(level) - 1)
    var from_at = glow_at(Int(level) - 1)
    var sum = vec(0, 0, 0)
    comptime for v in range(4):
        comptime for u in range(4):
            var weight: Float32 = Float32(3 if u == 1 or u == 2 else 1) * Float32(3 if v == 1 or v == 2 else 1)
            var at = from_at + (y * 2 + v - 1).clamp(0, wide - 1) * wide + (x * 2 + u - 1).clamp(0, wide - 1)
            sum += vector(ReadWords(unsafe_from_address=Int(glow)), at * 3) * weight
    var to = (glow_at(Int(level)) + y * (wide // 2) + x) * 3
    comptime for i in range(3):
        glow.unsafe_offset(to + i)[] = bitcast[DType.uint32](sum[i] * (1.0 / 64.0))


@always_inline
def light(glow: ReadWords, level: Int, u: Float32, v: Float32) -> Vec:
    """The ground's light about U, V (0 to 1), between the four patches there."""
    var w = GLOW_SIDE >> level
    var fx = (u * Float32(w) - 0.5).clamp(0, Float32(w) - 1.001)
    var fy = (v * Float32(w) - 0.5).clamp(0, Float32(w) - 1.001)
    var x = Int(fx)
    var y = Int(fy)
    var tx = fx - Float32(x)
    var ty = fy - Float32(y)
    var at = glow_at(level) + y * w + x
    return (vector(glow, at * 3) * (1 - tx) + vector(glow, (at + 1) * 3) * tx) * (1 - ty) + (
        vector(glow, (at + w) * 3) * (1 - tx) + vector(glow, (at + w + 1) * 3) * tx
    ) * ty


@always_inline
def tall_at(grid: ReadWords, side: Int, level: Int, x: Float32, z: Float32) -> Float32:
    var w = side >> level
    var cx = Int(x) >> level
    var cz = Int(z) >> level
    if x < 0 or z < 0 or cx >= w or cz >= w:
        return 0
    return Float32(Int(grid.unsafe_offset(level_at(side, level) + cz * w + cx)[])) * (1.0 / 16.0)


@always_inline
def surface(grid: ReadWords, states: ReadWords, glow: ReadWords, head: ReadWords, p: Vec, d: Vec, met: Hit, pixel: Float32, shadows: Bool) -> Vec:
    """The light that leaves the city at P toward the eye."""
    var side = whole(head, SIDE)
    var levels = whole(head, LEVELS)
    var n = Float32(side)
    var file = Int(met.word & FILE_MASK)
    var tall = Float32(Int(met.word >> 20)) * (1.0 / 16.0)
    var normal = vec(0, 1, 0)
    if met.side == 1:
        normal = vec(Float32(-1 if d.x > 0 else 1), 0, 0)
    elif met.side == 2:
        normal = vec(0, 0, Float32(-1 if d.z > 0 else 1))
    var own = vec(0.030, 0.032, 0.037)  # A street.
    var gilt: Float32 = 0
    var around = vec(1, 1, 1)
    var shining = vec(0, 0, 0)
    var edge: Float32 = 0
    if file != 0:
        var grain = _hash(UInt32(file))
        own = vec(0.044, 0.047, 0.056) * (0.45 + 1.1 * grain * grain)
        shining = (shine(states, file - 1, number(head, NOW), number(head, STRETCH)) if whole(head, BEAMS) == 0 else worked(states, file - 1, number(head, NOW), number(head, STRETCH), number(head, CALM)) + marked(head, file))
        # Its edge, a third of a cell wide: beside it stands something else.
        var a = vec(p.x, 0, p.z) - normal * 0.05
        var reach = max(Float32(0.16), pixel * 0.7)
        var fx = a.x - floor(a.x)
        var fz = a.z - floor(a.z)
        var x = Int(a.x)
        var z = Int(a.z)

        @always_inline
        def other(dx: Int, dz: Int) {imm} -> Bool:
            var u = (x + dx).clamp(0, side - 1)
            var v = (z + dz).clamp(0, side - 1)
            return Int(grid.unsafe_offset(v * side + u)[] & FILE_MASK) != file

        if met.side == 0:
            if (fx < reach and other(-1, 0)) or (fx > 1 - reach and other(1, 0)) or (fz < reach and other(0, -1)) or (fz > 1 - reach and other(0, 1)):
                edge = 1
        elif tall - p.y < reach:
            edge = 1
        edge *= (1 - pixel * 0.55).clamp(0, 1)
        if met.side != 0:
            # Its lines of text: a floor each.
            var row = p.y * 1.6
            var f = row - floor(row)
            var lines = Float32(1) if f > 0.62 else Float32(0)
            var many = (1 - pixel * 1.1).clamp(0, 1)
            own = own * (0.55 + 0.45 * (lines * many + 0.38 * (1 - many)))
            shining = shining * (0.35 + 0.65 * (lines * many + 0.38 * (1 - many)))
        if file == whole(head, CHOSEN):
            # Chosen: its own colour, never so bright that its floors and edges are lost, and a gold edge.
            own = own * 2.5
            shining = shining * min(Float32(0.34) / max(max(max(shining.x, shining.y), shining.z), Float32(1e-4)), Float32(1)) + vec(0.055, 0.046, 0.026) * (0.4 + shining.y)
            around = around * 0.35
            gilt = edge
    # The sky, less where higher things stand about; the lamp, low and to the left; the ground's light.
    var open: Float32 = 1
    comptime for level in range(2, 6):
        var out = Float32(1 << level) * 0.75
        var q = p + normal * out
        var above = tall_at(grid, side, level, q.x, q.z) - p.y - (0 if met.side == 0 else out * 0.5)
        open *= 1 - 0.28 * (above / (out * 1.6)).clamp(0, 1)
    var lamp = unit(vec(-0.62, 0.50, -0.42))
    var facing = max(dot(normal, lamp), Float32(0))
    if facing > 0 and shadows:
        var clear = trace(grid, side, levels, p + normal * 0.03, lamp, 400, 72)
        if clear.t < NOWHERE:
            facing = 0
    var sky = vec(0.42, 0.52, 0.75) * (0.16 + 0.14 * normal.y) * open
    var u = p.x / n
    var v = p.z / n
    var ground = exp(-max(p.y - 6, 0) * 0.030) if met.side != 0 else exp(-max(p.y - 14, 0) * 0.05)
    around = scaled(around, light(glow, 0, u + normal.x * 0.003, v + normal.z * 0.003) * 1.2 + light(glow, 1, u + normal.x * 0.005, v + normal.z * 0.005) * 1.5 + light(glow, 2, u + normal.x * 0.009, v + normal.z * 0.009) * 1.3 + light(glow, 3, u, v) * 0.8 + light(glow, 4, u, v) * 0.5)
    var lit = sky + vec(1.0, 0.93, 0.80) * (facing * 1.15) + around * (ground * Float32(3.0 if met.side != 0 else 1.7) * open)
    var back = unit(lamp - d)
    var gloss = max(dot(normal, back), Float32(0))
    gloss = gloss * gloss * gloss * gloss
    gloss = gloss * gloss * gloss * gloss
    return own * lit * 1.7 + shining + vec(1.0, 0.93, 0.80) * (facing * gloss * 0.10) + (vec(0.045, 0.050, 0.060) + shining * 0.9 + around * 0.16) * edge + vec(1.0, 0.72, 0.22) * (gilt * 0.8)


@always_inline
def scaled(a: Vec, b: Vec) -> Vec:
    return vec(a.x * b.x, a.y * b.y, a.z * b.z)


@always_inline
def _beyond(d: Vec) -> Vec:
    """What is behind the city: a night sky, a little light at its rim."""
    var up = max(d.y, Float32(0))
    return vec(0.0040, 0.0048, 0.0075) + vec(0.020, 0.024, 0.036) * exp(-up * 9)


def draw[width: Int](x: Int, y: Int, screen: Words, held: Words, grid: ReadWords, states: ReadWords, glow: ReadWords, letters: ReadWords, head: ReadWords):
    """The picture at X, Y: HELD keeps its light over frames, SCREEN is what is shown."""
    var w = whole(head, WIDTH)
    var h = whole(head, HEIGHT)
    if x >= w or y >= h:
        return
    var side = whole(head, SIDE)
    var levels = whole(head, LEVELS)
    var frame = whole(head, FRAME)
    var n = Float32(side)
    var seed = UInt32(y * w + x) * 2 + UInt32(frame) * 9781
    var jx = _hash(seed)
    var jy = _hash(seed + 1)
    var eye = vector(head, EYE)
    var right = vector(head, EYE + 4)
    var up = vector(head, EYE + 8)
    var forward = vector(head, EYE + 12)
    var focal = number(head, FOCAL)
    var d = unit(forward * focal + right * (Float32(x) + jx - Float32(w) / 2 - number(head, ASIDE)) + up * (Float32(h) / 2 - Float32(y) - jy - number(head, ABOVE)))
    focal = abs(focal)
    var shadows = whole(head, SHADOWS) != 0
    var alone = whole(head, ALONE) != 0
    var met = trace(grid, side, levels, eye, d, NOWHERE, 320)
    var colour = _beyond(d) if not alone else vec(0, 0, 0)
    var t = met.t
    if t < NOWHERE:
        var p = eye + d * t
        var pixel = t / focal
        colour = surface(grid, states, glow, head, p, d, met, pixel, shadows)
        # Streets and roofs mirror a little, the more the flatter the eye looks.
        if met.side == 0 and shadows:
            var flat = 1 - max(-d.y, Float32(0))
            var much = 0.04 + 0.5 * flat * flat * flat * flat
            var m = vec(d.x, -d.y, d.z)
            var seen = trace(grid, side, levels, p + vec(0, 0.02, 0), m, 260, 90)
            var other = _beyond(m)
            if seen.t < NOWHERE:
                other = surface(grid, states, glow, head, p + m * seen.t, m, seen, pixel + seen.t / focal, False) * exp(-seen.t * 0.012)
            colour += other * much
    elif not alone:
        # The ground beyond the city, a dark mirror of its glow.
        if d.y < -1e-4:
            t = -eye.y / d.y
            var p = eye + d * t
            var dx = max(max(-p.x, p.x - n), Float32(0))
            var dz = max(max(-p.z, p.z - n), Float32(0))
            var away = sqrt(dx * dx + dz * dz)
            var from_city = light(glow, 5, p.x / n, p.z / n) * (1.2 * exp(-away * 0.012))
            colour = (vec(0.0050, 0.0055, 0.0075) + from_city * 0.06) * exp(-t * 0.00012) + _beyond(d) * 0.25
            if shadows:
                var m = vec(d.x, -d.y, d.z)
                var seen = trace(grid, side, levels, p + vec(0, 0.02, 0), m, 900, 90)
                if seen.t < NOWHERE:
                    colour += surface(grid, states, glow, head, p + m * seen.t, m, seen, (t + seen.t) / focal, False) * (0.22 * exp(-seen.t * 0.006))
    # The haze over the city, lit from under: it lies thick at the streets.
    var end = min(t, n * 3)
    var top: Float32 = 90
    var enter: Float32 = 0
    if eye.y > top:
        enter = (top - eye.y) / min(d.y, Float32(-1e-4))
    var haze = vec(0, 0, 0)
    if enter < end:
        var stride = (end - enter) / 12
        for i in range(12):
            var p = eye + d * (enter + (Float32(i) + jx) * stride)
            var u = p.x / n
            var v = p.z / n
            if u < 0 or v < 0 or u > 1 or v > 1 or p.y < 0:
                continue
            haze += (light(glow, 2, u, v) * exp(-p.y * 0.045) + light(glow, 4, u, v) * (0.5 * exp(-p.y * 0.020))) * min(stride, Float32(60))
        colour += haze * 0.0026
    colour = colour * exp(-min(t, n * 3) * 0.00010)
    # The columns of light over those at work.
    for i in range(whole(head, BEAMS)):
        var beam = BEAMS_AT + i * BEAM
        var foot = vector(head, beam)
        var flat = d.x * d.x + d.z * d.z
        var along = ((foot.x - eye.x) * d.x + (foot.z - eye.z) * d.z) / max(flat, Float32(1e-6))
        if along <= 0 or along > t + 2:
            continue
        var p = eye + d * along
        var gone = (p.x - foot.x) * (p.x - foot.x) + (p.z - foot.z) * (p.z - foot.z)
        var up_by = (p.y - foot.y) / number(head, beam + 3)
        if up_by < 0 or up_by > 1:
            continue
        var thin = max(along * abs(dot(d, forward)) / focal * 1.6, Float32(0.8))
        var much = number(head, beam + 7) * (1 - up_by * 0.75) * (3.4 * exp(-gone / (thin * thin)) + 0.34 * exp(-sqrt(gone) * 0.22))
        colour += vector(head, beam + 4) * much
    # The ways between the files they were at, over the roofs.
    if whole(head, TRAILS) == 1:
        var tile = whole(head, TRAILS_AT + (y // TILE) * ((w + TILE - 1) // TILE) + x // TILE)
        var deep = t * dot(d, forward)
        for i in range(tile & 255):
            var piece = whole(head, (tile >> 8) + i)
            var ax = number(head, piece)
            var ay = number(head, piece + 1)
            var bx = number(head, piece + 3) - ax
            var by = number(head, piece + 4) - ay
            var px = Float32(x) + jx - ax
            var py = Float32(y) + jy - ay
            var on = ((px * bx + py * by) / max(bx * bx + by * by, Float32(1e-4))).clamp(0, 1)
            var gx = px - bx * on
            var gy = py - by * on
            var gone = gx * gx + gy * gy
            var here = 1 / max(number(head, piece + 2) + (number(head, piece + 5) - number(head, piece + 2)) * on, Float32(1e-6))
            var much = 0.95 * exp(-gone * number(head, piece + 9)) + 0.07 * exp(-gone * 0.020)
            colour += vector(head, piece + 6) * (much * Float32(1.0 if here < deep else 0.12))
    # Kept over frames: still, the picture grows smooth; moving, it follows at once.
    var keep = number(head, KEEP)
    var at = (y * w + x) * 3
    var soft = colour
    comptime for i in range(3):
        var c = min(colour[i], Float32(12))
        soft[i] = c + (bitcast[DType.float32](held.unsafe_offset(at + i)[]) - c) * keep if keep > 0 else c
        held.unsafe_offset(at + i)[] = bitcast[DType.uint32](soft[i])
    # A film's curve, the corners darker, a grain that hides the steps of eight bits.
    var cx = Float32(x) / Float32(w) - 0.5
    var cy = Float32(y) / Float32(h) - 0.5
    var shade = 1 - 0.75 * (cx * cx + cy * cy) if not alone else Float32(1)
    var out: UInt32 = 0xFF000000
    var brightest = 0
    comptime for i in range(3):
        var c = soft[i] * shade * 1.25
        c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14)
        var byte = Int((sqrt(c.clamp(0, 1)) * 255 + jy).clamp(0, 255))
        out |= UInt32(byte) << UInt32(8 * i)
        brightest = max(brightest, byte)
    # The whole city small, from above.
    var small = whole(head, MAP)
    var mx = x - whole(head, MAP_X)
    var my = y - whole(head, MAP_Y)
    if small > 0 and mx >= 0 and my >= 0 and mx < small and my < small:
        var u = (Float32(mx) + 0.5) / Float32(small)
        var v = (Float32(my) + 0.5) / Float32(small)
        var word = grid.unsafe_offset(Int(v * n) * side + Int(u * n))[]
        var file = Int(word & FILE_MASK)
        var c = vec(0.010, 0.011, 0.014)
        if file != 0:
            var grain = _hash(UInt32(file))
            c = vec(0.045, 0.048, 0.056) * (0.5 + grain)
            var shines = shine(states, file - 1, number(head, NOW), number(head, STRETCH)) if whole(head, BEAMS) == 0 else worked(states, file - 1, number(head, NOW), number(head, STRETCH), number(head, CALM))
            c += shines * 0.8
        for i in range(whole(head, BEAMS)):
            var beam = BEAMS_AT + i * BEAM
            var ax = (number(head, beam) / n - u) * Float32(small)
            var ay = (number(head, beam + 2) / n - v) * Float32(small)
            if ax * ax + ay * ay < 9:
                c = vector(head, beam + 4) * 1.5
        # Where the eye is: a ring about what it looks at.
        var ax = u - number(head, MAP_AT)
        var ay = v - number(head, MAP_AT + 1)
        if abs(sqrt(ax * ax + ay * ay) - number(head, MAP_AT + 2)) * Float32(small) < 0.9:
            c = vec(0.9, 0.62, 0.10)
        if mx == 0 or my == 0 or mx == small - 1 or my == small - 1:
            c = vec(0.10, 0.10, 0.11)
        out = 0xFF000000
        comptime for i in range(3):
            out |= UInt32(Int(sqrt(c[i].clamp(0, 1)) * 255)) << UInt32(8 * i)
    # The folders' signs, each on a pole that stands in its folder.
    var signed = False
    for i in range(whole(head, LABELS)):
        var sign = HEAD + i * LABEL
        var sx = x - whole(head, sign)
        var sy = y - whole(head, sign + 1)
        var wide = whole(head, sign + 2)
        var high = whole(head, sign + 3)
        var strength = whole(head, sign + 6)
        if sx < 0 or sx >= wide or sy < 0:
            continue
        var ink = 0
        var plate = 0
        if sy < high:
            ink = Int(letters.unsafe_offset(whole(head, sign + 4) + sy * wide + sx)[] & 0xFF) * strength // 255
            plate = 150 * strength // 255
        elif sx == wide // 2 and y < whole(head, sign + 5):
            ink = 110 * strength // 255
        if ink + plate == 0:
            continue
        var mixed: UInt32 = 0xFF000000
        comptime for c in range(3):
            var under = Int((out >> UInt32(8 * c)) & 0xFF) * (255 - plate) // 255
            var colour_of = Int((UInt32(whole(head, sign + 7) if whole(head, sign + 7) != 0 else 0x5CD4F2) >> UInt32(8 * c)) & 0xFF)
            mixed |= UInt32((under * (255 - ink) + colour_of * ink) // 255) << UInt32(8 * c)
        out = mixed
        signed = True
        if sy < high:
            break  # Nothing over a sign.
    # The words over it.
    if alone and met.t >= NOWHERE and not signed:
        # The haze alone is as thick as it is bright.
        out = (out & 0xFFFFFF) | UInt32(brightest) << 24
    var over = whole(head, OVER)
    var foot = whole(head, UNDER)
    if whole(head, OPEN) == 1 and y >= h - foot:
        out = 0xFF000000 | ((out >> 3) & 0x1F1F1F)
    var row = y if y < over else (y - (h - foot) + over if y >= h - foot else -1)
    if x >= whole(head, LIST) and y >= whole(head, LIST + 1) and x < whole(head, LIST) + whole(head, LIST + 2) and y < whole(head, LIST + 1) + whole(head, LIST + 3):
        out = 0xFF000000 | ((out >> 2) & 0x3F3F3F)
    var bar = whole(head, BAR_HIGH)
    if bar > 0 and y >= h - bar:
        out = 0xFF000000 | ((out >> 2) & 0x3F3F3F)
    if row >= 0:
        var ink = letters.unsafe_offset(row * w + x)[]
        if bar > 0 and y >= h - bar:
            var past = Float32(x) - number(head, BAR_AT)
            if abs(past) < 1:
                ink = 0xFFFFFFFF
            elif past > 0 and y < h - whole(head, BAR_WORDS):
                ink = (ink >> 2) & 0x3F3F3F  # Still to come.
        var much = max(max(Int(ink & 0xFF), Int((ink >> 8) & 0xFF)), Int((ink >> 16) & 0xFF))
        if much > 0:
            var words = UInt32(max(Int(out >> 24), much)) << 24
            comptime for i in range(3):
                var under = Int((out >> UInt32(8 * i)) & 0xFF)
                words |= UInt32(under * (255 - much) // 255 + Int((ink >> UInt32(8 * i)) & 0xFF)) << UInt32(8 * i)
            out = words
    screen.unsafe_offset(y * w + x)[] = out
