"""A screen drawn from a list of draws over its damage, on the GPU when there is one, else on the CPU.

A draw is a fill of one colour, an image (opaque, copied, or with alpha, over) or a mask (a colour
through coverage), each at its rectangle, bottom to top. Images and masks live in the compositor,
written by rows as their owners change them, or an image is a file of rows (a window's frame), whose
changed rows its owner names. The screen keeps what was drawn; a damage covers what changed.

The path is chosen when the compositor is made, and both have one interface:
- the GPU keeps the images, the masks and the screen (`gpu.Resident`), takes up the rows changed,
  and draws a frame in one dispatch;
- the CPU walks the list over each damaged rectangle with SIMD, skipping a draw that an opaque one
  above covers there, and reads an opaque file image's rows straight into the screen.
"""

from std.ffi import external_call
from std.math import ceildiv
from std.memory import unsafe_memcpy

from layout import Coord, ImmTileTensor, MutTileTensor, TensorLayout, TileTensor, row_major
from max.gpu.host import DeviceContext

import aretha.cpu as cpu

from .draws import FILL, IMAGE, MASK, OVER, Draw, contains, intersect, merged
from .gpu import TILE, WORDS, Resident
from .pixels import Rect

comptime _AT_FDCWD: Int32 = -100
comptime _O_RDONLY: Int32 = 0
comptime _O_CLOEXEC: Int32 = 0o2000000

