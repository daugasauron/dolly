"""The kernel of the room: a round library whose books are the files, a pillar whose rings are the kernel's calls, programs as
glass bodies with their memory in them, the bytes on their way, and the terminal on its desk. One ray a sample, one more off the floor."""

from std.math import exp, floor, sin, sqrt
from std.memory import bitcast

from tina.device import ReadWords, Words

# The frame's words, floats but for those marked I.
comptime W = 0  # I
comptime H = 1  # I
comptime SAMPLES = 2  # I
comptime BODIES = 3  # I
comptime CORDS = 4  # I
comptime LIT = 5  # I: books that are read or written.
comptime GLOWS = 6  # I
comptime TERM_COLUMNS = 7  # I
comptime TERM_ROWS = 8  # I
comptime CURSOR = 9  # I: the cell it stands at, 0xFFFFFFFF for none.
comptime SHAKE = 10  # I: which of the sample places.
comptime KEEP = 11  # How much of the pictures before stays.
comptime EYE = 12  # The eye, then what is right, up and ahead of it (right and up as long as half the picture is wide and high).
comptime RIGHT = 15
comptime UP = 18
comptime AHEAD = 21
comptime SLATE = 24  # The terminal's lower left corner, then along its foot, then up its side.
comptime SLATE_X = 27
comptime SLATE_Y = 30
comptime DOOR = 33  # How bright the door is.
comptime NOW = 34
comptime DIMMED = 35  # The room's light, 1 in full.
comptime RINGS = 40  # How bright each ring of the pillar is.
comptime RING_COUNT = 24
comptime FIRST_BODY = 64
comptime MOST_BODIES = 12
comptime BODY_WORDS = 10
# A body's: the middle of its foot, a cell's size, what state it is in (0 works, 1 waits, 2 ends badly, 3 ended), how much of it is there.
comptime X = 0
comptime Y = 1
comptime Z = 2
comptime CELL = 3
comptime STATE = 4
comptime THERE = 5
comptime MEMORY = 6  # I: which of the memories.
comptime CHOSEN = 7
comptime FIRST_CORD = FIRST_BODY + MOST_BODIES * BODY_WORDS
comptime MOST_CORDS = 24
comptime POINTS = 17
comptime CORD_WORDS = 16 + POINTS * 3
# A cord's: a ball around it, then
comptime THICK = 4
comptime GLASS = 5  # How much of a tube of glass it is.
comptime RED = 6
comptime GREEN = 7
comptime BLUE = 8
comptime TAIL = 9  # From where to where bytes are in it, along it, in letters.
comptime FRONT = 10
comptime LONG = 11  # Its length in letters.
comptime FIRST_LETTER = 12  # Of the tape, at the front.
comptime TEXT = 13  # I: where its bytes lie, and how many.
comptime TEXT_SIZE = 14
comptime PATH = 16
comptime FIRST_LIT = FIRST_CORD + MOST_CORDS * CORD_WORDS
comptime MOST_LIT = 32
comptime LIT_WORDS = 7  # A book that stands out: its angles, its shelf's height, its own, how far, how bright, colour (I).
comptime FIRST_GLOW = FIRST_LIT + MOST_LIT * LIT_WORDS
comptime MOST_GLOWS = 24
comptime GLOW_WORDS = 6  # Where, and its light.
comptime FRAME_WORDS = FIRST_GLOW + MOST_GLOWS * GLOW_WORDS

comptime WALL: Float32 = 15
comptime SHELVES = 14
comptime PITCH: Float32 = 0.8
comptime LOWEST: Float32 = 0.4
comptime BOARD: Float32 = 0.07
comptime CEILING: Float32 = 12.4
comptime BUCKETS = 1024  # Of each shelf: the first book that reaches into this part of the round.
comptime BOOKS_FROM = SHELVES * BUCKETS
comptime TURN: Float32 = 6.2831853
comptime DOOR_AT: Float32 = 0.60
comptime DOOR_HALF: Float32 = 0.095
comptime DOOR_HIGH: Float32 = 4.4
comptime BAY_FROM: Float32 = 5.60  # Left of the pillar: a lit bay for what one has and writes oneself.
comptime BAY_TO: Float32 = 6.06
comptime BAY_LOW = 2
comptime BAY_HIGH = 4
comptime PILLAR: Float32 = 0.85
comptime RING_LOW: Float32 = 1.0
comptime RING_PITCH: Float32 = 0.36
comptime ACROSS = 16  # A body's cells.
comptime DEEP = 8
comptime TALL = 32
comptime CELLS = 4096
comptime GLYPH_W = 24
comptime GLYPH_H = 48
comptime FAR: Float32 = 1.0e6


