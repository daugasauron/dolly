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
comptime FIRST_BLOCK = 24
comptime MOST_BLOCKS = 24
comptime BLOCK_WORDS = 8  # Its low corner (x, z), its high one, its height, how bright, which memory (I), 1 where it is looked at.
comptime FIRST_LIT = FIRST_BLOCK + MOST_BLOCKS * BLOCK_WORDS
comptime MOST_LIT = 48
comptime LIT_WORDS = 5  # A lot's corners and how bright.
comptime FRAME_WORDS = FIRST_LIT + MOST_LIT * LIT_WORDS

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
def ground(map: ReadWords, frame: ReadWords, x: Float32, z: Float32, foot: Float32) -> V:
    """The plate at a place, as wide as a pixel is there."""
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
def ray(px: Float32, py: Float32, tile: Int32, frame: ReadWords, map: ReadWords, memory: ReadWords, tiles: ReadWords, pieces: ReadWords) -> V:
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
        var seen = ground(map, frame, o.x + d.x * t, o.z + d.z * t, foot)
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
def plate[width: Int](x: Int, y: Int, screen: Words, frame: ReadWords, map: ReadWords, memory: ReadWords, tiles: ReadWords, pieces: ReadWords):
    var wide = whole(frame, W)
    var total = V(0, 0, 0)
    var samples = whole(frame, SAMPLES)
    for k in range(4):
        if Int32(k) >= samples:
            break
        var shift = (Float32(Int32(k)) + 0.5) / Float32(samples)
        total = total + ray(Float32(Int32(x)) + shift, Float32(Int32(y)) + (shift * 2 - floor(shift * 2) if samples > 1 else 0.5), Int32(y) // TILE * whole(frame, ACROSS) + Int32(x) // TILE, frame, map, memory, tiles, pieces)
    total = total * (1 / Float32(samples))
    screen.unsafe_offset(y * Int(wide) + x)[] = toned(total.x) | (toned(total.y) << 8) | (toned(total.z) << 16) | 0xFF000000
