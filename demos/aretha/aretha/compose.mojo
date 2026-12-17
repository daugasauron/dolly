"""A frame's kernel: the screen's pixels in the damage's pieces composed from their bins of draws, one
submit on the compositor's device (`tina.device`), whichever it is.

A frame's damage is cut by tiles of `draws.TILE` pixels into pieces, and the kernel runs over them
side by side, one grid row: the piece of a point is its column // TILE, and a call draws its columns
of the piece in each of the piece's rows. Each pixel is composed from its piece's bin, from its
tile's floor up (`draws.Bins`), a draw after another over the rows it reaches, with tina's pixel
functions: a call's lanes (a tile's columns, or some of them) together, a lane outside the piece or
a draw left as it is. A draw's words are read once a call, not once a row.

Its buffers: images, words of one (`pixels`), and masks, bytes of another, four a word (`coverage`),
each at an offset, with `MARGIN` words readable either side of each (`tina.pixels.load_bytes`); a
frame's draws, `WORDS` words each; its pieces, three each (its tile's column <<
16 | row; its rectangle in the tile, left | top << 8 | right << 16 | bottom << 24; where its bin
ends); its bins, the draws' places, a piece's after another's; and its triangles (`tina.triangles`).
"""

from std.memory import bitcast

from tina.device import ReadWords, Words
from tina.pixels import (
    Columns, Lanes, Pixels, columns, gather, load, load_bytes, mask, over, over_premultiplied, store, swap_red_blue,
)
from tina.triangles import WORDS as TRIANGLE_WORDS, Triangle, covered, shade

from .draws import BGRA_PREMULTIPLIED, FILL, IMAGE, MASK, TILE, TRIANGLE

# A draw's words: kind (its image's format << 8 beside it), x, y, width, height, its pixels' offset
# (an image's in words; a mask's, from its point, in bytes), colour, its source's width << 16 |
# height (an image's or a mask's), and where it shows (its rectangle inside its clip): x, y, width,
# height.
comptime WORDS = 12
comptime MARGIN = 4  # Words of the coverage buffer kept readable before and after its masks.


@always_inline
def _word(words: ReadWords, at: Int) -> Int:
    return Int(words.unsafe_offset(at)[])


@always_inline
def _signed(words: ReadWords, at: Int) -> Int:
    return Int(words.unsafe_offset(at)[].cast[DType.int32]())


@always_inline
def _span(draws: ReadWords, draw: Int, first: Int, width: Int) -> Int:
    """How much of a call's lanes (`width` from column `first`) the draw's columns reach, inside its
    rectangle and its clip: 0 none, 1 some, 2 all."""
    var base = draw * WORDS
    var at = first - _signed(draws, base + 8)
    var shown = _word(draws, base + 10)
    if at + width <= 0 or at >= shown:
        return 0
    return 2 if at >= 0 and at + width <= shown else 1


@always_inline
def _lanes[width: Int](draws: ReadWords, draw: Int, first: Int) -> Lanes[width]:
    """The lanes the draw shows at, of a call it shows at some of (`_span` 1)."""
    var at = columns[width](first - _signed(draws, draw * WORDS + 8))
    return at.ge(0) & at.lt(Int32(_word(draws, draw * WORDS + 10)))


@always_inline
def _i32(words: ReadWords, at: Int) -> Int32:
    return bitcast[DType.int32](words.unsafe_offset(at)[])


@always_inline
def _f32(words: ReadWords, at: Int) -> Float32:
    return bitcast[DType.float32](words.unsafe_offset(at)[])


@always_inline
def _triangle(t: ReadWords, number: Int) -> Triangle:
    """The frame's triangle from its words (`Triangle.words`)."""
    var at = number * TRIANGLE_WORDS
    return Triangle(
        _i32(t, at), _i32(t, at + 1), _i32(t, at + 2), _i32(t, at + 3), _i32(t, at + 4), _i32(t, at + 5),
        _i32(t, at + 6), _i32(t, at + 7), _i32(t, at + 8), _f32(t, at + 9), _f32(t, at + 10), _f32(t, at + 11),
        _f32(t, at + 12), _f32(t, at + 13), _f32(t, at + 14), t.unsafe_offset(at + 15)[], t.unsafe_offset(at + 16)[],
        t.unsafe_offset(at + 17)[],
    )


