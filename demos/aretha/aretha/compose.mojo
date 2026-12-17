"""A frame's kernel: the screen's pixels in the damage's pieces composed from their bins of draws, one
submit on the compositor's device (`tina.device`), whichever it is.

A frame's damage is cut by tiles of `draws.TILE` pixels into pieces, and the kernel runs over them
side by side: the piece of a point is its column // TILE, and its pixel in the screen the piece's.
Each pixel is composed from its piece's bin, from its tile's floor up (`draws.Bins`), with tina's
pixel functions: a call's lanes (a tile's row, or part of it) together, a lane outside the piece or
a draw left as it is.

Its buffers: images, words of one (`pixels`), and masks, bytes of another, four a word (`coverage`),
each at an offset; a frame's draws, `WORDS` words each; its pieces, three each (its tile's column <<
16 | row; its rectangle in the tile, left | top << 8 | right << 16 | bottom << 24; where its bin
ends); its bins, the draws' places, a piece's after another's; and its triangles (`tina.triangles`).
"""

from std.memory import bitcast

from tina.device import ReadWords, Words
from tina.pixels import Columns, Lanes, Pixels, columns, gather, gather_bytes, load, mask, over, store
from tina.triangles import WORDS as TRIANGLE_WORDS, Triangle, covered, shade

from .draws import FILL, IMAGE, MASK, TILE, TRIANGLE

# A draw's words: kind, x, y, width, height, its pixels' offset (an image's in words; a mask's, from
# its point, in bytes), colour, its source's width << 16 | height (an image's or a mask's), and where
# it shows (its rectangle inside its clip): x, y, width, height.
comptime WORDS = 12


@always_inline
def _word(words: ReadWords, at: Int) -> Int:
    return Int(words.unsafe_offset(at)[])


@always_inline
def _signed(words: ReadWords, at: Int) -> Int:
    return Int(words.unsafe_offset(at)[].cast[DType.int32]())


@always_inline
def _shows[width: Int](draws: ReadWords, draw: Int, column: Columns[width], row: Int) -> Lanes[width]:
    """Which lanes the draw shows at: inside its rectangle and its clip."""
    var base = draw * WORDS
    var x = column - Int32(_signed(draws, base + 8))
    var y = row - _signed(draws, base + 9)
    var in_row = y >= 0 and y < _word(draws, base + 11)
    return x.ge(0) & x.lt(Int32(_word(draws, base + 10))) & Lanes[width](fill=in_row)


@always_inline
def _opaque(draws: ReadWords, draw: Int) -> Bool:
    var kind = _word(draws, draw * WORDS)
    return kind == Int(IMAGE) or (kind == Int(FILL) and _word(draws, draw * WORDS + 6) >> 24 == 0xFF)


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
    """The pixels of row `y` of piece `x // TILE`, from `x % TILE` on: `width` of them."""
    var piece = x // TILE
    var tile = _word(pieces, piece * 3)
    var inside = _word(pieces, piece * 3 + 1)
    var end = _word(pieces, piece * 3 + 2)
    var begin = _word(pieces, piece * 3 - 1) if piece > 0 else 0
    var local = columns[width](x - piece * TILE)
    var lanes = local.ge(Int32(inside & 0xFF)) & local.lt(Int32((inside >> 16) & 0xFF))
    lanes &= Lanes[width](fill=y >= (inside >> 8) & 0xFF and y < inside >> 24)
    if not lanes.reduce_or():
        return  # Outside the damage: left as it is.
    var first = (tile >> 16) * TILE + x - piece * TILE
    var column = columns[width](first)
    var row = (tile & 0xFFFF) * TILE + y
    # The bin starts at its tile's floor: under an opaque first draw over all the lanes, the screen
    # is not read.
    var at = row * Int(stride) + first
    var floor = _word(bins, begin)
    var floored = _opaque(draws, floor) and (_shows(draws, floor, column, row) | ~lanes).reduce_and()
    var pixel = Pixels[width](0) if floored else load(screen, at, lanes)
    for listed in range(begin, end):
        var draw = _word(bins, listed)
        var shows = lanes & _shows(draws, draw, column, row)
        if not shows.reduce_or():
            continue
        var base = draw * WORDS
        var kind = _word(draws, base)
        var dx = _signed(draws, base + 1)
        var dy = _signed(draws, base + 2)
        var offset = _word(draws, base + 5)
        var colour = UInt32(_word(draws, base + 6))
        var source_width = _word(draws, base + 7) >> 16
        var source_height = _word(draws, base + 7) & 0xFFFF
        var drawn: Pixels[width]
        if kind == Int(FILL):
            drawn = Pixels[width](colour)
        elif kind == Int(MASK):
            var byte = Int32(offset + (row - dy) * source_width) + column - Int32(dx)
            drawn = mask[width](gather_bytes(coverage, byte, shows), colour, pixel)
        elif kind == Int(TRIANGLE):
            var t = _triangle(triangles, Int(colour))
            var c = covered[width](t, column, Int32(row))
            if not (shows & c.inside).reduce_or():
                continue
            var texel = Pixels[width](0xFFFFFFFF)
            if source_width > 0:
                var tx = c.u(t).cast[DType.int32]().clamp(0, Int32(source_width - 1))
                var ty = c.v(t).cast[DType.int32]().clamp(0, Int32(source_height - 1))
                texel = gather(pixels, Int32(offset) + ty * Int32(source_width) + tx, shows & c.inside)
            drawn = shade[width](t, c, texel, pixel)
        else:
            # The nearest source pixel: a row of the source along the lanes where of the draw's size.
            var draw_width = _word(draws, base + 3)
            var from_y = (row - dy) * source_height // _word(draws, base + 4)
            var source: Pixels[width]
            if draw_width == source_width and shows.reduce_and():
                source = pixels.unsafe_offset(offset + from_y * source_width + first - dx).unsafe_load[width=width]()
            else:
                var from_x = (column - Int32(dx)) * Int32(source_width) // Int32(draw_width)
                source = gather(pixels, Int32(offset + from_y * source_width) + from_x, shows)
            drawn = source if kind == Int(IMAGE) else over[width](source, pixel)
        pixel = shows.select(drawn, pixel)
    store(screen, at, pixel, lanes)
