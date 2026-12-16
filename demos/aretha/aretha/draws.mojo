"""A frame as aretha's callers give it: draws over the screen, bottom to top, and the damage to draw.

A draw is a fill of one colour, an image (opaque, copied, or with alpha, over) or a mask (a colour
through coverage, from a point of its mask: a glyph of an atlas), each at its rectangle and shown
inside its clip (`clipped`). Images and masks are numbers in the compositor.

A frame's draws are binned once by the pieces of the damage they reach, the damage cut by tiles
(`Bins`), from the topmost opaque draw that covers a tile whole up: the GPU walks a piece's draws, the
CPU skips a draw that opaque ones cover. So a frame costs what reaches its damage, not every draw by
every draw. Both paths draw the damage only: a caller gives the draws that reach it.
"""

from std.math import ceildiv

from .pixels import Rect
from .triangles import Triangle

comptime TILE = 16  # A tile's side in pixels: the GPU's block of threads, and the bins' unit.

comptime _ANY: Int32 = -(1 << 29)  # A clip's corner and size that hold any screen.
comptime _ALL: Int32 = 1 << 30

comptime FILL: Int32 = 0  # The rectangle in a colour; opaque where its alpha is 255.
comptime IMAGE: Int32 = 1  # An image copied into the rectangle (scaled where of another size): opaque.
comptime OVER: Int32 = 2  # An image of the rectangle's size over what is under it, by its alpha.
comptime MASK: Int32 = 3  # A colour through a mask of the rectangle's size.
comptime TRIANGLE: Int32 = 4  # A triangle of the frame's list, in its bounds: textured by an image or not.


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
    var from_x: Int32  # A mask's point that the rectangle's top left shows (a glyph in an atlas).
    var from_y: Int32
    var clip_x: Int32  # Only inside the clip is the draw shown; everywhere unless `clipped`.
    var clip_y: Int32
    var clip_width: Int32
    var clip_height: Int32

    @staticmethod
    def fill(rect: Rect, colour: UInt32) -> Self:
        return Self(FILL, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), -1, colour, 0, 0, _ANY, _ANY, _ALL, _ALL)

    @staticmethod
    def image(rect: Rect, image: Int, opaque: Bool = True) -> Self:
        return Self(IMAGE if opaque else OVER, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), Int32(image), 0, 0, 0, _ANY, _ANY, _ALL, _ALL)

    @staticmethod
    def mask(rect: Rect, mask: Int, colour: UInt32, from_x: Int = 0, from_y: Int = 0) -> Self:
        """The colour through the mask's pixels from (from_x, from_y), the rectangle's size of them."""
        return Self(
            MASK, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), Int32(mask), colour,
            Int32(from_x), Int32(from_y), _ANY, _ANY, _ALL, _ALL,
        )

    @staticmethod
    def triangle(number: Int, t: Triangle, texture: Int = -1) -> Self:
        """The frame's triangle `number` (the list the compositor draws with), textured by the image
        `texture` where it is one."""
        var bounds = t.bounds()
        return Self(
            TRIANGLE, Int32(bounds[0]), Int32(bounds[1]), Int32(bounds[2]), Int32(bounds[3]), Int32(texture), 0,
            Int32(number), 0, _ANY, _ANY, _ALL, _ALL,
        )

    def rect(self) -> Rect:
        return Rect(Int(self.x), Int(self.y), Int(self.width), Int(self.height))

    def clip(self) -> Rect:
        return Rect(Int(self.clip_x), Int(self.clip_y), Int(self.clip_width), Int(self.clip_height))

    def shown(self) -> Rect:
        """Where the draw shows: its rectangle inside its clip."""
        return intersect(self.rect(), self.clip())

    def clipped(self, clip: Rect) -> Self:
        """The draw shown only inside the clip too."""
        var inside = intersect(self.clip(), clip)
        var draw = self
        draw.clip_x = Int32(inside.x)
        draw.clip_y = Int32(inside.y)
        draw.clip_width = Int32(inside.width)
        draw.clip_height = Int32(inside.height)
        return draw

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