struct Compositor(Movable):
    """A screen, and the images and masks of its draws."""

    var width: Int
    var height: Int
    var screen: List[UInt32]  # The CPU's, a row after another; empty on the GPU's path.
    var images: List[List[UInt32]]
    var image_sizes: List[Tuple[Int, Int]]  # Width, height; (0, 0) a free number.
    var files: List[Int32]  # A file image's descriptor, or -1.
    var masks: List[List[UInt8]]
    var mask_sizes: List[Tuple[Int, Int]]
    var device: Optional[Resident]  # The GPU's, on its path.

    def __init__(out self, width: Int, height: Int, gpu: Bool = True):
        """A black screen of the size, on the GPU if `gpu` and one works, else on the CPU."""
        self.width = width
        self.height = height
        self.images = List[List[UInt32]]()
        self.image_sizes = List[Tuple[Int, Int]]()
        self.files = List[Int32]()
        self.masks = List[List[UInt8]]()
        self.mask_sizes = List[Tuple[Int, Int]]()
        self.device = None
        # Asked first: a context made where there is no device may crash rather than raise.
        if gpu and DeviceContext.number_of_devices() > 0:
            try:
                self.device = Resident(DeviceContext(), width, height)
            except:
                pass  # Its context or a buffer failed: the CPU's path.
        self.screen = List[UInt32]() if self.device else List[UInt32](length=width * height, fill=0)

    def on_gpu(self) -> Bool:
        return Bool(self.device)

    def resize(mut self, width: Int, height: Int) raises:
        """The screen at another size, black: the next frame's damage is all of it."""
        self.width = width
        self.height = height
        if self.device:
            self.device.value().resize_screen(width, height)
        else:
            self.screen = List[UInt32](length=width * height, fill=0)

    def draw(mut self, draws: List[Draw], damage: List[Rect]) raises:
        """The draws, bottom to top, over the damage."""
        if self.device:
            self._draw_gpu(draws, damage)
        else:
            self._draw_cpu(draws, damage)

    def read(self, rect: Rect, pixels: MutPointer[UInt32, _], stride: Int) raises:
        """The screen's pixels inside the rectangle, into the same place of an image of rows of
        `stride` pixels (a display's frame)."""
        var area = intersect(rect, Rect(0, 0, self.width, self.height))
        if area.width == 0 or area.height == 0:
            return
        if self.device:
            var rows = List[UInt32](length=area.height * self.width, fill=0)
            self.device.value().read(area.y, area.height, rows.unsafe_ptr())
            for y in range(area.height):
                unsafe_memcpy(
                    dest=pixels.unsafe_offset((area.y + y) * stride + area.x),
                    src=rows.unsafe_ptr().unsafe_offset(y * self.width + area.x),
                    count=area.width,
                )
            return
        for y in range(area.y, area.y + area.height):
            unsafe_memcpy(
                dest=pixels.unsafe_offset(y * stride + area.x),
                src=self.screen.unsafe_ptr().unsafe_offset(y * self.width + area.x),
                count=area.width,
            )

    def _number(mut self) -> Int:
        for i in range(len(self.image_sizes)):
            if self.image_sizes[i][0] == 0:
                return i
        self.images.append(List[UInt32]())
        self.image_sizes.append((0, 0))
        self.files.append(-1)
        return len(self.images) - 1

    def image(mut self, width: Int, height: Int) raises -> Int:
        """A new image of the size, black; its number."""
        var image = self._number()
        self.files[image] = -1
        self.resize_image(image, width, height)
        return image

    def file_image(mut self, path: String, width: Int, height: Int) raises -> Int:
        """An image that is a file of rows, width by height 32-bit pixels; its number, or -1."""
        # openat, not open, which Mojo's own open declares otherwise; variadic, its further
        # arguments by a pointer (none). A C string, from the working directory.
        var c = path + "\0"
        var fd = external_call["openat", Int32](_AT_FDCWD, c.unsafe_ptr(), _O_RDONLY | _O_CLOEXEC, Int(0))
        if fd < 0:
            return -1
        var image = self._number()
        self.files[image] = fd
        self.resize_image(image, width, height)
        return image

    def resize_image(mut self, image: Int, width: Int, height: Int) raises:
        if self.files[image] < 0:
            self.images[image] = List[UInt32](length=max(width * height, 1), fill=0)
        self.image_sizes[image] = (max(width, 1), max(height, 1))
        if self.device:
            self._place_image(image)

    def release_image(mut self, image: Int):
        if self.device:
            self.device.value().release_image(image)
        if self.files[image] >= 0:
            _ = external_call["close", Int32](self.files[image])
            self.files[image] = -1
        self.images[image] = List[UInt32]()
        self.image_sizes[image] = (0, 0)

    def rows_changed(mut self, image: Int, top: Int, rows: Int) raises:
        """A file image's rows changed in the file. The CPU reads them when it draws them; the GPU
        takes them up here."""
        if self.device:
            self._write_image(image, top, rows)

    def write_rows(mut self, image: Int, top: Int, rows: Int, pixels: ImmPointer[UInt32, _]) raises:
        """The image's rows from top, each its width of pixels."""
        var width = self.image_sizes[image][0]
        var count = min(rows, self.image_sizes[image][1] - top) * width
        if top < 0 or count <= 0:
            return
        unsafe_memcpy(dest=self.images[image].unsafe_ptr().unsafe_offset(top * width), src=pixels, count=count)
        if self.device:
            self._write_image(image, top, count // width)

    def mask(mut self, width: Int, height: Int) raises -> Int:
        """A new mask of the size, uncovered; its number."""
        var mask = len(self.masks)
        for i in range(len(self.masks)):
            if len(self.masks[i]) == 0:
                mask = i
                break
        if mask == len(self.masks):
            self.masks.append(List[UInt8]())
            self.mask_sizes.append((0, 0))
        self.masks[mask] = List[UInt8](length=max(width * height, 1), fill=0)
        self.mask_sizes[mask] = (width, height)
        if self.device:
            self._place_mask(mask)
        return mask

    def release_mask(mut self, mask: Int):
        self.masks[mask] = List[UInt8]()
        self.mask_sizes[mask] = (0, 0)
        if self.device:
            self.device.value().release_mask(mask)

    def write_mask(mut self, mask: Int, coverage: ImmPointer[UInt8, _]) raises:
        """The mask's coverage, a byte a pixel, its width by its height."""
        ref size = self.mask_sizes[mask]
        unsafe_memcpy(dest=self.masks[mask].unsafe_ptr(), src=coverage, count=size[0] * size[1])
        if self.device:
            self._write_mask(mask)

    def _place_image(mut self, image: Int) raises:
        """The GPU's room for the image, and its pixels; every image's again when the room grew."""
        ref size = self.image_sizes[image]
        var words = size[0] * size[1]
        if self.device.value().place_image(image, words):
            self._write_image(image, 0, size[1])
            return
        self.device.value().grow_pixels(words)
        for i in range(len(self.image_sizes)):
            if self.image_sizes[i][0] != 0:
                _ = self.device.value().place_image(i, self.image_sizes[i][0] * self.image_sizes[i][1])
                self._write_image(i, 0, self.image_sizes[i][1])

    def _write_image(self, image: Int, top: Int, rows: Int) raises:
        """The image's rows up to the GPU: a file's read from it, else from memory."""
        var width = self.image_sizes[image][0]
        var count = min(rows, self.image_sizes[image][1] - top) * width
        if top < 0 or count <= 0:
            return
        if self.files[image] < 0:
            self.device.value().write_image(image, top * width, self.images[image].unsafe_ptr().unsafe_offset(top * width).as_imm(), count)
            return
        var read = List[UInt32](length=count, fill=0)
        _ = external_call["pread", Int](self.files[image], read.unsafe_ptr(), count * 4, top * width * 4)
        self.device.value().write_image(image, top * width, read.unsafe_ptr().as_imm(), count)

    def _place_mask(mut self, mask: Int) raises:
        var words = ceildiv(max(self.mask_sizes[mask][0] * self.mask_sizes[mask][1], 1), 4)
        if self.device.value().place_mask(mask, words):
            self._write_mask(mask)
            return
        self.device.value().grow_coverage(words)
        for i in range(len(self.mask_sizes)):
            if self.mask_sizes[i][0] != 0:
                _ = self.device.value().place_mask(i, ceildiv(max(self.mask_sizes[i][0] * self.mask_sizes[i][1], 1), 4))
                self._write_mask(i)

    def _write_mask(self, mask: Int) raises:
        """The mask's bytes up to the GPU, four a word."""
        var bytes = self.mask_sizes[mask][0] * self.mask_sizes[mask][1]
        var packed = List[UInt32](length=ceildiv(max(bytes, 1), 4), fill=0)
        unsafe_memcpy(dest=packed.unsafe_ptr().unsafe_bitcast[UInt8](), src=self.masks[mask].unsafe_ptr(), count=bytes)
        self.device.value().write_mask(mask, packed.unsafe_ptr().as_imm())

    def _draw_gpu(mut self, draws: List[Draw], damage: List[Rect]) raises:
        """One dispatch over the damaged tiles, with the draws that reach them."""
        var width = self.width
        var height = self.height
        var columns = ceildiv(width, TILE)
        var marked = List[Bool](length=columns * ceildiv(height, TILE), fill=False)
        var tiles = List[UInt32]()
        var reached = List[Rect]()  # The damage in whole tiles: what the dispatch draws.
        for rect in merged(damage):
            var area = intersect(rect, Rect(0, 0, width, height))
            if area.width == 0 or area.height == 0:
                continue
            var left = area.x // TILE
            var top = area.y // TILE
            var right = ceildiv(area.x + area.width, TILE)
            var bottom = ceildiv(area.y + area.height, TILE)
            reached.append(Rect(left * TILE, top * TILE, (right - left) * TILE, (bottom - top) * TILE))
            for row in range(top, bottom):
                for column in range(left, right):
                    if not marked[row * columns + column]:
                        marked[row * columns + column] = True
                        tiles.append(UInt32(column << 16 | row))
        var words = List[UInt32](capacity=len(draws) * WORDS)
        for d in draws:
            var reaches = False
            for area in reached:
                var met = intersect(d.rect(), area)
                reaches = reaches or (met.width > 0 and met.height > 0)
            if not reaches:
                continue
            var offset = 0
            var size = (0, 0)
            if d.kind == MASK:
                offset = self.device.value().mask_at[Int(d.source)]
                size = self.mask_sizes[Int(d.source)]
            elif d.kind != FILL:
                offset = self.device.value().image_at[Int(d.source)]
                size = self.image_sizes[Int(d.source)]
            words.append(UInt32(d.kind))
            words.append(d.x.cast[DType.uint32]())
            words.append(d.y.cast[DType.uint32]())
            words.append(UInt32(d.width))
            words.append(UInt32(d.height))
            words.append(UInt32(offset))
            words.append(d.colour)
            words.append(UInt32(size[0] << 16 | size[1]))
        self.device.value().compose(words, tiles)

    def _draw_cpu(self, draws: List[Draw], damage: List[Rect]):
        """The draws inside each damaged rectangle, a draw that an opaque one covers there skipped."""
        # SAFETY: the draws read the images and masks, never the screen's list, which they write.
        var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=Int(self.screen.unsafe_ptr()))
        var target = TileTensor(pixels, row_major(self.height, self.width))
        for clip in merged(damage):
            for i in range(len(draws)):
                var area = intersect(draws[i].rect(), clip)
                if area.width == 0 or area.height == 0 or self._covered(draws, i, area):
                    continue
                self._draw_one(target, draws[i], clip)

    def _covered(self, draws: List[Draw], index: Int, area: Rect) -> Bool:
        """Whether an opaque draw above covers the area."""
        for j in range(index + 1, len(draws)):
            if draws[j].opaque() and contains(draws[j].rect(), area):
                return True
        return False

    def _draw_one[LT: TensorLayout](self, target: MutTileTensor[DType.uint32, LT, _], d: Draw, clip: Rect):
        comptime assert target.flat_rank == 2
        if d.kind == FILL:
            cpu.fill(target, d.rect(), d.colour, clip)
        elif d.kind == MASK:
            ref size = self.mask_sizes[Int(d.source)]
            var coverage = TileTensor(self.masks[Int(d.source)].unsafe_ptr(), row_major(size[1], size[0])).as_imm()
            cpu.mask(target, d.rect(), coverage, d.colour, clip)
        else:
            var image = Int(d.source)
            var width = self.image_sizes[image][0]
            var height = self.image_sizes[image][1]
            var fd = self.files[image]
            if fd >= 0 and d.kind == IMAGE and Int(d.width) == width and Int(d.height) == height:
                # Its rows from the file in one read, a call into the kernel being dear: straight
                # into the screen where they are whole rows of it, else through a scratch of whole
                # rows, a row's shown part copied from there.
                var shown = cpu.visible(target, d.rect(), clip)
                if shown.width == 0 or shown.height == 0:
                    return
                var top = shown.y - Int(d.y)
                if shown.x == 0 and shown.width == width and Int(target.dim[1]()) == width:
                    _ = external_call["pread", Int](
                        fd, target.ptr_at_offset(Coord(shown.y, 0)), shown.height * width * 4, top * width * 4
                    )
                    return
                var rows = List[UInt32](length=shown.height * width, fill=0)
                _ = external_call["pread", Int](fd, rows.unsafe_ptr(), shown.height * width * 4, top * width * 4)
                var left = shown.x - Int(d.x)
                for y in range(shown.height):
                    unsafe_memcpy(
                        dest=target.ptr_at_offset(Coord(shown.y + y, shown.x)),
                        src=rows.unsafe_ptr().unsafe_offset(y * width + left),
                        count=shown.width,
                    )
                _ = rows^
                return
            if fd < 0:
                _image(target, d, clip, TileTensor(self.images[image].unsafe_ptr(), row_major(height, width)).as_imm())
                return
            # Scaled or over: the file's pixels read first.
            var read = List[UInt32](length=width * height, fill=0)
            _ = external_call["pread", Int](fd, read.unsafe_ptr(), width * height * 4, Int(0))
            _image(target, d, clip, TileTensor(read.unsafe_ptr(), row_major(height, width)).as_imm())
            _ = read^


def _image[
    LT: TensorLayout, SL: TensorLayout
](target: MutTileTensor[DType.uint32, LT, _], d: Draw, clip: Rect, pixels: ImmTileTensor[DType.uint32, SL, _]):
    if d.kind == IMAGE:
        cpu.blit(target, d.rect(), pixels, clip)
    else:
        cpu.over(target, d.rect(), pixels, clip)
