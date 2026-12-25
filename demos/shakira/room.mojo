"""The room's kernels: a pixel is a ray from the eye, met with the windows and the floor, and the
windows again in the floor. And the halves of a window's picture, which what is far, tilted or out
of focus is read from."""

from std.math import floor, sin, sqrt
from std.memory import bitcast

from sheet import (
    LIGHTS, MODEL, NESTED, SMALL, TO_SHELL, TO_SKY, Arrival, Entry, entered,
    APERTURE, CENTRE, COUNT, DEPTH, COARSE, EYE, FLOOR, FOCAL, FOCUS, GLOW, HALF_H, HALF_W, HEAD, HEIGHT, HEIGHTS, HIGH, LABEL, LABEL_H,
    LABEL_LEVELS, LABEL_W, LAMP, LEVELS, LIT, MATERIAL, GLASS, NOWHERE, OBJECT, PIXELS, SCALE, SEEN, SHEET, STRIP, TIME, WIDE, WIDTH, REACH, ACROSS, RISE, SHARDED, SIDES, FRONT, REAR, ROOF, DAY, HERE, HOUSED, POINTED, ROOM, OUTSIDE,
    TO_ROOM, TO_WALL, TO_WATER, arrive, border, height, hit, number, vector, whole,
)
from space import Vec, atan, cross, dot, exp, length, log2, unit, vec
from tina.device import ReadWords, Words

comptime ACCENT = Vec(0.89, 0.66, 0.107)  # f2d45c, as light.
comptime DESK = Vec(0.0135, 0.0135, 0.0145)  # A flat desktop's ground.
comptime GLOOM = Vec(0.0045, 0.0045, 0.0055)
comptime MOON = Vec(-0.3230, 0.1850, -0.9281)  # Where it stands, seen from the room, and the evening's sun.
comptime SUNLIGHT = Vec(1.0, 0.56, 0.24)
comptime HEARTH: Float32 = 0.46  # Half the hearth's length, in the walls' distance.
comptime BULB = Vec(1.0, 0.64, 0.30)  # The light along the ceiling.
comptime MOONLIGHT = Vec(0.62, 0.72, 0.95)


@always_inline
def _texel(pixels: ReadWords, at: Int) -> Vec:
    """A pixel as light: its square, near enough to sRGB's curve and cheap."""
    var p = pixels.unsafe_offset(at)[]
    var c = vec(Float32(Int(p & 0xFF)), Float32(Int((p >> 8) & 0xFF)), Float32(Int((p >> 16) & 0xFF))) * (1.0 / 255.0)
    return c * c


@always_inline
def _word(c: Vec) -> UInt32:
    var r = UInt32(Int(sqrt(c[0].clamp(0, 1)) * 255 + 0.5))
    var g = UInt32(Int(sqrt(c[1].clamp(0, 1)) * 255 + 0.5))
    var b = UInt32(Int(sqrt(c[2].clamp(0, 1)) * 255 + 0.5))
    return r | (g << 8) | (b << 16) | 0xFF000000


@always_inline
def _smooth(a: Float32, b: Float32, x: Float32) -> Float32:
    var t = ((x - a) / (b - a)).clamp(0, 1)
    return t * t * (3 - 2 * t)


@always_inline
def _between(pixels: ReadWords, at: Int, w: Int, h: Int, x: Float32, y: Float32) -> Vec:
    """The picture at X, Y (in its pixels), between the four around it."""
    var fx = (x - 0.5).clamp(0, Float32(w - 1))
    var fy = (y - 0.5).clamp(0, Float32(h - 1))
    var ix = Int(fx)
    var iy = Int(fy)
    var tx = fx - Float32(ix)
    var ty = fy - Float32(iy)
    var jx = min(ix + 1, w - 1)
    var row = at + iy * w
    var under = at + min(iy + 1, h - 1) * w
    var above = _texel(pixels, row + ix) * (1 - tx) + _texel(pixels, row + jx) * tx
    var below = _texel(pixels, under + ix) * (1 - tx) + _texel(pixels, under + jx) * tx
    return above * (1 - ty) + below * ty


@always_inline
def _soft(pixels: ReadWords, at: Int, w: Int, h: Int, x: Float32, y: Float32) -> Vec:
    """The picture at X, Y, weighed over the nine around it: a small one drawn large stays smooth."""
    var fx = (x - 0.5).clamp(0, Float32(w - 1))
    var fy = (y - 0.5).clamp(0, Float32(h - 1))
    var ix = Int(fx + 0.5)
    var iy = Int(fy + 0.5)
    var tx = fx - Float32(ix)
    var ty = fy - Float32(iy)
    var wx = vec(0.5 * (0.5 - tx) * (0.5 - tx), 0.75 - tx * tx, 0.5 * (0.5 + tx) * (0.5 + tx))
    var wy = vec(0.5 * (0.5 - ty) * (0.5 - ty), 0.75 - ty * ty, 0.5 * (0.5 + ty) * (0.5 + ty))
    var left = max(ix - 1, 0)
    var right = min(ix + 1, w - 1)
    var sum = vec(0, 0, 0)
    comptime for j in range(3):
        var row = at + (iy + j - 1).clamp(0, h - 1) * w
        sum += (_texel(pixels, row + left) * wx[0] + _texel(pixels, row + ix) * wx[1] + _texel(pixels, row + right) * wx[2]) * wy[j]
    return sum


@always_inline
def picture(scene: ReadWords, pixels: ReadWords, sheet: Int, u: Float32, v: Float32, spread: Float32) -> Vec:
    """The window's picture at U, V (0 to 1), a spot SPREAD of its pixels wide."""
    return halved(pixels, whole(scene, sheet + PIXELS), whole(scene, sheet + WIDE), whole(scene, sheet + HIGH), whole(scene, sheet + LEVELS), u, v, spread)


@always_inline
def strip_of(scene: ReadWords, pixels: ReadWords, sheet: Int, u: Float32, v: Float32, spread: Float32) -> Vec:
    """The window's strip, with its title, as `picture`."""
    return halved(pixels, whole(scene, sheet + LABEL), whole(scene, sheet + LABEL_W), whole(scene, sheet + LABEL_H), LABEL_LEVELS, u, v, spread)


@always_inline
def halved(pixels: ReadWords, place: Int, wide: Int, high: Int, levels: Int, u: Float32, v: Float32, spread: Float32) -> Vec:
    """What stands at PLACE with its halves after it: between the two whose pixels are nearest the spot's size."""
    var at = place
    var w = wide
    var h = high
    var level = log2(max(spread, Float32(1))).clamp(0, Float32(levels - 1))
    var first = Int(level)
    for _ in range(first):
        at += w * h
        w = (w + 1) // 2
        h = (h + 1) // 2
    if first == 0 and spread < 1.1:
        return _between(pixels, at, w, h, u * Float32(w), v * Float32(h))
    var part = level - Float32(first)
    var c = vec(0, 0, 0)
    for n in range(2 if part > 0.01 else 1):
        c += _soft(pixels, at, w, h, u * Float32(w), v * Float32(h)) * (part if n == 1 else 1 - part)
        at += w * h
        w = (w + 1) // 2
        h = (h + 1) // 2
    return c


@always_inline
def clear(scene: ReadWords, pixels: ReadWords, sheet: Int, u: Float32, v: Float32, spread: Float32) -> Float32:
    """How much an object's picture covers at U, V: 0 where it is clear."""
    var at = whole(scene, sheet + PIXELS)
    var w = whole(scene, sheet + WIDE)
    var h = whole(scene, sheet + HIGH)
    for _ in range(Int(log2(max(spread, Float32(1))).clamp(0, Float32(whole(scene, sheet + LEVELS) - 1)) + 0.5)):
        at += w * h
        w = (w + 1) // 2
        h = (h + 1) // 2
    var fx = (u * Float32(w) - 0.5).clamp(0, Float32(w - 1))
    var fy = (v * Float32(h) - 0.5).clamp(0, Float32(h - 1))
    var ix = Int(fx)
    var iy = Int(fy)
    var tx = fx - Float32(ix)
    var ty = fy - Float32(iy)
    var jx = min(ix + 1, w - 1)
    var row = at + iy * w
    var under = at + min(iy + 1, h - 1) * w
    var a = Float32(Int(pixels.unsafe_offset(row + ix)[] >> 24)) * (1 - tx) + Float32(Int(pixels.unsafe_offset(row + jx)[] >> 24)) * tx
    var b = Float32(Int(pixels.unsafe_offset(under + ix)[] >> 24)) * (1 - tx) + Float32(Int(pixels.unsafe_offset(under + jx)[] >> 24)) * tx
    return (a * (1 - ty) + b * ty) / 255


