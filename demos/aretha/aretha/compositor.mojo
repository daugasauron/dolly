"""A screen drawn from a list of draws over its damage, on a device (tina's), whichever it is.

A draw is a fill of one colour, an image (opaque, copied, or with alpha, over) or a mask (a colour
through coverage), each at its rectangle, bottom to top. Images and masks live in the compositor,
written by rows as their owners change them, or an image is a file of rows (a window's frame), whose
changed rows its owner names, or another program's buffer on the device (a window's surface). The
screen keeps what was drawn; a damage covers what changed.

The device keeps the screen, the images and the masks; an image's changed rows go to it when a frame
draws the image, so a window not shown costs nothing. A frame is one submit of `compose.compose`
over the damage's pieces, each with its bin of draws.
"""

from std.collections import Dict
from std.ffi import external_call
from std.math import ceildiv
from std.memory import unsafe_memcpy
from std.os import abort

from tina.device import Buffer, Device, read_words, words
from tina.pixels import Rect, intersect, merged
from tina.triangles import WORDS as TRIANGLE_WORDS, Triangle

from .compose import MARGIN, WORDS, compose
from .draws import FILL, IMAGE, MASK, OVER, RGBA, TILE, TRIANGLE, Bins, Draw

comptime _AT_FDCWD: Int32 = -100
comptime _O_RDONLY: Int32 = 0
comptime _O_CLOEXEC: Int32 = 0o2000000

# The device's buffers of a frame's lists, by number (`_up`), after the screen, pixels and coverage.
comptime _DRAWS = 0
comptime _PIECES = 1
comptime _BINS = 2
comptime _TRIANGLES = 3