@fieldwise_init
struct V(TrivialRegisterPassable):
    var x: Float32
    var y: Float32
    var z: Float32

    @always_inline
    def __add__(self, o: V) -> V:
        return V(self.x + o.x, self.y + o.y, self.z + o.z)

    @always_inline
    def __sub__(self, o: V) -> V:
        return V(self.x - o.x, self.y - o.y, self.z - o.z)

    @always_inline
    def __mul__(self, k: Float32) -> V:
        return V(self.x * k, self.y * k, self.z * k)

    @always_inline
    def tint(self, o: V) -> V:
        return V(self.x * o.x, self.y * o.y, self.z * o.z)


@always_inline
def dot(a: V, b: V) -> Float32:
    return a.x * b.x + a.y * b.y + a.z * b.z


@always_inline
def unit(a: V) -> V:
    return a * (1 / sqrt(max(dot(a, a), Float32(1e-12))))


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
def smooth(low: Float32, high: Float32, x: Float32) -> Float32:
    var t = max(Float32(0), min(Float32(1), (x - low) / (high - low)))
    return t * t * (3 - 2 * t)


@always_inline
def mixed(a: V, b: V, k: Float32) -> V:
    return a * (1 - k) + b * k


@always_inline
def fraction(x: Float32) -> Float32:
    return x - floor(x)


@always_inline
def round_of(x: Float32, y: Float32) -> Float32:
    """The angle from straight ahead (y) towards the right (x), 0 to one turn."""
    var ax = abs(x)
    var ay = abs(y)
    var low = min(ax, ay) / max(max(ax, ay), Float32(1e-9))
    var s = low * low
    var a = ((-0.0464964749 * s + 0.15931422) * s - 0.327622764) * s * low + low
    if ax > ay:
        a = 1.57079637 - a
    if y < 0:
        a = 3.14159274 - a
    if x < 0:
        a = TURN - a
    return a


@always_inline
def coloured(kind: Int32) -> V:
    """What a file is: 0 a program, 1 text, 2 a library, 3 a header, 4 a page of help, 5 a picture or a font, 6 anything else, 7 new."""
    if kind == 0:
        return V(0.62, 0.30, 0.045)
    if kind == 1:
        return V(0.36, 0.32, 0.25)
    if kind == 2:
        return V(0.055, 0.12, 0.30)
    if kind == 3:
        return V(0.05, 0.22, 0.19)
    if kind == 4:
        return V(0.27, 0.095, 0.06)
    if kind == 5:
        return V(0.24, 0.07, 0.20)
    if kind == 7:
        return V(1.0, 0.75, 0.25)
    return V(0.12, 0.115, 0.11)


@always_inline
def lights(p: V, n: V, frame: ReadWords) -> V:
    """What falls on a place: the lamp over the pillar, a little from everywhere, and what glows in the room."""
    var dimmed = number(frame, DIMMED)
    var to = V(0, 0, 11.6) - p
    var far = dot(to, to)
    var out = V(1.0, 0.80, 0.55) * (dimmed * 46 * (0.25 + 0.75 * max(dot(n, to) / sqrt(far), Float32(0))) / (far + 12))
    out = out + V(0.10, 0.115, 0.15) * (dimmed * (0.75 + 0.35 * n.z))
    for i in range(MOST_GLOWS):
        if Int32(i) >= whole(frame, GLOWS):
            break
        var at = FIRST_GLOW + Int32(i) * GLOW_WORDS
        var l = place(frame, at) - p
        var d = dot(l, l)
        out = out + place(frame, at + 3) * ((0.35 + 0.65 * max(dot(n, l) / sqrt(d + 0.0001), Float32(0))) / (d + 0.5))
    return out


@always_inline
def ink(signs: ReadWords, letter: Int32, u: Float32, v: Float32) -> Float32:
    """How much of a letter lies at a place of its cell, both 0 to 1."""
    var px = u * GLYPH_W - 0.5
    var py = v * GLYPH_H - 0.5
    var ix = Int32(floor(px))
    var iy = Int32(floor(py))
    var fx = px - Float32(ix)
    var fy = py - Float32(iy)
    var total = Float32(0)
    for k in range(4):
        var qx = ix + Int32(k & 1)
        var qy = iy + Int32(k >> 1)
        if qx < 0 or qy < 0 or qx >= GLYPH_W or qy >= GLYPH_H:
            continue
        var w = (fx if (k & 1) == 1 else 1 - fx) * (fy if (k >> 1) == 1 else 1 - fy)
        var at = letter * (GLYPH_W * GLYPH_H) + qy * GLYPH_W + qx
        total += w * Float32((signs.unsafe_offset(Int(at >> 2))[] >> UInt32((at & 3) * 8)) & 255) / 255
    return total


@always_inline
def unpacked(colour: UInt32) -> V:
    """A screen's colour as light."""
    var r = Float32(colour & 255) / 255
    var g = Float32((colour >> 8) & 255) / 255
    var b = Float32((colour >> 16) & 255) / 255
    return V(r * r, g * g, b * b)


@fieldwise_init
struct Seen(TrivialRegisterPassable):
    var far: Float32
    var light: V
    var normal: V
    var mirror: Float32  # How much of what it mirrors it shows.


