"""The compositor's GPU path: its images, masks and screen resident on the device, and a frame one
dispatch over the damage's pieces (its parts in tiles of `draws.TILE` pixels), a block a piece. A
thread inside the piece composes its pixel from the piece's bin of draws, from the topmost opaque one
over the pixel up, with the CPU's pixel functions at width 1.

Images are words of one buffer and masks bytes of another, four a word (WGSL stores no bytes), each
at an offset: a dispatch binds a few buffers, not one an image. A frame's draws go up as `WORDS`
words each, its pieces as three each (its tile's column << 16 | row; its rectangle in the tile, left
| top << 8 | right << 16 | bottom << 24; where its bin ends), and its bins as the draws' places, a
piece's after another's.
"""

from std.collections import Dict

from layout import ImmTileTensor, MutTileTensor, TensorLayout, TileTensor, row_major
from max.gpu import block_idx, thread_idx
from max.gpu.host import DeviceBuffer, DeviceContext

from .draws import FILL, IMAGE, MASK, TILE
from .pixels import Pixels, mask as mask_pixels, over as over_pixels

# A draw's words: kind, x, y, width, height, its pixels' offset (an image's in words; a mask's, from
# its point, in bytes), colour, its source's width << 16 | height (an image's or a mask's), and where
# it shows (its rectangle inside its clip): x, y, width, height.
comptime WORDS = 12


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
    """Whether the draw shows at the pixel: inside its rectangle and its clip."""
    var x = column - _signed(draws, draw, 8)
    var y = row - _signed(draws, draw, 9)
    return x >= 0 and y >= 0 and x < _word(draws, draw, 10) and y < _word(draws, draw, 11)


@always_inline
def _opaque[DL: TensorLayout](draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin], draw: Int) -> Bool:
    var kind = _word(draws, draw, 0)
    return kind == Int(IMAGE) or (kind == Int(FILL) and _word(draws, draw, 6) >> 24 == 0xFF)


@always_inline
def _listed[BL: TensorLayout](bins: ImmTileTensor[DType.uint32, BL, ImmUntrackedOrigin], at: Int) -> Int:
    comptime assert bins.flat_rank == 2
    return Int(rebind[UInt32](bins[0, at]))