def halve[width: Int](x: Int, y: Int, pixels: Words, source: Int32, target: Int32, w: Int32, h: Int32):
    """A picture's next half: sixteen pixels of the one before weighed for each, so that a small one
    drawn large shows no squares."""
    var half = (Int(w) + 1) // 2
    comptime for lane in range(width):
        var sum = vec(0, 0, 0)
        var covers: Float32 = 0
        comptime for j in range(4):
            var row = Int(source) + (y * 2 + j - 1).clamp(0, Int(h) - 1) * Int(w)
            comptime for i in range(4):
                comptime weight = Float32((3 if i == 1 or i == 2 else 1) * (3 if j == 1 or j == 2 else 1)) / 64.0
                var p = pixels.unsafe_offset(row + ((x + lane) * 2 + i - 1).clamp(0, Int(w) - 1))[]
                var c = vec(Float32(Int(p & 0xFF)), Float32(Int((p >> 8) & 0xFF)), Float32(Int((p >> 16) & 0xFF))) * (1.0 / 255.0)
                sum += c * c * weight
                covers += Float32(Int(p >> 24)) * weight
        pixels.unsafe_offset(Int(target) + y * half + x + lane)[] = (_word(sum) & 0xFFFFFF) | (UInt32(Int(covers + 0.5)) << 24)


@always_inline
def air(scene: ReadWords, ray: Vec) -> Vec:
    """What a ray that meets nothing sees: dark, with a low warm light far behind the horizon."""
    var up = ray[1]
    var low = exp(-abs(up) * 16) * 0.044
    var wide = exp(-abs(up) * 3.2) * 0.005
    var side = ray[0] - number(scene, LAMP) * 0.35
    var warm = exp(-side * side * 3.2)
    return GLOOM + ACCENT * (low * (0.25 + 0.75 * warm)) + Vec(0.55, 0.6, 0.85) * wide


@always_inline
def lamp(scene: ReadWords, ray: Vec) -> Float32:
    """The long soft lamp hung over and behind the eye, as a window's face mirrors it."""
    if ray[2] < 0.05:
        return 0
    var x = ray[0] / ray[2] - number(scene, LAMP)
    var y = ray[1] / ray[2]
    var bar = _smooth(0.13, 0.03, abs(x + y * 0.35 - 0.42)) + 0.45 * _smooth(0.05, 0.01, abs(x + y * 0.35 - 0.66))
    return bar * _smooth(1.9, 0.5, abs(y))


@fieldwise_init
struct Layer(Copyable, Movable, TrivialRegisterPassable):
    var colour: Vec
    var over: Float32  # How much of what is behind it covers.
    var normal: Vec


@fieldwise_init
struct Seen(Copyable, Movable, TrivialRegisterPassable):
    """What a ray saw of the windows, and the ray as it went on, bent by the glass it went through."""

    var colour: Vec
    var over: Float32
    var eye: Vec
    var ray: Vec
    var came: Float32  # Above 0: EYE is where the ray came into the house, so far from where it began.


@fieldwise_init
struct Met(Copyable, Movable, TrivialRegisterPassable):
    var sheet: Int  # Its words' place, -1 none.
    var far: Float32
    var x: Float32
    var y: Float32
    var shard: Int


@always_inline
def nearest[close: Bool](
    scene: ReadWords, room: Int, eye: Vec, ray: Vec, after: Float32, until: Float32, but: Int, gone: Float32, rough: Float32, root: Float32, focus: Float32,
) -> Met:
    """The first window the ray meets past AFTER, until UNTIL, the sheet BUT left out; GONE: the way
    the ray came before EYE; ROOM: the room whose windows they are."""
    var met = Met(-1, until, 0, 0, 0)
    for i in range(whole(scene, COUNT)):
        var sheet = HEAD + i * SHEET
        if sheet == but or whole(scene, sheet + ROOM) != room:
            continue
        var out = vector(scene, sheet + CENTRE) - eye
        var along = dot(out, ray)
        var reach = number(scene, sheet + HALF_W) + number(scene, sheet + HALF_H) + number(scene, sheet + STRIP)
        if whole(scene, sheet + MATERIAL) == SHARDED:
            reach = number(scene, sheet + REACH)
        if along < -reach or dot(out, out) - along * along > reach * reach:
            continue
        var whole_way = max(along + gone, Float32(1))
        var away = abs(whole_way - focus) / focus
        var margin = away * number(scene, APERTURE) * whole_way / number(scene, FOCAL) + rough * max(along, Float32(0)) + root + 2
        var h = hit[close](scene, sheet, eye, ray, margin)
        if h.far > after and h.far < met.far:
            met = Met(sheet, h.far, h.x, h.y, h.shard)
    return met


@always_inline
def light(scene: ReadWords, pixels: ReadWords, room: Int, but: Int, at: Vec, normal: Vec) -> Vec:
    """The windows' light that falls on a point: each a lamp of its picture's mean colour."""
    var sum = vec(0, 0, 0)
    for i in range(whole(scene, COUNT)):
        var sheet = HEAD + i * SHEET
        if sheet == but or whole(scene, sheet + ROOM) != room:
            continue
        var out = vector(scene, sheet + CENTRE) - at
        var size = 4 * number(scene, sheet + HALF_W) * number(scene, sheet + HALF_H)
        var d2 = dot(out, out)
        var d = sqrt(d2)
        var given = max(-dot(out, vector(scene, sheet + CENTRE + 12)) / d, Float32(0.06))
        var taken = max(dot(out, normal) / d + 0.15, Float32(0))
        sum += _texel(pixels, whole(scene, sheet + GLOW)) * (size * given * taken / (3.14 * d2 + size) * number(scene, sheet + SEEN))
    return sum


@always_inline
def face[close: Bool](
    scene: ReadWords, pixels: ReadWords, met: Met, eye: Vec, ray: Vec, gone: Float32, rough: Float32, focus: Float32,
) -> Layer:
    """The window's sheet where the ray met it."""
    var sheet = met.sheet
    var x = met.x
    var y = met.y
    var far = met.far + gone
    var half_w = number(scene, sheet + HALF_W)
    var half_h = number(scene, sheet + HALF_H)
    var strip = number(scene, sheet + STRIP)
    var normal = vector(scene, sheet + CENTRE + 12)
    var bend = vec(0, 0, 0)
    if close and met.shard != 0:
        normal = cross(vector(scene, met.shard + 6), vector(scene, met.shard + 9))
    elif close and whole(scene, sheet + HEIGHTS) != 0:
        var h = height(scene, sheet, x, y)
        bend = vec(h[1], h[2], 0)
    var inside = min(half_w - abs(x), min(half_h + strip - y, y + half_h))
    if close and met.shard != 0:
        inside = min(inside, border(scene, sheet, met.shard, x, y))
    var glass = whole(scene, sheet + MATERIAL) == GLASS
    if glass:
        # A pane's rim is ground round: near it the face falls away.
        comptime RIM: Float32 = 26
        var t = (1 - inside / RIM).clamp(0, 1)
        var fall = t * t * 1.3
        if half_w - abs(x) < min(half_h + strip - y, y + half_h):
            bend[0] -= fall if x > 0 else -fall
        else:
            bend[1] -= fall if y > 0 else -fall
    var flat_facing = max(abs(dot(ray, normal)), Float32(0.02))
    normal = unit(normal - vector(scene, sheet + CENTRE + 4) * bend[0] - vector(scene, sheet + CENTRE + 8) * bend[1])
    var facing = -dot(ray, normal)
    var behind = facing < 0
    if behind:
        normal = -normal
        facing = -facing
    # A pixel of the screen here in the window's pixels, longer the more it is tilted (one exactly where a window
    # hangs straight before the eye), and how far it is out of focus.
    var straight = max(abs(dot(ray, vector(scene, EYE + 12))), Float32(0.2))
    var foot = far * straight / number(scene, FOCAL)
    flat_facing = max(flat_facing / straight, Float32(0.02))
    var blur = abs(far * straight - focus) / focus
    blur = max(blur - 0.03, Float32(0)) * number(scene, APERTURE) * foot + rough
    var slant = foot / max(sqrt(flat_facing), Float32(0.2))
    var soft = max(foot * 0.75 / max(flat_facing, Float32(0.25)), blur)
    var cover = _smooth(-soft, soft, inside) if blur > foot else (inside / (2 * soft) + 0.5).clamp(0, 1)
    var spread = max(slant, blur * 1.6) / number(scene, sheet + SCALE)
    if spread < 1.02:
        spread = 1
    var u = (x + half_w) / (2 * half_w)
    var thing = whole(scene, sheet + MATERIAL) == OBJECT
    var from_behind = behind and not glass and not thing  # The picture through the sheet, as through thin paper.
    # The title's strip and the picture under it, one running into the other as far as it is blurred.
    var part = _smooth(-blur, blur, y - half_h) if blur > foot else (Float32(1) if y > half_h else Float32(0))
    if thing or from_behind:
        part = 0
    var c = vec(0, 0, 0)
    var v = ((half_h - y) / (2 * half_h)).clamp(0, 1)
    for n in range(2):
        var titled = n == 1
        var share = part if titled else 1 - part
        if share > 0:
            c += halved(
                pixels,
                whole(scene, sheet + (LABEL if titled else PIXELS)), whole(scene, sheet + (LABEL_W if titled else WIDE)),
                whole(scene, sheet + (LABEL_H if titled else HIGH)), LABEL_LEVELS if titled else whole(scene, sheet + LEVELS),
                u.clamp(0, 1), ((half_h + strip - y) / strip).clamp(0, 1) if titled else v, max(spread, Float32(5)) if from_behind else spread,
            ) * share
    if thing:
        var shows = clear(scene, pixels, sheet, u.clamp(0, 1), v, spread) * (cover if y < half_h else Float32(0))
        return Layer(c * (1 / max(shows, Float32(0.02))), shows * number(scene, sheet + SEEN), normal)
    if from_behind:
        c = c * 0.16 + Vec(0.016, 0.016, 0.018)
    if glass:
        # What is dark in the picture is clear glass, what is bright is light in it.
        var bright = max(c[0], max(c[1], c[2]))
        var solid = _smooth(0.02, 0.22, bright)
        c = c * (0.35 + 0.65 * solid) * 1.15 + Vec(0.004, 0.006, 0.007)
        cover *= 0.12 + 0.80 * solid
        c = c * (1 / max(0.12 + 0.80 * solid, Float32(0.12))) if solid > 0.5 else c * 2
    var at = eye + ray * met.far
    var depth = number(scene, DEPTH)
    c += light(scene, pixels, whole(scene, sheet + ROOM), sheet, at, normal) * ((Vec(0.16, 0.16, 0.16) + c * 0.35) * depth)
    # Its polished face: the lamp in it and the air, more the more aslant it is seen.
    var mirrored = ray + normal * (2 * facing)
    var aslant = 1 - facing
    var fresnel = 0.04 + 0.7 * aslant * aslant * aslant * aslant * aslant
    var shine = Vec(1.0, 0.93, 0.8) * (lamp(scene, mirrored) * (0.35 + fresnel)) + air(scene, mirrored) * 2
    c += shine * (depth * (fresnel if not glass else fresnel * 2.5))
    var line = max(foot * 1.4, Float32(1.4))
    var edge = _smooth(line + soft, line - soft * 0.2, inside)
    edge *= line / (line + soft * 0.9)  # A line out of focus is wider and as much fainter.
    if glass:
        cover = max(cover, edge * 0.8)
    c = c * (1 - edge * 0.9) + (ACCENT if whole(scene, sheet + LIT) == 1 else Vec(0.13, 0.13, 0.128)) * (edge * 0.9)
    return Layer(c, cover * number(scene, sheet + SEEN), normal)


