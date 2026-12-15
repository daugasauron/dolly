"""A frame as aretha's callers give it: draws over the screen, bottom to top, and the damage to draw.

A draw is a fill of one colour, an image (opaque, copied, or with alpha, over) or a mask (a colour
through coverage), each at its rectangle. Images and masks are numbers in the compositor.
"""

from .pixels import Rect

comptime FILL: Int32 = 0  # The rectangle in a colour; opaque where its alpha is 255.
comptime IMAGE: Int32 = 1  # An image copied into the rectangle (scaled where of another size): opaque.
comptime OVER: Int32 = 2  # An image of the rectangle's size over what is under it, by its alpha.
comptime MASK: Int32 = 3  # A colour through a mask of the rectangle's size.


@fieldwise_init
struct Draw(TrivialRegisterPassable, Writable):
    """One draw."""

    var kind: Int32
    var x: Int32
    var y: Int32
    var width: Int32
    var height: Int32
    var source: Int32  # An image's or a mask's number.
    var colour: UInt32

    @staticmethod
    def fill(rect: Rect, colour: UInt32) -> Self:
        return Self(FILL, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), -1, colour)

    @staticmethod
    def image(rect: Rect, image: Int, opaque: Bool = True) -> Self:
        return Self(IMAGE if opaque else OVER, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), Int32(image), 0)

    @staticmethod
    def mask(rect: Rect, mask: Int, colour: UInt32) -> Self:
        return Self(MASK, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), Int32(mask), colour)

    def rect(self) -> Rect:
        return Rect(Int(self.x), Int(self.y), Int(self.width), Int(self.height))

    def opaque(self) -> Bool:
        return self.kind == IMAGE or (self.kind == FILL and self.colour >> 24 == 0xFF)


def intersect(a: Rect, b: Rect) -> Rect:
    var left = max(a.x, b.x)
    var top = max(a.y, b.y)
    var right = min(a.x + a.width, b.x + b.width)
    var bottom = min(a.y + a.height, b.y + b.height)
    return Rect(left, top, max(right - left, 0), max(bottom - top, 0))


def contains(outer: Rect, inner: Rect) -> Bool:
    return (
        inner.x >= outer.x and inner.y >= outer.y
        and inner.x + inner.width <= outer.x + outer.width
        and inner.y + inner.height <= outer.y + outer.height
    )


def merged(rects: List[Rect]) -> List[Rect]:
    """The rectangles, each that overlaps or touches another joined with it into their bounds."""
    var out = List[Rect]()
    for r in rects:
        if r.width > 0 and r.height > 0:
            out.append(r)
    var joined = True
    while joined:
        joined = False
        for i in range(len(out)):
            for j in range(i + 1, len(out)):
                ref a = out[i]
                ref b = out[j]
                if a.x <= b.x + b.width and b.x <= a.x + a.width and a.y <= b.y + b.height and b.y <= a.y + a.height:
                    var left = min(a.x, b.x)
                    var top = min(a.y, b.y)
                    out[i] = Rect(left, top, max(a.x + a.width, b.x + b.width) - left, max(a.y + a.height, b.y + b.height) - top)
                    _ = out.pop(j)
                    joined = True
                    break
            if joined:
                break
    return out^
