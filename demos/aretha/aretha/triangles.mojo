"""Triangles, as a user interface's renderer draws them (Dear ImGui's): each vertex a position, a point
of a texture and a colour.

A pixel is the triangle's where its centre is inside, an edge through a centre counted for one side
only (the top-left rule), so that two triangles sharing an edge draw each of its pixels once. Its
colour is the vertices' interpolated, times the texture's nearest pixel where the triangle has a
texture, over what is under it. Positions are fixed point, an eighth of a pixel, from the triangle's
own top left, so that the edges' sums are exact in 32 bits for triangles up to 2048 pixels across
(WebGPU has no 64-bit integers). Written once for a SIMD width: the CPU's vectors, the GPU's one
pixel a thread.
"""

from std.math import floor
from std.memory import bitcast

from .pixels import Pixels, over

comptime SUBPIXEL: Int32 = 8  # A position's units in a pixel.
comptime WORDS = 18  # A triangle's words, as the GPU reads them.


@fieldwise_init
struct Vertex(Copyable, Movable, TrivialRegisterPassable):
    var x: Float32  # Screen pixels.
    var y: Float32
    var u: Float32  # The texture's pixels.
    var v: Float32
    var colour: UInt32  # RGBA, red in the low byte.


def _fixed(p: Float32, origin: Int32) -> Int32:
    return Int32(floor((p - Float32(origin)) * Float32(SUBPIXEL) + 0.5))


@fieldwise_init
struct Triangle(Copyable, Movable, TrivialRegisterPassable):
    """A triangle set up to be drawn: its vertices from its top left, turned so that its area is
    positive."""

    var left: Int32  # Its top left, whole pixels: the fixed point's origin.
    var top: Int32
    var x0: Int32
    var y0: Int32
    var x1: Int32
    var y1: Int32
    var x2: Int32
    var y2: Int32
    var area: Int32  # Twice its area, in square eighths.
    var u0: Float32
    var v0: Float32
    var u1: Float32
    var v1: Float32
    var u2: Float32
    var v2: Float32
    var c0: UInt32
    var c1: UInt32
    var c2: UInt32

    @staticmethod
    def of(a: Vertex, b: Vertex, c: Vertex) -> Self:
        var left = Int32(floor(min(a.x, b.x, c.x)))
        var top = Int32(floor(min(a.y, b.y, c.y)))
        var x0 = _fixed(a.x, left)
        var y0 = _fixed(a.y, top)
        var x1 = _fixed(b.x, left)
        var y1 = _fixed(b.y, top)
        var x2 = _fixed(c.x, left)
        var y2 = _fixed(c.y, top)
        var area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
        if area >= 0:
            return Self(left, top, x0, y0, x1, y1, x2, y2, area, a.u, a.v, b.u, b.v, c.u, c.v, a.colour, b.colour, c.colour)
        # Turned: the second and third vertices swapped.
        return Self(left, top, x0, y0, x2, y2, x1, y1, -area, a.u, a.v, c.u, c.v, b.u, b.v, a.colour, c.colour, b.colour)

    def bounds(self) -> Tuple[Int, Int, Int, Int]:
        """The pixels it may cover: left, top, width, height."""
        var right = (max(self.x0, self.x1, self.x2) + SUBPIXEL - 1) // SUBPIXEL
        var bottom = (max(self.y0, self.y1, self.y2) + SUBPIXEL - 1) // SUBPIXEL
        return (Int(self.left), Int(self.top), Int(right), Int(bottom))

    def words(self, mut out: List[UInt32]):
        """Its `WORDS` words for the GPU, in the order of its fields."""
        for value in [self.left, self.top, self.x0, self.y0, self.x1, self.y1, self.x2, self.y2, self.area]:
            out.append(bitcast[DType.uint32](value))
        for value in [self.u0, self.v0, self.u1, self.v1, self.u2, self.v2]:
            out.append(bitcast[DType.uint32](value))
        for value in [self.c0, self.c1, self.c2]:
            out.append(value)