struct Compositor(Movable):
    """A screen, and the images and masks of its draws, on a device."""

    var device: Device
    var width: Int
    var height: Int
    var screen: Buffer  # A row after another.
    var pixels: Buffer  # The images', each at its offset.
    var coverage: Buffer  # The masks', four bytes a word, each at MARGIN plus its offset in words.
    var lists: List[Buffer]  # A frame's draws, pieces, bins and triangles.
    var capacity: List[Int]  # Of pixels, coverage, then the lists, in words.
    var images: List[List[UInt32]]  # Each memory image's pixels, which go up as they change.
    var image_sizes: List[Tuple[Int, Int]]  # Width, height; (0, 0) a free number.
    var files: List[Int32]  # A file image's descriptor, or -1.
    var formats: List[Int]  # Each image's pixels: RGBA or BGRA_PREMULTIPLIED (draws.mojo).
    var surfaces: Dict[Int, Buffer]  # Another program's buffer, by the image it is.
    # The rows of each image that changed and are not up yet (top, bottom; (0, 0) none), taken up
    # when a frame draws the image.
    var stale: List[Tuple[Int, Int]]
    var image_at: List[Int]  # Each image's offset in pixels, or -1.
    var image_words: List[Int]
    var masks: List[List[UInt8]]
    var mask_sizes: List[Tuple[Int, Int]]
    var mask_at: List[Int]  # Each mask's offset in coverage, in words, or -1.
    var mask_words: List[Int]

    def __init__(out self, width: Int, height: Int):
        """A black screen of the size on the program's device (tina's `Device()`), the CPU where
        that fails."""
        try:
            self = Self(width, height, Device())
            return
        except:
            pass  # Its context or a buffer failed: the CPU.
        try:
            self = Self(width, height, Device(cpu=True))
        except e:
            abort(String("aretha: no device: ", e))

    def __init__(out self, width: Int, height: Int, var device: Device) raises:
        """A black screen of the size on the device."""
        self.capacity = [1 << 20, 1 << 14, WORDS * 64, 2048, 4096, TRIANGLE_WORDS * 64]
        self.screen = device.buffer(width * height)
        self.pixels = device.buffer(self.capacity[0])
        self.coverage = device.buffer(self.capacity[1] + 2 * MARGIN)
        self.lists = List[Buffer]()
        for which in range(4):
            self.lists.append(device.buffer(self.capacity[2 + which]))
        self.device = device^
        self.width = width
        self.height = height
        self.images = List[List[UInt32]]()
        self.image_sizes = List[Tuple[Int, Int]]()
        self.files = List[Int32]()
        self.formats = List[Int]()
        self.surfaces = Dict[Int, Buffer]()
        self.stale = List[Tuple[Int, Int]]()
        self.image_at = List[Int]()
        self.image_words = List[Int]()
        self.masks = List[List[UInt8]]()
        self.mask_sizes = List[Tuple[Int, Int]]()
        self.mask_at = List[Int]()
        self.mask_words = List[Int]()

    def resize(mut self, width: Int, height: Int) raises:
        """The screen at another size, black: the next frame's damage is all of it."""
        self.width = width
        self.height = height
        self.screen = self.device.buffer(width * height)

    def move(mut self, top: Int, rows: Int, to: Int) raises:
        """The screen's rows from `top`, `rows` of them, moved to start at `to` (a scroll): the
        rows they leave keep their pixels until drawn over. Rows outside the screen are left out."""
        var count = min(rows, self.height - top, self.height - to)
        if top < 0 or to < 0 or count <= 0 or top == to:
            return
        self.device.move(self.screen, top * self.width, to * self.width, count * self.width)

    def read(self, rect: Rect, pixels: MutPointer[UInt32, _], stride: Int) raises:
        """The screen's pixels inside the rectangle, `pixels` its top left, rows `stride` pixels
        apart (a display's frame, a window's rows); where it is outside the screen, nothing."""
        var area = intersect(rect, Rect(0, 0, self.width, self.height))
        var corner = pixels.unsafe_offset((area.y - rect.y) * stride + area.x - rect.x)
        self.device.read_rect(self.screen, self.width, area.x, area.y, area.width, area.height, corner, stride)

    def _number(mut self) -> Int:
        for i in range(len(self.image_sizes)):
            if self.image_sizes[i][0] == 0:
                return i
        self.images.append(List[UInt32]())
        self.image_sizes.append((0, 0))
        self.files.append(-1)
        self.formats.append(RGBA)
        self.stale.append((0, 0))
        return len(self.images) - 1

    def image(mut self, width: Int, height: Int, format: Int = RGBA) raises -> Int:
        """A new image of the size, black, its pixels in the format (draws.mojo); its number."""
        var image = self._number()
        self.files[image] = -1
        self.formats[image] = format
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
        self.formats[image] = RGBA
        self.resize_image(image, width, height)
        return image

    def surface(mut self, image: Int, handle: UInt64) raises:
        """The image's pixels another program's buffer on the device from now on (a window's surface,
        by its handle), copied on the device as its rows change, never through the program; handle
        0: its file or memory again. A surface is the size the image has when it is set. A device
        whose buffers are not shared has none: such a program writes its file."""
        if not self.device.shares():
            return
        self._release_surface(image)
        if handle != 0:
            self.surfaces[image] = self.device.import_surface(handle, self.image_sizes[image][0] * self.image_sizes[image][1])
        self._write_image(image, 0, self.image_sizes[image][1])

    def _release_surface(mut self, image: Int):
        try:
            _ = self.surfaces.pop(image)
        except:
            pass  # It had none.

    def resize_image(mut self, image: Int, width: Int, height: Int) raises:
        self._release_surface(image)  # Its surface was the old size.
        if self.files[image] < 0:
            self.images[image] = List[UInt32](length=max(width * height, 1), fill=0)
        self.image_sizes[image] = (max(width, 1), max(height, 1))
        self.stale[image] = (0, 0)
        self._place_image(image)

    def release_image(mut self, image: Int):
        self._release_surface(image)
        if image < len(self.image_at):
            self.image_at[image] = -1
        if self.files[image] >= 0:
            _ = external_call["close", Int32](self.files[image])
            self.files[image] = -1
        self.images[image] = List[UInt32]()
        self.image_sizes[image] = (0, 0)
        self.stale[image] = (0, 0)

    def rows_changed(mut self, image: Int, top: Int, rows: Int) raises:
        """A file or surface image's rows changed: taken up when a frame next draws the image."""
        self._stale(image, top, rows)

    def _stale(mut self, image: Int, top: Int, rows: Int):
        """The image's rows from top changed and wait to go up."""
        var bottom = min(top + rows, self.image_sizes[image][1])
        if top < 0 or bottom <= top:
            return
        var was = self.stale[image]
        self.stale[image] = (top, bottom) if was[1] == 0 else (min(was[0], top), max(was[1], bottom))

    def _take_up(mut self, image: Int) raises:
        """The image's changed rows up to the device, before a frame draws it."""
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
        self._place_mask(mask)
        return mask

    def release_mask(mut self, mask: Int):
        self.masks[mask] = List[UInt8]()
        self.mask_sizes[mask] = (0, 0)
        if mask < len(self.mask_at):
            self.mask_at[mask] = -1

    def write_mask(mut self, mask: Int, coverage: ImmPointer[UInt8, _]) raises:
        """The mask's coverage, a byte a pixel, its width by its height."""
        ref size = self.mask_sizes[mask]
        unsafe_memcpy(dest=self.masks[mask].unsafe_ptr(), src=coverage, count=size[0] * size[1])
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
        if area.height > 0:
            self._write_mask(mask, area.y, area.height)

    def _place_image(mut self, image: Int) raises:
        """The device's room for the image, and its pixels; every image's again when the room grew."""
        ref size = self.image_sizes[image]
        var need = size[0] * size[1]
        if _place(self.image_at, self.image_words, image, need, self.capacity[0]):
            self._write_image(image, 0, size[1])
            return
        self.capacity[0] = max(self.capacity[0] * 2, self.capacity[0] + need)
        self.pixels = self.device.buffer(self.capacity[0])
        for i in range(len(self.image_at)):
            self.image_at[i] = -1
        for i in range(len(self.image_sizes)):
            if self.image_sizes[i][0] != 0:
                _ = _place(self.image_at, self.image_words, i, self.image_sizes[i][0] * self.image_sizes[i][1], self.capacity[0])
                self._write_image(i, 0, self.image_sizes[i][1])

    def _write_image(self, image: Int, top: Int, rows: Int) raises:
        """The image's rows up to the device: from its surface, its file or memory."""
        var width = self.image_sizes[image][0]
        var count = min(rows, self.image_sizes[image][1] - top) * width
        if top < 0 or count <= 0:
            return
        var at = self.image_at[image] + top * width
        if image in self.surfaces:
            self.device.copy(self.pixels, at, self.surfaces[image], top * width, count)
        elif self.files[image] >= 0:
            self.device.write_file(self.pixels, at, self.files[image], top * width * 4, count)
        else:
            self.device.write(self.pixels, at, self.images[image].unsafe_ptr().unsafe_offset(top * width).as_imm(), count)

    def _place_mask(mut self, mask: Int) raises:
        var need = ceildiv(max(self.mask_sizes[mask][0] * self.mask_sizes[mask][1], 1), 4)
        if _place(self.mask_at, self.mask_words, mask, need, self.capacity[1]):
            self._write_mask(mask, 0, self.mask_sizes[mask][1])
            return
        self.capacity[1] = max(self.capacity[1] * 2, self.capacity[1] + need)
        self.coverage = self.device.buffer(self.capacity[1] + 2 * MARGIN)
        for i in range(len(self.mask_at)):
            self.mask_at[i] = -1
        for i in range(len(self.mask_sizes)):
            if self.mask_sizes[i][0] != 0:
                _ = _place(self.mask_at, self.mask_words, i, ceildiv(max(self.mask_sizes[i][0] * self.mask_sizes[i][1], 1), 4), self.capacity[1])
                self._write_mask(i, 0, self.mask_sizes[i][1])

    def _write_mask(self, mask: Int, top: Int, rows: Int) raises:
        """The mask's rows up to the device, four bytes a word: the words they lie in."""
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
        self.device.write(self.coverage, MARGIN + self.mask_at[mask] + first, packed.unsafe_ptr().as_imm(), last - first)

    def draw(mut self, draws: List[Draw], damage: List[Rect], triangles: List[Triangle] = List[Triangle]()) raises:
        """The draws, bottom to top, over the damage; a TRIANGLE draw names one of `triangles`. One
        submit over the damage's pieces, each with its bin of draws; only the draws a bin holds go
        to the device."""
        var bins = Bins(draws, damage, self.width, self.height)
        bins.list(draws)
        if len(bins.draws) == 0:
            return
        var sent = List[Int](length=len(draws), fill=-1)  # Each draw's place among those sent.
        var encoded = List[UInt32]()
        var listed = List[UInt32](capacity=len(bins.draws))
        for i in bins.draws:
            if sent[i] < 0:
                var kind = draws[i].kind
                if (kind == IMAGE or kind == OVER or kind == TRIANGLE) and draws[i].source >= 0:
                    self._take_up(Int(draws[i].source))
                sent[i] = len(encoded) // WORDS
                self._encode(draws[i], encoded)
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
        var corners = List[UInt32](capacity=len(triangles) * TRIANGLE_WORDS)
        for t in triangles:
            t.words(corners)
        self._up(_DRAWS, encoded)
        self._up(_PIECES, pieces)
        self._up(_BINS, listed)
        self._up(_TRIANGLES, corners)
        self.device.submit[compose, lanes=TILE](
            len(bins.pieces) * TILE, 1, words(self.screen), read_words(self.pixels), read_words(self.coverage),
            read_words(self.lists[_DRAWS]), read_words(self.lists[_PIECES]), read_words(self.lists[_BINS]),
            read_words(self.lists[_TRIANGLES]), Int32(self.width),
        )

    def _up(mut self, which: Int, list: List[UInt32]) raises:
        """A frame's list into its buffer, grown to twice its need if short."""
        if len(list) > self.capacity[2 + which]:
            self.capacity[2 + which] = len(list) * 2
            self.lists[which] = self.device.buffer(self.capacity[2 + which])
        self.device.write(self.lists[which], 0, list.unsafe_ptr().as_imm(), len(list))

    def _encode(self, d: Draw, mut encoded: List[UInt32]):
        """A draw as the kernel reads it (`compose.WORDS`)."""
        var offset = 0
        var size = (0, 0)
        var colour = d.colour
        if d.kind == MASK:
            size = self.mask_sizes[Int(d.source)]
            offset = (MARGIN + self.mask_at[Int(d.source)]) * 4 + Int(d.from_y) * size[0] + Int(d.from_x)
        elif d.kind == TRIANGLE:
            colour = UInt32(d.from_x)  # Its number in the frame's triangles.
            if d.source >= 0:
                size = self.image_sizes[Int(d.source)]
                offset = self.image_at[Int(d.source)]
        elif d.kind != FILL:
            size = self.image_sizes[Int(d.source)]
            offset = self.image_at[Int(d.source)]
        var format = self.formats[Int(d.source)] if d.kind != FILL and d.kind != MASK and d.source >= 0 else RGBA
        encoded.append(UInt32(d.kind) | UInt32(format << 8))
        encoded.append(d.x.cast[DType.uint32]())
        encoded.append(d.y.cast[DType.uint32]())
        encoded.append(UInt32(d.width))
        encoded.append(UInt32(d.height))
        encoded.append(UInt32(offset))
        encoded.append(colour)
        encoded.append(UInt32(size[0] << 16 | size[1]))
        var shown = d.shown()
        encoded.append(Int32(shown.x).cast[DType.uint32]())
        encoded.append(Int32(shown.y).cast[DType.uint32]())
        encoded.append(UInt32(shown.width))
        encoded.append(UInt32(shown.height))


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