@always_inline
def shelf(p: V, d: V, far: Float32, frame: ReadWords, books: ReadWords) -> V:
    """The wall at a place of it."""
    var a = round_of(p.x, p.y)
    var inward = V(-p.x / WALL, -p.y / WALL, 0)
    var beside = abs(a - DOOR_AT)
    if beside < DOOR_HALF + 0.012 and p.z < DOOR_HIGH + 0.18:
        # The one door out, to the browser.
        if beside > DOOR_HALF or p.z > DOOR_HIGH:
            return V(0.05, 0.09, 0.16).tint(lights(p, inward, frame)) + V(0.02, 0.07, 0.16) * number(frame, DOOR)
        var u = (a - DOOR_AT) / DOOR_HALF
        var pane = max(smooth(0.06, 0.0, abs(u)), smooth(0.05, 0.0, abs(fraction(p.z / 1.1) - 0.5) * 1.1))
        return V(0.05, 0.26, 0.85) * (number(frame, DOOR) * (0.35 + 0.65 * p.z / DOOR_HIGH) * (1 - 0.75 * pane)) + V(0.1, 0.3, 0.8) * (0.25 * number(frame, DOOR) * smooth(1.0, 0.7, abs(u)))
    var level = (p.z - LOWEST) / PITCH
    var row = Int32(floor(level))
    if row < 0 or row >= SHELVES:
        return V(0.030, 0.024, 0.020).tint(lights(p, inward, frame))
    var up = (level - Float32(row)) * PITCH
    var bay = a > BAY_FROM and a < BAY_TO and row >= BAY_LOW and row <= BAY_HIGH
    if bay and min(a - BAY_FROM, BAY_TO - a) < 0.004:
        return V(0.62, 0.38, 0.07)
    var lit = Float32(4) if bay else Float32(1)
    if up < BOARD:
        return V(0.085, 0.055, 0.034).tint(lights(p, inward, frame)) * ((0.7 + 0.5 * up / BOARD) * lit)
    up -= BOARD
    var bucket = min(Int32(a / TURN * BUCKETS), Int32(BUCKETS - 1))
    var at = Int32(books.unsafe_offset(Int(row * BUCKETS + bucket))[])
    for _ in range(24):
        var word = BOOKS_FROM + at * 3
        var from_ = number(books, word)
        if from_ > a:
            break
        var to = number(books, word + 1)
        if a < to:
            var what = books.unsafe_offset(Int(word + 2))[]
            var high = (PITCH - BOARD) * (0.55 + 0.42 * Float32((what >> 8) & 255) / 255)
            var u = (a - from_) / (to - from_)
            var pixel = far * 0.0008 / (WALL * (to - from_))  # A picture's point, in books.
            var gap = min(Float32(0.35), 0.010 / (WALL * (to - from_)) + pixel * 0.3)
            if up > high or u < gap or u > 1 - gap:
                break
            var turned = (u - 0.5) * 1.5 * smooth(0.6, 0.1, pixel)
            var n = unit(inward + V(p.y / WALL, -p.x / WALL, 0) * turned)
            var hue = coloured(Int32(what & 15)) * (0.72 + 0.56 * Float32((what >> 16) & 255) / 255)
            var shift = Float32((what >> 16) * 7 & 255) / 255  # A folder's own tone.
            if (what & 15) == 3 or (what & 15) == 1:
                hue = hue.tint(V(0.5 + 1.7 * shift, 1.12 - 0.24 * shift, 1.4 - 0.8 * shift))
            # Two bands around a book's back.
            var h = up / high
            hue = hue * (1 + 0.55 * (smooth(0.018, 0.006, abs(h - 0.86)) + smooth(0.018, 0.006, abs(h - 0.14))))
            var shade = 0.45 + 0.55 * smooth(0, 0.10, PITCH - BOARD - up)
            return hue.tint(lights(p, n, frame)) * (lit * shade * (0.55 + 0.45 * smooth(gap, gap + 0.18, u) * smooth(1 - gap, 0.82 - gap, u)))
        at += 1
    return V(0.012, 0.009, 0.007).tint(lights(p, inward, frame)) * ((0.4 + 0.6 * smooth(0.5, 0.0, up)) * lit * lit)


