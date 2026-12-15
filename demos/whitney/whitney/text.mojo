"""whitney's text: a font, its glyphs packed into one aretha mask as they are first shown (an atlas),
and a line of text as aretha mask draws from it, a glyph a draw.

The glyphs' shapes and coverage come from stb_truetype, through `glyphs.c`.
"""

from std.collections import Dict
from std.ffi import external_call

from aretha import Compositor, Draw, Rect


@fieldwise_init
struct Glyph(Copyable, Movable, TrivialRegisterPassable):
    var x: Int  # Its place in the atlas.
    var y: Int
    var width: Int
    var height: Int
    var left: Int  # From the pen to its left edge.
    var top: Int  # From the baseline to its top: up is negative.
    var advance: Int  # The pen's move, in 64ths of a pixel.


struct Font(Movable):
    """A font's file at a size: lines of `pixels`."""

    var bytes: List[UInt8]  # stb_truetype reads them for as long as the font lives.
    var info: Int  # stb_truetype's font, made by `whitney_font`.
    var scale: Float32
    var ascent: Int  # Above the baseline, in whole pixels.
    var descent: Int  # Below it.
    var gap: Int  # Between lines.

    def __init__(out self, path: String, pixels: Int) raises:
        with open(path, "r") as file:
            self.bytes = file.read_bytes()
        self.info = Int(external_call["whitney_font", OpaquePointer[MutAnyOrigin]](self.bytes.unsafe_ptr()))
        if self.info == 0:
            raise Error("whitney: no font in ", path)
        var metrics = List[Int32](length=3, fill=0)
        self.scale = external_call["whitney_font_metrics", Float32](self.info, Float32(pixels), metrics.unsafe_ptr())
        self.ascent = Int(metrics[0])
        self.descent = Int(metrics[1])
        self.gap = Int(metrics[2])

    def line_height(self) -> Int:
        return self.ascent + self.descent + self.gap


struct Atlas(Movable):
    """A font's glyphs in one aretha mask, placed on shelves (rows of glyphs) as they are first asked for."""

    var font: Font
    var mask: Int  # Its number in the compositor.
    var width: Int
    var height: Int
    var x: Int  # The next glyph's place on the shelf.
    var y: Int  # The shelf's top.
    var shelf: Int  # The shelf's height so far.
    var glyphs: Dict[Int, Glyph]  # By codepoint.

    def __init__(out self, var font: Font, mut compositor: Compositor, width: Int = 1024, height: Int = 1024) raises:
        self.font = font^
        self.mask = compositor.mask(width, height)
        self.width = width
        self.height = height
        self.x = 0
        self.y = 0
        self.shelf = 0
        self.glyphs = Dict[Int, Glyph]()

    def glyph(mut self, mut compositor: Compositor, codepoint: Int) raises -> Glyph:
        """The codepoint's glyph, drawn into the atlas the first time."""
        if codepoint in self.glyphs:
            return self.glyphs[codepoint]
        var box = List[Int32](length=5, fill=0)
        external_call["whitney_glyph", NoneType](self.font.info, Int32(codepoint), self.font.scale, box.unsafe_ptr())
        var width = Int(box[2])
        var height = Int(box[3])
        if self.x + width > self.width:
            self.x = 0
            self.y += self.shelf + 1
            self.shelf = 0
        if width > self.width or self.y + height > self.height:
            raise Error("whitney: the glyph atlas is full")
        if width > 0 and height > 0:
            var coverage = List[UInt8](length=width * height, fill=0)
            external_call["whitney_glyph_coverage", NoneType](
                self.font.info, Int32(codepoint), self.font.scale, coverage.unsafe_ptr(), Int32(width), Int32(height), Int32(width)
            )
            compositor.write_mask_rect(self.mask, Rect(self.x, self.y, width, height), coverage.unsafe_ptr().as_imm(), width)
        var glyph = Glyph(self.x, self.y, width, height, Int(box[0]), Int(box[1]), Int(box[4]))
        self.x += width + 1  # A pixel apart: no glyph samples its neighbour's.
        self.shelf = max(self.shelf, height)
        self.glyphs[codepoint] = glyph
        return glyph

    def line(
        mut self, mut compositor: Compositor, text: StringSlice, x: Int, baseline: Int, colour: UInt32, mut draws: List[Draw]
    ) raises -> Int:
        """The text's glyphs from the pen at (x, baseline), appended as mask draws; the pen's x after."""
        var pen = x * 64
        for codepoint in text.codepoints():
            var glyph = self.glyph(compositor, Int(codepoint.to_u32()))
            if glyph.width > 0 and glyph.height > 0:
                var left = (pen + 32) // 64 + glyph.left
                draws.append(Draw.mask(Rect(left, baseline + glyph.top, glyph.width, glyph.height), self.mask, colour, glyph.x, glyph.y))
            pen += glyph.advance
        return (pen + 32) // 64