@always_inline
def through(ray: Vec, normal: Vec) -> Vec:
    """A ray through a pane whose far face is flat and whose near face is ground to NORMAL."""
    var facing = dot(ray, normal)
    comptime INTO: Float32 = 1 / 1.45
    var k = 1 - INTO * INTO * (1 - facing * facing)
    return unit(ray * INTO + normal * (-INTO * facing - sqrt(max(k, Float32(0)))))


@always_inline
def windows[close: Bool](
    scene: ReadWords, pixels: ReadWords, room: Int, from_eye: Vec, from_ray: Vec, until: Float32, came: Float32, rough: Float32, root: Float32, focus: Float32,
) -> Seen:
    """ROOM's windows a ray meets, the nearest first, until UNTIL: at most five, and none past one that covers. CAME: the
    way the ray came before. ROUGH and ROOT: the blur of a mirror that is not clean, more the farther from it."""
    var sum = vec(0, 0, 0)
    var left: Float32 = 1
    var eye = from_eye
    var ray = from_ray
    var last: Float32 = 0
    var gone = came
    var but = -1
    var end = until
    var frost: Float32 = root
    for _ in range(5):
        var met = nearest[close](scene, room, eye, ray, last, end, but, gone, rough, frost, focus)
        if met.sheet < 0:
            break
        var layer = face[close](scene, pixels, met, eye, ray, gone, rough * met.far + frost, focus)
        sum += layer.colour * (left * layer.over)
        left *= 1 - layer.over
        if left < 0.02:
            break
        if whole(scene, met.sheet + MATERIAL) == GLASS:
            # In by the ground face, out by the flat one behind.
            var flat = vector(scene, met.sheet + CENTRE + 12)
            if dot(ray, flat) > 0:
                flat = -flat
            var straight = through(ray, flat)
            var bent = through(ray, layer.normal)
            eye = eye + ray * met.far
            ray = unit(ray + (bent - straight) * 1.45)
            gone += met.far
            last = 0
            but = met.sheet
            # The pane is lightly frosted and smoked: what is behind it is softer and darker than what is on it.
            left *= 0.34
            frost += 3.5
            if until < NOWHERE:
                end = (number(scene, FLOOR) - eye[1]) / ray[1] if ray[1] < -1e-4 else NOWHERE
        else:
            last = met.far + 1e-3
    return Seen(sum, 1 - left, eye, ray, 0)


@always_inline
def haze(scene: ReadWords, pixels: ReadWords, room: Int, eye: Vec, ray: Vec, until: Float32) -> Vec:
    """The windows' light on the air between the eye and UNTIL along the ray: each a lamp at its
    middle, summed along the ray in closed form."""
    var sum = vec(0, 0, 0)
    for i in range(whole(scene, COUNT)):
        var sheet = HEAD + i * SHEET
        if whole(scene, sheet + ROOM) != room:
            continue
        var out = vector(scene, sheet + CENTRE) - eye
        var along = dot(out, ray)
        var size = 4 * number(scene, sheet + HALF_W) * number(scene, sheet + HALF_H)
        var beside = sqrt(max(dot(out, out) - along * along, Float32(0)) + size * 0.22)
        var path = (atan((until - along) / beside) + atan(along / beside)) / beside
        sum += _texel(pixels, whole(scene, sheet + GLOW)) * (path * sqrt(size) * number(scene, sheet + SEEN))
    return sum * (0.0034 * number(scene, DEPTH))


@always_inline
def _grain(x: Int, y: Int, time: Float32) -> Float32:
    var n = Float32(x) * 0.06711056 + Float32(y) * 0.00583715 + time * 0.37
    n = 52.9829189 * (n - floor(n))
    return n - floor(n) - 0.5


@always_inline
def _slow(x: Float32, y: Float32) -> Float32:
    """A slow uneven swell, -1 to 1, without a table."""
    return 0.5 * sin(x * 2.1 + 1.7 * sin(y * 1.3)) + 0.5 * sin(y * 2.7 + 1.9 * sin(x * 0.9 + 1))


@always_inline
def _chance(x: Int, y: Int) -> Float32:
    """0 to 1, another for every X and Y."""
    var n = UInt32(x & 0xFFFF) * 1973 + UInt32(y & 0xFFFF) * 9277 + 89173
    n = (n << 13) ^ n
    n = n * (n * n * 15731 + 789221) + 1376312589
    return Float32(Int((n >> 8) & 0xFFFF)) / 65535


def shore(across: Float32, up: Float32) -> Vec:
    """The town on the other side of the water: lamps, out of focus as soft discs."""
    var sum = vec(0, 0, 0)
    comptime CELL: Float32 = 0.0105
    var first = Int(floor(across / CELL))
    comptime for n in range(3):
        var cell = first + n - 1
        var there = _chance(cell, 3)
        # Thick in two places, thin between them.
        if there > 0.30 + 0.55 * _slow(Float32(cell) * 0.021, 0.4):
            continue
        var x = (Float32(cell) + 0.2 + 0.6 * _chance(cell, 5)) * CELL - across
        var tall = _chance(cell, 7)
        var y = 0.0016 + tall * tall * tall * 0.030 - up
        var far = sqrt(x * x + y * y)
        var kind = _chance(cell, 11)
        var tone = Vec(1.0, 0.62, 0.25) if kind < 0.7 else (Vec(0.9, 0.95, 1.0) if kind < 0.94 else Vec(1.0, 0.16, 0.1))
        sum += tone * (_smooth(0.0036, 0.0024, far) * (0.10 + 0.35 * _chance(cell, 13)))
    return sum


def sky(day: Float32, up: Float32) -> Vec:
    """Over the sea at the height UP, by night and in the evening."""
    var dark = Vec(0.0052, 0.0085, 0.019) + Vec(0.020, 0.022, 0.030) * exp(-up * 5) + Vec(0.050, 0.026, 0.010) * exp(-up * 34)
    var evening = Vec(0.050, 0.070, 0.150) + Vec(0.300, 0.155, 0.130) * exp(-up * 4.5) + Vec(0.560, 0.230, 0.040) * exp(-up * 14)
    return dark * (1 - day) + evening * day


