"""Drawing with the device's triangle hardware: the program's side of `tina.draw`.

    var light = Picture(device, width, height, Format.LIGHT, samples=4)
    var depth = Picture(device, width, height, Format.DEPTH, samples=4)
    var pass_ = Pass.on(device, light, depth, shown=picture.view)
    pass_.draw[corner, colour](scene, vertices=3 * triangles)
    pass_.end()

A pass draws on pictures, or on the page (`Pass.page`), what its `draw`s say, in their order; they
all happen at its end. A scene is one struct of numbers, buffers' words, matrices and pictures
(`Picture.texture`, `Picture.depths`). The kernels `run` launches take one too, without its pictures.
"""

from std.builtin.device_passable import DevicePassable, DeviceTypeEncoder
from std.ffi import external_call
from std.math import ceildiv
from std.memory import OpaquePointer
from max.gpu import global_idx
from max.gpu.host.device_context import _CString, _checked

from .device import BLOCK, Buffer, Device
from .draw import DepthTexture, Texture, raster, shape
from .vectors import Vec2, Vec4


@fieldwise_init
struct Given[A: TrivialRegisterPassable](DevicePassable, TrivialRegisterPassable):
    """A program's struct as a launch takes it: field by field, each pointer with its buffer."""

    comptime device_type: AnyType = Self
    var value: Self.A

    def _to_device_type(self, mut encoder: Some[DeviceTypeEncoder], target: MutOpaquePointer[_]):
        encoder.encode_fields(self.value, target)

    @staticmethod
    def get_type_name() -> String:
        return "Given"


