"""A screen drawn from a list of draws over its damage, on the GPU when there is one, else on the CPU.

A draw is a fill of one colour, an image (opaque, copied, or with alpha, over) or a mask (a colour
through coverage), each at its rectangle, bottom to top. Images and masks live in the compositor,
written by rows as their owners change them, or an image is a file of rows (a window's frame), whose
changed rows its owner names. The screen keeps what was drawn; a damage covers what changed.

The path is chosen when the compositor is made, and both have one interface:
- the GPU keeps the images, the masks and the screen (`gpu.Resident`), takes up the rows changed,
  and draws a frame in one dispatch;
- the CPU walks the list over each damaged rectangle with SIMD, skipping a draw that opaque ones
  above cover there, and reads an opaque file image's rows straight into the screen.
"""

from std.ffi import external_call
from std.math import ceildiv
from std.memory import unsafe_memcpy, unsafe_memmove

from layout import Coord, ImmTileTensor, MutTileTensor, TensorLayout, TileTensor, row_major
from max.gpu.host import DeviceContext

import aretha.cpu as cpu

from .draws import FILL, IMAGE, MASK, OVER, TILE, TRIANGLE, Bins, Draw, intersect, merged
from .gpu import WORDS, Resident
from .pixels import Rect
from .triangles import Triangle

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
    # On the GPU: the rows of each image that changed and are not up yet (top, bottom; (0, 0) none),
    # taken up when a frame draws the image: a window not shown costs nothing.
    var stale: List[Tuple[Int, Int]]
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
        self.stale = List[Tuple[Int, Int]]()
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

    def present(mut self) raises:
        """The GPU's screen shown on the page once drawn, with no copy back (Dolly's present, on
        WebGPU); the work goes now. Pace by the page's frames (display@0's frame wait): waiting for
        the work to be done after a present costs two of them. The CPU's screen is shown through
        the display's lease."""
        ref device = self.device.value()
        device.ctx.enqueue_present(device.screen, self.width, self.height)

    def move(mut self, top: Int, rows: Int, to: Int) raises:
        """The screen's rows from `top`, `rows` of them, moved to start at `to` (a scroll): the
        rows they leave keep their pixels until drawn over. Rows outside the screen are left out."""
        var count = min(rows, self.height - top, self.height - to)
        if top < 0 or to < 0 or count <= 0 or top == to:
            return
        if self.device:
            self.device.value().move(top, count, to)
            return
        var screen = self.screen.unsafe_ptr()
        # SAFETY: both ends are the screen's, which outlives the call; memmove takes their overlap.
        unsafe_memmove(
            dest=screen.unsafe_offset(to * self.width),
            src=screen.unsafe_offset(top * self.width).as_imm().unsafe_origin_cast[ImmUntrackedOrigin](),
            count=count * self.width,
        )

    def draw(mut self, draws: List[Draw], damage: List[Rect], triangles: List[Triangle] = List[Triangle]()) raises:
        """The draws, bottom to top, over the damage; a TRIANGLE draw names one of `triangles`."""
        if self.device:
            self._draw_gpu(draws, damage, triangles)
        else:
            self._draw_cpu(draws, damage, triangles)

    def read(self, rect: Rect, pixels: MutPointer[UInt32, _], stride: Int) raises:
        """The screen's pixels inside the rectangle, `pixels` its top left, rows `stride` pixels
        apart (a display's frame, a window's rows); where it is outside the screen, nothing."""
        var area = intersect(rect, Rect(0, 0, self.width, self.height))
        if area.width == 0 or area.height == 0:
            return
        var corner = pixels.unsafe_offset((area.y - rect.y) * stride + area.x - rect.x)
        if self.device:
            var rows = List[UInt32](length=area.height * self.width, fill=0)
            self.device.value().read(area.y, area.height, rows.unsafe_ptr())
            for y in range(area.height):
                unsafe_memcpy(
                    dest=corner.unsafe_offset(y * stride),
                    src=rows.unsafe_ptr().unsafe_offset(y * self.width + area.x),
                    count=area.width,
                )
            return
        for y in range(area.height):
            unsafe_memcpy(
                dest=corner.unsafe_offset(y * stride),
                src=self.screen.unsafe_ptr().unsafe_offset((area.y + y) * self.width + area.x),
                count=area.width,
            )

    def _number(mut self) -> Int:
        for i in range(len(self.image_sizes)):
            if self.image_sizes[i][0] == 0:
                return i
        self.images.append(List[UInt32]())
        self.image_sizes.append((0, 0))
        self.files.append(-1)
        self.stale.append((0, 0))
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

    def surface(mut self, image: Int, handle: UInt64) raises:
        """The image's pixels another program's GPU buffer from now on (a window's surface, by its
        handle), copied on the GPU as its rows change, never through the host; handle 0: its file or
        memory again. A surface is the size the image has when it is set. On the CPU's path there
        are none: a program without the GPU writes its file."""
        if not self.device:
            return
        self.device.value().release_surface(image)
        if handle != 0:
            self.device.value().import_surface(image, handle, self.image_sizes[image][0] * self.image_sizes[image][1])
        self._write_image(image, 0, self.image_sizes[image][1])

    def resize_image(mut self, image: Int, width: Int, height: Int) raises:
        if self.device:
            self.device.value().release_surface(image)  # Its surface was the old size.
        if self.files[image] < 0:
            self.images[image] = List[UInt32](length=max(width * height, 1), fill=0)
        self.image_sizes[image] = (max(width, 1), max(height, 1))
        if self.device:
            self._place_image(image)

    def release_image(mut self, image: Int):
        if self.device:
            self.device.value().release_surface(image)
            self.device.value().release_image(image)
        if self.files[image] >= 0:
            _ = external_call["close", Int32](self.files[image])
            self.files[image] = -1
        self.images[image] = List[UInt32]()
        self.image_sizes[image] = (0, 0)
        self.stale[image] = (0, 0)

    def rows_changed(mut self, image: Int, top: Int, rows: Int) raises:
        """A file or surface image's rows changed. The CPU reads a file's when it draws them; the GPU
        takes them up when it next draws the image, a surface's from the GPU itself."""
        if self.device:
            self._stale(image, top, rows)

    def _stale(mut self, image: Int, top: Int, rows: Int):
        """The image's rows from top changed and wait to go up."""
        var bottom = min(top + rows, self.image_sizes[image][1])
        if top < 0 or bottom <= top:
            return
        var was = self.stale[image]
        self.stale[image] = (top, bottom) if was[1] == 0 else (min(was[0], top), max(was[1], bottom))

    def _take_up(mut self, image: Int) raises:
        """The image's changed rows up to the GPU, before a frame draws it."""
        var rows = self.stale[image]
        if rows[1] == 0:
            return
        self.stale[image] = (0, 0)
        self._write_image(image, rows[0], rows[1] - rows[0])

    def write_rows(mut self, image: Int, top: Int, rows: Int, pixels: ImmPointer[UInt32, _]) raises:
        """The image's rows from top, each its width of pixels."""
        var width = self.image_sizes[image][0]
        var count = min(rows, self.image_sizes[image][1] - top) * width
        if top < 0 or count <= 0:
            return
        unsafe_memcpy(dest=self.images[image].unsafe_ptr().unsafe_offset(top * width), src=pixels, count=count)
        if self.device:
            self._stale(image, top, count // width)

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
            self._write_mask(mask, 0, size[1])

    def write_mask_rect(mut self, mask: Int, rect: Rect, coverage: ImmPointer[UInt8, _], stride: Int) raises:
        """The mask's coverage inside the rectangle (a glyph into an atlas), from rows `stride` bytes
        apart."""
        var width = self.mask_sizes[mask][0]
        var area = intersect(rect, Rect(0, 0, width, self.mask_sizes[mask][1]))
        for y in range(area.height):
            unsafe_memcpy(
                dest=self.masks[mask].unsafe_ptr().unsafe_offset((area.y + y) * width + area.x),
                src=coverage.unsafe_offset((area.y - rect.y + y) * stride + area.x - rect.x),
                count=area.width,
            )
        if self.device and area.height > 0:
            self._write_mask(mask, area.y, area.height)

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
        if self.device.value().has_surface(image):
            self.device.value().copy_surface(image, top * width, count)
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
            self._write_mask(mask, 0, self.mask_sizes[mask][1])
            return
        self.device.value().grow_coverage(words)
        for i in range(len(self.mask_sizes)):
            if self.mask_sizes[i][0] != 0:
                _ = self.device.value().place_mask(i, ceildiv(max(self.mask_sizes[i][0] * self.mask_sizes[i][1], 1), 4))
                self._write_mask(i, 0, self.mask_sizes[i][1])

    def _write_mask(self, mask: Int, top: Int, rows: Int) raises:
        """The mask's rows up to the GPU, four bytes a word: the words they lie in."""
        var width = self.mask_sizes[mask][0]
        var bytes = width * self.mask_sizes[mask][1]
        var first = top * width // 4
        var last = ceildiv(max((top + rows) * width, 1), 4)
        var packed = List[UInt32](length=last - first, fill=0)
        unsafe_memcpy(
            dest=packed.unsafe_ptr().unsafe_bitcast[UInt8](),
            src=self.masks[mask].unsafe_ptr().unsafe_offset(first * 4),
            count=min(last * 4, bytes) - first * 4,
        )
        self.device.value().write_mask(mask, first, packed.unsafe_ptr().as_imm(), last - first)

    def _draw_gpu(mut self, draws: List[Draw], damage: List[Rect], triangles: List[Triangle]) raises:
        """One dispatch over the damage's pieces, a block a piece, each with its bin of draws; only
        the draws a bin holds go up."""
        var bins = Bins(draws, damage, self.width, self.height)
        bins.list(draws)
        var sent = List[Int](length=len(draws), fill=-1)  # Each draw's place among those sent.
        var words = List[UInt32]()
        var listed = List[UInt32](capacity=len(bins.draws))
        for i in bins.draws:
            if sent[i] < 0:
                var kind = draws[i].kind
                if (kind == IMAGE or kind == OVER or kind == TRIANGLE) and draws[i].source >= 0:
                    self._take_up(Int(draws[i].source))
                sent[i] = len(words) // WORDS
                self._encode(draws[i], words)
            listed.append(UInt32(sent[i]))
        var pieces = List[UInt32](capacity=len(bins.pieces) * 3)
        for at in range(len(bins.pieces)):
            ref piece = bins.pieces[at]
            var column = piece.x // TILE
            var row = piece.y // TILE
            var left = piece.x - column * TILE
            var top = piece.y - row * TILE
            pieces.append(UInt32(column << 16 | row))
            pieces.append(UInt32(left | top << 8 | (left + piece.width) << 16 | (top + piece.height) << 24))
            pieces.append(UInt32(bins.ends[at]))
        var corners = List[UInt32](capacity=len(triangles) * 18)
        for t in triangles:
            t.words(corners)
        self.device.value().compose(words, pieces, listed, corners)

    def _encode(self, d: Draw, mut words: List[UInt32]):
        """A draw as the GPU reads it (`gpu.WORDS`)."""
        var offset = 0
        var size = (0, 0)
        var colour = d.colour
        if d.kind == MASK:
            size = self.mask_sizes[Int(d.source)]
            offset = self.device.value().mask_at[Int(d.source)] * 4 + Int(d.from_y) * size[0] + Int(d.from_x)
        elif d.kind == TRIANGLE:
            colour = UInt32(d.from_x)  # Its number in the frame's triangles.
            if d.source >= 0:
                size = self.image_sizes[Int(d.source)]
                offset = self.device.value().image_at[Int(d.source)]
        elif d.kind != FILL:
            size = self.image_sizes[Int(d.source)]
            offset = self.device.value().image_at[Int(d.source)]
        words.append(UInt32(d.kind))
        words.append(d.x.cast[DType.uint32]())
        words.append(d.y.cast[DType.uint32]())
        words.append(UInt32(d.width))
        words.append(UInt32(d.height))
        words.append(UInt32(offset))
        words.append(colour)
        words.append(UInt32(size[0] << 16 | size[1]))
        var shown = d.shown()
        words.append(Int32(shown.x).cast[DType.uint32]())
        words.append(Int32(shown.y).cast[DType.uint32]())
        words.append(UInt32(shown.width))
        words.append(UInt32(shown.height))

    def _draw_cpu(self, draws: List[Draw], damage: List[Rect], triangles: List[Triangle]):
        """The draws inside each damaged rectangle, a draw that opaque ones cover there skipped."""
        var bins = Bins(draws, damage, self.width, self.height)
        # SAFETY: the draws read the images and masks, never the screen's list, which they write.
        var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=Int(self.screen.unsafe_ptr()))
        var target = TileTensor(pixels, row_major(self.height, self.width))
        for clip in merged(damage):
            for i in range(len(draws)):
                var area = intersect(draws[i].shown(), clip)
                if area.width == 0 or area.height == 0 or bins.hidden(i, area):
                    continue
                self._draw_one(target, draws[i], intersect(clip, draws[i].clip()), triangles)

    def _draw_one[LT: TensorLayout](self, target: MutTileTensor[DType.uint32, LT, _], d: Draw, clip: Rect, triangles: List[Triangle]):
        comptime assert target.flat_rank == 2
        if d.kind == FILL:
            cpu.fill(target, d.rect(), d.colour, clip)
        elif d.kind == TRIANGLE:
            var t = triangles[Int(d.from_x)]
            if d.source < 0:
                cpu.triangle(target, t, d.rect(), self.screen.unsafe_ptr().as_imm(), 0, 0, clip)
            else:
                ref size = self.image_sizes[Int(d.source)]
                cpu.triangle(target, t, d.rect(), self.images[Int(d.source)].unsafe_ptr().as_imm(), size[0], size[1], clip)
        elif d.kind == MASK:
            ref size = self.mask_sizes[Int(d.source)]
            var coverage = TileTensor(self.masks[Int(d.source)].unsafe_ptr(), row_major(size[1], size[0])).as_imm()
            cpu.mask(target, d.rect(), coverage, d.colour, clip, Int(d.from_x), Int(d.from_y))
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