def outdoors(scene: ReadWords, ray: Vec) -> Vec:
    """What is out there: a moon or a low sun over the sea, stars, and a town on the hills of the far shore."""
    var ahead = max(abs(ray[2]), Float32(0.05))
    var across = ray[0] / ahead
    var up = ray[1] / ahead
    var day = number(scene, DAY)
    var time = number(scene, TIME)
    var hill = 0.016 + 0.011 * _slow(across * 4.1, 0.7) + 0.0035 * _slow(across * 23, 2.1)
    var shade = Vec(0.0035, 0.0042, 0.0070) * (1 - day) + Vec(0.105, 0.052, 0.050) * day
    var bright = MOONLIGHT * (1 - day) + SUNLIGHT * day
    # The sea mirrors the sky in waves the smaller the farther: the moon a broken road on it, the lamps streaks.
    var down = -up
    var wave: Float32 = 0
    var fine: Float32 = 0
    if up < 0:
        var far = 0.05 / (down + 0.004)
        wave = _slow(across * far * 46 + time * 0.23, far * 21 - time * 0.55)
        fine = _slow(across * far * 170 - time * 0.4, far * 63 - time * 1.1)
    var lights = shore(across + wave * 0.0022, up if up >= 0 else 0.003 + down * 0.10) * (1 - 0.92 * day)
    var c = sky(day, up if up >= 0 else down * (1.0 + 0.5 * wave))
    if up >= 0:
        var near = dot(ray, MOON)
        c += bright * ((0.030 + 0.16 * day) * exp((near - 1) * 90) + (0.055 + 0.5 * day) * exp((near - 1) * 1500))
        var disc = _smooth(0.999800, 0.999850, near)
        if disc > 0:
            var face = 0.88 + 0.12 * _slow(across * 170, up * 150)
            c += (Vec(1.0, 0.95, 0.84) * (face * 0.95 * (1 - day)) + Vec(1.0, 0.86, 0.55) * day) * disc
        comptime CELL: Float32 = 0.022
        var x = Int(floor(across / CELL))
        var y = Int(floor(up / CELL))
        if _chance(x, y + 101) > 0.72 and disc == 0:
            var dx = across / CELL - Float32(x) - 0.25 - 0.5 * _chance(x, y + 211)
            var dy = up / CELL - Float32(y) - 0.25 - 0.5 * _chance(x, y + 307)
            var star = _chance(x, y + 401)
            c += Vec(0.75, 0.85, 1.0) * (
                _smooth(0.085, 0.03, sqrt(dx * dx + dy * dy)) * star * star * star * 0.5 * _smooth(0.01, 0.12, up) * (1 - day)
            )
        var over = _smooth(-0.0012, 0.0012, up - hill)
        return c * over + shade * (1 - over) + lights
    var moon_x = MOON[0] / -MOON[2]
    var road = (across - moon_x) / (0.030 + down * 0.42)
    var glints = _smooth(0.10, 0.75, wave * 0.55 + fine * 0.62)
    c = c * (0.42 + 0.10 * day)
    c += bright * (exp(-road * road) * (0.018 + (0.40 + 0.6 * day) * glints * exp(-down * 3.2)))
    # The hills in it, near the shore.
    c = c * (1 - 0.6 * _smooth(0.016, 0.004, down)) + shade * (0.6 * _smooth(0.016, 0.004, down))
    return c + lights * (exp(-down * 15) * (0.35 + 0.3 * fine))


def beam(scene: ReadWords, room: Int, at: Vec, normal: Vec) -> Vec:
    """The moon's or the sun's light that comes through the glass to a point, the posts' and the windows' shadows in it."""
    var facing = dot(MOON, normal)
    if facing <= 0:
        return vec(0, 0, 0)
    var out = at[2] <= number(scene, FRONT) + 1
    var far = (number(scene, FRONT) - at[2]) / MOON[2] if not out else number(scene, FOCAL) * 2
    if far < 1:
        return vec(0, 0, 0)
    var there = at + MOON * far
    var soft = 1 + far * 0.0045
    var sides = number(scene, SIDES)
    var tall = number(scene, ROOF) - number(scene, FLOOR)
    var frame = min(sides * 0.86 - abs(there[0]), min(number(scene, ROOF) - tall * 0.09 - there[1], there[1] - number(scene, FLOOR) - tall * 0.012))
    var pane = sides * 0.43
    var post = (0.5 - abs(there[0] / pane - floor(there[0] / pane) - 0.5)) * pane
    var comes = Float32(1) if out else _smooth(-soft, soft, min(frame, post - tall * 0.007))
    if comes <= 0:
        return vec(0, 0, 0)
    for i in range(whole(scene, COUNT)):
        var sheet = HEAD + i * SHEET
        var axis = vector(scene, sheet + CENTRE + 12)
        var turned = dot(MOON, axis)
        if abs(turned) < 0.02 or whole(scene, sheet + MATERIAL) == SHARDED or whole(scene, sheet + ROOM) != room:
            continue
        var away = vector(scene, sheet + CENTRE) - at
        var way = dot(away, axis) / turned
        if way < 1 or way > far:
            continue
        var on = MOON * way - away
        var x = dot(on, vector(scene, sheet + CENTRE + 4))
        var y = dot(on, vector(scene, sheet + CENTRE + 8))
        var half_h = number(scene, sheet + HALF_H)
        var in_edge = min(number(scene, sheet + HALF_W) - abs(x), min(half_h + number(scene, sheet + STRIP) - y, y + half_h))
        var blurred = 1 + way * 0.0045
        var dense: Float32 = 0.55 if whole(scene, sheet + MATERIAL) == GLASS else (Float32(0.5) if whole(scene, sheet + MATERIAL) == OBJECT else Float32(0.96))
        comes *= 1 - _smooth(-blurred, blurred, in_edge) * dense * number(scene, sheet + SEEN)
    var day = number(scene, DAY)
    return (MOONLIGHT * (0.34 * (1 - day)) + SUNLIGHT * (3.4 * day)) * (comes * facing)


def fire(across: Float32, up: Float32, time: Float32) -> Vec:
    """The flames of the long hearth: ACROSS in its heights from its middle, UP from 0 at the coals to 1 at its top."""
    var sway = _slow(across * 1.7 + 0.6 * sin(time * 0.9), up * 1.3 - time * 1.4) * 0.35 * up
    var x = across + sway
    var tongues = 0.52 + 0.20 * _slow(x * 2.3, up * 0.9 - time * 1.9) + 0.17 * _slow(x * 5.9 + 3, up * 2.2 - time * 3.7) + 0.10 * _slow(x * 13.0, up * 4.0 - time * 6.1)
    var hot = _smooth(-0.05, 0.42, tongues - up)
    var coals = _smooth(0.10, 0.0, up) * (0.45 + 0.4 * _slow(across * 21, time * 0.7))
    var body = 0.72 + 0.28 * _slow(x * 7.1 + 1, up * 3.1 - time * 4.3)
    return Vec(0.95, 0.30, 0.040) * (hot * hot * body) + Vec(0.12, 0.40, 0.13) * (hot * hot * hot * hot * body * (1 - 0.6 * up)) + Vec(0.8, 0.15, 0.015) * coals


def warmth(scene: ReadWords, at: Vec, normal: Vec) -> Vec:
    """What the hearth gives a point of the room: a lamp as long as it, and never quite still."""
    var tall = number(scene, ROOF) - number(scene, FLOOR)
    var half = number(scene, SIDES) * HEARTH
    var time = number(scene, TIME)
    var out = vec(at[0].clamp(-half, half) * 0.8, number(scene, FLOOR) + tall * 0.16, number(scene, REAR)) - at
    var d2 = dot(out, out)
    var d = sqrt(max(d2, Float32(1)))
    var size = tall * tall * 0.10
    var taken = max(dot(out, normal) / d + 0.12, Float32(0)) * max(out[2] / d, Float32(0))
    return Vec(1.5, 0.52, 0.13) * (taken * size / (d2 + size) * (1 + 0.10 * sin(time * 7.3) + 0.07 * sin(time * 12.1 + 1)))


def edge(scene: ReadWords) -> Float32:
    """Where the terrace before the glass ends, over the sea."""
    return number(scene, FRONT) - (number(scene, ROOF) - number(scene, FLOOR)) * 1.15


def railed(scene: ReadWords, eye: Vec, ray: Vec, there: Vec) -> Vec:
    """THERE, what is out there, from the terrace: its rail of glass dark, its upper edge faintly lit."""
    var c = there
    if ray[2] < -1e-4:
        var far = (edge(scene) - eye[2]) / ray[2]
        if far > 0:
            var tall = number(scene, ROOF) - number(scene, FLOOR)
            var foot = max(far / number(scene, FOCAL), Float32(1))
            var over = eye[1] + ray[1] * far - number(scene, FLOOR) - tall * 0.17
            var bar = tall * 0.0014
            var rail = _smooth(bar + foot * 0.5, bar - foot * 0.5, abs(over + bar))
            var lit = _smooth(foot * 1.1, foot * 0.2, abs(over))
            if over < 0:
                c = c * 0.90 + Vec(0.0015, 0.0018, 0.0020)
            c = c * (1 - rail) + Vec(0.010, 0.009, 0.009) * rail
            c = c * (1 - lit * 0.4) + ACCENT * (0.10 * lit)
    return c


