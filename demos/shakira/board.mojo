"""A board of pixels that the processor draws: grounds, frames, text and small pictures of strokes."""

from std.ffi import external_call
from std.math import sqrt

comptime INK: UInt32 = 0xFFD7E3E8
comptime YELLOW: UInt32 = 0xFF5CD4F2
comptime GREY: UInt32 = 0xFF8E9094
comptime DARK: UInt32 = 0xFF1C1C1C
comptime GROUND: UInt32 = 0xFF242424
comptime RAISED: UInt32 = 0xFF3A3A3A
comptime LINE: UInt32 = 0xFF4A4A4A
comptime CLEAR: UInt32 = 0  # The room is seen through it, darker.

comptime LETTERS: Float32 = 0.0245  # Of the screen's height: 22 pixels of 900.


def write_text(mut pixels: List[UInt32], width: Int, height: Int, x: Int, y: Int, size: Float32, text: String, ink: UInt32):
    var c = text + "\0"
    _ = external_call["text_draw", NoneType](
        pixels.unsafe_ptr(), UInt32(width), UInt32(height), Int32(x), Int32(y), size, c.unsafe_ptr(), ink
    )


def text_width(size: Float32, text: String) -> Int:
    var c = text + "\0"
    return Int(external_call["text_width", Int32](size, c.unsafe_ptr()))


def short(size: Float32, text: String, most: Int) -> String:
    """As much of the text as is no wider than MOST, with two dots where more follows; every letter is as wide as another."""
    if text_width(size, text) <= most:
        return text
    var many = most // max(text_width(size, "m"), 1) - 2
    var out = String()
    for c in text.codepoint_slices():
        if many <= 0:
            break
        out += String(c)
        many -= 1
    return out + ".." if out else String()


def strokes_of(words: List[String]) -> List[Float32]:
    """A small picture's lines from point to point on a square of 24; a `/` between two of them is -1."""
    var strokes = List[Float32]()
    for word in words:
        try:
            strokes.append(-1 if word == "/" else Float32(atof(word)))
        except:
            pass
    return strokes^


@fieldwise_init
struct Spot(Copyable, Movable):
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var says: String


struct Board(Movable):
    var pixels: List[UInt32]
    var width: Int
    var height: Int

    def __init__(out self, width: Int, height: Int, ground: UInt32):
        self.width = max(width, 1)
        self.height = max(height, 1)
        self.pixels = List[UInt32](length=self.width * self.height, fill=ground)

    def fill(mut self, x: Int, y: Int, width: Int, height: Int, ink: UInt32):
        for row in range(max(y, 0), min(y + height, self.height)):
            for column in range(max(x, 0), min(x + width, self.width)):
                self.pixels[row * self.width + column] = ink

    def frame(mut self, x: Int, y: Int, width: Int, height: Int, ink: UInt32, line: Int):
        self.fill(x, y, width, line, ink)
        self.fill(x, y + height - line, width, line, ink)
        self.fill(x, y, line, height, ink)
        self.fill(x + width - line, y, line, height, ink)

    def text(mut self, x: Int, y: Int, size: Float32, text: String, ink: UInt32) -> Int:
        """The text with its upper left corner there; how wide it is."""
        var wide = text_width(size, text)
        var w = wide + 2
        var h = Int(size * 1.35) + 1
        var part = List[UInt32](length=w * h, fill=0)
        for row in range(h):
            for column in range(w):
                if 0 <= x + column < self.width and 0 <= y + row < self.height:
                    part[row * w + column] = self.pixels[(y + row) * self.width + x + column]
        write_text(part, w, h, 0, 0, size, text, ink)
        for row in range(h):
            for column in range(w):
                if 0 <= x + column < self.width and 0 <= y + row < self.height:
                    self.pixels[(y + row) * self.width + x + column] = part[row * w + column]
        return wide

    def icon(mut self, strokes: List[Float32], left: Int, top: Int, side: Int, ink: UInt32):
        var unit = Float32(side) / 24
        for y in range(side):
            for x in range(side):
                if not (0 <= left + x < self.width and 0 <= top + y < self.height):
                    continue
                var near: Float32 = 1e9
                var n = 0
                while n + 3 < len(strokes):
                    if strokes[n] < 0:
                        n += 1
                        continue
                    if strokes[n + 2] < 0:
                        n += 3
                        continue
                    var ax = (Float32(x) + 0.5) / unit - strokes[n]
                    var ay = (Float32(y) + 0.5) / unit - strokes[n + 1]
                    var bx = strokes[n + 2] - strokes[n]
                    var by = strokes[n + 3] - strokes[n + 1]
                    var part = ((ax * bx + ay * by) / max(bx * bx + by * by, Float32(0.001))).clamp(0, 1)
                    near = min(near, (ax - bx * part) * (ax - bx * part) + (ay - by * part) * (ay - by * part))
                    n += 2
                var cover = ((Float32(1.1) - sqrt(near)) * unit + 0.5).clamp(0, 1)
                if cover > 0:
                    var at = (top + y) * self.width + left + x
                    var mixed = UInt32(0xFF000000)
                    for shift in range(0, 24, 8):
                        var under = Float32((self.pixels[at] >> UInt32(shift)) & 0xFF)
                        mixed |= UInt32(under + (Float32((ink >> UInt32(shift)) & 0xFF) - under) * cover) << UInt32(shift)
                    self.pixels[at] = mixed
