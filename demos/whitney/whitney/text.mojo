"""whitney's text: a font, its glyphs packed into one aretha mask as they are first shown (an atlas),
and a line of text as aretha mask draws from it, a glyph a draw. A codepoint the font lacks comes
from the atlas's first fallback font that has it.

The glyphs' shapes and coverage come from stb_truetype, through `glyphs.c`.
"""

from std.collections import Dict
from std.ffi import external_call
from std.os import SEEK_END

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
    var pixels: Int
    var scale: Float32
    var ascent: Int  # Above the baseline, in whole pixels.
    var descent: Int  # Below it.
    var gap: Int  # Between lines.

    def __init__(out self, path: String, pixels: Int) raises:
        with open(path, "r") as file:
            # At its size: read to its end unsized, the list doubles on the way, copied each time.
            var size = Int(file.seek(0, SEEK_END))
            _ = file.seek(0)
            self.bytes = file.read_bytes(size)
        self.info = Int(external_call["whitney_font", OpaquePointer[MutAnyOrigin]](self.bytes.unsafe_ptr()))
        if self.info == 0:
            raise Error("whitney: no font in ", path)
        self.pixels = 0
        self.scale = 0
        self.ascent = 0
        self.descent = 0
        self.gap = 0
        self.size(pixels)

    def size(mut self, pixels: Int):
        """The font at lines of `pixels`."""
        var metrics = List[Int32](length=3, fill=0)
        self.pixels = pixels
        self.scale = external_call["whitney_font_metrics", Float32](self.info, Float32(pixels), metrics.unsafe_ptr())
        self.ascent = Int(metrics[0])
        self.descent = Int(metrics[1])
        self.gap = Int(metrics[2])

    def has(self, codepoint: Int) -> Bool:
        return external_call["whitney_has_glyph", Int32](self.info, Int32(codepoint)) != 0

    def line_height(self) -> Int:
        return self.ascent + self.descent + self.gap


comptime REGULAR = 0  # A font's faces, as `Atlas.glyph` takes them.
comptime BOLD = 1
comptime ITALIC = 2
comptime BOLD_ITALIC = 3


struct Atlas(Movable):
    """A font's glyphs in one aretha mask, placed on shelves (rows of glyphs) as they are first asked
    for: its regular face, the others where given (each read the first time a glyph needs it), and
    fallback fonts for the codepoints it lacks."""

    var font: Font  # The regular face: its metrics are the lines'.
    var faces: List[Optional[Font]]  # Bold, italic and bold italic, once read.
    var paths: List[String]  # Their files: "" for none, which the regular face stands in for.
    var fallbacks: List[Font]  # For the codepoints the face lacks, in order.
    var mask: Int  # Its number in the compositor.
    var width: Int
    var height: Int
    var x: Int  # The next glyph's place on the shelf.
    var y: Int  # The shelf's top.
    var shelf: Int  # The shelf's height so far.
    var glyphs: Dict[Int, Glyph]  # By codepoint and face.

    def __init__(out self, var font: Font, mut compositor: Compositor, width: Int = 1024, height: Int = 1024) raises:
        self.font = font^
        self.faces = List[Optional[Font]]()
        for _ in range(3):
            self.faces.append(None)
        self.paths = [String(), String(), String()]
        self.fallbacks = List[Font]()
        self.mask = compositor.mask(width, height)
        self.width = width
        self.height = height
        self.x = 0
        self.y = 0
        self.shelf = 0
        self.glyphs = Dict[Int, Glyph]()

    def styled(mut self, bold: String, italic: String, bold_italic: String):
        """The files of the bold, italic and bold italic faces."""
        self.paths = [bold, italic, bold_italic]

    def fallback(mut self, var font: Font):
        """A font for the codepoints the fonts before it lack."""
        self.fallbacks.append(font^)

    def size(mut self, pixels: Int):
        """Every font at lines of `pixels`, the atlas empty again: its glyphs are drawn anew as
        they are asked for, over the old ones."""
        self.font.size(pixels)
        for at in range(len(self.faces)):
            if self.faces[at]:
                self.faces[at].value().size(pixels)
        for at in range(len(self.fallbacks)):
            self.fallbacks[at].size(pixels)
        self.glyphs.clear()
        self.x = 0
        self.y = 0
        self.shelf = 0

    def glyph(mut self, mut compositor: Compositor, codepoint: Int, face: Int = REGULAR) raises -> Glyph:
        """The codepoint's glyph in the face, drawn into the atlas the first time."""
        var key = codepoint * 4 + face
        if key in self.glyphs:
            return self.glyphs[key]
        var info = self.font.info
        var scale = self.font.scale
        if face != REGULAR:
            if not self.faces[face - 1] and self.paths[face - 1]:
                try:
                    self.faces[face - 1] = Font(self.paths[face - 1], self.font.pixels)
                except:
                    self.paths[face - 1] = String()  # None to read: the regular face stands in.
            if self.faces[face - 1]:
                info = self.faces[face - 1].value().info
                scale = self.faces[face - 1].value().scale
        if external_call["whitney_has_glyph", Int32](info, Int32(codepoint)) == 0:
            for at in range(len(self.fallbacks)):
                if self.fallbacks[at].has(codepoint):
                    info = self.fallbacks[at].info
                    scale = self.fallbacks[at].scale
                    break
        var box = List[Int32](length=5, fill=0)
        external_call["whitney_glyph", NoneType](info, Int32(codepoint), scale, box.unsafe_ptr())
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
                info, Int32(codepoint), scale, coverage.unsafe_ptr(), Int32(width), Int32(height), Int32(width)
            )
            compositor.write_mask_rect(self.mask, Rect(self.x, self.y, width, height), coverage.unsafe_ptr().as_imm(), width)
        var glyph = Glyph(self.x, self.y, width, height, Int(box[0]), Int(box[1]), Int(box[4]))
        self.x += width + 1  # A pixel apart: no glyph samples its neighbour's.
        self.shelf = max(self.shelf, height)
        self.glyphs[key] = glyph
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


comptime FONTS = "/usr/share/fonts/iosevka-term-nerd/IosevkaTermNerdFontMono-"


def regular_font(pixels: Int) raises -> Font:
    """Iosevka Term Nerd Font Mono where the image has it, else the terminal's Iosevka Term, which
    every session with a display has."""
    try:
        return Font(FONTS + "Regular.ttf", pixels)
    except:
        return Font("/usr/share/fonts/IosevkaTerm-SemiBold.ttf", pixels)


def default_atlas(mut compositor: Compositor, pixels: Int) raises -> Atlas:
    """whitney's font at lines of `pixels`: Iosevka Term Nerd Font Mono in its four faces where the
    image has them (the whitney-fonts package), else the terminal's Iosevka Term for all
    four; then for what it lacks the fallbacks an image has: Noto Sans JP, Droid Sans Fallback
    (CJK), Noto Emoji."""
    var atlas = Atlas(regular_font(pixels), compositor)
    atlas.styled(FONTS + "Bold.ttf", FONTS + "Italic.ttf", FONTS + "BoldItalic.ttf")
    var fallbacks: List[StaticString] = [
        "/usr/share/fonts/noto-sans-jp/NotoSansJP-Regular.otf", "/usr/share/fonts/DroidSansFallback.ttf",
        "/usr/share/fonts/NotoEmoji-Regular.ttf",
    ]
    for path in fallbacks:
        try:
            atlas.fallback(Font(String(path), pixels))
        except:
            pass  # Not in this image.
    return atlas^