@fieldwise_init
struct Pane(Copyable, Movable, TrivialRegisterPassable):
    """The glass wall where a ray goes through it: the light of its posts and how much of the ray they leave."""

    var colour: Vec
    var left: Float32
    var at: Vec


def glazed(scene: ReadWords, eye: Vec, ray: Vec, open_: Bool) -> Pane:
    """The wall of glass, from the floor nearly to the ceiling between posts, met from either side; LEFT is 1 and AT the
    eye itself where the ray does not come to it."""
    var none = Pane(vec(0, 0, 0), 1, eye)
    if number(scene, DEPTH) < 0.01 or abs(ray[2]) < 1e-4 or (ray[2] > 0) != open_:
        return none
    var far = (number(scene, FRONT) - eye[2]) / ray[2]
    var at = eye + ray * far
    var sides = number(scene, SIDES)
    var roof = number(scene, ROOF)
    var tall = roof - number(scene, FLOOR)
    var v = at[1] - number(scene, FLOOR)
    if far <= 0 or v < 0 or v > tall or abs(at[0]) > sides:
        return none
    var foot = max(far / number(scene, FOCAL), Float32(1)) * 1.6
    var frame = min(sides * 0.86 - abs(at[0]), min(roof - tall * 0.09 - at[1], v - tall * 0.012))
    var pane = sides * 0.43
    var post = (0.5 - abs(at[0] / pane - floor(at[0] / pane) - 0.5)) * pane
    var glass = _smooth(-foot, foot, min(frame, post - tall * 0.007))
    var steel = Float32(0.0014) + 0.010 * number(scene, DAY) * (Float32(1) if open_ else Float32(0.12))
    if frame < 0:
        steel *= 3.4
    return Pane(Vec(1, 1, 1.04) * (steel * (1 - glass)), glass, at)


@always_inline
def over_house(scene: ReadWords, eye: Vec, ray: Vec) -> Bool:
    """Whether a ray from the terrace goes out, past the front of the house."""
    var far = (number(scene, FRONT) - eye[2]) / ray[2] if ray[2] > 1e-4 else NOWHERE
    return far == NOWHERE or eye[1] + ray[1] * far > number(scene, ROOF) + (number(scene, ROOF) - number(scene, FLOOR)) * 0.22


def around(scene: ReadWords, pixels: ReadWords, room: Int, eye: Vec, ray: Vec, came: Float32, open_: Bool) -> Vec:
    """What a ray meets that meets no window and no floor: the walls, lit by the windows, the ceiling, and the hearth;
    from the terrace the front of the house."""
    if number(scene, DEPTH) < 0.01:
        return GLOOM
    var sides = number(scene, SIDES)
    var roof = number(scene, ROOF)
    var ground = number(scene, FLOOR)
    var tall = roof - ground
    var by_x = ((sides if ray[0] > 0 else -sides) - eye[0]) / ray[0] if abs(ray[0]) > 1e-4 else NOWHERE
    var by_z = ((number(scene, FRONT) if ray[2] < 0 else number(scene, REAR)) - eye[2]) / ray[2] if abs(ray[2]) > 1e-4 else NOWHERE
    var by_y = (roof - eye[1]) / ray[1] if ray[1] > 1e-4 else NOWHERE
    if open_:
        by_x = NOWHERE
        by_y = NOWHERE
        by_z = (number(scene, FRONT) - eye[2]) / ray[2] if ray[2] > 1e-4 else NOWHERE
    var far = max(min(by_x, min(by_y, by_z)), Float32(1))
    var at = eye + ray * far
    var foot = max((far + came) / number(scene, FOCAL), Float32(1)) * 1.6
    var normal: Vec
    var u: Float32
    var v: Float32
    var washed: Float32 = 0
    var day = number(scene, DAY)
    var slab = tall * 0.5
    if far == by_y:
        normal = vec(0, -1, 0)
        u = at[0]
        v = at[2]
        slab = tall * 0.72
    elif far == by_x:
        normal = vec(Float32(-1) if ray[0] > 0 else Float32(1), 0, 0)
        u = at[2]
        v = at[1] - ground
        # A line of light let into the ceiling along the wall.
        var from_line = (roof - at[1]) / tall
        washed = 0.085 / (1 + from_line * from_line * 22) + 0.9 * _smooth(0.012, 0.004, from_line)
    else:
        normal = vec(0, 0, Float32(-1))
        u = at[0]
        v = at[1] - ground
        var from_line = (roof - at[1]) / tall
        washed = 0.080 / (1 + from_line * from_line * 22) if not open_ else Float32(0)
        # The wall behind the seat: a long low hearth in it, and its iron frame.
        var low = v / tall - 0.055
        var in_hearth = min(sides * HEARTH - abs(at[0]), min(low, 0.17 - low) * tall)
        var iron = tall * 0.008
        if not open_ and in_hearth > -iron:
            if in_hearth < 0:
                return Vec(0.012, 0.012, 0.012)
            # The flames stand back in it: they shift against the frame as the eye moves.
            var deep = tall * 0.09 / max(ray[2], Float32(0.2))
            return fire((at[0] + ray[0] * deep) / (tall * 0.17), ((low + ray[1] * deep / tall) / 0.17).clamp(0, 1), number(scene, TIME)) + Vec(0.010, 0.004, 0.002)
    var lit = light(scene, pixels, room, -1, at, normal)
    # Cast concrete: slabs with a joint, each its own tone, clouds in it, and four holes where it was held.
    var su = u / slab
    var sv = v / slab
    var iu = Int(floor(su))
    var iv = Int(floor(sv))
    var in_u = min(su - Float32(iu), Float32(iu) + 1 - su) * slab
    var in_v = min(sv - Float32(iv), Float32(iv) + 1 - sv) * slab
    var joint = _smooth(1.0 + foot, 0.4, min(in_u, in_v))
    var hole_u = in_u - slab * 0.2
    var hole_v = in_v - slab * 0.2
    var hole = _smooth(slab * 0.016 + foot, slab * 0.012 - foot * 0.5, sqrt(hole_u * hole_u + hole_v * hole_v))
    var cloud = _slow(u / slab * 1.9, v / slab * 2.3) * 0.5 + _slow(u / slab * 7.1 + 3, v / slab * 5.3) * 0.3
    var tone = (0.88 + 0.24 * _chance(iu, iv + 17)) * (1 + 0.14 * cloud) * (1 - 0.62 * joint) * (1 - 0.7 * hole)
    var c = warmth(scene, at, normal) * 0.42 + lit * Vec(1.9, 1.85, 1.78)
    c += (BULB if washed < 0.5 else ACCENT) * washed + MOONLIGHT * 0.0035 + GLOOM * 0.4 + beam(scene, room, at, normal) * 0.42
    c += Vec(0.050, 0.030, 0.026) * day
    return c * paint(room) * tone


@always_inline
def paint(room: Int) -> Vec:
    """Each room's walls their own: bare concrete, a deep green, terracotta, a night blue."""
    var n = room % 4
    if n == 0:
        return vec(1, 1, 1)
    if n == 1:
        return vec(0.62, 1.12, 0.86)
    return vec(1.32, 0.78, 0.60) if n == 2 else vec(0.66, 0.84, 1.42)


@always_inline
def cut_through(scene: ReadWords, room: Int, at: Vec, lip: Float32, came: Float32) -> Vec:
    """A wall or a floor where the house is cut open: rough stone, its edge lit by the room beside it, and marked at the one pointed at."""
    var foot = came / number(scene, FOCAL)
    var line = max(foot * 1.6, Float32(1.6))
    var rim = _smooth(line + foot, line, lip) * (Float32(1) if lip > 0 else Float32(0))
    var own = Vec(0.0085, 0.0085, 0.0095) * (1 + 0.25 * _slow(at[0] * 0.013, at[1] * 0.017))
    own += Vec(0.030, 0.026, 0.022) * exp(-lip / (number(scene, HEIGHT) * 0.012))
    return own * (1 - rim) + (ACCENT if room == whole(scene, POINTED) else Vec(0.075, 0.070, 0.062)) * rim


@fieldwise_init
struct Floor(Copyable, Movable, TrivialRegisterPassable):
    """The floor's own light, how much it mirrors, and the ray that leaves it."""

    var colour: Vec
    var mirror: Float32
    var at: Vec
    var ray: Vec
    var rough: Float32
    var foot: Float32


