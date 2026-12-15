"""The compositor's GPU path: its images, masks and screen resident on the device, and a frame one
dispatch over the damaged tiles of 16 by 16 pixels. A thread composes its pixel from the topmost
opaque draw over it up, with the CPU's pixel functions at width 1.

Images are words of one buffer and masks bytes of another, four a word (WGSL stores no bytes), each
at an offset: a dispatch binds a few buffers, not one an image. A frame's draws go up as `WORDS`
words each, its tiles as a word each (column << 16 | row, counted in tiles).
"""

from layout import ImmTileTensor, MutTileTensor, TensorLayout, TileTensor, row_major
from max.gpu import block_idx, thread_idx
from max.gpu.host import DeviceBuffer, DeviceContext

from .draws import FILL, IMAGE, MASK
from .pixels import Pixels, mask as mask_pixels, over as over_pixels

comptime TILE = 16
# A draw's words: kind, x, y, width, height, its pixels' offset, colour, and its source's width << 16
# | height (an image's or a mask's).
comptime WORDS = 8


@always_inline
def _word[DL: TensorLayout](draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin], draw: Int, index: Int) -> Int:
    comptime assert draws.flat_rank == 2
    return Int(rebind[UInt32](draws[draw, index]))


@always_inline
def _signed[DL: TensorLayout](draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin], draw: Int, index: Int) -> Int:
    comptime assert draws.flat_rank == 2
    return Int(rebind[UInt32](draws[draw, index]).cast[DType.int32]())


@always_inline
def _covers[DL: TensorLayout](draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin], draw: Int, column: Int, row: Int) -> Bool:
    var x = column - _signed(draws, draw, 1)
    var y = row - _signed(draws, draw, 2)
    return x >= 0 and y >= 0 and x < _word(draws, draw, 3) and y < _word(draws, draw, 4)


@always_inline
def _opaque[DL: TensorLayout](draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin], draw: Int) -> Bool:
    var kind = _word(draws, draw, 0)
    return kind == Int(IMAGE) or (kind == Int(FILL) and _word(draws, draw, 6) >> 24 == 0xFF)


def _compose_kernel[
    SL: TensorLayout, PL: TensorLayout, CL: TensorLayout, DL: TensorLayout, TL: TensorLayout
](
    screen: MutTileTensor[DType.uint32, SL, MutUntrackedOrigin],
    pixels: ImmTileTensor[DType.uint32, PL, ImmUntrackedOrigin],
    coverage: ImmTileTensor[DType.uint32, CL, ImmUntrackedOrigin],
    draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin],
    tiles: ImmTileTensor[DType.uint32, TL, ImmUntrackedOrigin],
    count: Int32,
):
    comptime assert screen.flat_rank == 2 and pixels.flat_rank == 2 and coverage.flat_rank == 2 and tiles.flat_rank == 2
    var tile = Int(rebind[UInt32](tiles[0, Int(block_idx.x)]))
    var column = (tile >> 16) * TILE + Int(thread_idx.x)
    var row = (tile & 0xFFFF) * TILE + Int(thread_idx.y)
    if row >= Int(screen.dim[0]()) or column >= Int(screen.dim[1]()):
        return
    # Nothing under the topmost opaque draw over the pixel shows.
    var start = 0
    var below = Int(count) - 1
    while below >= 0:
        if _covers(draws, below, column, row) and _opaque(draws, below):
            start = below
            break
        below -= 1
    var pixel = rebind[Pixels[1]](screen[row, column])
    for draw in range(start, Int(count)):
        if not _covers(draws, draw, column, row):
            continue
        var kind = _word(draws, draw, 0)
        var x = column - _signed(draws, draw, 1)
        var y = row - _signed(draws, draw, 2)
        var colour = UInt32(_word(draws, draw, 6))
        var source_width = _word(draws, draw, 7) >> 16
        if kind == Int(FILL):
            pixel = colour
        elif kind == Int(MASK):
            var byte = _word(draws, draw, 5) * 4 + y * source_width + x
            var covered = (rebind[UInt32](coverage[0, byte >> 2]) >> UInt32((byte & 3) * 8)) & 0xFF
            pixel = mask_pixels[1](covered.cast[DType.uint8](), colour, pixel)
        else:
            # The nearest source pixel, as the CPU's blit takes it; over is of the rectangle's size.
            var source_height = _word(draws, draw, 7) & 0xFFFF
            var from_y = y * source_height // _word(draws, draw, 4)
            var from_x = x * source_width // _word(draws, draw, 3)
            var source = rebind[Pixels[1]](pixels[0, _word(draws, draw, 5) + from_y * source_width + from_x])
            pixel = source if kind == Int(IMAGE) else over_pixels[1](source, pixel)
    screen[row, column] = rebind[screen.ElementType](pixel)