@always_inline
def lit_books(o: V, d: V, best: Seen, frame: ReadWords) -> Seen:
    """Books pulled out of their shelves: pieces of a ring that ends nearer to the middle."""
    var seen = best
    for i in range(MOST_LIT):
        if Int32(i) >= whole(frame, LIT):
            break
        var at = FIRST_LIT + Int32(i) * LIT_WORDS
        var from_ = number(frame, at)
        var to = number(frame, at + 1)
        var low = number(frame, at + 2)
        var high = low + number(frame, at + 3)
        var middle = (from_ + to) / 2
        var out = number(frame, at + 4)
        var bright = number(frame, at + 5)
        # A box: its back's middle, and its three ways.
        var s = sin(middle)
        var c = sin(middle + 1.57079637)
        var half = max((to - from_) * WALL / 2, Float32(0.03))
        var rx = (o.x * c - o.y * s)
        var ry = (o.x * s + o.y * c)
        var dx = (d.x * c - d.y * s)
        var dy = (d.x * s + d.y * c)
        var front = WALL - out
        var ix = 1 / (dx if abs(dx) > 1e-6 else Float32(1e-6))
        var iy = 1 / (dy if abs(dy) > 1e-6 else Float32(1e-6))
        var iz = 1 / (d.z if abs(d.z) > 1e-6 else Float32(1e-6))
        var ax = min((-half - rx) * ix, (half - rx) * ix)
        var bx = max((-half - rx) * ix, (half - rx) * ix)
        var ay = min((front - ry) * iy, (WALL + 0.5 - ry) * iy)
        var by = max((front - ry) * iy, (WALL + 0.5 - ry) * iy)
        var az = min((low - o.z) * iz, (high - o.z) * iz)
        var bz = max((low - o.z) * iz, (high - o.z) * iz)
        var near = max(max(ax, ay), az)
        if near > min(min(bx, by), bz) or near < 0 or near > seen.far:
            continue
        var n = V(-s, -c, 0) if near == ay else (V(0, 0, 1) if near == az else V(c, -s, 0))
        if near == az and d.z > 0:
            n = V(0, 0, -1)
        var p = o + d * near
        var hue = coloured(whole(frame, at + 6))
        var paper = Float32(1.6) if near == az else Float32(1)
        seen = Seen(near, hue.tint(lights(p, n, frame)) * paper + (hue * 2 + V(0.25, 0.16, 0.05)) * bright, n, 0)
    return seen


@always_inline
def slate(o: V, d: V, best: Seen, frame: ReadWords, cells: ReadWords, signs: ReadWords) -> Seen:
    """The terminal: a sheet of light with a thin edge."""
    var corner = place(frame, SLATE)
    var along = place(frame, SLATE_X)
    var up = place(frame, SLATE_Y)
    var n = unit(V(along.y * up.z - along.z * up.y, along.z * up.x - along.x * up.z, along.x * up.y - along.y * up.x))
    var way = dot(d, n)
    if abs(way) < 1e-5:
        return best
    var t = dot(corner - o, n) / way
    if t < 0.01 or t > best.far:
        return best
    var q = o + d * t - corner
    var u = dot(q, along) / dot(along, along)
    var v = 1 - dot(q, up) / dot(up, up)
    var rim_x = 0.02 / sqrt(dot(along, along))
    var rim_y = 0.02 / sqrt(dot(up, up))
    if u < -rim_x or u > 1 + rim_x or v < -rim_y or v > 1 + rim_y:
        return best
    if u < 0 or u > 1 or v < 0 or v > 1:
        return Seen(t, V(0.9, 0.55, 0.10) * 0.55, n, 0)
    if way > 0:
        return Seen(t, V(0.012, 0.012, 0.013), n, 0.1)
    var columns = whole(frame, TERM_COLUMNS)
    var rows = whole(frame, TERM_ROWS)
    var x = (u * 1.03 - 0.015) * Float32(columns)
    var y = (v * 1.04 - 0.02) * Float32(rows)
    var column = Int32(floor(x))
    var row = Int32(floor(y))
    var ground = V(0.0075, 0.0072, 0.0068)
    if column < 0 or row < 0 or column >= columns or row >= rows:
        return Seen(t, ground, n, 0.04)
    var at = row * columns + column
    var letter = Int32(cells.unsafe_offset(Int(at * 3))[])
    var fore = unpacked(cells.unsafe_offset(Int(at * 3 + 1))[])
    var back = unpacked(cells.unsafe_offset(Int(at * 3 + 2))[])
    if at == whole(frame, CURSOR):
        var other = fore
        fore = back
        back = V(0.90, 0.68, 0.12) if other.x + other.y > 0 else other
    var much = Float32(0)
    if letter > 32:
        much = ink(signs, letter, x - Float32(column), y - Float32(row))
    return Seen(t, mixed(back, fore * 1.25, much), n, 0.04)