@always_inline
def ground(scene: ReadWords, pixels: ReadWords, room: Int, eye: Vec, ray: Vec, far: Float32, came: Float32, open_: Bool) -> Floor:
    """The floor met FAR along the ray: dark oak, oiled, the windows' light on it and the room in it; outside (OUT) wet stone."""
    var at = eye + ray * far
    var foot = (far + came) / number(scene, FOCAL)
    var long_foot = foot / max(-ray[1], Float32(0.02))
    var tall = number(scene, ROOF) - number(scene, FLOOR)
    var board = tall * (Float32(0.36) if open_ else Float32(0.075))
    var row = floor(at[0] / board)
    var in_x = (at[0] / board - row) * board
    var side = min(in_x, board - in_x)
    var length_ = board * (Float32(1.6) if open_ else Float32(11))
    var shift = at[2] + _chance(Int(row), 23) * length_
    var piece = floor(shift / length_)
    var in_z = (shift / length_ - piece) * length_
    var end = min(in_z, length_ - in_z)
    var own = _chance(Int(row), Int(piece) + 31)
    var gap = max(_smooth(1.3 + foot, 0.3, side) * min(2.6 / foot, Float32(1)), _smooth(1.3 + long_foot, 0.3, end) * min(3 / long_foot, Float32(1)))
    # The grain runs along the board; far off it is too fine to be seen.
    var fine = _smooth(9, 2, foot * 3)
    var grain = _slow(in_x / board * 9 + own * 40 + 0.8 * _slow(at[2] / board * 0.23, own * 9), at[2] / board * 0.35 + own * 17)
    var wood = (Vec(0.078, 0.082, 0.090) if open_ else Vec(0.150, 0.098, 0.056)) * ((0.62 + 0.62 * own) * (1 + (Float32(0.08) if open_ else Float32(0.28)) * grain * fine))
    var c = light(scene, pixels, room, -1, at, vec(0, 1, 0)) * wood * 4.2 + wood * (beam(scene, room, at, vec(0, 1, 0)) + warmth(scene, at, vec(0, 1, 0)) * 4 + vec(0.040, 0.040, 0.040) + Vec(0.26, 0.16, 0.14) * number(scene, DAY)) + wood * MOONLIGHT * 0.05
    # What stands on the floor as a thing keeps the light from it there.
    for i in range(whole(scene, COUNT)):
        var sheet = HEAD + i * SHEET
        if whole(scene, sheet + MATERIAL) == OBJECT and whole(scene, sheet + ROOM) == room:
            var from_foot = at - vector(scene, sheet + CENTRE)
            var wide = number(scene, sheet + HALF_W) * 0.55
            var over = max((-from_foot[1] - number(scene, sheet + HALF_H)) / wide, Float32(0))
            var near = (from_foot[0] * from_foot[0] + from_foot[2] * from_foot[2]) / (wide * wide * (1 + over))
            c = c * (1 - 0.75 * exp(-near * 1.6) / (1 + 3 * over) * number(scene, sheet + SEEN))
    # Each board lies a little differently, so what is mirrored breaks from one to the next.
    var tipped = (own - 0.5) * 0.012 + (in_x / board - 0.5) * 0.006
    var down = unit(vec(ray[0] + tipped, -ray[1], ray[2]))
    var aslant = 1 + ray[1]
    var open = 1 - 0.80 * gap
    var mirror = (0.16 + 0.70 * aslant * aslant * aslant * aslant) * open
    return Floor(c * open, mirror, vec(at[0], at[1] + 0.5, at[2]), down, 0.045 + 0.02 * own + 0.012 * grain * fine, foot)


@always_inline
def _packed(c: Vec) -> UInt32:
    """Light in 11, 11 and 10 bits: the dark keeps its steps apart."""
    var r = UInt32(Int(sqrt(c[0].clamp(0, 1)) * 2047 + 0.5))
    var g = UInt32(Int(sqrt(c[1].clamp(0, 1)) * 2047 + 0.5))
    var b = UInt32(Int(sqrt(c[2].clamp(0, 1)) * 1023 + 0.5))
    return r | (g << 11) | (b << 22)


