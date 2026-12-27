"""The plate: every file a lot whose lights are its bytes, and the kernel that draws it with the blocks that stand on it and the beams between them."""

from std.math import exp, floor, sqrt
from std.memory import bitcast

from tina.device import Buffer, Device, ReadWords, Words, read_words, words

comptime SIDE = 1024  # Lights along the plate's side.
comptime LEVELS = 6  # Each level of the map has half as many as the one before.
comptime CELLS = 4096  # Of a block's memory.
comptime TILE = 16  # Pixels, the side of a piece of the picture that knows its beams.

# The frame's words, floats but for those marked I.
comptime W = 0  # I
comptime H = 1  # I
comptime BLOCKS = 2  # I
comptime ACROSS = 3  # I: tiles.
comptime LIT = 4  # I: lots that are read or written.
comptime EYE = 6
comptime RIGHT = 9  # As long as half the picture is wide, up as half its height, one step ahead.
comptime UP = 12
comptime AHEAD = 15
comptime STEP = 18  # How wide a pixel is one step ahead.
comptime SAMPLES = 5  # I: rays for a pixel.
comptime GLOW = 19  # How far a beam's light reaches, in pixels.
comptime BASE = 20  # I: the light the eye looks at (x, z), and where the eye is from there: fine enough for a byte.
comptime FROM = 22
comptime LEAST = 24  # Pixels a byte is large, from which on it is shown.
comptime OPEN = 25  # How far the lights have opened into their bytes, 0 to 1.
comptime PICKED = 26  # I: the lot and the byte the pointer is on.
comptime FIRST_BLOCK = 28
comptime MOST_BLOCKS = 24
comptime BLOCK_WORDS = 8  # Its low corner (x, z), its high one, its height, how bright, which memory (I), 1 where it is looked at.
comptime FIRST_LIT = FIRST_BLOCK + MOST_BLOCKS * BLOCK_WORDS
comptime MOST_LIT = 48
comptime LIT_WORDS = 5  # A lot's corners and how bright.
comptime FRAME_WORDS = FIRST_LIT + MOST_LIT * LIT_WORDS

# What is seen from near, in words: which lot each light belongs to (from 1), the lots, the letters' shapes, then bytes.
comptime LOTS = SIDE * SIDE
comptime MOST_LOTS = 8192
comptime LOT_WORDS = 16
comptime LOT_X = 0  # Its first light inside the rim, how many it has across and down,
comptime LOT_Z = 1
comptime LOT_ACROSS = 2
comptime LOT_DOWN = 3
comptime LOT_COLUMNS = 4  # its bytes' columns and rows, how many bytes, its hue,
comptime LOT_ROWS = 5
comptime LOT_SIZE = 6
comptime LOT_HUE = 7
comptime LOT_MEANS = 8  # where the means of 8 by 8 of its bytes are, 0: none, and how many are in a row,
comptime LOT_MEANS_WIDE = 9
comptime LOT_FIRST_ROW = 10  # and which of its bytes are there, and where.
comptime LOT_FIRST_COLUMN = 11
comptime LOT_HELD_ROWS = 12
comptime LOT_HELD_COLUMNS = 13
comptime LOT_BYTES = 14
comptime SHAPES = LOTS + MOST_LOTS * LOT_WORDS
comptime SHAPE_WIDE = 32
comptime SHAPE_TALL = 64
comptime MEANS = SHAPES + 96 * SHAPE_WIDE * SHAPE_TALL // 4

comptime PIECE_WORDS = 7  # A piece of a beam: from, to (pixels), how far ahead, its light, its colour (I).
comptime FAR: Float32 = 1.0e9


@fieldwise_init
struct V(TrivialRegisterPassable):
    var x: Float32
    var y: Float32
    var z: Float32

    @always_inline
    def __add__(self, o: V) -> V:
        return V(self.x + o.x, self.y + o.y, self.z + o.z)

    @always_inline
    def __mul__(self, k: Float32) -> V:
        return V(self.x * k, self.y * k, self.z * k)


