"""One picture's eye, blocks and beams, and what of them each piece of the picture has to look at."""

from std.math import exp, floor, sqrt
from std.memory import bitcast

from tina.device import Buffer, Device, read_words, words

import plate as p
from lots import packed

comptime P = Tuple[Float64, Float64, Float64]
comptime ICE: P = (0.42, 0.88, 1.0)
comptime GOLD: P = (1.0, 0.70, 0.24)
comptime PIECES = 28  # Of a beam.
comptime MOST_PIECES = 6000


def level(a: P) -> P:
    var k = 1 / sqrt(max(a[0] * a[0] + a[1] * a[1] + a[2] * a[2], 1e-12))
    return (a[0] * k, a[1] * k, a[2] * k)


def cross(a: P, b: P) -> P:
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a: P, b: P) -> Float64:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


struct Scene(Movable):
    var device: Device
    var frame: List[UInt32]
    var pieces: List[UInt32]
    var width: Int
    var height: Int
    var blocks: Int
    var lit: Int
    var eye: P
    var right: P
    var up: P
    var ahead: P
    var half: Tuple[Float64, Float64]
    var on: Buffer  # The device's.
    var tiles: Buffer
    var tile_room: Int
    var beams: Buffer
    var memory: Buffer
    var stands: Float64  # How far what stands on the ground does, and its beams shine: from near there is the ground alone.
    var closest: Float64  # Nearer than this is behind the eye.

    def __init__(out self, device: Device) raises:
        self.device = device.copy()
        self.frame = List[UInt32](length=p.FRAME_WORDS, fill=0)
        self.pieces = List[UInt32]()
        self.width = 1
        self.height = 1
        self.blocks = 0
        self.lit = 0
        self.eye = (0.0, 0.0, 0.0)
        self.right = (1.0, 0.0, 0.0)
        self.up = (0.0, 1.0, 0.0)
        self.ahead = (0.0, 0.0, -1.0)
        self.half = (1.0, 1.0)
        self.on = device.buffer(p.FRAME_WORDS)
        self.tile_room = 1 << 16
        self.tiles = device.buffer(self.tile_room)
        self.beams = device.buffer(MOST_PIECES * p.PIECE_WORDS)
        self.memory = device.buffer(p.MOST_BLOCKS * p.CELLS)
        self.stands = 1
        self.closest = 1

    def put(mut self, at: Int, value: Float64):
        self.frame[at] = bitcast[DType.uint32](Float32(value))

    def look(mut self, eye: P, to: P, tall: Float64, width: Int, height: Int):
        """From an eye to a place; `tall` is half the picture's height one step ahead."""
        self.blocks = 0
        self.lit = 0
        self.pieces.clear()
        self.width = width
        self.height = height
        self.eye = eye
        self.ahead = level((to[0] - eye[0], to[1] - eye[1], to[2] - eye[2]))
        self.right = level(cross(self.ahead, (0.0, 1.0, 0.0)))
        self.up = cross(self.right, self.ahead)
        self.half = (tall * Float64(width) / Float64(height), tall)
        for i in range(3):
            var e = (eye[0], eye[1], eye[2])
            self.put(p.EYE + i, e[0] if i == 0 else e[1] if i == 1 else e[2])
            self.put(p.RIGHT + i, (self.right[0] if i == 0 else self.right[1] if i == 1 else self.right[2]) * self.half[0])
            self.put(p.UP + i, (self.up[0] if i == 0 else self.up[1] if i == 1 else self.up[2]) * self.half[1])
            self.put(p.AHEAD + i, self.ahead[0] if i == 0 else self.ahead[1] if i == 1 else self.ahead[2])
        self.put(p.STEP, 2 * tall / Float64(height))
        self.frame[p.BASE] = bitcast[DType.uint32](Int32(floor(to[0])))
        self.frame[p.BASE + 1] = bitcast[DType.uint32](Int32(floor(to[2])))
        self.put(p.FROM, eye[0] - floor(to[0]))
        self.put(p.FROM + 1, eye[2] - floor(to[2]))

    def seen(self, at: P) -> P:
        """The pixel of a place, and how far ahead it is; below 1: behind the eye."""
        var to = (at[0] - self.eye[0], at[1] - self.eye[1], at[2] - self.eye[2])
        var far = dot(to, self.ahead)
        if far < self.closest:
            return (0.0, 0.0, 0.0)
        return ((dot(to, self.right) / far / self.half[0] + 1) / 2 * Float64(self.width), (1 - dot(to, self.up) / far / self.half[1]) / 2 * Float64(self.height), far)

    def ground(self, x: Float64, y: Float64) -> Optional[P]:
        """The ground's place that is seen at a pixel (x, z), and how much of it a pixel there covers, in lights."""
        var to = self.under(x, y, 1)
        var way = (to[0] - self.eye[0], to[1] - self.eye[1], to[2] - self.eye[2])
        if way[1] > -0.0001:
            return None
        var far = -self.eye[1] / way[1]
        var slant = max(sqrt(-way[1] / sqrt(dot(way, way))), 0.2)
        return Optional[P]((self.eye[0] + way[0] * far, self.eye[2] + way[2] * far, far * 2 * self.half[1] / Float64(self.height) / slant))

    def under(self, x: Float64, y: Float64, far: Float64) -> P:
        """The place that far ahead that is seen at a pixel."""
        var a = (x / Float64(self.width) * 2 - 1) * self.half[0]
        var b = (1 - y / Float64(self.height) * 2) * self.half[1]
        return (self.eye[0] + (self.ahead[0] + self.right[0] * a + self.up[0] * b) * far, self.eye[1] + (self.ahead[1] + self.right[1] * a + self.up[1] * b) * far, self.eye[2] + (self.ahead[2] + self.right[2] * a + self.up[2] * b) * far)

    def block(mut self, x: Float64, z: Float64, wide: Float64, deep: Float64, tall: Float64, bright: Float64, memory: Int, chosen: Float64):
        if self.blocks >= p.MOST_BLOCKS or tall * self.stands < 0.5:
            return
        var at = p.FIRST_BLOCK + self.blocks * p.BLOCK_WORDS
        self.put(at, x)
        self.put(at + 1, z)
        self.put(at + 2, x + wide)
        self.put(at + 3, z + deep)
        self.put(at + 4, tall * self.stands)
        self.put(at + 5, bright)
        self.frame[at + 6] = UInt32(memory)
        self.put(at + 7, chosen)
        self.blocks += 1

    def lot(mut self, x: Int, z: Int, wide: Int, deep: Int, bright: Float64):
        if self.lit >= p.MOST_LIT or self.stands <= 0:
            return
        var at = p.FIRST_LIT + self.lit * p.LIT_WORDS
        self.put(at, Float64(x))
        self.put(at + 1, Float64(z))
        self.put(at + 2, Float64(x + wide - 1))
        self.put(at + 3, Float64(z + deep - 1))
        self.put(at + 4, bright * self.stands)
        self.lit += 1

    def along(self, a: P, b: P, arch: Float64, t: Float64) -> P:
        """A beam's place, 0 to 1 of its way."""
        return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + arch * 4 * t * (1 - t), a[2] + (b[2] - a[2]) * t)

    def beam(mut self, a: P, b: P, arch: Float64, ink: P, much: Float64, now: Float64, strands: Int):
        """From a to b in an arc. What goes along it is at `now`, 0 to 1 and on to 2, where its light has faded."""
        if self.stands <= 0:
            return
        var way = level(cross((b[0] - a[0], 0.0, b[2] - a[2]), (0.0, 1.0, 0.0)))
        for strand in range(strands):
            var o = Float64(strand) / Float64(max(strands - 1, 1)) - 0.5 if strands > 1 else 0.0
            var last: P = (0.0, 0.0, 0.0)
            for i in range(PIECES + 1):
                var t = Float64(i) / PIECES
                var up = 4 * t * (1 - t)
                var at = (a[0] + (b[0] - a[0]) * t + way[0] * o * arch * 0.22 * up, a[1] + (b[1] - a[1]) * t + arch * (1 + o * 0.25) * up, a[2] + (b[2] - a[2]) * t + way[2] * o * arch * 0.22 * up)
                var here = self.seen(at)
                if i and here[2] > 0 and last[2] > 0 and len(self.pieces) < MOST_PIECES * p.PIECE_WORDS:
                    var behind = now - t + 0.5 / PIECES
                    var light = (exp(-behind * 2.6) if behind > 0 else 0.0) * much + (1.4 * much if behind >= 0 and behind < 1.0 / PIECES else 0.0)
                    light *= self.stands
                    if light > 0.01:
                        for value in [last[0], last[1], here[0], here[1], min(last[2], here[2]), light]:
                            self.pieces.append(bitcast[DType.uint32](Float32(value)))
                        self.pieces.append(packed(ink[0], ink[1], ink[2]))
                last = here

    def draw(mut self, map: Buffer, deep: Buffer, screen: Buffer, reach: Float64, samples: Int) raises:
        """The picture, once each of its pieces knows its beams."""
        var across = (self.width + p.TILE - 1) // p.TILE
        var down = (self.height + p.TILE - 1) // p.TILE
        var count = len(self.pieces) // p.PIECE_WORDS
        var bounds = List[Tuple[Int, Int, Int, Int]]()
        var many = List[UInt32](length=across * down + 1, fill=0)
        for i in range(count):
            def at(k: Int) {imm self, imm i} -> Float64:
                return Float64(bitcast[DType.float32](self.pieces[i * p.PIECE_WORDS + k]))
            var low = max(Int((min(at(0), at(2)) - reach) // p.TILE), 0)
            var top = max(Int((min(at(1), at(3)) - reach) // p.TILE), 0)
            var high = min(Int((max(at(0), at(2)) + reach) // p.TILE), across - 1)
            var foot = min(Int((max(at(1), at(3)) + reach) // p.TILE), down - 1)
            bounds.append((low, top, high, foot))
            for y in range(top, foot + 1):
                for x in range(low, high + 1):
                    many[y * across + x] += 1
        var next = across * down + 1
        for i in range(len(many)):
            var here = Int(many[i])
            many[i] = UInt32(next)
            next += here
        var list = List[UInt32](length=next, fill=0)
        for i in range(len(many)):
            list[i] = many[i]
        for i in range(count):
            var b = bounds[i]
            for y in range(b[1], b[3] + 1):
                for x in range(b[0], b[2] + 1):
                    var tile = y * across + x
                    list[Int(many[tile])] = UInt32(i)
                    many[tile] += 1
        if next > self.tile_room:
            self.tile_room = next * 2
            self.tiles = self.device.buffer(self.tile_room)
        self.device.write(self.tiles, 0, list.unsafe_ptr().as_imm(), next)
        if count:
            self.device.write(self.beams, 0, self.pieces.unsafe_ptr().as_imm(), len(self.pieces))
        self.frame[p.W] = UInt32(self.width)
        self.frame[p.H] = UInt32(self.height)
        self.frame[p.BLOCKS] = UInt32(self.blocks)
        self.frame[p.LIT] = UInt32(self.lit)
        self.frame[p.ACROSS] = UInt32(across)
        self.put(p.GLOW, reach)
        self.frame[p.SAMPLES] = UInt32(samples)
        self.device.write(self.on, 0, self.frame.unsafe_ptr().as_imm(), p.FRAME_WORDS)
        self.device.submit[p.plate, 1](self.width, self.height, words(screen), read_words(self.on), read_words(map), read_words(self.memory), read_words(self.tiles), read_words(self.beams), read_words(deep))