@always_inline
def _coarse(back: ReadWords, at: Int, w: Int, x: Float32, y: Float32) -> Vec:
    """The coarse picture that begins AT, W wide, between the four about X, Y."""
    var ix = Int(x)
    var iy = Int(y)
    var tx = x - Float32(ix)
    var ty = y - Float32(iy)
    var sum = vec(0, 0, 0)
    comptime for n in range(4):
        var p = back.unsafe_offset(at + (iy + n // 2) * w + ix + n % 2)[]
        var c = vec(Float32(Int(p & 2047)) / 2047, Float32(Int((p >> 11) & 2047)) / 2047, Float32(Int(p >> 22)) / 1023)
        sum += c * c * ((tx if n % 2 == 1 else 1 - tx) * (ty if n // 2 == 1 else 1 - ty))
    return sum


@always_inline
def _ray(scene: ReadWords, x: Float32, y: Float32) -> Vec:
    """From the eye through the screen's X, Y."""
    var across = x - number(scene, WIDTH) / 2 - number(scene, ACROSS)
    var rise = number(scene, HEIGHT) / 2 - y - number(scene, RISE)
    return unit(vector(scene, EYE + 12) * number(scene, FOCAL) + vector(scene, EYE + 4) * across + vector(scene, EYE + 8) * rise)


@always_inline
def _bottom(scene: ReadWords, eye: Vec, ray: Vec) -> Float32:
    if ray[1] > -1e-4:
        return NOWHERE
    var far = (number(scene, FLOOR) - eye[1]) / ray[1]
    var z = eye[2] + ray[2] * far
    # It ends at the walls and at the terrace's edge.
    if number(scene, DEPTH) > 0.01 and ((abs(eye[0] + ray[0] * far) > number(scene, SIDES) and z > number(scene, FRONT)) or z < edge(scene) or z > number(scene, REAR)):
        return NOWHERE
    return far


@always_inline
def _landing(scene: ReadWords, eye: Vec, ray: Vec, open_: Bool) -> Float32:
    """How far to the floor of the room, or OUT to the terrace's; NOWHERE where the ray comes to something else first."""
    if ray[1] > -1e-4:
        return NOWHERE
    var far = (number(scene, FLOOR) - eye[1]) / ray[1]
    var z = eye[2] + ray[2] * far
    if number(scene, DEPTH) > 0.01:
        if open_ and (z < edge(scene) or z > number(scene, FRONT)):
            return NOWHERE
        if not open_ and (abs(eye[0] + ray[0] * far) > number(scene, SIDES) or z < number(scene, FRONT) or z > number(scene, REAR)):
            return NOWHERE
    return far


@fieldwise_init
struct Out(Copyable, Movable, TrivialRegisterPassable):
    """A ray that leaves the house, how much of it is left, and whether it passes the terrace's rail."""

    var ray: Vec
    var eye: Vec
    var left: Float32
    var railed: Bool


@always_inline
def _view[direct: Bool](scene: ReadWords, pixels: ReadWords, from_eye: Vec, from_ray: Vec) -> Seen:
    """What a ray sees: from before the house what is carried there, then the room it comes into, and over the water that
    once more; in a room its windows (DIRECT), or else the floor, the windows in it and the room about them. In one
    loop, for the card's compiler takes the windows once then, not at each place."""
    var depth = number(scene, DEPTH)
    var eye = from_eye
    var ray = from_ray
    var room = OUTSIDE if whole(scene, HOUSED) != 0 else whole(scene, HERE)
    var first = vec(0, 0, 0)  # The windows seen straight, and how much they cover.
    var over: Float32 = 0
    var sum = vec(0, 0, 0)
    var left: Float32 = 1
    var rough: Float32 = 0
    var foot: Float32 = 0
    var came: Float32 = 0
    var straight = True
    var focus = number(scene, FOCUS)
    var modelled = False  # The ray has gone into the model.
    # Where the ray goes out to the sky and the sea, over the water a second time: what is there is added after the loop.
    var sky = Out(ray, eye, 0, False)
    var sky_mirrored = Out(ray, eye, 0, False)
    for _ in range(6):
        var until = NOWHERE
        if room != OUTSIDE and straight:
            until = _bottom(scene, eye, ray)
        # The model stands in the room; in the model's rooms it stands again.
        var model = Entry(Arrival(TO_SKY, NOWHERE, 0, eye, NOWHERE), ray)
        if room != OUTSIDE and number(scene, SMALL) > 0:
            model = entered(scene, NESTED if modelled else MODEL, eye, ray)
            until = min(until, model.to.far)
        var began = eye
        if direct or not straight:
            var seen = windows[direct](scene, pixels, room, eye, ray, until, came, rough, foot, focus)
            eye = seen.eye
            ray = seen.ray
            if straight:
                first += seen.colour * (1 - over)
                over += seen.over * (1 - over)
                if over >= 0.98:
                    break
            else:
                sum += seen.colour * left
                left *= 1 - seen.over
        if room == OUTSIDE:
            var to = arrive(scene, eye, ray)
            if to.kind == TO_ROOM:
                room = to.room
                eye = to.at
                came += to.far
                continue
            comptime if direct:
                break
            if to.kind == TO_WALL:
                sum += cut_through(scene, to.room, to.at, to.lip, came + to.far) * left
                break
            if not straight:
                sky_mirrored = Out(ray, eye, left, False)
                break
            if to.kind != TO_WATER:
                sky = Out(ray, eye, left, False)
                break
            # The water before the house, black, and the lit rooms in it, broken by its waves the more the farther down.
            var time = number(scene, TIME)
            var h = number(scene, HEIGHT)
            var x = to.at[0] / h
            var z = to.at[2] / h
            var swell = _slow(x * 2.3 + 0.2 * time, z * 5.1 - time * 0.5) + 0.6 * _slow(x * 7.9 - time * 0.3, z * 17.0 - time * 1.1)
            var ripple = _slow(x * 23 + time * 0.6, z * 47 - time * 1.9)
            var aslant = 1 + ray[1]
            sky = Out(ray, eye, 0.4, False)
            left = 0.42 + 0.5 * aslant * aslant * aslant
            eye = to.at
            ray = unit(vec(ray[0] + 0.010 * swell + 0.006 * ripple, -ray[1] * (1 + 0.22 * swell + 0.10 * ripple), ray[2]))
            came += to.far
            rough = 0.012
            foot = came / number(scene, FOCAL)
            straight = False
            continue
        if model.to.kind != TO_SKY and model.to.far <= until:
            var small = number(scene, SMALL + (NESTED - MODEL if modelled else 0))
            if model.to.kind == TO_ROOM:
                room = model.to.room
                eye = model.to.at
                ray = model.ray
                came = (came + model.to.far) / small
                foot /= small
                focus /= small
                modelled = True
                continue
            modelled = True
            comptime if not direct:
                var footed = (came + model.to.far) / small
                if model.to.kind == TO_WALL:
                    sum += cut_through(scene, model.to.room, model.to.at, model.to.lip, footed) * left
                else:
                    # Its outside: black steel, a line of light along its edges.
                    var line = max(footed / number(scene, FOCAL) * 1.4, Float32(1.4))
                    var rim = _smooth(line * 2, line, model.to.lip)
                    var lit = light(scene, pixels, room, -1, began + ray * model.to.far, model.to.at)
                    sum += (Vec(0.007, 0.007, 0.008) + lit * 0.10 + Vec(0.012, 0.012, 0.013) * max(model.to.at[1], Float32(0)) + ACCENT * (0.35 * rim)) * left
            break
        comptime if direct:
            break
        # Through the wall of glass, from whichever side.
        var open_ = eye[2] < number(scene, FRONT)
        var pane = glazed(scene, eye, ray, open_)
        if pane.left < 1 or pane.at[2] != eye[2]:
            sum += pane.colour * left
            left *= pane.left
            eye = pane.at
            open_ = not open_
            if left < 0.004:
                break
        var bottom = _landing(scene, eye, ray, open_) if straight else NOWHERE
        if bottom == NOWHERE:
            if open_ and number(scene, DEPTH) >= 0.01 and over_house(scene, eye, ray):
                var out = Out(ray, eye, left, True)
                if straight:
                    sky = out
                else:
                    sky_mirrored = out
            elif left > 0.004:
                sum += around(scene, pixels, room, eye, ray, came, open_) * left
            break
        var floor_ = ground(scene, pixels, room, eye, ray, bottom, came, open_)
        sum += floor_.colour * left
        left *= floor_.mirror
        eye = floor_.at
        ray = floor_.ray
        rough = floor_.rough
        foot = floor_.foot
        straight = False
    if modelled:  # What is drawn coarser is looked up where the ray began.
        eye = from_eye
        ray = from_ray
        came = 0
    comptime if direct:
        return Seen(first, over, eye, ray, came)
    for n in range(2):
        var out = sky if n == 0 else sky_mirrored
        if out.left > 0:
            var c = outdoors(scene, out.ray)
            if out.railed:
                c = railed(scene, out.eye, out.ray, c)
            sum += c * out.left
    # A flat desktop's ground where there is no depth.
    return Seen(sum * depth + DESK * (1 - depth), 0, eye, ray, came)


@always_inline
def _air(scene: ReadWords, pixels: ReadWords, eye: Vec, ray: Vec) -> Vec:
    """The haze along a ray, of the room it goes through."""
    var room = whole(scene, HERE)
    var at = eye
    if whole(scene, HOUSED) != 0:
        var to = arrive(scene, eye, ray)
        if to.kind != TO_ROOM:
            return vec(0, 0, 0)
        room = to.room
        at = to.at
    return haze(scene, pixels, room, at, ray, min(_bottom(scene, at, ray), number(scene, FOCUS) * 3))


def behind[width: Int](x: Int, y: Int, back: Words, scene: ReadWords, pixels: ReadWords):
    """The room without its windows, a pixel for COARSE of the screen's a side, and after it the haze alone."""
    var step = whole(scene, COARSE)
    var w = Int(number(scene, WIDTH)) // step + 2
    var size = w * (Int(number(scene, HEIGHT)) // step + 2)
    comptime for lane in range(width):
        var ray = _ray(scene, Float32((x + lane) * step), Float32(y * step))
        var eye = vector(scene, EYE)
        var air = _air(scene, pixels, eye, ray)
        back.unsafe_offset(y * w + x + lane)[] = _packed(_view[False](scene, pixels, eye, ray).colour)
        back.unsafe_offset(size + y * w + x + lane)[] = _packed(air)


def draw[width: Int](x: Int, y: Int, screen: Words, scene: ReadWords, pixels: ReadWords, back: ReadWords):
    """The windows at a pixel of the screen, before the room that `behind` drew."""
    var w = number(scene, WIDTH)
    var h = number(scene, HEIGHT)
    var step = whole(scene, COARSE)
    var coarse_w = Int(w) // step + 2
    comptime for lane in range(width):
        var eye = vector(scene, EYE)
        var ray = _ray(scene, Float32(x + lane) + 0.5, Float32(y) + 0.5)
        var seen = _view[True](scene, pixels, eye, ray)
        var c = seen.colour
        if seen.over < 0.98:
            # Where the ray, bent by a pane or not, comes out on the screen.
            var far = min(_bottom(scene, seen.eye, seen.ray), number(scene, FOCUS) * 20)
            var out = seen.eye + seen.ray * far - eye
            if seen.came > 0:
                out = ray * seen.came + seen.ray * far
            var part = number(scene, FOCAL) / max(dot(out, vector(scene, EYE + 12)), Float32(1))
            var sx = w / 2 + number(scene, ACROSS) + dot(out, vector(scene, EYE + 4)) * part
            var sy = h / 2 - number(scene, RISE) - dot(out, vector(scene, EYE + 8)) * part
            var there = _coarse(back, 0, coarse_w, sx.clamp(0, w) / Float32(step), sy.clamp(0, h) / Float32(step))
            c += there * (1 - seen.over)
        var hazy = _coarse(
            back, coarse_w * (Int(h) // step + 2), coarse_w, (Float32(x + lane) + 0.5) / Float32(step), (Float32(y) + 0.5) / Float32(step)
        )
        c += hazy * (1 - seen.over * 0.75)
        comptime for n in range(2):
            var size = number(scene, LIGHTS + n * 4 + 3)
            if size > 0:
                var to = vector(scene, LIGHTS + n * 4) - eye
                var along = dot(to, ray)
                var off = (dot(to, to) - along * along) / (size * size)
                if along > 0:
                    c += ACCENT * (1.6 * exp(-off * 3) + 0.10 / (1 + off))
        # Darker to the corners where no window is, and a grain under a step of colour: no bands in the dark.
        var nx = (Float32(x + lane) + 0.5) / w - 0.5
        var ny = (Float32(y) + 0.5) / h - 0.5
        c = c * (1 - (1 - seen.over) * (nx * nx + ny * ny) * 0.9)
        var g = _grain(x + lane, y, number(scene, TIME) - floor(number(scene, TIME))) * 0.0016
        g *= sqrt(max(c[1], Float32(0))) * 2 + 0.05
        c += vec(g, g, g)
        screen.unsafe_offset(y * Int(w) + x + lane)[] = _word(c)


def plainly[width: Int](x: Int, y: Int, screen: Words, scene: ReadWords, pixels: ReadWords, back: ReadWords):
    """The windows without their light, before what the processor has drawn of the room (`Stage.sketch`): what is seen
    until the card's compiler has the room (`draw`)."""
    var w = number(scene, WIDTH)
    var step = whole(scene, COARSE)
    var coarse_w = Int(w) // max(step, 1) + 2
    var coarse_size = coarse_w * (Int(number(scene, HEIGHT)) // max(step, 1) + 2)
    comptime for lane in range(width):
        var eye = vector(scene, EYE)
        var ray = _ray(scene, Float32(x + lane) + 0.5, Float32(y) + 0.5)
        var start = eye
        var room = whole(scene, HERE)
        var came: Float32 = 0
        if whole(scene, HOUSED) != 0:
            var to = arrive(scene, eye, ray)
            room = to.room if to.kind == TO_ROOM else -1
            came = to.far if to.kind == TO_ROOM else Float32(0)
            eye = to.at if to.kind == TO_ROOM else eye
        var sum = vec(0, 0, 0)
        var left: Float32 = 1
        var after: Float32 = 1 - came
        for _ in range(4):
            var sheet = -1
            var far = NOWHERE
            var mx: Float32 = 0
            var my: Float32 = 0
            for i in range(whole(scene, COUNT)):
                var one = HEAD + i * SHEET
                var axis = vector(scene, one + CENTRE + 12)
                var turned = dot(ray, axis)
                var carried = whole(scene, one + ROOM) == OUTSIDE  # Before the house, told from the eye there.
                if (whole(scene, one + ROOM) != room and not carried) or whole(scene, one + MATERIAL) == SHARDED or number(scene, one + SEEN) < 0.01 or abs(turned) < 0.01:
                    continue
                var from_ = start - ray * -came if carried else eye
                var way = dot(vector(scene, one + CENTRE) - from_, axis) / turned
                if way <= after or way >= far:
                    continue
                var on = from_ + ray * way - vector(scene, one + CENTRE)
                var across = dot(on, vector(scene, one + CENTRE + 4))
                var up = dot(on, vector(scene, one + CENTRE + 8))
                var half_h = number(scene, one + HALF_H)
                if abs(across) > number(scene, one + HALF_W) or up < -half_h or up > half_h + number(scene, one + STRIP):
                    continue
                sheet = one
                far = way
                mx = across
                my = up
            if sheet < 0:
                break
            after = far
            var half_w = number(scene, sheet + HALF_W)
            var half_h = number(scene, sheet + HALF_H)
            var strip = number(scene, sheet + STRIP)
            var foot = (came + far) / number(scene, FOCAL)
            var u = (mx + half_w) / (2 * half_w)
            var spread = foot / number(scene, sheet + SCALE)
            var over = number(scene, sheet + SEEN)
            var c = Vec(0.0148, 0.0148, 0.0148)
            var thing = whole(scene, sheet + MATERIAL) == OBJECT
            if my <= half_h:
                var v = ((half_h - my) / (2 * half_h)).clamp(0, 1)
                c = picture(scene, pixels, sheet, u, v, max(spread, Float32(1)))
                if thing:
                    sum += c * (left * over)
                    left *= 1 - clear(scene, pixels, sheet, u, v, max(spread, Float32(1))) * over
                    continue
            elif thing:
                continue
            elif whole(scene, sheet + LABEL_H) > 0:
                c = strip_of(scene, pixels, sheet, u, (half_h + strip - my) / strip, max(spread, Float32(1)))
            var inside = min(half_w - abs(mx), min(half_h + strip - my, my + half_h))
            if inside < max(foot * 1.4, Float32(1.4)):
                c = c * 0.1 + (ACCENT if whole(scene, sheet + LIT) == 1 else Vec(0.13, 0.13, 0.128)) * 0.9
            sum += c * (left * over)
            left *= 1 - over
            if left < 0.02:
                break
        var ground_ = DESK
        if step > 0 and left > 0.01:
            var bx = (Float32(x + lane) + 0.5) / Float32(step)
            var by = (Float32(y) + 0.5) / Float32(step)
            ground_ = _coarse(back, 0, coarse_w, bx, by) + _coarse(back, coarse_size, coarse_w, bx, by)
        screen.unsafe_offset(y * Int(w) + x + lane)[] = _word(sum + ground_ * left)


def noted[width: Int](x: Int, y: Int, screen: Words, note: ReadWords, across: Int32, left: Int32, top: Int32, wide: Int32):
    """A board over the room; where it is clear, the picture is seen darker under it."""
    comptime for lane in range(width):
        var at = (Int(top) + y) * Int(across) + Int(left) + x + lane
        var under = screen.unsafe_offset(at)[]
        var over = note.unsafe_offset(y * Int(wide) + x + lane)[]
        var sum = UInt32(0xFF000000)
        comptime for part in range(3):
            comptime shift = UInt32(part * 8)
            sum |= ((over >> shift) & 0xFF if over >= 0xFF000000 else max(((under >> shift) & 0xFF) / 5, (over >> shift) & 0xFF)) << shift
        screen.unsafe_offset(at)[] = sum


comptime STRAND = 36  # Words of a cable's piece: how many points, half its thickness, how fast something runs through it and how far that
comptime STRAND_POINTS = 9  # has come, its length before this piece, how lit it is and whether it is a socket; then its points from STRAND_AT.
comptime STRAND_AT = 8


@always_inline
def _hidden(scene: ReadWords, eye: Vec, ray: Vec, until: Float32) -> Bool:
    """Whether a window hangs before that point."""
    for i in range(whole(scene, COUNT)):
        var sheet = HEAD + i * SHEET
        var made = whole(scene, sheet + MATERIAL)
        if whole(scene, sheet + ROOM) != whole(scene, HERE) or made == SHARDED or made == OBJECT or number(scene, sheet + SEEN) < 0.5:
            continue
        if hit[False](scene, sheet, eye, ray, 0).far < until:
            return True
    return False


def cabled[width: Int](x: Int, y: Int, screen: Words, scene: ReadWords, strands: ReadWords, first: Int32, left: Int32, top: Int32):
    """A piece of a cable over the picture, in the rectangle from LEFT and TOP on that it is seen in: round, and light runs through it
    as the bytes do. FIRST: its words."""
    var strand = Int(first)
    var w = Int(number(scene, WIDTH))
    comptime for lane in range(width):
        var px = Int(left) + x + lane
        var py = Int(top) + y
        var eye = vector(scene, EYE)
        var ray = _ray(scene, Float32(px) + 0.5, Float32(py) + 0.5)
        var thick = number(strands, strand + 1)
        var best: Float32 = 0  # How much of the pixel it covers,
        var far = NOWHERE  # and there: how far, how far along the cable, and from the axis to the ray.
        var along: Float32 = 0
        var aside = vec(0, 0, 0)
        var run = number(strands, strand + 4)
        for n in range(whole(strands, strand) - 1):
            var a = vector(strands, strand + STRAND_AT + n * 3)
            var b = vector(strands, strand + STRAND_AT + n * 3 + 3)
            var way = b - a
            var size = max(length(way), Float32(0.001))
            var axis = way * (1 / size)
            var from_ = eye - a
            # Where the ray and the axis are nearest.
            var both = dot(ray, axis)
            var on_ray = dot(ray, from_)
            var on_axis = dot(axis, from_)
            var part = ((on_axis - both * on_ray) / max(1 - both * both, Float32(1e-4))).clamp(0, size)
            var t = part * both - on_ray
            var gap = from_ + ray * t - axis * part
            var pixel = max(t, Float32(1)) / number(scene, FOCAL)
            var cover = ((thick - length(gap)) / pixel + 0.5).clamp(0, 1)
            if t > 1 and cover > 0.01 and (cover > best + 0.05 or (cover > best - 0.05 and t < far)):
                best = cover
                far = t
                along = run + part
                aside = gap
            run += size
        if best > 0.01 and not _hidden(scene, eye, ray, far - thick * 1.5):
            var out = aside * (1 / thick)
            var toward = sqrt(max(1 - dot(out, out), Float32(0)))
            var normal = out - ray * toward
            var sun = max(dot(normal, vec(-0.36, 0.80, 0.48)), Float32(0))
            var shine = max(dot(normal, unit(vec(-0.36, 0.80, 0.48) - ray)), Float32(0))
            shine = shine * shine
            shine = shine * shine
            shine = shine * shine
            shine = shine * shine
            var lit = number(strands, strand + 5)
            var c = vec(0, 0, 0)
            if whole(strands, strand + 6) == 1:  # A socket: a ring, its middle dark until something can be plugged there.
                var rim = _smooth(0.52, 0.66, sqrt(dot(out, out)))
                c = ACCENT * ((0.10 + 0.55 * sun + 0.35 * lit) * rim) + (GLOOM * 1.5 + ACCENT * lit) * (1 - rim)
            else:
                # Woven: a thread's shade goes round it and along.
                var weave = along / (thick * 1.9)
                var thread = abs(weave - floor(weave) - 0.5) * 2
                c = ACCENT * ((0.035 + 0.30 * sun) * (0.72 + 0.28 * thread)) + ACCENT * (0.30 * lit)
                var beat = along / (thick * 26) - number(strands, strand + 3)
                beat = (beat - floor(beat) - 0.5) * 7
                c += vec(1.25, 1.0, 0.48) * (exp(-beat * beat) * number(strands, strand + 2) * (0.35 + 0.65 * toward))
            c += vec(1, 1, 1) * (shine * 0.22)
            var at = py * w + px
            var was = screen.unsafe_offset(at)[]
            var under = vec(Float32(Int(was & 0xFF)), Float32(Int((was >> 8) & 0xFF)), Float32(Int((was >> 16) & 0xFF))) * (1.0 / 255.0)
            screen.unsafe_offset(at)[] = _word(under * under * (1 - best) + c * best)
