"""The picture's kernels. A pixel is a ray through a tree about the bodies (gravity.c's `grow`), numbered as a
heap, so that a ray needs no stack. What light falls on a thing (the sun, the sky, once
off another thing) is found with a ray or two a pixel, kept where the same place was in the picture before, and smoothed over what lies
in one plane; what shines itself, the letters, stays sharp."""

from std.bit import count_trailing_zeros
from std.math import cos, exp, floor, sin, sqrt
from std.memory import bitcast

from space import Turn, Vec, cross, dot, unit, vec
from tina.device import ReadWords, Words

comptime NODE = 8  # As gravity.h.
comptime ITEM = 24
comptime TEXT_WORDS = 2400
comptime FAR_WORDS = 520
comptime MOST = 2048
comptime ITEMS_AT = MOST * 2 * NODE  # In the scene's words, after the nodes.
comptime SCENE = ITEMS_AT + MOST * ITEM

# The head: the eye as ui.c gives it, sixteen words, and the picture before's; then
comptime ASIDE = 3
comptime ABOVE = 7
comptime FOCAL = 11
comptime SAID = 15  # How much is seen of the words over the picture.
comptime BEFORE = 16
comptime W = 32
comptime H = 33
comptime NODES = 34
comptime FRAME = 35
comptime SCREEN_W = 36
comptime SCREEN_H = 37
comptime JITTER = 38  # And the one before.
comptime KEEPS = 43  # Of how many pictures the light is the mean.
comptime DEAD = 44  # 1 while no engine moves the city.
comptime BOUNCE = 45  # Integer: 1 with light off other things, 0 a device that is slow.
comptime CLEAR = 46  # How far from the eye nothing is seen: what stands before a brick that is read.
comptime DUST = 64  # Clouds of dust, five numbers each: where, how wide, how thick.
comptime CLOUDS = 12
comptime HEAD = 128

comptime MEANS = 0  # The small words: each letter's mean cover, the inks, the letters' pictures.
comptime INKS = 96
comptime GLYPHS = 256
comptime GLYPH_W = 24
comptime GLYPH_H = 56
comptime NOWHERE: Float32 = 1e9
comptime GROUND: UInt32 = 0xFFFF
comptime SIGN: Float32 = 0.09  # A letter's width on a broken brick's line, as gravity.c has it.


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
def put(words: Words, at: Int, v: Vec):
    comptime for i in range(3):
        words.unsafe_offset(at + i)[] = bitcast[DType.uint32](v[i])


@always_inline
def turned(q: Vec, w: Float32, v: Vec) -> Vec:
    var t = cross(q, v) * 2
    return v + t * w + cross(q, t)


@always_inline
def mixed(n: UInt32) -> UInt32:
    var x = n * 747796405 + 2891336453
    x = ((x >> ((x >> 28) + 4)) ^ x) * 277803737
    return (x >> 22) ^ x


@always_inline
def chance(n: UInt32) -> Float32:
    return Float32(Int(mixed(n) >> 8)) * Float32(1.0 / 16777216.0)


