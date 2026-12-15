"""A frame as aretha's callers give it: a list of draws over the screen and the damage to draw.

A draw is a fill of one colour, an image (opaque, copied, or with alpha, over) or a mask (a colour
through coverage), each at its rectangle, bottom to top. Images and masks live in the compositor,
written by rows as their owners change them, or an image is a file of rows (a window's frame), whose
changed rows its owner names; on the GPU they are resident there. The CPU walks the list over each
damaged rectangle with SIMD, skipping a draw that an opaque one above covers there, and reads an
opaque file image's rows straight into the screen.
"""

from std.ffi import external_call
from std.memory import unsafe_memcpy

from layout import Coord, ImmTileTensor, MutTileTensor, TensorLayout, TileTensor, row_major

import aretha.cpu as cpu

from .pixels import Rect

comptime _AT_FDCWD: Int32 = -100
comptime _O_RDONLY: Int32 = 0
comptime _O_CLOEXEC: Int32 = 0o2000000

comptime FILL: Int32 = 0  # The rectangle in a colour; opaque where its alpha is 255.
comptime IMAGE: Int32 = 1  # An image copied into the rectangle (scaled where of another size): opaque.
comptime OVER: Int32 = 2  # An image of the rectangle's size over what is under it, by its alpha.
comptime MASK: Int32 = 3  # A colour through a mask of the rectangle's size.


@fieldwise_init
struct Draw(TrivialRegisterPassable, Writable):
    """One draw, 32 bytes, as the GPU's kernel reads it."""

    var kind: Int32
    var x: Int32
    var y: Int32
    var width: Int32
    var height: Int32
    var source: Int32  # An image's or a mask's number.
    var colour: UInt32
    var reserved: Int32

    @staticmethod
    def fill(rect: Rect, colour: UInt32) -> Self:
        return Self(FILL, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), -1, colour, 0)

    @staticmethod
    def image(rect: Rect, image: Int, opaque: Bool = True) -> Self:
        return Self(IMAGE if opaque else OVER, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), Int32(image), 0, 0)

    @staticmethod
    def mask(rect: Rect, mask: Int, colour: UInt32) -> Self:
        return Self(MASK, Int32(rect.x), Int32(rect.y), Int32(rect.width), Int32(rect.height), Int32(mask), colour, 0)

    def rect(self) -> Rect:
        return Rect(Int(self.x), Int(self.y), Int(self.width), Int(self.height))

    def opaque(self) -> Bool:
        return self.kind == IMAGE or (self.kind == FILL and self.colour >> 24 == 0xFF)


def intersect(a: Rect, b: Rect) -> Rect:
    var left = max(a.x, b.x)
    var top = max(a.y, b.y)
    var right = min(a.x + a.width, b.x + b.width)
    var bottom = min(a.y + a.height, b.y + b.height)
    return Rect(left, top, max(right - left, 0), max(bottom - top, 0))


def contains(outer: Rect, inner: Rect) -> Bool:
    return (
        inner.x >= outer.x and inner.y >= outer.y
        and inner.x + inner.width <= outer.x + outer.width
        and inner.y + inner.height <= outer.y + outer.height
    )


def merged(rects: List[Rect]) -> List[Rect]:
    """The rectangles, each that overlaps or touches another joined with it into their bounds."""
    var out = List[Rect]()
    for r in rects:
        if r.width > 0 and r.height > 0:
            out.append(r)
    var joined = True
    while joined:
        joined = False
        for i in range(len(out)):
            for j in range(i + 1, len(out)):
                ref a = out[i]
                ref b = out[j]
                if a.x <= b.x + b.width and b.x <= a.x + a.width and a.y <= b.y + b.height and b.y <= a.y + a.height:
                    var left = min(a.x, b.x)
                    var top = min(a.y, b.y)
                    out[i] = Rect(left, top, max(a.x + a.width, b.x + b.width) - left, max(a.y + a.height, b.y + b.height) - top)
                    _ = out.pop(j)
                    joined = True
                    break
            if joined:
                break
    return out^


struct Compositor(Movable):
    """The images and masks of a screen's draws, and the CPU's drawing of a frame."""

    var images: List[List[UInt32]]
    var image_sizes: List[Tuple[Int, Int]]  # Width, height; (0, 0) a free number.
    var files: List[Int32]  # A file image's descriptor, or -1.
    var masks: List[List[UInt8]]
    var mask_sizes: List[Tuple[Int, Int]]

    def __init__(out self):
        self.images = List[List[UInt32]]()
        self.image_sizes = List[Tuple[Int, Int]]()
        self.files = List[Int32]()
        self.masks = List[List[UInt8]]()
        self.mask_sizes = List[Tuple[Int, Int]]()

    def _number(mut self) -> Int:
        for i in range(len(self.image_sizes)):
            if self.image_sizes[i][0] == 0:
                return i
        self.images.append(List[UInt32]())
        self.image_sizes.append((0, 0))
        self.files.append(-1)
        return len(self.images) - 1

    def image(mut self, width: Int, height: Int) -> Int:
        """A new image of the size, black; its number."""
        var image = self._number()
        self.files[image] = -1
        self.resize_image(image, width, height)
        return image

    def file_image(mut self, path: String, width: Int, height: Int) -> Int:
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

    def resize_image(mut self, image: Int, width: Int, height: Int):
        if self.files[image] < 0:
            self.images[image] = List[UInt32](length=max(width * height, 1), fill=0)
        self.image_sizes[image] = (max(width, 1), max(height, 1))

    def release_image(mut self, image: Int):
        if self.files[image] >= 0:
            _ = external_call["close", Int32](self.files[image])
            self.files[image] = -1
        self.images[image] = List[UInt32]()
        self.image_sizes[image] = (0, 0)

    def rows_changed(mut self, image: Int, top: Int, rows: Int):
        """A file image's rows changed in the file. The CPU reads them when it draws them; the GPU
        takes them up to its copy here."""
        return

    def write_rows(mut self, image: Int, top: Int, rows: Int, pixels: ImmPointer[UInt32, _]):
        """The image's rows from top, each its width of pixels."""
        var width = self.image_sizes[image][0]
        var count = min(rows, self.image_sizes[image][1] - top) * width
        if top < 0 or count <= 0:
            return
        unsafe_memcpy(dest=self.images[image].unsafe_ptr().unsafe_offset(top * width), src=pixels, count=count)

    def mask(mut self, width: Int, height: Int) -> Int:
        """A new mask of the size, uncovered; its number."""
        for i in range(len(self.masks)):
            if len(self.masks[i]) == 0:
                self.masks[i] = List[UInt8](length=max(width * height, 1), fill=0)
                self.mask_sizes[i] = (width, height)
                return i
        self.masks.append(List[UInt8](length=max(width * height, 1), fill=0))
        self.mask_sizes.append((width, height))
        return len(self.masks) - 1

    def release_mask(mut self, mask: Int):
        self.masks[mask] = List[UInt8]()
        self.mask_sizes[mask] = (0, 0)

    def write_mask(mut self, mask: Int, coverage: ImmPointer[UInt8, _]):
        """The mask's coverage, a byte a pixel, its width by its height."""
        ref size = self.mask_sizes[mask]
        unsafe_memcpy(dest=self.masks[mask].unsafe_ptr(), src=coverage, count=size[0] * size[1])

    def draw[LT: TensorLayout](self, target: MutTileTensor[DType.uint32, LT, _], draws: List[Draw], damage: List[Rect]):
        """The draws, bottom to top, inside each damaged rectangle of the target."""
        comptime assert target.flat_rank == 2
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