def compose[width: Int](
    x: Int, y: Int, screen: Words, pixels: ReadWords, coverage: ReadWords, draws: ReadWords, pieces: ReadWords,
    bins: ReadWords, triangles: ReadWords, stride: Int32,
):
    """The pixels of piece `x // TILE` from its column `x % TILE` on, `width` of them, in each of its
    rows (the grid has one row): each draw of its bin over the rows it reaches, bottom to top."""
    var piece = x // TILE
    var tile = _word(pieces, piece * 3)
    var inside = _word(pieces, piece * 3 + 1)
    var end = _word(pieces, piece * 3 + 2)
    var begin = _word(pieces, piece * 3 - 1) if piece > 0 else 0
    var local = x - piece * TILE
    var left = inside & 0xFF
    var right = (inside >> 16) & 0xFF
    if local + width <= left or local >= right:
        return  # Outside the damage: left as it is.
    var top = (inside >> 8) & 0xFF
    var bottom = inside >> 24
    # The lanes inside the damage: all of them but at a piece's edge, where a mask says which.
    var whole = left <= local and local + width <= right
    var lanes = Lanes[width](fill=True)
    if not whole:
        var at = columns[width](local)
        lanes = at.ge(Int32(left)) & at.lt(Int32(right))
    var first = (tile >> 16) * TILE + local
    var column = columns[width](first)
    var origin = (tile & 0xFFFF) * TILE  # The piece's first row on the screen.
    for listed in range(begin, end):
        var draw = _word(bins, listed)
        var base = draw * WORDS
        var span = _span(draws, draw, first, width)
        var from_row = max(top, _signed(draws, base + 9) - origin)
        var to_row = min(bottom, _signed(draws, base + 9) + _word(draws, base + 11) - origin)
        if span == 0 or from_row >= to_row:
            continue
        var all = span == 2 and whole
        var shows = lanes if span == 2 else lanes & _lanes[width](draws, draw, first)
        if not all and not shows.reduce_or():
            continue
        var kind = _word(draws, base) & 0xFF
        var premultiplied = _word(draws, base) >> 8 == Int(BGRA_PREMULTIPLIED)
        var dx = _signed(draws, base + 1)
        var dy = _signed(draws, base + 2)
        var offset = _word(draws, base + 5)
        var colour = UInt32(_word(draws, base + 6))
        var source_width = _word(draws, base + 7) >> 16
        var source_height = _word(draws, base + 7) & 0xFFFF
        var draw_width = _word(draws, base + 3)
        var draw_height = _word(draws, base + 4)
        # Each kind its own loop over the rows, what it needs read once. An opaque draw over all
        # the lanes replaces them: the screen under it is not read.
        if kind == Int(FILL):
            var replaces = all and colour >> 24 == 0xFF
            for r in range(from_row, to_row):
                var at = (origin + r) * Int(stride) + first
                if replaces:
                    store(screen, at, Pixels[width](colour), lanes)
                else:
                    store(screen, at, shows.select(Pixels[width](colour), load(screen, at, lanes)), lanes)
        elif kind == Int(MASK):
            for r in range(from_row, to_row):
                var row = origin + r
                var at = row * Int(stride) + first
                var pixel = load(screen, at, lanes)
                var byte = offset + (row - dy) * source_width + first - dx
                var drawn = mask[width](load_bytes(coverage, byte, shows), colour, pixel)
                store(screen, at, drawn if all else shows.select(drawn, pixel), lanes)
        elif kind == Int(TRIANGLE):
            var t = _triangle(triangles, Int(colour))
            for r in range(from_row, to_row):
                var row = origin + r
                var c = covered[width](t, column, Int32(row))
                var touched = shows & c.inside
                if not touched.reduce_or():
                    continue
                var at = row * Int(stride) + first
                var pixel = load(screen, at, lanes)
                var texel = Pixels[width](0xFFFFFFFF)
                if source_width > 0:
                    var tx = c.u(t).cast[DType.int32]().clamp(0, Int32(source_width - 1))
                    var ty = c.v(t).cast[DType.int32]().clamp(0, Int32(source_height - 1))
                    texel = gather(pixels, Int32(offset) + ty * Int32(source_width) + tx, touched)
                    if premultiplied:
                        texel = swap_red_blue(texel)
                store(screen, at, shows.select(shade[width](t, c, texel, pixel), pixel), lanes)
        else:
            # The nearest source pixel: a row of the source along the lanes where of the draw's size.
            var copied = draw_width == source_width and all
            var from_x = (column - Int32(dx)) * Int32(source_width) // Int32(draw_width)
            for r in range(from_row, to_row):
                var row = origin + r
                var at = row * Int(stride) + first
                var source_row = offset + (row - dy) * source_height // draw_height * source_width
                var source: Pixels[width]
                if copied:
                    source = pixels.unsafe_offset(source_row + first - dx).unsafe_load[width=width]()
                else:
                    source = gather(pixels, Int32(source_row) + from_x, shows)
                if premultiplied:
                    source = swap_red_blue(source)
                if kind == Int(IMAGE) and all:
                    store(screen, at, source, lanes)
                    continue
                var pixel = load(screen, at, lanes)
                var drawn = source if kind == Int(IMAGE) else (
                    over_premultiplied[width](source, pixel) if premultiplied else over[width](source, pixel)
                )
                store(screen, at, drawn if all else shows.select(drawn, pixel), lanes)