def _compose_kernel[
    SL: TensorLayout, PL: TensorLayout, CL: TensorLayout, DL: TensorLayout, TL: TensorLayout, BL: TensorLayout
](
    screen: MutTileTensor[DType.uint32, SL, MutUntrackedOrigin],
    pixels: ImmTileTensor[DType.uint32, PL, ImmUntrackedOrigin],
    coverage: ImmTileTensor[DType.uint32, CL, ImmUntrackedOrigin],
    draws: ImmTileTensor[DType.uint32, DL, ImmUntrackedOrigin],
    tiles: ImmTileTensor[DType.uint32, TL, ImmUntrackedOrigin],
    bins: ImmTileTensor[DType.uint32, BL, ImmUntrackedOrigin],
):
    comptime assert screen.flat_rank == 2 and pixels.flat_rank == 2 and coverage.flat_rank == 2 and tiles.flat_rank == 2
    var block = Int(block_idx.x)
    var tile = Int(rebind[UInt32](tiles[block, 0]))
    var inside = Int(rebind[UInt32](tiles[block, 1]))
    var end = Int(rebind[UInt32](tiles[block, 2]))
    var begin = Int(rebind[UInt32](tiles[block - 1, 2])) if block > 0 else 0
    var x = Int(thread_idx.x)
    var y = Int(thread_idx.y)
    if x < inside & 0xFF or y < (inside >> 8) & 0xFF or x >= (inside >> 16) & 0xFF or y >= inside >> 24:
        return  # Outside the damage: left as it is.
    var column = (tile >> 16) * TILE + x
    var row = (tile & 0xFFFF) * TILE + y
    # Nothing under the topmost opaque draw over the pixel shows.
    var start = begin
    var below = end - 1
    while below >= begin:
        var draw = _listed(bins, below)
        if _covers(draws, draw, column, row) and _opaque(draws, draw):
            start = below
            break
        below -= 1
    var pixel = rebind[Pixels[1]](screen[row, column])
    for at in range(start, end):
        var draw = _listed(bins, at)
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
            var byte = _word(draws, draw, 5) + y * source_width + x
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
    SL: TensorLayout, PL: TensorLayout, CL: TensorLayout, DL: TensorLayout, TL: TensorLayout, BL: TensorLayout
](
    ctx: DeviceContext,
    screen: MutTileTensor[DType.uint32, SL, _],
    pixels: ImmTileTensor[DType.uint32, PL, _],
    coverage: ImmTileTensor[DType.uint32, CL, _],
    draws: ImmTileTensor[DType.uint32, DL, _],
    tiles: ImmTileTensor[DType.uint32, TL, _],
    bins: ImmTileTensor[DType.uint32, BL, _],
    blocks: Int,
) raises:
    comptime kernel = _compose_kernel[SL, PL, CL, DL, TL, BL]
    ctx.enqueue_function[kernel](
        screen, pixels, coverage, draws, tiles, bins, grid_dim=(blocks, 1), block_dim=(TILE, TILE)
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
    var bins: DeviceBuffer[DType.uint32]
    var scratch: DeviceBuffer[DType.uint32]  # Rows on their way to another place of the screen.
    var surfaces: Dict[Int, DeviceBuffer[DType.uint32]]  # Another program's buffer, by the image it is.
    var capacity: List[Int]  # Of pixels, coverage, draws, tiles, bins and scratch, in words.
    var image_at: List[Int]  # Each image's offset in pixels, or -1.
    var image_words: List[Int]
    var mask_at: List[Int]  # Each mask's offset in coverage, in words, or -1.
    var mask_words: List[Int]

    def __init__(out self, var ctx: DeviceContext, width: Int, height: Int) raises:
        self.capacity = [1 << 20, 1 << 14, WORDS * 64, 2048, 4096, 1]
        self.screen = ctx.enqueue_create_buffer[DType.uint32](width * height)
        self.screen.enqueue_fill(0)
        self.pixels = ctx.enqueue_create_buffer[DType.uint32](self.capacity[0])
        self.coverage = ctx.enqueue_create_buffer[DType.uint32](self.capacity[1])
        self.draws = ctx.enqueue_create_buffer[DType.uint32](self.capacity[2])
        self.tiles = ctx.enqueue_create_buffer[DType.uint32](self.capacity[3])
        self.bins = ctx.enqueue_create_buffer[DType.uint32](self.capacity[4])
        self.scratch = ctx.enqueue_create_buffer[DType.uint32](self.capacity[5])
        self.surfaces = Dict[Int, DeviceBuffer[DType.uint32]]()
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

    def move(mut self, top: Int, rows: Int, to: Int) raises:
        """The screen's rows from `top` to `to`, through the scratch buffer: a buffer is not copied
        onto itself."""
        var words = rows * self.width
        if words > self.capacity[5]:
            self.capacity[5] = words
            self.scratch = self.ctx.enqueue_create_buffer[DType.uint32](words)
        var through = self.scratch.create_sub_buffer[DType.uint32](0, words)
        self.ctx.enqueue_copy(through, self.screen.create_sub_buffer[DType.uint32](top * self.width, words))
        self.ctx.enqueue_copy(self.screen.create_sub_buffer[DType.uint32](to * self.width, words), through)

    def import_surface(mut self, image: Int, handle: UInt64, words: Int) raises:
        """The image's pixels another program's buffer from now on, held until released: a
        window's surface, by its handle (Dolly's gpu@0 IMPORT, on WebGPU alone)."""
        self.surfaces[image] = self.ctx.import_surface[DType.uint32](handle, words)

    def release_surface(mut self, image: Int):
        try:
            _ = self.surfaces.pop(image)
        except:
            pass  # It had none.

    def has_surface(self, image: Int) -> Bool:
        return image in self.surfaces

    def copy_surface(self, image: Int, word: Int, words: Int) raises:
        """The image's words from `word` on, from its surface into pixels: no copy through the host."""
        self.ctx.enqueue_copy(
            self.pixels.create_sub_buffer[DType.uint32](self.image_at[image] + word, words),
            self.surfaces[image].create_sub_buffer[DType.uint32](word, words),
        )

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

    def write_mask(self, mask: Int, word: Int, source: ImmPointer[UInt32, _], words: Int) raises:
        """Words of the mask from `word` on, from the host."""
        self.ctx.enqueue_copy(self.coverage.create_sub_buffer[DType.uint32](self.mask_at[mask] + word, words), source)

    def compose(mut self, draws: List[UInt32], tiles: List[UInt32], bins: List[UInt32]) raises:
        """The draws (`WORDS` words each) over the damage's pieces (three words each), each piece's
        from its bin, into the screen: one dispatch."""
        if len(bins) == 0:
            return
        self._up(2, draws)
        self._up(3, tiles)
        self._up(4, bins)
        _launch(
            self.ctx,
            TileTensor(self.screen, row_major(self.height, self.width)),
            TileTensor(self.pixels, row_major(1, self.capacity[0])).as_imm(),
            TileTensor(self.coverage, row_major(1, self.capacity[1])).as_imm(),
            TileTensor(self.draws, row_major(self.capacity[2] // WORDS, WORDS)).as_imm(),
            TileTensor(self.tiles, row_major(self.capacity[3] // 3, 3)).as_imm(),
            TileTensor(self.bins, row_major(1, self.capacity[4])).as_imm(),
            len(tiles) // 3,
        )

    def _up(mut self, which: Int, words: List[UInt32]) raises:
        """A frame's list into its buffer (draws, tiles or bins), grown to twice its need if short."""
        if len(words) > self.capacity[which]:
            self.capacity[which] = len(words) * 2
            var grown = self.ctx.enqueue_create_buffer[DType.uint32](self.capacity[which])
            if which == 2:
                self.draws = grown
            elif which == 3:
                self.tiles = grown
            else:
                self.bins = grown
        ref buffer = self.draws if which == 2 else (self.tiles if which == 3 else self.bins)
        self.ctx.enqueue_copy(buffer.create_sub_buffer[DType.uint32](0, len(words)), words.unsafe_ptr().as_imm())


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