@always_inline
def bodies(o: V, d: V, best: Seen, frame: ReadWords, memory: ReadWords) -> Seen:
    """The programs' memories: a cube for each of 4096 pieces that holds more than zeros."""
    var seen = best
    var ix = 1 / (d.x if abs(d.x) > 1e-6 else Float32(1e-6))
    var iy = 1 / (d.y if abs(d.y) > 1e-6 else Float32(1e-6))
    var iz = 1 / (d.z if abs(d.z) > 1e-6 else Float32(1e-6))
    for i in range(MOST_BODIES):
        if Int32(i) >= whole(frame, BODIES):
            break
        var at = FIRST_BODY + Int32(i) * BODY_WORDS
        var cell = number(frame, at + CELL)
        var there = number(frame, at + THERE)
        var gx = (o.x - number(frame, at + X)) / cell + ACROSS / 2
        var gy = (o.y - number(frame, at + Y)) / cell + DEEP / 2
        var gz = (o.z - number(frame, at + Z)) / cell
        var top = Float32(TALL) * there
        var ax = min(-gx * ix, (ACROSS - gx) * ix)
        var bx = max(-gx * ix, (ACROSS - gx) * ix)
        var ay = min(-gy * iy, (DEEP - gy) * iy)
        var by = max(-gy * iy, (DEEP - gy) * iy)
        var az = min(-gz * iz, (top - gz) * iz)
        var bz = max(-gz * iz, (top - gz) * iz)
        var near = max(max(max(ax, ay), az), Float32(0))
        var leave = min(min(bx, by), bz)
        if near >= leave or near * cell > seen.far:
            continue
        # From cell to cell along the ray.
        var t = near + 0.0005
        var state = number(frame, at + STATE)
        var from_ = whole(frame, at + MEMORY) * CELLS
        var cx = Int32(floor(gx + d.x * t))
        var cy = Int32(floor(gy + d.y * t))
        var cz = Int32(floor(gz + d.z * t))
        for _ in range(58):
            if cx < 0 or cy < 0 or cz < 0 or cx >= ACROSS or cy >= DEEP or cz >= TALL or t > leave:
                break
            var word = memory.unsafe_offset(Int(from_ + cz * (ACROSS * DEEP) + cy * ACROSS + cx))[]
            if word & 255 != 0:
                # The cube is a little smaller than its cell.
                var lx = Float32(cx) + 0.5
                var ly = Float32(cy) + 0.5
                var lz = Float32(cz) + 0.5
                var half = Float32(0.41)
                var qx = min((lx - half - gx) * ix, (lx + half - gx) * ix)
                var qy = min((ly - half - gy) * iy, (ly + half - gy) * iy)
                var qz = min((lz - half - gz) * iz, (lz + half - gz) * iz)
                var rx = max((lx - half - gx) * ix, (lx + half - gx) * ix)
                var ry = max((ly - half - gy) * iy, (ly + half - gy) * iy)
                var rz = max((lz - half - gz) * iz, (lz + half - gz) * iz)
                var hit = max(max(qx, qy), qz)
                if hit < min(min(rx, ry), rz) and hit * cell < seen.far and hit > 0:
                    var sx = Float32(-1) if d.x > 0 else Float32(1)
                    var sy = Float32(-1) if d.y > 0 else Float32(1)
                    var sz = Float32(-1) if d.z > 0 else Float32(1)
                    var n = V(sx, 0, 0) if hit == qx else (V(0, sy, 0) if hit == qy else V(0, 0, sz))
                    var region = (word >> 8) & 3
                    var hue = V(0.95, 0.52, 0.10)  # Data.
                    if region == 1:
                        hue = V(0.10, 0.62, 0.52)  # The stack.
                    elif region == 2:
                        hue = V(0.16, 0.34, 0.95)  # What it asked for since.
                    var value = Float32(word & 255) / 255
                    var hot = Float32((word >> 16) & 255) / 255
                    var alive = Float32(1) if state < 2.5 else Float32(0.25)
                    if state > 0.5 and state < 1.5:
                        alive = 0.45
                    var p = o + d * (hit * cell)
                    var c = hue.tint(lights(p, n, frame)) * 0.55 + hue * ((0.10 + 0.32 * value * value) * alive * (0.8 + 0.2 * n.z)) + V(1.0, 0.75, 0.35) * (hot * 1.5)
                    seen = Seen(hit * cell, c, n, 0.03)
                    break
            var tx = (Float32(cx + 1) - gx if d.x > 0 else Float32(cx) - gx) * ix
            var ty = (Float32(cy + 1) - gy if d.y > 0 else Float32(cy) - gy) * iy
            var tz = (Float32(cz + 1) - gz if d.z > 0 else Float32(cz) - gz) * iz
            if tx < ty and tx < tz:
                cx += Int32(1) if d.x > 0 else Int32(-1)
                t = tx
            elif ty < tz:
                cy += Int32(1) if d.y > 0 else Int32(-1)
                t = ty
            else:
                cz += Int32(1) if d.z > 0 else Int32(-1)
                t = tz
    return seen