@fieldwise_init
struct Hit(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var t: Float32
    var item: Int32  # -1 the ground.
    var face: Int32  # 0 and 1 its ends, 2 its top, 3 its foot, 4 its front, 5 its back; a ball 6.


@always_inline
def trace(scene: ReadWords, count: Int, o: Vec, d: Vec, far: Float32, any: Bool) -> Hit:
    """What the ray from O along D meets first before FAR, or, for a shadow, whether it meets ANY thing."""
    var ix = 1 / (d.x if abs(d.x) > 1e-7 else Float32(1e-7))
    var iy = 1 / (d.y if abs(d.y) > 1e-7 else Float32(1e-7))
    var iz = 1 / (d.z if abs(d.z) > 1e-7 else Float32(1e-7))
    # Apart, not one Hit: Mojo's WGSL names a frozen struct it never declares.
    var near = far
    var hit: Int32 = -2
    var face: Int32 = 0
    if d.y < -1e-6:
        var t = -o.y * iy
        if t > 0 and t < far:
            near = t
            hit = -1
            face = 2

    @always_inline
    def enters(n: Int) {imm} -> Float32:
        """Where the ray enters a node's box, NOWHERE where it doesn't before what it met."""
        var ax = (number(scene, n) - o.x) * ix
        var bx = (number(scene, n + 4) - o.x) * ix
        var ay = (number(scene, n + 1) - o.y) * iy
        var by = (number(scene, n + 5) - o.y) * iy
        var az = (number(scene, n + 2) - o.z) * iz
        var bz = (number(scene, n + 6) - o.z) * iz
        var enter = max(max(min(ax, bx), min(ay, by)), max(min(az, bz), Float32(0)))
        var leave = min(min(max(ax, bx), max(ay, by)), min(max(az, bz), near))
        return enter if enter <= leave else NOWHERE

    # The nodes are numbered as a heap's: LEFT has a bit for each level above whose other half is still to be seen.
    var i = 1
    var left: UInt32 = 0
    var goes = count > 1 and enters(NODE) < NOWHERE
    while goes:
        # Down, the nearer half first, as far as its boxes are met.
        var item = whole(scene, i * NODE + 7)
        var down = item == 0
        while down:
            var a = enters(i * 2 * NODE)
            var b = enters((i * 2 + 1) * NODE)
            down = a < NOWHERE or b < NOWHERE
            if down:
                left = (left << 1) | (UInt32(1) if a < NOWHERE and b < NOWHERE else UInt32(0))
                i = i * 2 + (1 if b < a else 0)
                item = whole(scene, i * NODE + 7)
                down = item == 0
        if item != 0:
            against(scene, item, o, d, near, hit, face)
        goes = left != 0 and not (any and hit >= 0)
        if goes:
            var up = count_trailing_zeros(left)
            i = (i >> Int(up)) ^ 1
            left = (left >> up) ^ 1
    return Hit(near, hit, face)


@always_inline
def against(scene: ReadWords, item: Int, o: Vec, d: Vec, mut near: Float32, mut hit: Int32, mut face: Int32):
    """Where the ray meets this body before NEAR, that becomes what it met."""
    var at = ITEMS_AT + (item - 1) * ITEM
    var half = vector(scene, at + 7)
    var from_it = o - vector(scene, at)
    if half.y == 0:
        var b = dot(from_it, d)
        var under = b * b - dot(from_it, from_it) + half.x * half.x
        if under > 0:
            var t = -b - sqrt(under)
            if t > 0 and t < near:
                near = t
                hit = Int32(item - 1)
                face = 6
        return
    var q = -vector(scene, at + 3)
    var w = number(scene, at + 6)
    var p = turned(q, w, from_it)
    var v = turned(q, w, d)
    var jx = 1 / (v.x if abs(v.x) > 1e-7 else Float32(1e-7))
    var jy = 1 / (v.y if abs(v.y) > 1e-7 else Float32(1e-7))
    var jz = 1 / (v.z if abs(v.z) > 1e-7 else Float32(1e-7))
    var nx = -p.x * jx - half.x * abs(jx)
    var ny = -p.y * jy - half.y * abs(jy)
    var nz = -p.z * jz - half.z * abs(jz)
    var enter = max(max(nx, ny), nz)
    var end = min(min(-p.x * jx + half.x * abs(jx), -p.y * jy + half.y * abs(jy)), -p.z * jz + half.z * abs(jz))
    if enter >= end or enter <= 0 or enter >= near:
        return
    near = enter
    hit = Int32(item - 1)
    if enter == nx:
        face = 1 if v.x > 0 else 0
    elif enter == ny:
        face = 3 if v.y > 0 else 2
    else:
        face = 5 if v.z > 0 else 4


@always_inline
def sun_way() -> Vec:
    return unit(vec(-0.72, 0.20, 0.18))


@always_inline
def sunlight(head: ReadWords) -> Vec:
    return vec(1.0, 0.52, 0.27) * 2.5 if number(head, DEAD) == 0 else vec(1.0, 0.16, 0.08) * 1.5


@always_inline
def sky(d: Vec, dead: Float32) -> Vec:
    """An evening: blue above, the last light low about the sun."""
    var up = max(d.y, Float32(0))
    var near = max(dot(d, sun_way()), Float32(0))
    var low = exp(-up * 5.5)
    var toward = near * near
    var out = vec(0.026, 0.044, 0.095) * (0.45 + 0.75 * exp(-up * 2.2)) + (vec(0.055, 0.050, 0.075) + vec(0.75, 0.30, 0.085) * (toward * toward)) * low
    var disc = near * near * near * near
    disc = disc * disc * disc * disc
    disc = disc * disc
    out = out * 0.58 + vec(1.0, 0.45, 0.16) * (disc * 0.8)
    if dead != 0:
        out = vec(0.11, 0.022, 0.018) * (0.25 + 1.4 * low)
    return out


@always_inline
def unpacked(word: UInt32) -> Vec:
    """A mean's light, kept as its root."""
    var out = vec(Float32(Int(word & 255)), Float32(Int((word >> 8) & 255)), Float32(Int((word >> 16) & 255))) * Float32(1.0 / 255.0)
    return out * out * 2.1


@always_inline
def letter(small: ReadWords, c: Int, u: Float32, v: Float32) -> Float32:
    """How much the letter C covers at U, V of its cell."""
    if c <= 32 or c > 127:
        return 0
    return Float32(Int(small.unsafe_offset(GLYPHS + ((c - 32) * GLYPH_H + Int(v * GLYPH_H).clamp(0, GLYPH_H - 1)) * GLYPH_W + Int(u * GLYPH_W).clamp(0, GLYPH_W - 1))[])) * Float32(1.0 / 255.0)


@always_inline
def writing(text: ReadWords, away: ReadWords, small: ReadWords, item: Int, face: Int, q: Vec, half: Vec, pixel: Float32, dice: Float32, typed: Int) -> Vec:
    """The light of what is written on a brick at Q of its own, seen by a pixel so wide. TYPED: its first letters alone, and a cursor; 0 all."""
    var none = vec(0, 0, 0)
    if face >= 4:
        var u = ((q.x if face == 4 else -q.x) / half.x * 0.5 + 0.5 - 0.025) / 0.95
        var v = (0.5 - q.y / half.y * 0.5 - 0.03) / 0.94
        if u < 0 or v < 0 or u >= 1 or v >= 1:
            return none
        var row = Int(v * 24) + (24 if face == 5 else 0)
        var column = Int(u * 100)
        var wide = pixel * 52 * (0.7 + 0.6 * dice)  # Letters a pixel.
        if typed > 0:
            var so_far = Int(v * 24) * 100 + column
            if so_far >= typed:
                return vec(2.2, 1.5, 0.35) if so_far < typed + 3 else none
        if wide < 5:
            var word = text.unsafe_offset(item * TEXT_WORDS + (row * 100 + column) // 2)[]
            word = (word >> 16) if column & 1 == 1 else word & 0xFFFF
            var c = Int(word & 127)
            if c <= 32:
                return none
            var ink = vector(small, INKS + Int((word >> 7) & 7) * 3)
            if wide < 0.9:
                return ink * (letter(small, c, u * 100 - Float32(column), v * 24 - floor(v * 24)) * 2.1)
            return ink * (number(small, MEANS + c - 32) * 2.1)
        var far = away.unsafe_offset(item * FAR_WORDS)
        if wide < 14:
            return unpacked(far.unsafe_offset(row * 10 + column // 10)[])
        if wide < 45:
            return unpacked(far.unsafe_offset(480 + row // 8 * 5 + column // 20)[])
        return unpacked(far.unsafe_offset(510 + face - 4)[])
    # Its file's name on its top and its ends, and there which lines it holds.
    if face == 3:
        return none
    var far = away.unsafe_offset(item * FAR_WORDS + 512)
    var along = (q.x if face == 2 else (-q.z if face == 0 else q.z))
    var room = half.x if face == 2 else half.z
    var down = q.z if face == 2 else -q.y
    var second = face != 2 and down > 0.06
    var from_at = 16 if second else 0
    var size = 0
    while size < 16 and (far.unsafe_offset((from_at + size) >> 2)[] >> UInt32(((from_at + size) & 3) * 8)) & 255 != 0:
        size += 1
    var each = room * 1.72 / Float32(max(size, 9))
    var tall = each * 2.33
    var u = along / each + Float32(size) * 0.5
    var v = down / tall + (0.5 if face == 2 else (Float32(1.0) if not second else -0.06 / tall))
    if u < 0 or v < 0 or v >= 1 or u >= Float32(size):
        return none
    var i = from_at + Int(u)
    var c = Int((far.unsafe_offset(i >> 2)[] >> UInt32((i & 3) * 8)) & 255)
    var cover = letter(small, c, u - floor(u), v) if pixel < each else number(small, MEANS + max(c - 32, 0))
    return vec(0.95, 0.70, 0.24) * (cover * Float32(0.42 if second else 0.85))


@always_inline
def rod(text: ReadWords, small: ReadWords, line: Int, face: Int, q: Vec, half: Vec, pixel: Float32) -> Vec:
    """The light of a line of a broken brick, on each of its rod's four sides: LINE has the brick, the row there, the first letter."""
    if face < 2:
        return vec(0, 0, 0)
    var along = (-q.x if face == 5 else q.x) + half.x
    var down = (q.z if face == 2 else (-q.z if face == 3 else -q.y)) / half.y * 0.5 + 0.5
    var letters = along / SIGN
    var column = (line & 255) + Int(letters)
    if column > 99:
        return vec(0, 0, 0)
    var word = text.unsafe_offset(((line >> 16) & 0x7FFF) * TEXT_WORDS + (((line >> 8) & 255) * 100 + column) // 2)[]
    word = (word >> 16) if column & 1 == 1 else word & 0xFFFF
    var c = Int(word & 127)
    if c <= 32:
        return vec(0, 0, 0)
    var ink = vector(small, INKS + Int((word >> 7) & 7) * 3)
    return ink * ((letter(small, c, letters - floor(letters), down) if pixel < SIGN else number(small, MEANS + c - 32)) * 2.1)


@fieldwise_init
struct Place(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """What a ray met: which way it looks, what it is made of, what it shines with."""

    var normal: Vec
    var own: Vec
    var shine: Vec


@always_inline
def met(scene: ReadWords, text: ReadWords, away: ReadWords, small: ReadWords, head: ReadWords, hit: Hit, p: Vec, d: Vec, pixel: Float32, dice: Float32) -> Place:
    if hit.item < 0:
        # The square: dark slabs, their joints.
        var gx = abs(p.x * 0.25 - floor(p.x * 0.25) - 0.5)
        var gz = abs(p.z * 0.25 - floor(p.z * 0.25) - 0.5)
        var joint = max(gx, gz) > 0.5 - 0.006 - pixel * 0.12
        var slab = mixed(UInt32((Int(floor(p.x * 0.25)) + 4096) * 8192 + Int(floor(p.z * 0.25)) + 4096)) & 255
        var own = vec(0.030, 0.032, 0.038) * (0.75 + Float32(Int(slab)) * 0.0018)
        if joint:
            own = own * (0.45 + min(pixel * 3, Float32(0.5)))
        var shine = vec(0, 0, 0)
        return Place(vec(0, 1, 0), own, shine)
    var at = ITEMS_AT + Int(hit.item) * ITEM
    var q = vector(scene, at + 3)
    var w = number(scene, at + 6)
    var half = vector(scene, at + 7)
    if hit.face == 6:
        var normal = unit(p - vector(scene, at))
        var rim = 1 - max(-dot(normal, d), Float32(0))
        return Place(normal, vec(0.10, 0.06, 0.04), vec(1.0, 0.33, 0.06) * (1.1 + 1.6 * rim * rim))
    var own_p = turned(-q, w, p - vector(scene, at))
    var side = vec(0, 0, 0)
    var a = 0
    if hit.face < 2:
        side.x = 1 if hit.face == 0 else -1
    elif hit.face < 4:
        side.y = 1 if hit.face == 2 else -1
        a = 1
    else:
        side.z = 1 if hit.face == 4 else -1
        a = 2
    # Its edges are broken a little: they catch the light.
    var bent = side
    var edge: Float32 = 1
    comptime for i in range(3):
        if i != a:
            var gone = half[i] - abs(own_p[i])
            edge = min(edge, gone)
            if gone < 0.022:
                bent[i] = (0.75 if own_p[i] > 0 else Float32(-0.75)) * (1 - gone / 0.022)
    var normal = unit(turned(q, w, bent if pixel < 0.03 else side))
    var grain = Float32(Int(mixed(UInt32(Int(hit.item)) + 77) & 255)) * Float32(1.0 / 255.0)
    # Slate: each its own shade, its layers seen from near.
    var layers = Float32(Int(mixed(UInt32(Int((own_p[1 if a != 1 else 2] + 2) * 90)) + UInt32(Int(hit.item)) * 131) & 255)) * Float32(1.0 / 255.0)
    var own = vec(0.046, 0.054, 0.070) * (0.60 + 0.65 * grain) * (1 + (layers - 0.5) * 0.16 * (1 - pixel * 60).clamp(0, 1))
    var line = whole(scene, at + 23)
    var shine = writing(text, away, small, Int(hit.item), Int(hit.face), own_p, half, pixel, dice, whole(scene, at + 19)) if line == 0 else rod(text, small, line, Int(hit.face), own_p, half, pixel)
    if hit.face >= 4 and line == 0:
        # The lines of a function that has just run: windows with the light on.
        var u = own_p.x / half.x * 0.5 + 0.5
        var v = (0.5 - own_p.y / half.y * 0.5 - 0.03) / 0.94
        if u > 0.03 and u < 0.97 and v >= 0 and v < 1 and (whole(scene, at + 20 + Int(hit.face) - 4) >> Int(v * 24)) & 1 == 1:
            shine = (shine * 1.6 + vec(1.0, 0.50, 0.13) * 0.40) * number(scene, at + 22) + shine * (1 - number(scene, at + 22))
    var heat = number(scene, at + 17)
    if heat > 0.01:
        # It has just been put together.
        shine = shine * (1 + heat * 2.5) + vec(1.0, 0.50, 0.08) * (heat * (0.10 + 1.6 * exp(-edge * 26)))
    var file = whole(scene, at + 18)
    if file > 0:
        # Each file its own colour, as stone from one quarry.
        var hue = Float32(file) * 0.618034
        own = scaled(own, vec(1.1 + 0.52 * cos(6.2832 * hue), 1.1 + 0.42 * cos(6.2832 * (hue - 0.333)), 1.1 + 0.60 * cos(6.2832 * (hue - 0.667))))
    return Place(normal, own, shine)


@always_inline
def scaled(a: Vec, b: Vec) -> Vec:
    return vec(a.x * b.x, a.y * b.y, a.z * b.z)


@always_inline
def over_half(n: Vec, a: Float32, b: Float32) -> Vec:
    """A way off a plane that looks along N, by its cosine."""
    var turn = a * 6.2831853
    var y = 1 - 2 * b
    var r = sqrt(max(1 - y * y, Float32(0)))
    return unit(n * 1.001 + vec(r * cos(turn), y, r * sin(turn)))


@always_inline
def _way(head: ReadWords, x: Float32, y: Float32, at: Int) -> Vec:
    return unit(
        vector(head, at + 12) * number(head, at + FOCAL)
        + vector(head, at + 4) * (x - Float32(whole(head, W)) * 0.5 - number(head, at + ASIDE))
        + vector(head, at + 8) * (Float32(whole(head, H)) * 0.5 - y - number(head, at + ABOVE))
    )


@always_inline
def dusted(head: ReadWords, o: Vec, d: Vec, t: Float32, shine: Vec, dead: Float32) -> Tuple[Vec, Float32]:
    """SHINE from T away through the dust, and how much of it comes through."""
    var deep: Float32 = 0
    comptime for i in range(CLOUDS):
        var thick = number(head, DUST + i * 5 + 4)
        if thick > 0:
            var wide = number(head, DUST + i * 5 + 3)
            var to = vector(head, DUST + i * 5) - o
            var at = dot(to, d)
            var off = to - d * at
            var p = off * (2.6 / wide) + vec(Float32(i) * 1.7, thick, 0)
            var ragged = 1 + 0.34 * sin(p.x * 2.1 + p.y * 1.3) * sin(p.y * 2.7 - p.z * 1.9) + 0.22 * sin(p.z * 5.3 + p.x * 4.1) * sin(p.y * 6.1 + p.x)
            var part = ((t - at) / wide * 0.6 + 0.5).clamp(0, 1) * (at / wide + 0.5).clamp(0, 1)
            deep += thick * exp(-dot(off, off) / (wide * wide)) * ragged * part
    if deep <= 0.001:
        return (shine, Float32(1))
    var through = exp(-deep)
    var near = max(dot(d, sun_way()), Float32(0))
    var own = vec(0.125, 0.092, 0.080) + vec(0.55, 0.25, 0.10) * (near * near * near * 0.8 + 0.06)
    if dead != 0:
        own = vec(0.16, 0.04, 0.03)
    return (shine * through + own * (1 - through), through)


def look[width: Int](x: Int, y: Int, places: Words, shines: Words, light: Words, scene: ReadWords, text: ReadWords, away: ReadWords, small: ReadWords, head: ReadWords):
    """What a pixel sees: PLACES the thing, how far, which way it looks; SHINES its own light and its colour; LIGHT what falls on it, by chance."""
    var w = whole(head, W)
    if x >= w or y >= whole(head, H):
        return
    var count = whole(head, NODES)
    var i = y * w + x
    var o = vector(head, 0)
    var d = _way(head, Float32(x) + number(head, JITTER), Float32(y) + number(head, JITTER + 1), 0)
    var seed = mixed(UInt32(i) + UInt32(whole(head, FRAME)) * 1973931) 
    var clear = number(head, CLEAR)
    var hit = trace(scene, count, o + d * clear, d, NOWHERE, False)
    hit.t += clear
    var dead = number(head, DEAD)
    if hit.item == -2:
        places.unsafe_offset(i * 3)[] = 0
        places.unsafe_offset(i * 3 + 1)[] = bitcast[DType.uint32](NOWHERE)
        places.unsafe_offset(i * 3 + 2)[] = 0
        put(shines, i * 4, dusted(head, o, d, 4000, sky(d, dead), dead)[0])
        shines.unsafe_offset(i * 4 + 3)[] = 0
        put(light, i * 3, vec(0, 0, 0))
        return
    var p = o + d * hit.t
    var pixel = hit.t / number(head, FOCAL)
    var place = met(scene, text, away, small, head, hit, p, d, pixel, chance(seed + 9))
    var n = place.normal
    var off = p + n * (0.004 + hit.t * 0.00004)
    var sun = sun_way()
    var sunny = sunlight(head)
    # The sun is a disc: its shadows grow soft with their length.
    var fall = vec(0, 0, 0)
    var facing = dot(n, sun)
    if facing > 0:
        var toward = unit(sun + vec(chance(seed + 1) - 0.5, chance(seed + 2) - 0.5, chance(seed + 3) - 0.5) * 0.045)
        if trace(scene, count, off, toward, 300, True).item < 0:
            fall = sunny * facing
    # The sky, or what stands before it, by one way at a time.
    if whole(head, BOUNCE) == 1:
        var way = over_half(n, chance(seed + 4), chance(seed + 5))
        var other = trace(scene, count, off, way, 160, False)
        if other.item == -2:
            fall += sky(way, dead)
        else:
            var there = p + way * other.t
            var that = met(scene, text, away, small, head, other, there, way, 1.2 + other.t * 0.3, 0.5)
            var got = vec(0.05, 0.06, 0.085)
            var lit = dot(that.normal, sun)
            if lit > 0 and trace(scene, count, there + that.normal * 0.01, sun, 200, True).item < 0:
                got += sunny * lit
            fall += scaled(that.own, got) + that.shine * Float32(1.0 if other.face != 6 else 2.6)
    else:
        fall += sky(vec(n.x * 0.5, 0.6 + n.y * 0.4, n.z * 0.5), dead) * (0.55 + 0.45 * n.y) * (Float32(1) - 0.5 * exp(-p.y * 0.3))
    var shine = place.shine
    # The square is polished, the bricks' edges a little: it mirrors the more the flatter one looks.
    if hit.item == -1 and hit.t < 900:
        var flat = 1 - max(-d.y, Float32(0))
        var much = 0.05 + 0.65 * flat * flat * flat * flat * flat
        var rough = Float32(0.010)
        var m = unit(vec(d.x + (chance(seed + 6) - 0.5) * rough, abs(d.y) + (chance(seed + 7) - 0.5) * rough, d.z + (chance(seed + 8) - 0.5) * rough))
        var mirrored = trace(scene, count, off, m, 400, False)
        var seen = sky(m, dead)
        if mirrored.item >= 0:
            var there = p + m * mirrored.t
            var that = met(scene, text, away, small, head, mirrored, there, m, pixel + mirrored.t / number(head, FOCAL) + 0.01, 0.5)
            var got = vec(0.07, 0.08, 0.11)
            var lit = dot(that.normal, sun)
            if lit > 0 and trace(scene, count, there + that.normal * 0.01, sun, 200, True).item < 0:
                got += sunny * lit
            seen = scaled(that.own, got) + that.shine
        shine += seen * much
    elif hit.item >= 0:
        var back = unit(sun - d)
        var gloss = max(dot(n, back), Float32(0))
        gloss = gloss * gloss * gloss * gloss
        gloss = gloss * gloss * gloss
        shine += fall * (gloss * 0.10)
    # The air between.
    var air = 1 - exp(-hit.t * 0.0012 - hit.t * hit.t * 0.000006)
    shine = shine * (1 - air) + sky(vec(d.x, max(d.y, Float32(0)), d.z), dead) * air
    var hazy = dusted(head, o, d, hit.t, shine, dead)
    shine = hazy[0]
    var own = place.own * ((1 - air) * hazy[1])
    places.unsafe_offset(i * 3)[] = (UInt32(Int(hit.item) + 1) if hit.item >= 0 else GROUND) | UInt32(Int(hit.face)) << 16
    places.unsafe_offset(i * 3 + 1)[] = bitcast[DType.uint32](hit.t)
    places.unsafe_offset(i * 3 + 2)[] = UInt32(Int(n.x * 500 + 512)) | UInt32(Int(n.y * 500 + 512)) << 10 | UInt32(Int(n.z * 500 + 512)) << 20
    put(shines, i * 4, shine)
    shines.unsafe_offset(i * 4 + 3)[] = UInt32(Int(sqrt(own.x) * 1023)) | UInt32(Int(sqrt(own.y) * 1023)) << 10 | UInt32(Int(sqrt(own.z) * 1023)) << 20
    put(light, i * 3, fall)


@always_inline
def was_at(head: ReadWords, scene: ReadWords, thing: UInt32, t: Float32, x: Int, y: Int) -> Vec:
    """Where in the picture before, in pixels, the place was that a pixel sees; its third how far from the eye."""
    var d = _way(head, Float32(x) + number(head, JITTER), Float32(y) + number(head, JITTER + 1), 0)
    var p = vector(head, 0) + d * min(t, Float32(4000))
    if thing != 0 and (thing & 0xFFFF) != GROUND:
        var at = ITEMS_AT + (Int(thing & 0xFFFF) - 1) * ITEM
        var own = turned(-vector(scene, at + 3), number(scene, at + 6), p - vector(scene, at))
        p = vector(scene, at + 10) + turned(vector(scene, at + 13), number(scene, at + 16), own)
    var from_eye = p - vector(head, BEFORE)
    var deep = dot(from_eye, vector(head, BEFORE + 12))
    if deep < 0.05:
        return vec(-9, -9, 0)
    var by = number(head, BEFORE + FOCAL) / deep
    return vec(
        dot(from_eye, vector(head, BEFORE + 4)) * by + Float32(whole(head, W)) * 0.5 + number(head, BEFORE + ASIDE),
        Float32(whole(head, H)) * 0.5 - number(head, BEFORE + ABOVE) - dot(from_eye, vector(head, BEFORE + 8)) * by, deep)


def keep[width: Int](x: Int, y: Int, kept: Words, light: ReadWords, places: ReadWords, before: ReadWords, places_before: ReadWords, scene: ReadWords, head: ReadWords):
    """The light with what fell on the same place in the pictures before; the fourth word counts them."""
    var w = whole(head, W)
    var h = whole(head, H)
    if x >= w or y >= h:
        return
    var i = y * w + x
    var thing = places.unsafe_offset(i * 3)[]
    var fresh = vector(light, i * 3)
    var count: Float32 = 0
    var sum = vec(0, 0, 0)
    if thing != 0:
        var was = was_at(head, scene, thing, number(places, i * 3 + 1), x, y)
        var fx = was.x - 0.5
        var fy = was.y - 0.5
        var x0 = Int(floor(fx))
        var y0 = Int(floor(fy))
        var much: Float32 = 0
        comptime for v in range(2):
            comptime for u in range(2):
                var a = x0 + u
                var b = y0 + v
                if a >= 0 and b >= 0 and a < w and b < h:
                    var j = b * w + a
                    if places_before.unsafe_offset(j * 3)[] == thing and ((thing & 0xFFFF) != GROUND or abs(number(places_before, j * 3 + 1) - number(places, i * 3 + 1)) < 4 + number(places, i * 3 + 1) * 0.1):
                        var weight = (1 - abs(fx - Float32(a))) * (1 - abs(fy - Float32(b))) + 0.001
                        sum += vector(before, j * 4) * weight
                        count += number(before, j * 4 + 3) * weight
                        much += weight
        if much > 0:
            sum = sum * (1 / much)
            count = count / much
        else:
            count = 0
    count = min(count + 1, number(head, KEEPS))
    put(kept, i * 4, sum + (fresh - sum) * (1 / count))
    kept.unsafe_offset(i * 4 + 3)[] = bitcast[DType.uint32](count)


def smooth[width: Int](x: Int, y: Int, into: Words, light: ReadWords, places: ReadWords, head: ReadWords, wide: Int32, apart: Int32):
    """The light over the places about that lie in the same plane, WIDE pixels from each other; APART: the words from one light to the next."""
    var w = whole(head, W)
    var h = whole(head, H)
    if x >= w or y >= h:
        return
    var i = y * w + x
    var own = vector(light, i * Int(apart))
    var thing = places.unsafe_offset(i * 3)[]
    if thing == 0:
        put(into, i * 3, own)
        return
    var side = places.unsafe_offset(i * 3 + 2)[]
    var n = vec(Float32(Int(side & 1023)) - 512, Float32(Int((side >> 10) & 1023)) - 512, Float32(Int((side >> 20) & 1023)) - 512) * 0.002
    var t = number(places, i * 3 + 1)
    var o = vector(head, 0)
    var p = _way(head, Float32(x), Float32(y), 0) * t
    var bright = max(max(own.x, own.y), own.z)
    var sum = own * 0.36
    var much: Float32 = 0.36
    comptime for v in range(-2, 3):
        comptime for u in range(-2, 3):
            comptime if u != 0 or v != 0:
                var a = x + u * Int(wide)
                var b = y + v * Int(wide)
                if a >= 0 and b >= 0 and a < w and b < h:
                    var j = b * w + a
                    var other = places.unsafe_offset(j * 3 + 2)[]
                    if other == side:
                        var q = _way(head, Float32(a), Float32(b), 0) * number(places, j * 3 + 1)
                        var gone = abs(dot(q - p, n))
                        if gone < 0.03 + t * 0.002:
                            var light_there = vector(light, j * Int(apart))
                            var differ = abs(max(max(light_there.x, light_there.y), light_there.z) - bright)
                            var weight = exp(-Float32(u * u + v * v) * 0.45 - differ / (0.12 + bright * 0.6))
                            sum += light_there * weight
                            much += weight
    put(into, i * 3, sum * (1 / much))


def join[width: Int](x: Int, y: Int, into: Words, light: ReadWords, shines: ReadWords, head: ReadWords):
    """What reaches the eye."""
    var w = whole(head, W)
    if x >= w or y >= whole(head, H):
        return
    var i = y * w + x
    var own = shines.unsafe_offset(i * 4 + 3)[]
    var colour = vec(Float32(Int(own & 1023)), Float32(Int((own >> 10) & 1023)), Float32(Int((own >> 20) & 1023))) * Float32(1.0 / 1023.0)
    put(into, i * 3, vector(shines, i * 4) + scaled(scaled(colour, colour), vector(light, i * 3)))


@always_inline
def tamed(c: Vec) -> Vec:
    """So that one very bright pixel does not outweigh its neighbours."""
    return c * (1 / (1 + max(max(c.x, c.y), c.z)))


def steady[width: Int](x: Int, y: Int, into: Words, colours: ReadWords, before: ReadWords, places: ReadWords, scene: ReadWords, head: ReadWords):
    """The picture's edges smooth: the mean of pictures, each a part of a pixel beside the other, where the same is still to be seen."""
    var w = whole(head, W)
    var h = whole(head, H)
    if x >= w or y >= h:
        return
    var i = y * w + x
    var now = tamed(vector(colours, i * 3))
    var low = now
    var high = now
    var near = i
    comptime for v in range(-1, 2):
        comptime for u in range(-1, 2):
            var j = (y + v).clamp(0, h - 1) * w + (x + u).clamp(0, w - 1)
            var c = tamed(vector(colours, j * 3))
            low = vec(min(low.x, c.x), min(low.y, c.y), min(low.z, c.z))
            high = vec(max(high.x, c.x), max(high.y, c.y), max(high.z, c.z))
            if number(places, j * 3 + 1) < number(places, near * 3 + 1):
                near = j
    var was = was_at(head, scene, places.unsafe_offset(near * 3)[], number(places, near * 3 + 1), near % w, near // w)
    var fx = was.x + Float32(x - near % w) - 0.5
    var fy = was.y + Float32(y - near // w) - 0.5
    if whole(head, FRAME) == 0 or fx < 0 or fy < 0 or fx >= Float32(w - 1) or fy >= Float32(h - 1):
        put(into, i * 3, now)
        return
    # The jitter is the ray's, not the picture's: it stands still.
    fx -= number(head, JITTER) - 0.5
    fy -= number(head, JITTER + 1) - 0.5
    fx = fx.clamp(0, Float32(w) - 1.001)
    fy = fy.clamp(0, Float32(h) - 1.001)
    var a = Int(fx)
    var b = Int(fy)
    var tx = fx - Float32(a)
    var ty = fy - Float32(b)
    var at = (b * w + a) * 3
    var old = (vector(before, at) * (1 - tx) + vector(before, at + 3) * tx) * (1 - ty) + (vector(before, at + w * 3) * (1 - tx) + vector(before, at + w * 3 + 3) * tx) * ty
    old = vec(old.x.clamp(low.x, high.x), old.y.clamp(low.y, high.y), old.z.clamp(low.z, high.z))
    put(into, i * 3, old + (now - old) * 0.10)


comptime GLOW = 8  # The glow's pixels, of the picture's.


def shrink[width: Int](x: Int, y: Int, glow: Words, colours: ReadWords, head: ReadWords):
    """What is bright, small."""
    var w = whole(head, W)
    var h = whole(head, H)
    if x * GLOW >= w or y * GLOW >= h:
        return
    var sum = vec(0, 0, 0)
    comptime for v in range(4):
        comptime for u in range(4):
            var c = vector(colours, ((y * GLOW + v * 2 + 1).clamp(0, h - 1) * w + (x * GLOW + u * 2 + 1).clamp(0, w - 1)) * 3)
            sum += c * (1 / max(1 - max(max(c.x, c.y), c.z), Float32(0.08)))
    put(glow, (y * ((w + GLOW - 1) // GLOW) + x) * 3, sum * Float32(1.0 / 16.0))


def spread[width: Int](x: Int, y: Int, into: Words, glow: ReadWords, head: ReadWords, across: Int32):
    var w = (whole(head, W) + GLOW - 1) // GLOW
    var h = (whole(head, H) + GLOW - 1) // GLOW
    if x >= w or y >= h:
        return
    var sum = vec(0, 0, 0)
    var much: Float32 = 0
    for k in range(-14, 15):
        var a = x + (k if across == 1 else 0)
        var b = y + (k if across == 0 else 0)
        if a < 0 or b < 0 or a >= w or b >= h:
            continue
        var weight = exp(-Float32(k * k) * 0.02) + 1.6 * exp(-Float32(k * k) * 0.5)
        sum += vector(glow, (b * w + a) * 3) * weight
        much += weight
    put(into, (y * w + x) * 3, sum * (1 / much))


def show[width: Int](x: Int, y: Int, screen: Words, colours: ReadWords, glow: ReadWords, letters: ReadWords, head: ReadWords):
    """On the screen: as large as it, the glow about what is bright, a film's curve, the words over it."""
    var sw = whole(head, SCREEN_W)
    var sh = whole(head, SCREEN_H)
    if x >= sw or y >= sh:
        return
    var w = whole(head, W)
    var h = whole(head, H)
    var u = (Float32(x) + 0.5) / Float32(sw)
    var v = (Float32(y) + 0.5) / Float32(sh)

    @always_inline
    def between(words: ReadWords, w: Int, h: Int) {imm} -> Vec:
        var fx = (u * Float32(w) - 0.5).clamp(0, Float32(w) - 1.001)
        var fy = (v * Float32(h) - 0.5).clamp(0, Float32(h) - 1.001)
        var tx = fx - floor(fx)
        var ty = fy - floor(fy)
        var at = (Int(fy) * w + Int(fx)) * 3
        return (vector(words, at) * (1 - tx) + vector(words, at + 3) * tx) * (1 - ty) + (vector(words, at + w * 3) * (1 - tx) + vector(words, at + w * 3 + 3) * tx) * ty

    var c = between(colours, w, h)
    c = c * (1 / max(1 - max(max(c.x, c.y), c.z), Float32(0.02)))
    c = c * 0.88 + between(glow, (w + GLOW - 1) // GLOW, (h + GLOW - 1) // GLOW) * 0.16
    var shade = 1 - 0.55 * ((u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5))
    var ink = letters.unsafe_offset(y * sw + x)[]
    var said = number(head, SAID)
    var clear = 255 - Int(Float32(Int(ink >> 24)) * said)
    var out: UInt32 = 0xFF000000
    var grain = chance(UInt32(y * sw + x))
    comptime for i in range(3):
        var a = c[i] * shade * 1.6
        a = a * (2.51 * a + 0.03) / (a * (2.43 * a + 0.59) + 0.14)
        var byte = Int((sqrt(a.clamp(0, 1)) * 254.0 + grain).clamp(0, 255))
        byte = min(byte * clear // 255 + Int(Float32(Int((ink >> UInt32(8 * i)) & 255)) * said), 255)
        out |= UInt32(byte) << UInt32(8 * i)
    screen.unsafe_offset(y * sw + x)[] = out
