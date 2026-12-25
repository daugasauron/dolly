"""The room's picture as the program fills it: the eye, the bodies, the cords, the books pulled out and the lights, frame by frame."""

from std.math import cos, sin, sqrt
from std.memory import bitcast

import room as g

comptime P = Tuple[Float64, Float64, Float64]


def lerp(a: P, b: P, k: Float64) -> P:
    return (a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k)


def less(a: P, b: P) -> P:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def long(a: P) -> Float64:
    return sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def cross(a: P, b: P) -> P:
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def times(a: P, k: Float64) -> P:
    return (a[0] * k, a[1] * k, a[2] * k)


def level(a: P) -> P:
    return times(a, 1 / max(long(a), 1e-9))


struct Stage(Movable):
    var frame: List[UInt32]
    var bodies: Int
    var cords: Int
    var lit: Int
    var glows: Int
    var tapes: List[UInt8]  # The bytes of the cords.
    var eye: P
    var right: P
    var up: P
    var ahead: P

    def __init__(out self):
        self.frame = List[UInt32](length=g.FRAME_WORDS, fill=0)
        self.bodies = 0
        self.cords = 0
        self.lit = 0
        self.glows = 0
        self.tapes = List[UInt8]()
        self.eye = (0.0, 0.0, 0.0)
        self.right = (1.0, 0.0, 0.0)
        self.up = (0.0, 0.0, 1.0)
        self.ahead = (0.0, 1.0, 0.0)

    def put(mut self, at: Int, value: Float64):
        self.frame[at] = bitcast[DType.uint32](Float32(value))

    def place(mut self, at: Int, p: P):
        self.put(at, p[0])
        self.put(at + 1, p[1])
        self.put(at + 2, p[2])

    def begin(mut self):
        self.bodies = 0
        self.cords = 0
        self.lit = 0
        self.glows = 0
        self.tapes.clear()
        for i in range(g.RING_COUNT):
            self.put(g.RINGS + i, 0)

    def end(mut self):
        self.frame[g.BODIES] = UInt32(self.bodies)
        self.frame[g.CORDS] = UInt32(self.cords)
        self.frame[g.LIT] = UInt32(self.lit)
        self.frame[g.GLOWS] = UInt32(self.glows)

    def look(mut self, eye: P, to: P, tall: Float64, width: Int, height: Int):
        """From an eye to a place; `tall` is half the picture's height one step ahead."""
        self.eye = eye
        var ahead = level(less(to, eye))
        var right = level(cross(ahead, (0.0, 0.0, 1.0)))
        var up = times(cross(right, ahead), tall)
        right = times(right, tall * Float64(width) / Float64(height))
        self.ahead = ahead
        self.right = right
        self.up = up
        self.place(g.EYE, eye)
        self.place(g.RIGHT, right)
        self.place(g.UP, up)
        self.place(g.AHEAD, ahead)

    def seen(self, p: P) -> P:
        """Where a place is in the picture, -1 to 1 to the right and up, and how far ahead."""
        var to = less(p, self.eye)
        var far = to[0] * self.ahead[0] + to[1] * self.ahead[1] + to[2] * self.ahead[2]
        if far < 0.05:
            return (0.0, 0.0, -1.0)
        var rr = long(self.right)
        var uu = long(self.up)
        return (
            (to[0] * self.right[0] + to[1] * self.right[1] + to[2] * self.right[2]) / (rr * rr) / far,
            (to[0] * self.up[0] + to[1] * self.up[1] + to[2] * self.up[2]) / (uu * uu) / far, far,
        )

    def slate(mut self, middle: P, wide: Float64, high: Float64, lean: Float64, turn: Float64):
        """The terminal: the middle of its foot, its size, how far it leans back and is turned."""
        var x: P = (cos(turn), sin(turn), 0.0)
        var y: P = (-sin(turn) * sin(lean), cos(turn) * sin(lean), cos(lean))
        self.place(g.SLATE, (middle[0] - x[0] * wide / 2, middle[1] - x[1] * wide / 2, middle[2]))
        self.place(g.SLATE_X, times(x, wide))
        self.place(g.SLATE_Y, times(y, high))

    def body(mut self, p: P, cell: Float64, state: Float64, there: Float64, memory: Int, chosen: Float64):
        if self.bodies >= g.MOST_BODIES:
            return
        var at = g.FIRST_BODY + self.bodies * g.BODY_WORDS
        self.place(at, p)
        self.put(at + g.CELL, cell)
        self.put(at + g.STATE, state)
        self.put(at + g.THERE, there)
        self.frame[at + g.MEMORY] = UInt32(memory)
        self.put(at + g.CHOSEN, chosen)
        self.bodies += 1

    def glow(mut self, p: P, red: Float64, green: Float64, blue: Float64):
        if self.glows >= g.MOST_GLOWS or red + green + blue < 0.002:
            return
        var at = g.FIRST_GLOW + self.glows * g.GLOW_WORDS
        self.place(at, p)
        self.place(at + 3, (red, green, blue))
        self.glows += 1

    def book(mut self, from_: Float64, to: Float64, shelf: Int, tall: Int, kind: Int, out_: Float64, bright: Float64):
        if self.lit >= g.MOST_LIT:
            return
        var at = g.FIRST_LIT + self.lit * g.LIT_WORDS
        var pitch = Float64(g.PITCH)
        var board = Float64(g.BOARD)
        self.put(at, from_)
        self.put(at + 1, to)
        self.put(at + 2, Float64(g.LOWEST) + pitch * Float64(shelf) + board)
        self.put(at + 3, (pitch - board) * (0.55 + 0.42 * Float64(tall) / 255))
        self.put(at + 4, out_)
        self.put(at + 5, bright)
        self.frame[at + 6] = UInt32(kind)
        self.lit += 1

    def cord(
        mut self, a: P, b: P, c: P, d: P, thick: Float64, glass: Float64, colour: P, tail: Float64, front: Float64, first: Float64, bytes: Span[UInt8, _]
    ) -> Float64:
        """Bytes along a line from a past b and c to d, `tail` to `front` of its way; its length in letters."""
        if self.cords >= g.MOST_CORDS:
            return 1
        var at = g.FIRST_CORD + self.cords * g.CORD_WORDS
        var points = List[P]()
        var low = (1e9, 1e9, 1e9)
        var high = (-1e9, -1e9, -1e9)
        var length = 0.0
        for i in range(g.POINTS):
            var t = Float64(i) / Float64(g.POINTS - 1)
            var ab = lerp(a, b, t)
            var bc = lerp(b, c, t)
            var cd = lerp(c, d, t)
            var p = lerp(lerp(ab, bc, t), lerp(bc, cd, t), t)
            if i:
                length += long(less(p, points[i - 1]))
            points.append(p)
            low = (min(low[0], p[0]), min(low[1], p[1]), min(low[2], p[2]))
            high = (max(high[0], p[0]), max(high[1], p[1]), max(high[2], p[2]))
            self.place(at + g.PATH + i * 3, p)
        var middle = lerp(low, high, 0.5)
        self.place(at, middle)
        self.put(at + 3, long(less(high, low)) / 2 + thick * 7)
        var letters = length / (thick * 1.25)
        self.put(at + g.THICK, thick)
        self.put(at + g.GLASS, glass)
        self.place(at + g.RED, colour)
        self.put(at + g.TAIL, tail * letters)
        self.put(at + g.FRONT, front * letters)
        self.put(at + g.LONG, letters)
        self.put(at + g.FIRST_LETTER, first)
        self.frame[at + g.TEXT] = UInt32(len(self.tapes))
        self.frame[at + g.TEXT_SIZE] = UInt32(len(bytes))
        for byte in bytes:
            self.tapes.append(byte)
        self.cords += 1
        return letters