def _launch[
    SL: TensorLayout, PL: TensorLayout, CL: TensorLayout, DL: TensorLayout, TL: TensorLayout
](
    ctx: DeviceContext,
    screen: MutTileTensor[DType.uint32, SL, _],
    pixels: ImmTileTensor[DType.uint32, PL, _],
    coverage: ImmTileTensor[DType.uint32, CL, _],
    draws: ImmTileTensor[DType.uint32, DL, _],
    tiles: ImmTileTensor[DType.uint32, TL, _],
    count: Int,
    blocks: Int,
) raises:
    comptime kernel = _compose_kernel[SL, PL, CL, DL, TL]
    ctx.enqueue_function[kernel](
        screen, pixels, coverage, draws, tiles, Int32(count), grid_dim=(blocks, 1), block_dim=(TILE, TILE)
    )


def _fit(at: List[Int], words: List[Int], need: Int, capacity: Int) -> Int:
    """The lowest offset with `need` words that no placed range overlaps, or -1."""
    var start = 0
    var moved = True
    while moved:
        moved = False
        for i in range(len(at)):
            if at[i] >= 0 and at[i] < start + need and start < at[i] + words[i]:
                start = at[i] + words[i]
                moved = True
    return start if start + need <= capacity else -1


struct Resident(Copyable, Movable):
    """What the GPU keeps: the screen, the images' and the masks' buffers with where each is, and a
    frame's draws and tiles. A copy up from the host returns once it has read the host's memory."""

    var ctx: DeviceContext
    var width: Int
    var height: Int
    var screen: DeviceBuffer[DType.uint32]
    var pixels: DeviceBuffer[DType.uint32]
    var coverage: DeviceBuffer[DType.uint32]
    var draws: DeviceBuffer[DType.uint32]
    var tiles: DeviceBuffer[DType.uint32]
    var capacity: List[Int]  # Of pixels, coverage, draws and tiles, in words.
    var image_at: List[Int]  # Each image's offset in pixels, or -1.
    var image_words: List[Int]
    var mask_at: List[Int]  # Each mask's offset in coverage, in words, or -1.
    var mask_words: List[Int]

    def __init__(out self, var ctx: DeviceContext, width: Int, height: Int) raises:
        self.capacity = [1 << 20, 1 << 14, WORDS * 64, 1024]
        self.screen = ctx.enqueue_create_buffer[DType.uint32](width * height)
        self.screen.enqueue_fill(0)
        self.pixels = ctx.enqueue_create_buffer[DType.uint32](self.capacity[0])
        self.coverage = ctx.enqueue_create_buffer[DType.uint32](self.capacity[1])
        self.draws = ctx.enqueue_create_buffer[DType.uint32](self.capacity[2])
        self.tiles = ctx.enqueue_create_buffer[DType.uint32](self.capacity[3])
        self.ctx = ctx^
        self.width = width
        self.height = height
        self.image_at = List[Int]()
        self.image_words = List[Int]()
        self.mask_at = List[Int]()
        self.mask_words = List[Int]()

    def resize_screen(mut self, width: Int, height: Int) raises:
        self.width = width
        self.height = height
        self.screen = self.ctx.enqueue_create_buffer[DType.uint32](width * height)
        self.screen.enqueue_fill(0)

    def read(self, top: Int, rows: Int, pixels: MutPointer[UInt32, _]) raises:
        """The screen's rows from top, down to the host."""
        self.ctx.enqueue_copy(pixels, self.screen.create_sub_buffer[DType.uint32](top * self.width, rows * self.width))
        self.ctx.synchronize()

    def place_image(mut self, image: Int, words: Int) -> Bool:
        """Room for the image's words in pixels; False when there is none: grow, then place all."""
        return _place(self.image_at, self.image_words, image, words, self.capacity[0])

    def place_mask(mut self, mask: Int, words: Int) -> Bool:
        return _place(self.mask_at, self.mask_words, mask, words, self.capacity[1])

    def release_image(mut self, image: Int):
        self.image_at[image] = -1

    def release_mask(mut self, mask: Int):
        self.mask_at[mask] = -1

    def grow_pixels(mut self, need: Int) raises:
        """A larger pixels buffer, every image unplaced: its owner places and writes them again."""
        self.capacity[0] = max(self.capacity[0] * 2, self.capacity[0] + need)
        self.pixels = self.ctx.enqueue_create_buffer[DType.uint32](self.capacity[0])
        for i in range(len(self.image_at)):
            self.image_at[i] = -1

    def grow_coverage(mut self, need: Int) raises:
        self.capacity[1] = max(self.capacity[1] * 2, self.capacity[1] + need)
        self.coverage = self.ctx.enqueue_create_buffer[DType.uint32](self.capacity[1])
        for i in range(len(self.mask_at)):
            self.mask_at[i] = -1

    def write_image(self, image: Int, word: Int, source: ImmPointer[UInt32, _], words: Int) raises:
        """Words of the image from `word` on, from the host."""
        if words > 0:
            self.ctx.enqueue_copy(self.pixels.create_sub_buffer[DType.uint32](self.image_at[image] + word, words), source)

    def clear_image(self, image: Int) raises:
        self.pixels.create_sub_buffer[DType.uint32](self.image_at[image], self.image_words[image]).enqueue_fill(0)

    def write_mask(self, mask: Int, source: ImmPointer[UInt32, _]) raises:
        self.ctx.enqueue_copy(self.coverage.create_sub_buffer[DType.uint32](self.mask_at[mask], self.mask_words[mask]), source)

    def compose(mut self, draws: List[UInt32], tiles: List[UInt32]) raises:
        """The draws (`WORDS` words each) over the tiles, into the screen: one dispatch."""
        var count = len(draws) // WORDS
        if count == 0 or len(tiles) == 0:
            return
        if len(draws) > self.capacity[2]:
            self.capacity[2] = len(draws) * 2
            self.draws = self.ctx.enqueue_create_buffer[DType.uint32](self.capacity[2])
        if len(tiles) > self.capacity[3]:
            self.capacity[3] = len(tiles) * 2
            self.tiles = self.ctx.enqueue_create_buffer[DType.uint32](self.capacity[3])
        self.ctx.enqueue_copy(self.draws.create_sub_buffer[DType.uint32](0, len(draws)), draws.unsafe_ptr().as_imm())
        self.ctx.enqueue_copy(self.tiles.create_sub_buffer[DType.uint32](0, len(tiles)), tiles.unsafe_ptr().as_imm())
        _launch(
            self.ctx,
            TileTensor(self.screen, row_major(self.height, self.width)),
            TileTensor(self.pixels, row_major(1, self.capacity[0])).as_imm(),
            TileTensor(self.coverage, row_major(1, self.capacity[1])).as_imm(),
            TileTensor(self.draws, row_major(self.capacity[2] // WORDS, WORDS)).as_imm(),
            TileTensor(self.tiles, row_major(1, self.capacity[3])).as_imm(),
            count,
            len(tiles),
        )


def _place(mut at: List[Int], mut words: List[Int], index: Int, need: Int, capacity: Int) -> Bool:
    while len(at) <= index:
        at.append(-1)
        words.append(0)
    at[index] = -1
    var offset = _fit(at, words, need, capacity)
    if offset < 0:
        return False
    at[index] = offset
    words[index] = need
    return True