@always_inline
def number(frame: ReadWords, at: Int32) -> Float32:
    return bitcast[DType.float32](frame.unsafe_offset(Int(at))[])


@always_inline
def whole(frame: ReadWords, at: Int32) -> Int32:
    return Int32(frame.unsafe_offset(Int(at))[])


@always_inline
def place(frame: ReadWords, at: Int32) -> V:
    return V(number(frame, at), number(frame, at + 1), number(frame, at + 2))


@always_inline
def unpacked(word: UInt32) -> V:
    """Light from eight bits a colour, dark ones finer."""
    var r = Float32(Int32(word & 255)) / 255
    var g = Float32(Int32((word >> 8) & 255)) / 255
    var b = Float32(Int32((word >> 16) & 255)) / 255
    return V(r * r, g * g, b * b)


@always_inline
def bounded(x: Float32, low: Float32, high: Float32) -> Float32:
    return max(low, min(high, x))


@always_inline
def light(map: ReadWords, level: Int32, x: Float32, z: Float32) -> V:
    """The map at a level, between its four nearest lights."""
    var side = Int32(SIDE) >> level
    var from_ = Int32(0)
    for i in range(LEVELS):
        if Int32(i) < level:
            from_ += (Int32(SIDE) >> Int32(i)) * (Int32(SIDE) >> Int32(i))
    var k = 1 / Float32(Int32(1) << level)
    var u = x * k - 0.5
    var v = z * k - 0.5
    var fu = u - floor(u)
    var fv = v - floor(v)
    var a = max(Int32(0), min(side - 1, Int32(floor(u))))
    var b = min(side - 1, a + 1)
    var c = max(Int32(0), min(side - 1, Int32(floor(v))))
    var d = min(side - 1, c + 1)
    var top = unpacked(map.unsafe_offset(Int(from_ + c * side + a))[]) * (1 - fu) + unpacked(map.unsafe_offset(Int(from_ + c * side + b))[]) * fu
    var low = unpacked(map.unsafe_offset(Int(from_ + d * side + a))[]) * (1 - fu) + unpacked(map.unsafe_offset(Int(from_ + d * side + b))[]) * fu
    return top * (1 - fv) + low * fv


@always_inline
def byte_at(deep: ReadWords, at: Int32) -> Int32:
    """A byte, by its number from the first word on."""
    return Int32((deep.unsafe_offset(Int(at >> 2))[] >> UInt32((at & 3) * 8)) & 255)


@always_inline
def lamp(value: Float32) -> Float32:
    """How bright a byte's value shines, or a mean."""
    var over = max(value / 255 - 0.12, Float32(0))
    return 0.014 + 1.1 * over * over


@always_inline
def shape(deep: ReadWords, letter: Int32, x: Float32, y: Float32, sharp: Float32) -> Float32:
    """How much of a letter covers a place of its own, 0 to 1 each way."""
    if x <= 0 or y <= 0 or x >= 1 or y >= 1:
        return 0
    var u = bounded(x * SHAPE_WIDE - 0.5, 0, SHAPE_WIDE - 1.01)
    var v = bounded(y * SHAPE_TALL - 0.5, 0, SHAPE_TALL - 1.01)
    var a = Int32(u)
    var b = Int32(v)
    var fu = u - Float32(a)
    var fv = v - Float32(b)
    var at = Int32(SHAPES * 4) + (letter - 32) * Int32(SHAPE_WIDE * SHAPE_TALL) + b * Int32(SHAPE_WIDE) + a
    var top = Float32(byte_at(deep, at)) * (1 - fu) + Float32(byte_at(deep, at + 1)) * fu
    var low = Float32(byte_at(deep, at + Int32(SHAPE_WIDE))) * (1 - fu) + Float32(byte_at(deep, at + Int32(SHAPE_WIDE) + 1)) * fu
    return bounded(((top * (1 - fv) + low * fv) / 255 - 0.5) * sharp + 0.5, 0, 1)


