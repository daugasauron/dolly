"""whitney's drawing: a frame's list of aretha draws, made with a stack of clips."""

from aretha import Compositor, Draw, Rect, Triangle
from aretha.draws import intersect

from .text import Atlas


struct DrawList(Movable):
    """Draws, bottom to top, each shown inside the clips pushed when it was added."""

    var draws: List[Draw]
    var triangles: List[Triangle]  # Those the TRIANGLE draws name.
    var clips: List[Rect]  # Each inside the one before.

    def __init__(out self):
        self.draws = List[Draw]()
        self.triangles = List[Triangle]()
        self.clips = List[Rect]()

    def clip(mut self, rect: Rect):
        """Draws added from now on are shown only inside the rectangle too, until `unclip`."""
        self.clips.append(intersect(self.clips[len(self.clips) - 1], rect) if self.clips else rect)

    def unclip(mut self):
        _ = self.clips.pop()

    def add(mut self, draw: Draw):
        self.draws.append(draw.clipped(self.clips[len(self.clips) - 1]) if self.clips else draw)

    def rect(mut self, rect: Rect, colour: UInt32):
        self.add(Draw.fill(rect, colour))

    def triangle(mut self, t: Triangle, texture: Int = -1):
        """A triangle, textured by the aretha image `texture` where it is one."""
        self.add(Draw.triangle(len(self.triangles), t, texture))
        self.triangles.append(t)

    def image(mut self, rect: Rect, image: Int, alpha: Bool = False):
        """An aretha image, scaled into the rectangle; over what is under it by its alpha if `alpha`."""
        self.add(Draw.image(rect, image, opaque=not alpha))

    def text(
        mut self, mut atlas: Atlas, mut compositor: Compositor, text: StringSlice, x: Int, baseline: Int, colour: UInt32
    ) raises -> Int:
        """The text's glyphs from the pen at (x, baseline); the pen's x after."""
        var glyphs = List[Draw]()
        var end = atlas.line(compositor, text, x, baseline, colour, glyphs)
        for glyph in glyphs:
            self.add(glyph)
        return end