@always_inline
def _edge[
    width: Int
](ax: Int32, ay: Int32, bx: Int32, by: Int32, px: SIMD[DType.int32, width], py: Int32) -> SIMD[DType.int32, width]:
    """Which side of the edge from a to b each point is: positive on the triangle's."""
    return (bx - ax) * (py - ay) - (by - ay) * (px - ax)


@always_inline
def _owns[width: Int](value: SIMD[DType.int32, width], ax: Int32, ay: Int32, bx: Int32, by: Int32) -> SIMD[DType.bool, width]:
    """Inside the edge: past it, or on it where it is a top edge (level, the inside below it) or a
    left one (going up)."""
    var top_left = by < ay or (by == ay and bx > ax)
    return value.gt(0) | (value.eq(0) & SIMD[DType.bool, width](fill=top_left))


@fieldwise_init
struct Covered[width: Int](TrivialRegisterPassable):
    """Which of `width` pixels a triangle covers, and each one's weights of its three vertices."""

    var inside: SIMD[DType.bool, Self.width]
    var b0: SIMD[DType.float32, Self.width]
    var b1: SIMD[DType.float32, Self.width]
    var b2: SIMD[DType.float32, Self.width]

    def u(self, t: Triangle) -> SIMD[DType.float32, Self.width]:
        return self.b0 * t.u0 + self.b1 * t.u1 + self.b2 * t.u2

    def v(self, t: Triangle) -> SIMD[DType.float32, Self.width]:
        return self.b0 * t.v0 + self.b1 * t.v1 + self.b2 * t.v2


@always_inline
def covered[width: Int](t: Triangle, column: SIMD[DType.int32, width], row: Int32) -> Covered[width]:
    """The pixels (`column`, `row`) the triangle covers, by their centres."""
    var px = (column - t.left) * SUBPIXEL + SUBPIXEL // 2
    var py = (row - t.top) * SUBPIXEL + SUBPIXEL // 2
    var e0 = _edge(t.x1, t.y1, t.x2, t.y2, px, py)  # Across from the first vertex: its weight.
    var e1 = _edge(t.x2, t.y2, t.x0, t.y0, px, py)
    var e2 = _edge(t.x0, t.y0, t.x1, t.y1, px, py)
    var inside = _owns(e0, t.x1, t.y1, t.x2, t.y2) & _owns(e1, t.x2, t.y2, t.x0, t.y0) & _owns(e2, t.x0, t.y0, t.x1, t.y1)
    inside &= SIMD[DType.bool, width](fill=t.area > 0)  # A line or a point covers nothing.
    var area = Float32(max(t.area, 1))
    return Covered[width](inside, e0.cast[DType.float32]() / area, e1.cast[DType.float32]() / area, e2.cast[DType.float32]() / area)


@always_inline
def _channel[width: Int](colour: UInt32, shift: Int) -> SIMD[DType.float32, width]:
    return SIMD[DType.float32, width](Float32((colour >> UInt32(shift)) & 0xFF))


@always_inline
def shade[width: Int](t: Triangle, c: Covered[width], texel: Pixels[width], target: Pixels[width]) -> Pixels[width]:
    """The triangle over the target where it covers: its vertices' colours interpolated, times the
    texel (white where it has no texture); elsewhere the target as it was."""
    var colour = Pixels[width](0)
    comptime for shift in range(0, 32, 8):
        var mixed = c.b0 * _channel[width](t.c0, shift) + c.b1 * _channel[width](t.c1, shift) + c.b2 * _channel[width](t.c2, shift)
        var by = ((texel >> UInt32(shift)) & 0xFF).cast[DType.float32]()
        # Both 0 to 255: their product back to 0 to 255, rounded to the nearest.
        var channel = (mixed * by / 255 + 0.5).cast[DType.int32]().clamp(0, 255).cast[DType.uint32]()
        colour |= channel << UInt32(shift)
    return c.inside.select(over[width](colour, target), target)