@always_inline
def digits(deep: ReadWords, value: Int32, x: Float32, y: Float32, tall: Float32, sharp: Float32) -> Float32:
    """A number round the middle of its line, the line's top at 0."""
    var count = Int32(3) if value > 99 else (Int32(2) if value > 9 else Int32(1))
    var wide = tall * 0.44
    var place = x / wide + Float32(count) / 2
    if place < 0 or place >= Float32(count):
        return 0
    var which = Int32(place)
    var left = count - 1 - which
    var digit = value
    if left > 0:
        digit = digit // 10
    if left > 1:
        digit = digit // 10
    return shape(deep, 48 + digit % 10, (place - Float32(which)) * 0.88 + 0.06, y / tall, sharp)


@always_inline
def opened(deep: ReadWords, frame: ReadWords, x: Float32, z: Float32, foot: Float32, far: V) -> V:
    """The ground where one is near: a light opens into the bytes it is the mean of, and each of them into its letter and its value.
    The place is told from the light the eye looks at."""
    var open = number(frame, OPEN)
    var lx = whole(frame, BASE) + Int32(floor(x))
    var lz = whole(frame, BASE + 1) + Int32(floor(z))
    if open <= 0 or lx < 0 or lz < 0 or lx >= Int32(SIDE) or lz >= Int32(SIDE):
        return far
    var lot = Int32(deep.unsafe_offset(Int(lz * Int32(SIDE) + lx))[])
    if lot == 0:
        return far
    var at = Int32(LOTS) + (lot - 1) * Int32(LOT_WORDS)
    var columns = whole(deep, at + LOT_COLUMNS)
    var rows = whole(deep, at + LOT_ROWS)
    if columns == 0:  # Not read yet.
        return far
    var wide = Float32(whole(deep, at + LOT_ACROSS)) / Float32(columns)  # A byte's, in lights.
    var tall = Float32(whole(deep, at + LOT_DOWN)) / Float32(rows)
    var u = (Float32(whole(frame, BASE) - whole(deep, at + LOT_X)) + x) / wide
    var v = (Float32(whole(frame, BASE + 1) - whole(deep, at + LOT_Z)) + z) / tall
    var column = min(max(Int32(u), 0), columns - 1)
    var row = min(max(Int32(v), 0), rows - 1)
    var which = row * columns + column
    var least = number(frame, LEAST)
    var small = min(wide, tall)
    var pixels = small / max(foot, Float32(1e-9))  # A byte's.
    var hue = unpacked(deep.unsafe_offset(Int(at + LOT_HUE))[])
    var out = far
    if which >= whole(deep, at + LOT_SIZE):  # The last row's end.
        var much = bounded(pixels / least - 1, 0, 1) * open
        return out * (1 - much) + hue * (0.014 * much)
    var means = whole(deep, at + LOT_MEANS)
    if means > 0:
        var much = bounded(pixels * 8 / least - 1, 0, 1) * open
        if much > 0:
            out = out * (1 - much) + hue * (lamp(Float32(byte_at(deep, means * 4 + (row >> 3) * whole(deep, at + LOT_MEANS_WIDE) + (column >> 3)))) * much)
    var much = bounded(pixels / least - 1, 0, 1) * open
    var held_row = row - whole(deep, at + LOT_FIRST_ROW)
    var held_column = column - whole(deep, at + LOT_FIRST_COLUMN)
    if much <= 0 or held_row < 0 or held_column < 0 or held_row >= whole(deep, at + LOT_HELD_ROWS) or held_column >= whole(deep, at + LOT_HELD_COLUMNS):
        return out
    var value = byte_at(deep, whole(deep, at + LOT_BYTES) * 4 + held_row * whole(deep, at + LOT_HELD_COLUMNS) + held_column)
    var fu = u - floor(u)
    var fv = v - floor(v)
    # A cell of its own, once a seam has room.
    var edge = min(min(fu, 1 - fu) * wide, min(fv, 1 - fv) * tall) / max(foot, Float32(1e-9))
    var seams = bounded((pixels - 3) / 5, 0, 1)
    var inside = bounded(edge - 0.02 * pixels, 0, 1)
    var letters = bounded((pixels - 9) / 7, 0, 1)
    var light = lamp(Float32(value))
    var cell = hue * ((light * (1 - 0.72 * letters) + 0.03 * letters) * (1 - seams * (1 - inside)))
    if letters > 0:
        var qx = (fu - 0.5) * wide / small
        var qz = (fv - 0.5) * tall / small
        var ink: Float32
        if value > 32 and value < 127:
            ink = shape(deep, value, qx / 0.32 + 0.5, (qz + 0.47) / 0.64, max(pixels * 0.64 / 28, Float32(1)))
            ink = max(ink, digits(deep, value, qx, qz - 0.17, 0.27, max(pixels * 0.27 / 28, Float32(1))) * 0.55 * bounded((pixels - 24) / 12, 0, 1))
        else:
            ink = 0.5 * digits(deep, value, qx, qz + 0.21, 0.42, max(pixels * 0.42 / 28, Float32(1)))
        cell = cell * (1 - ink * letters) + V(1.0, 0.86, 0.60) * (ink * letters)
    if lot == whole(frame, PICKED) and which == whole(frame, PICKED + 1):
        var rim = bounded(2.5 + 0.02 * pixels - edge, 0, 1) * letters
        cell = cell * (1 - rim) + V(1.0, 0.62, 0.12) * rim
    return out * (1 - much) + cell * much