@always_inline
def panes(o: V, d: V, far: Float32, frame: ReadWords) -> V:
    """The glass around the programs: what it adds to what is behind."""
    var out = V(0, 0, 0)
    var ix = 1 / (d.x if abs(d.x) > 1e-6 else Float32(1e-6))
    var iy = 1 / (d.y if abs(d.y) > 1e-6 else Float32(1e-6))
    var iz = 1 / (d.z if abs(d.z) > 1e-6 else Float32(1e-6))
    for i in range(MOST_BODIES):
        if Int32(i) >= whole(frame, BODIES):
            break
        var at = FIRST_BODY + Int32(i) * BODY_WORDS
        var cell = number(frame, at + CELL)
        var there = number(frame, at + THERE)
        var hx = cell * (ACROSS / 2 + 0.9)
        var hy = cell * (DEEP / 2 + 0.9)
        var high = cell * (TALL * there + 0.9)
        var px = number(frame, at + X) - o.x
        var py = number(frame, at + Y) - o.y
        var pz = number(frame, at + Z) - cell * 0.4 - o.z
        var ax = min((px - hx) * ix, (px + hx) * ix)
        var bx = max((px - hx) * ix, (px + hx) * ix)
        var ay = min((py - hy) * iy, (py + hy) * iy)
        var by = max((py - hy) * iy, (py + hy) * iy)
        var az = min(pz * iz, (pz + high) * iz)
        var bz = max(pz * iz, (pz + high) * iz)
        var near = max(max(ax, ay), az)
        var leave = min(min(bx, by), bz)
        if near > leave or leave < 0:
            continue
        var state = number(frame, at + STATE)
        var hue = V(0.95, 0.55, 0.12)
        if state > 2.5:
            hue = V(0.20, 0.21, 0.23)
        elif state > 1.5:
            hue = V(1.0, 0.10, 0.05)
        elif state > 0.5:
            hue = V(0.10, 0.36, 0.95)
        var strong = 0.35 + 0.8 * number(frame, at + CHOSEN)
        for side in range(2):
            var t = near if side == 0 else leave
            if t < 0 or t > far:
                continue
            var qx = abs(o.x + d.x * t - number(frame, at + X)) - hx
            var qy = abs(o.y + d.y * t - number(frame, at + Y)) - hy
            var qz = abs(o.z + d.z * t - number(frame, at + Z) + cell * 0.4 - high / 2) - high / 2
            # The nearest edge: two of the three are 0 there.
            var a = max(max(qx, qy), qz)
            var b = min(min(qx, qy), qz)
            var second = qx + qy + qz - a - b
            var edge = exp(second / (cell * 0.16)) + 0.18 * exp(second / (cell * 1.3))
            var way = abs(d.x) if a == qx else (abs(d.y) if a == qy else abs(d.z))
            var grazing = (1 - way) * (1 - way) * (1 - way)
            out = out + hue * (edge * strong * (Float32(1) if side == 0 else Float32(0.45))) + V(0.20, 0.22, 0.26) * (0.05 + 0.5 * grazing) * (Float32(0.30) if side == 0 else Float32(0.10))
    return out


@always_inline
def cords(o: V, d: V, far: Float32, frame: ReadWords, tapes: ReadWords, signs: ReadWords) -> V:
    """Bytes on their way: letters along a line through the room, in glass where it is a pipe."""
    var out = V(0, 0, 0)
    for i in range(MOST_CORDS):
        if Int32(i) >= whole(frame, CORDS):
            break
        var at = FIRST_CORD + Int32(i) * CORD_WORDS
        var ball = place(frame, at) - o
        var ahead = dot(ball, d)
        var r = number(frame, at + 3)
        if dot(ball, ball) - ahead * ahead > r * r or ahead < -r:
            continue
        var thick = number(frame, at + THICK)
        var glass = number(frame, at + GLASS)
        var hue = V(number(frame, at + RED), number(frame, at + GREEN), number(frame, at + BLUE))
        var closest = Float32(1000)
        var letter_at = Float32(0)
        var across = Float32(0)
        var depth = Float32(0)
        var a = place(frame, at + PATH)
        for k in range(POINTS - 1):
            var b = place(frame, at + PATH + Int32(k + 1) * 3)
            # Where the ray and this piece come nearest to each other.
            var u = b - a
            var w = o - a
            var uu = dot(u, u)
            var ud = dot(u, d)
            var uw = dot(u, w)
            var dw = dot(d, w)
            var s = max(Float32(0), min(Float32(1), (uw - ud * dw) / max(uu - ud * ud, Float32(1e-6))))
            var t = max(s * ud - dw, Float32(0))
            var gap = o + d * t - (a + u * s)
            var g = dot(gap, gap)
            if g < closest * closest and t < far + thick:
                closest = sqrt(g)
                depth = t
                letter_at = (Float32(k) + s) / (POINTS - 1)
                var side = V(u.y * d.z - u.z * d.y, u.z * d.x - u.x * d.z, u.x * d.y - u.y * d.x)
                across = dot(gap, unit(side))
            a = b
        if closest > thick * 7:
            continue
        var q = closest / thick
        var tail = number(frame, at + TAIL)
        var front = number(frame, at + FRONT)
        var s = letter_at * number(frame, at + LONG)
        var inside = smooth(tail - 0.7, tail + 0.7, s) * smooth(front + 0.7, front - 0.7, s)
        # Their own light around them.
        out = out + hue * (inside * (0.045 * exp(-q * 0.8) + 0.10 * exp(-q * 2.2)))
        if q < 1:
            var size = whole(frame, at + TEXT_SIZE)
            if size > 0 and inside > 0:
                var cell = Int32(floor(s))
                var index = Int32(floor(number(frame, at + FIRST_LETTER))) - cell
                index = ((index % size) + size) % size
                var word_at = whole(frame, at + TEXT) + index
                var letter = Int32((tapes.unsafe_offset(Int(word_at >> 2))[] >> UInt32((word_at & 3) * 8)) & 255)
                # As far away as letters can't be read, a bead of light.
                var tiny = smooth(9, 22, depth / thick * 0.02 * 9)
                var bead = exp(-3.2 * (q * q + (fraction(s) - 0.5) * (fraction(s) - 0.5) * 2.2))
                var much = bead * (0.35 + 0.65 * tiny)
                if letter > 32 and letter < 128:
                    var v = 0.5 - across / thick * 0.62
                    if v > 0 and v < 1:
                        much += (1 - tiny) * 1.3 * ink(signs, letter, fraction(s), v)
                out = out + mixed(hue, V(1, 0.9, 0.7), 0.35) * (much * inside * 1.7)
            var nz = sqrt(max(1 - q * q, Float32(0)))
            var rim = (1 - nz) * (1 - nz)
            var turned = across / thick
            out = out + (V(0.30, 0.36, 0.45) * (0.05 + 0.75 * rim) + V(0.8, 0.9, 1.0) * (0.30 * exp(-(turned + 0.55) * (turned + 0.55) * 90))) * glass
    return out