def _launched[A: TrivialRegisterPassable, //, kernel: def(Int, Int, A) thin -> None](given: Given[A], columns: Int32, rows: Int32):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel(x, y, given.value)


def _drawn[
    B: TrivialRegisterPassable, C: TrivialRegisterPassable, A: TrivialRegisterPassable, //,
    corner: def(Int, Int, A) thin -> B, colour: def(B, A) thin -> C,
](given: Given[A]):
    raster[corner, colour](given.value)


def _shaped[B: TrivialRegisterPassable, A: TrivialRegisterPassable, //, corner: def(Int, Int, A) thin -> B](given: Given[A]):
    shape[corner](given.value)


def run[A: TrivialRegisterPassable, //, kernel: def(Int, Int, A) thin -> None](
    device: Device, scene: A, columns: Int, rows: Int = 1
) raises:
    """Runs `kernel` at every point of `columns` by `rows`."""
    comptime launched = _launched[kernel]
    device.ctx.enqueue_function[launched](
        Given(scene), Int32(columns), Int32(rows),
        grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK),
    )


@fieldwise_init
struct _Whole(TrivialRegisterPassable):
    var position: Vec4


def _whole[A: TrivialRegisterPassable](i: Int, instance: Int, scene: A) -> _Whole:  # One triangle over the picture.
    return _Whole(Vec4(Float32(i % 2) * 4 - 1, Float32(i // 2) * 4 - 1, 0, 1))


def _filled[A: TrivialRegisterPassable, //, colour: def(Vec2, A) thin -> Vec4](at: _Whole, scene: A) -> Vec4:
    return colour(Vec2(at.position[0], at.position[1]), scene)


struct Format:
    """What a picture's pixels are; the numbers are gpu@0's."""

    comptime COLOUR = 1  # Red, green, blue and alpha, 0 to 1, a byte each.
    comptime DEPTH = 6  # A 32-bit number: 1 near, 0 far.
    comptime LIGHT = 39  # Four 16-bit floats: light brighter than the screen's.


struct Picture(Movable):
    """A picture on the device, which passes draw on and shaders read."""

    var view: UInt64
    var width: Int
    var height: Int

    def __init__(out self, device: Device, width: Int, height: Int, format: Int, samples: Int = 1) raises:
        """One that is drawn on. With four samples a pixel only a pass's `shown` can be read."""
        self.width = width
        self.height = height
        self.view = 0
        _checked(external_call["mojo_gpu_texture", _CString[]](
            device.ctx._handle, Pointer(to=self.view), UInt32(width), UInt32(height), UInt32(1), UInt32(format), UInt32(samples), True
        ))

    def __init__(out self, device: Device, size: Int, copies: List[List[UInt32]]) raises:
        """A square one of the program's own pixels (RGBA, red in the low byte), then its halves."""
        self.width = size
        self.height = size
        self.view = 0
        _checked(external_call["mojo_gpu_texture", _CString[]](
            device.ctx._handle, Pointer(to=self.view), UInt32(size), UInt32(size), UInt32(len(copies)), UInt32(Format.COLOUR), UInt32(1), False
        ))
        for i in range(len(copies)):
            var side = max(size >> i, 1)
            _checked(external_call["mojo_gpu_texture_write", _CString[]](
                device.ctx._handle, self.view, UInt32(i), UInt32(side), UInt32(side), copies[i].unsafe_ptr(), UInt32(side * side * 4)
            ))

    def __deinit__(deinit self):
        external_call["mojo_gpu_texture_release", NoneType](self.view)

    def fill[A: TrivialRegisterPassable, //, colour: def(Vec2, A) thin -> Vec4](self, device: Device, scene: A, add: Bool = False) raises:
        """Each pixel is what `colour` gives for it (or that much more), its middle at (0.5, 0.5) in the upper left corner:
        what a kernel left in a buffer becomes a picture, which `Texture.sample` reads smoothly. Not one of four
        samples a pixel."""
        var on: List[UInt64] = [self.view]
        var shown: List[UInt64] = [0]
        var drawing = Pass(device, on=on, shown=shown, depth=0, width=0, height=0, keep=1 if add else 0, clear=Vec4(0, 0, 0, 1))
        drawing.draw[_whole[A], _filled[colour]](scene, vertices=3, how=Drawing(blend=2 if add else 0))
        drawing.end()

    def copy_to(self, device: Device, buffer: Buffer, stride: Int) raises:
        """Its pixels in the buffer's words, `stride` a row (a multiple of 64), where kernels read them: they read
        no pictures. Not one of four samples a pixel, nor of LIGHT."""
        _checked(external_call["mojo_gpu_texture_read", _CString[]](device.ctx._handle, self.view, buffer._handle, UInt32(stride)))

    def texture(self) -> Texture:
        return Texture(Texture.Handle(unsafe_from_address=Int(self.view << 40)))

    def depths(self) -> DepthTexture:
        return DepthTexture(DepthTexture.Handle(unsafe_from_address=Int(self.view << 40)))


@fieldwise_init
struct Drawing(TrivialRegisterPassable):
    """How triangles are drawn; the fields are libmojo-gpu's `struct drawing`, the numbers gpu@0's."""

    comptime NEARER = UInt32(5)
    comptime SAME = UInt32(3)
    comptime ALWAYS = UInt32(8)

    var hidden_side: UInt32  # 0 both sides are drawn, 1 the front is not, 2 the back is not.
    var where_depth: UInt32  # Drawn where it is NEARER than, the SAME as, or whatever (ALWAYS) is there.
    var keeps_depth: UInt32
    var blend: UInt32  # 0 over all, 1 over by its alpha, 2 added.
    var bias: Int32  # Depths moved away: a light's view, so that a surface does not shade itself.
    var slope: Float32
    var indices: UInt64  # The corners' numbers, 32-bit words of a buffer (`indexed`), or 0.
    var indirect: UInt64  # The draw's own numbers, words of a buffer a kernel wrote, or 0.

    def __init__(out self, *, hidden_side: Int = 0, where_depth: UInt32 = Self.NEARER, keeps_depth: Bool = True,
                 blend: Int = 0, bias: Int = 0, slope: Float32 = 0):
        self = Self(UInt32(hidden_side), where_depth, UInt32(1 if keeps_depth else 0), UInt32(blend), Int32(bias), slope, 0, 0)

    def indexed(self, indices: Buffer) -> Self:
        var how = self
        how.indices = UInt64(Int(indices.unsafe_ptr()))
        return how

    def counted_by(self, numbers: Buffer, at: Int) -> Self:
        """The corners and instances from the buffer's words from `at`: corners (or indices), instances, 0, 0, 0."""
        var how = self
        how.indirect = UInt64(Int(numbers.unsafe_ptr()) + at * 4)
        return how


struct Pass(Movable):
    """Draws that happen together at its `end`; the next pass cannot begin before."""

    var device: Device

    def __init__(out self, device: Device, *, on: List[UInt64], shown: List[UInt64], depth: UInt64, width: Int, height: Int,
                 keep: Int, clear: Vec4) raises:
        self.device = device.copy()
        var c = [clear[0], clear[1], clear[2], clear[3]]
        _checked(external_call["mojo_gpu_pass", _CString[]](
            device.ctx._handle, on.unsafe_ptr(), shown.unsafe_ptr(), UInt32(len(on)), depth, UInt32(width), UInt32(height),
            UInt32(keep), Pointer(to=c),
        ))

    @staticmethod
    def light(device: Device, depth: Picture) raises -> Self:
        """Only depths: what a light sees."""
        var none = List[UInt64]()
        return Self(device, on=none, shown=none, depth=depth.view, width=0, height=0, keep=0, clear=Vec4(0, 0, 0, 0))

    @staticmethod
    def on(device: Device, picture: Picture, depth: Picture, shown: Optional[UInt64] = None, clear: Vec4 = Vec4(0, 0, 0, 1)) raises -> Self:
        """On a picture; one of four samples a pixel is given to `shown` (a `Picture.view`), one a pixel."""
        var pictures: List[UInt64] = [picture.view]
        var given: List[UInt64] = [shown.or_else(0)]
        return Self(device, on=pictures, shown=given, depth=depth.view, width=0, height=0, keep=0, clear=clear)

    @staticmethod
    def page(device: Device, width: Int, height: Int) raises -> Self:
        """On the page: its next frame."""
        var none = List[UInt64]()
        return Self(device, on=none, shown=none, depth=0, width=width, height=height, keep=0, clear=Vec4(0, 0, 0, 1))

    def draw[
        B: TrivialRegisterPassable, C: TrivialRegisterPassable, A: TrivialRegisterPassable, //,
        corner: def(Int, Int, A) thin -> B, colour: def(B, A) thin -> C,
    ](self, scene: A, vertices: Int = 0, instances: Int = 1, how: Drawing = Drawing()) raises:
        """Triangles: `corner` gives each corner, three a triangle, and `colour` each pixel. Where
        `how` is `counted_by` a buffer, its numbers count and not these."""
        external_call["mojo_gpu_drawing", NoneType](Pointer(to=how))
        comptime drawn = _drawn[corner, colour]
        self.device.ctx.enqueue_function[drawn](Given(scene), grid_dim=(max(vertices, 1), instances), block_dim=(1, 1))

    def draw[
        B: TrivialRegisterPassable, A: TrivialRegisterPassable, //, corner: def(Int, Int, A) thin -> B,
    ](self, scene: A, vertices: Int = 0, instances: Int = 1, how: Drawing = Drawing()) raises:
        """Their depths alone."""
        external_call["mojo_gpu_drawing", NoneType](Pointer(to=how))
        comptime shaped = _shaped[corner]
        self.device.ctx.enqueue_function[shaped](Given(scene), grid_dim=(max(vertices, 1), instances), block_dim=(1, 1))

    def end(self) raises:
        """The pass's draws, given to the device; on the page, its frame shown."""
        _checked(external_call["mojo_gpu_pass_end", _CString[]](self.device.ctx._handle))