@always_inline
def ground(map: ReadWords, frame: ReadWords, deep: ReadWords, x: Float32, z: Float32, near_x: Float32, near_z: Float32, foot: Float32) -> V:
    """The plate at a place, as wide as a pixel is there; the place told from the light the eye looks at, too."""
    var side = Float32(SIDE)
    if x < -10 or z < -10 or x > side + 10 or z > side + 10:
        return V(-1, 0, 0)
    if x < 0 or z < 0 or x > side or z > side:
        return V(0.75, 0.46, 0.12)
    var level = Int32(0)
    var wide = Float32(1)
    while level < Int32(LEVELS - 1) and wide < foot:
        level += 1
        wide *= 2
    var out: V
    if level == 0:  # Near: each light by itself, a dark seam round it.
        var fx = x - floor(x)
        var fz = z - floor(z)
        var in_ = bounded(min(min(fx, 1 - fx), min(fz, 1 - fz)) / max(foot, Float32(0.001)) - 0.1 / max(foot, Float32(0.001)) + 0.5, 0, 1)
        out = unpacked(map.unsafe_offset(Int(Int32(z) * Int32(SIDE) + Int32(x)))[]) * (0.35 + 0.65 * in_)
    else:
        var part = bounded((foot - wide * 0.5) / (wide * 0.5), 0, 1)
        out = light(map, level - 1, x, z) * (1 - part) + light(map, level, x, z) * part
    out = opened(deep, frame, near_x, near_z, foot, out)
    for i in range(MOST_LIT):
        if Int32(i) >= whole(frame, LIT):
            break
        var at = Int32(FIRST_LIT + i * LIT_WORDS)
        if x >= number(frame, at) and z >= number(frame, at + 1) and x <= number(frame, at + 2) and z <= number(frame, at + 3):
            out = out * (1 + 3 * number(frame, at + 4)) + V(0.05, 0.16, 0.22) * number(frame, at + 4)
    return out


@always_inline
def toned(x: Float32) -> UInt32:
    return UInt32(sqrt(bounded(1 - exp(-x * 1.35), 0, 1)) * 255 + 0.5)