@always_inline
def pillar(o: V, d: V, best: Seen, frame: ReadWords) -> Seen:
    """The kernel: a ring for each kind of call."""
    var a = d.x * d.x + d.y * d.y
    var b = o.x * d.x + o.y * d.y
    var c = o.x * o.x + o.y * o.y - PILLAR * PILLAR
    var h = b * b - a * c
    if h < 0:
        return best
    var t = (-b - sqrt(h)) / max(a, Float32(1e-6))
    if t < 0 or t > best.far:
        return best
    var p = o + d * t
    if p.z > CEILING or p.z < 0:
        return best
    var n = V(p.x / PILLAR, p.y / PILLAR, 0)
    var level = (p.z - RING_LOW) / RING_PITCH
    var ring = Int32(floor(level))
    var u = level - Float32(ring)
    var light = V(0.035, 0.033, 0.034).tint(lights(p, n, frame))
    if ring < 0 or ring >= RING_COUNT:
        return Seen(t, light, n, 0.10)
    var band = smooth(0.24, 0.30, u) * smooth(0.76, 0.70, u)
    var lift = (0.5 - u) * 1.6 * band
    var m = unit(n + V(0, 0, -lift))
    light = V(0.035, 0.033, 0.034).tint(lights(p, m, frame)) * (0.5 + 0.9 * band)
    var bright = number(frame, RINGS + ring)
    var hue = ring_hue(ring)
    light = light + hue * (band * (0.035 + bright * 1.5) + bright * 0.12)
    return Seen(t, light, m, 0.10)


@always_inline
def ring_hue(ring: Int32) -> V:
    """Programs amber, files teal, bytes yellow, what waits blue, the terminal pale, the door to the net the browser's blue."""
    if ring < 6:
        return V(1.0, 0.42, 0.08)
    if ring < 12:
        return V(0.08, 0.72, 0.58)
    if ring < 16:
        return V(1.0, 0.68, 0.14)
    if ring < 20:
        return V(0.14, 0.42, 1.0)
    if ring < 22:
        return V(0.85, 0.80, 0.70)
    return V(0.10, 0.35, 1.0)


@always_inline
def desk(o: V, d: V, best: Seen, frame: ReadWords) -> Seen:
    if d.z >= -1e-5:
        return best
    var t = (1.42 - o.z) / d.z
    if t < 0 or t > best.far:
        return best
    var p = o + d * t
    if abs(p.x) > 2.9 or p.y < -13.2 or p.y > -9.75:
        return best
    var edge = min(min(2.9 - abs(p.x), p.y + 13.2), -9.75 - p.y)
    var grain = 0.8 + 0.2 * sin(p.y * 46 + sin(p.x * 1.7) * 3) * sin(p.y * 13 + p.x * 0.6)
    return Seen(t, V(0.075, 0.045, 0.027).tint(lights(p, V(0, 0, 1), frame)) * grain + V(0.35, 0.2, 0.05) * (0.25 * exp(-edge * 60)), V(0, 0, 1), 0.10)