def _span(area: Rect) -> Tuple[Int, Int, Int, Int]:
    """The tiles the area reaches: left, top, right and bottom, the last two past them."""
    if area.width <= 0 or area.height <= 0:
        return (0, 0, 0, 0)
    return (area.x // TILE, area.y // TILE, ceildiv(area.x + area.width, TILE), ceildiv(area.y + area.height, TILE))


def _inner(area: Rect, width: Int, height: Int) -> Tuple[Int, Int, Int, Int]:
    """The tiles the area (inside the screen) covers whole, a tile at the screen's edge as far as it
    is on the screen: left, top, right and bottom, the last two past them."""
    if area.width <= 0 or area.height <= 0:
        return (0, 0, 0, 0)
    var right = area.x + area.width
    var bottom = area.y + area.height
    return (
        ceildiv(area.x, TILE),
        ceildiv(area.y, TILE),
        ceildiv(width, TILE) if right >= width else right // TILE,
        ceildiv(height, TILE) if bottom >= height else bottom // TILE,
    )


struct Bins(Movable):
    """A frame's damage in tiles, each tile's topmost opaque draw covering it whole, and (`list`) the
    damage cut by the tiles into pieces, each piece's draws from its tile's floor up."""

    var width: Int
    var height: Int
    var columns: Int
    var damage: List[Rect]  # Merged, inside the screen: apart from each other.
    var slot: List[Int]  # Each tile of the screen's place in `tiles`, or -1 where undamaged.
    var tiles: List[Int]  # The damaged tiles, each row * columns + column.
    var floors: List[Int]  # Each damaged tile's topmost opaque draw covering it whole, or -1.
    var pieces: List[Rect]  # Each damage rectangle's part in each tile it reaches, row by row.
    var ends: List[Int]  # Where each piece's draws end in `draws` (begin: the piece before's end).
    var draws: List[Int]  # Draws' numbers, bottom to top, a piece's after another's.

    def __init__(out self, draws: List[Draw], damage: List[Rect], width: Int, height: Int):
        var screen = Rect(0, 0, width, height)
        self.width = width
        self.height = height
        self.columns = ceildiv(width, TILE)
        self.damage = List[Rect]()
        for rect in merged(damage):
            var area = intersect(rect, screen)
            if area.width > 0 and area.height > 0:
                self.damage.append(area)
        self.slot = List[Int](length=self.columns * ceildiv(height, TILE), fill=-1)
        self.tiles = List[Int]()
        for area in self.damage:
            var span = _span(area)
            for row in range(span[1], span[3]):
                for column in range(span[0], span[2]):
                    if self.slot[row * self.columns + column] < 0:
                        self.slot[row * self.columns + column] = len(self.tiles)
                        self.tiles.append(row * self.columns + column)
        self.floors = List[Int](length=len(self.tiles), fill=-1)
        for i in range(len(draws)):
            if not draws[i].opaque():
                continue
            var inner = _inner(intersect(draws[i].shown(), screen), width, height)
            for area in self.damage:
                var span = _span(area)
                for row in range(max(inner[1], span[1]), min(inner[3], span[3])):
                    for column in range(max(inner[0], span[0]), min(inner[2], span[2])):
                        self.floors[self.slot[row * self.columns + column]] = i
        self.pieces = List[Rect]()
        self.ends = List[Int]()
        self.draws = List[Int]()

    def hidden(self, draw: Int, area: Rect) -> Bool:
        """Whether opaque draws above the draw cover every tile of the area (inside the damage)."""
        var span = _span(area)
        for row in range(span[1], span[3]):
            for column in range(span[0], span[2]):
                var at = self.slot[row * self.columns + column]
                if at < 0 or self.floors[at] <= draw:
                    return False
        return True

    def list(mut self, draws: List[Draw]):
        """The pieces, and each one's draws from its tile's floor up, in the draws' order: counted,
        then placed. A damage rectangle's pieces are its span's tiles, row by row, from `first`."""
        var screen = Rect(0, 0, self.width, self.height)
        var first = List[Int]()
        for area in self.damage:
            first.append(len(self.pieces))
            var span = _span(area)
            for row in range(span[1], span[3]):
                for column in range(span[0], span[2]):
                    self.pieces.append(intersect(Rect(column * TILE, row * TILE, TILE, TILE), area))
        self.ends = List[Int](length=len(self.pieces), fill=0)
        for placing in range(2):
            var next = List[Int](length=len(self.pieces), fill=0)
            if placing == 1:
                var total = 0
                for at in range(len(self.ends)):
                    next[at] = total
                    total += self.ends[at]
                    self.ends[at] = total
                self.draws = List[Int](length=total, fill=0)
            for i in range(len(draws)):
                var reach = intersect(draws[i].shown(), screen)
                for d in range(len(self.damage)):
                    var span = _span(self.damage[d])
                    var met = _span(intersect(reach, self.damage[d]))
                    for row in range(met[1], met[3]):
                        for column in range(met[0], met[2]):
                            if i < self.floors[self.slot[row * self.columns + column]]:
                                continue
                            var at = first[d] + (row - span[1]) * (span[2] - span[0]) + column - span[0]
                            if placing == 1:
                                self.draws[next[at]] = i
                                next[at] += 1
                            else:
                                self.ends[at] += 1