@always_inline
def ray(px: Float32, py: Float32, tile: Int32, frame: ReadWords, map: ReadWords, memory: ReadWords, tiles: ReadWords, pieces: ReadWords, deep: ReadWords) -> V:
    var wide = whole(frame, W)
    var high = whole(frame, H)
    var d = place(frame, AHEAD) + place(frame, RIGHT) * (px / Float32(wide) * 2 - 1) + place(frame, UP) * (1 - py / Float32(high) * 2)
    var o = place(frame, EYE)
    var down = py / Float32(high)
    var out = V(0.010, 0.012, 0.030) * (1 - down) + V(0.004, 0.007, 0.016) * down
    var far = FAR
    if d.y < -0.0001:
        var t = -o.y / d.y
        var foot = t * number(frame, STEP) / max(sqrt(-d.y / sqrt(d.x * d.x + d.y * d.y + d.z * d.z)), Float32(0.2))
        var seen = ground(map, frame, deep, o.x + d.x * t, o.z + d.z * t, number(frame, FROM) + d.x * t, number(frame, FROM + 1) + d.z * t, foot)
        if seen.x >= 0:
            out = seen
            far = t
            # What stands there lights the ground round it.
            for i in range(MOST_BLOCKS):
                if Int32(i) >= whole(frame, BLOCKS):
                    break
                var at = Int32(FIRST_BLOCK + i * BLOCK_WORDS)
                var ax = o.x + d.x * t
                var az = o.z + d.z * t
                var gx = max(max(number(frame, at) - ax, ax - number(frame, at + 2)), Float32(0))
                var gz = max(max(number(frame, at + 1) - az, az - number(frame, at + 3)), Float32(0))
                out = out + V(1.0, 0.56, 0.16) * (0.10 * number(frame, at + 5) * bounded(number(frame, at + 4) / 40, 0, 1) * exp(-(gx * gx + gz * gz) * 0.0009))
    for i in range(MOST_BLOCKS):
        if Int32(i) >= whole(frame, BLOCKS):
            break
        var at = Int32(FIRST_BLOCK + i * BLOCK_WORDS)
        var lowx = number(frame, at)
        var lowz = number(frame, at + 1)
        var highx = number(frame, at + 2)
        var highz = number(frame, at + 3)
        var tall = number(frame, at + 4)
        var dx = d.x if abs(d.x) > 1e-6 else Float32(1e-6)
        var dy = d.y if abs(d.y) > 1e-6 else Float32(1e-6)
        var dz = d.z if abs(d.z) > 1e-6 else Float32(1e-6)
        var nx = ((lowx if dx > 0 else highx) - o.x) / dx
        var ny = ((Float32(0) if dy > 0 else tall) - o.y) / dy
        var nz = ((lowz if dz > 0 else highz) - o.z) / dz
        var ex = ((highx if dx > 0 else lowx) - o.x) / dx
        var ey = ((tall if dy > 0 else Float32(0)) - o.y) / dy
        var ez = ((highz if dz > 0 else lowz) - o.z) / dz
        var near = max(max(nx, ny), nz)
        if near >= min(min(ex, ey), ez) or near <= 0 or near > far:
            continue
        far = near
        var p = o + d * near
        var bright = number(frame, at + 5)
        var foot = near * number(frame, STEP)
        # Flat light by the side one sees, and its memory in it, a light for each of 4096 parts.
        var u: Float32
        var v: Float32
        var face: Float32
        var side = Int32(0)
        var edge: Float32
        if near == ny:
            u = (p.x - lowx) / (highx - lowx)
            v = (p.z - lowz) / (highz - lowz)
            face = 1.0
            side = 2
            edge = min(min(p.x - lowx, highx - p.x), min(p.z - lowz, highz - p.z))
        elif near == nz:
            u = (p.x - lowx) / (highx - lowx)
            v = 1 - p.y / tall
            face = 0.62
            edge = min(min(p.x - lowx, highx - p.x), tall - p.y)
        else:
            u = (p.z - lowz) / (highz - lowz)
            v = 1 - p.y / tall
            face = 0.38
            side = 1
            edge = min(min(p.z - lowz, highz - p.z), tall - p.y)
        out = V(1.0, 0.62, 0.20) * (0.085 * face + 0.01)
        if side < 2:
            var across = Float32(32)
            var rows = Float32(64)  # 4096 parts on two sides.
            var cu = bounded(u * across, 0, across - 0.01)
            var cv = bounded(v * rows, 0, rows - 0.01)
            var word = memory.unsafe_offset(Int(whole(frame, at + 6) * CELLS + side * 2048 + Int32(cv) * 32 + Int32(cu)))[]
            var fu = cu - floor(cu)
            var fv = cv - floor(cv)
            var in_ = Float32(1) if fu > 0.15 and fu < 0.85 and fv > 0.2 and fv < 0.8 else Float32(0)
            var close = bounded(2.2 - foot * 2 * across / max(highx - lowx, Float32(1)), 0, 1)
            var value = Float32(Int32(word & 255)) / 255
            var hot = Float32(Int32((word >> 16) & 255)) / 255
            var lamp = in_ * close + 0.42 * (1 - close)
            out = out + V(1.0, 0.72, 0.30) * (lamp * face * bright * (value * value * 1.3 + hot * 1.2))
        var rim = bounded(1.5 - edge / max(foot, Float32(0.0001)) * 0.9, 0, 1)
        out = out * (1 - rim) + V(1.0, 0.72, 0.26) * (rim * (0.55 + 0.45 * bright))
        if number(frame, at + 7) > 0:
            out = out + V(0.25, 0.20, 0.06) * number(frame, at + 7)
    # The beams of this piece of the picture.
    var first = Int32(tiles.unsafe_offset(Int(tile))[])
    var last = Int32(tiles.unsafe_offset(Int(tile + 1))[])
    var reach = number(frame, GLOW)
    while first < last:
        var at = whole(tiles, first) * PIECE_WORDS
        first += 1
        if number(pieces, at + 4) > far * 1.02:
            continue
        var ax = number(pieces, at)
        var ay = number(pieces, at + 1)
        var bx = number(pieces, at + 2) - ax
        var by = number(pieces, at + 3) - ay
        var t = ((px - ax) * bx + (py - ay) * by) / max(bx * bx + by * by, Float32(0.0001))
        if t < 0 or t >= 1:  # The next piece's.
            continue
        var gx = px - ax - bx * t
        var gy = py - ay - by * t
        var away = (gx * gx + gy * gy) / (reach * reach)
        if away < 1:
            var soft = 1 - away
            var much = number(pieces, at + 5)
            out = out + unpacked(pieces.unsafe_offset(Int(at + 6))[]) * (much * (exp(-away * 30) + 0.20 * soft * soft * soft * soft))
    return out


@always_inline
def plate[width: Int](x: Int, y: Int, screen: Words, frame: ReadWords, map: ReadWords, memory: ReadWords, tiles: ReadWords, pieces: ReadWords, deep: ReadWords):
    var wide = whole(frame, W)
    var total = V(0, 0, 0)
    var samples = whole(frame, SAMPLES)
    for k in range(4):
        if Int32(k) >= samples:
            break
        var shift = (Float32(Int32(k)) + 0.5) / Float32(samples)
        total = total + ray(Float32(Int32(x)) + shift, Float32(Int32(y)) + (shift * 2 - floor(shift * 2) if samples > 1 else 0.5), Int32(y) // TILE * whole(frame, ACROSS) + Int32(x) // TILE, frame, map, memory, tiles, pieces, deep)
    total = total * (1 / Float32(samples))
    screen.unsafe_offset(y * Int(wide) + x)[] = toned(total.x) | (toned(total.y) << 8) | (toned(total.z) << 16) | 0xFF000000