@always_inline
def look(o: V, d: V, frame: ReadWords, books: ReadWords, memory: ReadWords, tapes: ReadWords, cells: ReadWords, signs: ReadWords) -> Seen:
    """What a ray meets first, with the glass and the bytes before it."""
    # The wall round it all.
    var a = max(d.x * d.x + d.y * d.y, Float32(1e-8))
    var b = o.x * d.x + o.y * d.y
    var c = o.x * o.x + o.y * o.y - WALL * WALL
    var t = (-b + sqrt(max(b * b - a * c, Float32(0)))) / a
    var p = o + d * t
    var seen: Seen
    if p.z < 0:
        t = -o.z / d.z
        p = o + d * t
        var from_ = sqrt(p.x * p.x + p.y * p.y)
        var stone = V(0.036, 0.033, 0.032)
        # Rings in the floor.
        var ring = abs(fraction(from_ / 2.2) - 0.5) * 2.2
        stone = stone * (1 - 0.55 * smooth(0.02 + 0.001 * t, 0.0, ring))
        var shadow = Float32(1)
        for i in range(MOST_BODIES):
            if Int32(i) >= whole(frame, BODIES):
                break
            var at = FIRST_BODY + Int32(i) * BODY_WORDS
            var cell = number(frame, at + CELL)
            var qx = max(abs(p.x - number(frame, at + X)) - cell * 8, Float32(0))
            var qy = max(abs(p.y - number(frame, at + Y)) - cell * 4, Float32(0))
            shadow *= 1 - 0.6 * number(frame, at + THERE) * exp(-(qx * qx + qy * qy) * 3)
        seen = Seen(t, stone.tint(lights(p, V(0, 0, 1), frame)) * shadow, V(0, 0, 1), 0.16)
    elif p.z > CEILING:
        t = (CEILING - o.z) / d.z
        p = o + d * t
        var from_ = sqrt(p.x * p.x + p.y * p.y)
        var lamp = smooth(0.32, 0.22, abs(from_ - 2.6))
        seen = Seen(t, V(0.012, 0.011, 0.011) + V(1.0, 0.78, 0.50) * (number(frame, DIMMED) * (2.2 * lamp + 0.10 * exp(-abs(from_ - 2.6) * 0.8))), V(0, 0, -1), 0)
    else:
        seen = Seen(t, shelf(p, d, t, frame, books), V(-p.x / WALL, -p.y / WALL, 0), 0)
    seen = pillar(o, d, seen, frame)
    seen = desk(o, d, seen, frame)
    seen = lit_books(o, d, seen, frame)
    seen = bodies(o, d, seen, frame, memory)
    seen = slate(o, d, seen, frame, cells, signs)
    seen.light = seen.light + panes(o, d, seen.far, frame) + cords(o, d, seen.far, frame, tapes, signs)
    return seen


@always_inline
def toned(x: Float32) -> UInt32:
    var y = x * (1 + x * 0.12) / (1 + x * 0.75)
    return UInt32(min(sqrt(max(y, Float32(0))), Float32(1)) * 255 + 0.5)


@always_inline
def room[width: Int](x: Int, y: Int, screen: Words, held: Words, frame: ReadWords, books: ReadWords, memory: ReadWords, tapes: ReadWords, cells: ReadWords, signs: ReadWords):
    var wide = whole(frame, W)
    var high = whole(frame, H)
    var samples = whole(frame, SAMPLES)
    var o = place(frame, EYE)
    var total = V(0, 0, 0)
    for i in range(16):
        if Int32(i) >= samples:
            break
        # Places spread evenly, others in every picture (R2).
        var k = Float32(Int32(i) + whole(frame, SHAKE))
        var sx = (Float32(x) + fraction(0.5 + k * 0.7548777)) / Float32(wide) * 2 - 1
        var sy = 1 - (Float32(y) + fraction(0.5 + k * 0.5698403)) / Float32(high) * 2
        var d = unit(place(frame, AHEAD) + place(frame, RIGHT) * sx + place(frame, UP) * sy)
        var from_ = o
        var share = Float32(1)
        for bounce in range(2):
            var seen = look(from_, d, frame, books, memory, tapes, cells, signs)
            var c = seen.light
            total = total + V(min(c.x, Float32(6)), min(c.y, Float32(6)), min(c.z, Float32(6))) * share
            if seen.mirror < 0.05 or bounce == 1:
                break
            var way = max(-dot(d, seen.normal), Float32(0))
            var f = 1 - way
            share *= seen.mirror * (0.35 + 0.65 * 4 * f * f * f * f)
            from_ = from_ + d * seen.far + seen.normal * 0.003
            d = d - seen.normal * (2 * dot(d, seen.normal))
    total = total * (1 / Float32(samples))
    var at = (y * Int(wide) + x)
    var keep = number(frame, KEEP)
    if keep > 0:
        var before = V(
            bitcast[DType.float32](held.unsafe_offset(at * 3)[]), bitcast[DType.float32](held.unsafe_offset(at * 3 + 1)[]), bitcast[DType.float32](held.unsafe_offset(at * 3 + 2)[])
        )
        total = mixed(total, before, keep)
    held.unsafe_offset(at * 3)[] = bitcast[DType.uint32](total.x)
    held.unsafe_offset(at * 3 + 1)[] = bitcast[DType.uint32](total.y)
    held.unsafe_offset(at * 3 + 2)[] = bitcast[DType.uint32](total.z)
    screen.unsafe_offset(at)[] = toned(total.x) | (toned(total.y) << 8) | (toned(total.z) << 16) | 0xFF000000
