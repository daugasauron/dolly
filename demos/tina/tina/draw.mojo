"""Triangles drawn by a graphics card's own hardware: two functions of the program's and one call.
A whole program is `examples/triangle.mojo`, in Dolly /usr/share/tina/triangle.mojo: one lit triangle, turning.

`corner` runs for each corner, three a triangle, and `colour` for each pixel between them, which has
the corners' `Between` interpolated (whole numbers are taken from one corner). `Scene` is one struct
of numbers, matrices, buffers' words (`ReadWords`) and pictures; the program fills it, and both
functions and the CPU see one layout of it. Both are compiled together: what `colour` does not use of
`Between`, `corner` does not compute. Neither can print. A page's pass
(`Pass.page`) has no depth; a `Stage`'s frames (`tina.stage`) and those on a `Picture` with a depth have.
"""

from std.ffi import external_call
from std.memory import AddressSpace, bitcast
from std.reflection import reflect
from std.sys import size_of

from .vectors import Vec2, Vec3, Vec4


@always_inline
def _is_vertex() -> Bool:
    return external_call["__webgpu_is_vertex", UInt32]() != 0


@always_inline
def _between[write: Bool, T: AnyType, at: Int](mut value: T):
    """The scalars of `value`, numbered from `at`, given to the pixels or taken from the corners."""
    comptime if T == Float32 or T == Vec2 or T == Vec4:
        var lanes = Pointer(to=value).unsafe_bitcast[Float32]()
        comptime for i in range(size_of[T]() // 4):
            comptime if write:
                external_call["__webgpu_output", NoneType](Int32(at + i), lanes.unsafe_offset(i)[])
            else:
                lanes.unsafe_offset(i)[] = external_call["__webgpu_input", Float32](Int32(at + i))
    elif T == UInt32 or T == Int32:
        var word = Pointer(to=value).unsafe_bitcast[UInt32]()
        comptime if write:
            external_call["__webgpu_output_flat", NoneType](Int32(at), word[])
        else:
            word[] = external_call["__webgpu_input_flat", UInt32](Int32(at))
    else:
        comptime assert reflect[T].is_struct(), "what goes between is Float32, vectors of it, UInt32, Int32 and structs of them"
        _fields[write, T, at, 0](value)


@always_inline
def _fields[write: Bool, T: AnyType, at: Int, first: Int](mut value: T):
    comptime for i in range(first, reflect[T].field_count()):
        _between[write, reflect[T].field_types()[i], at + reflect[T].field_offset[index=i]() // 4](reflect[T].field_ref[i](value))


@always_inline
def _give[T: TrivialRegisterPassable](var value: T):
    """A pixel's colours: one, or a struct of one for each target, and maybe its `depth`."""
    comptime if T == Vec4:
        var v = Pointer(to=value).unsafe_bitcast[Vec4]()[]
        external_call["__webgpu_color", NoneType](Int32(0), v[0], v[1], v[2], v[3])
    else:
        comptime for i in range(reflect[T].field_count()):
            comptime F = reflect[T].field_types()[i]
            comptime if F == Vec4:
                var v = Pointer(to=reflect[T].field_ref[i](value)).unsafe_bitcast[Vec4]()[]
                external_call["__webgpu_color", NoneType](Int32(i), v[0], v[1], v[2], v[3])
            else:
                comptime assert F == Float32 and i == reflect[T].field_count() - 1, "a pixel gives Vec4 colours, then maybe a Float32 depth"
                external_call["__webgpu_depth", NoneType](Pointer(to=reflect[T].field_ref[i](value)).unsafe_bitcast[Float32]()[])


@always_inline
def _corner[B: TrivialRegisterPassable, A: TrivialRegisterPassable, //, corner: def(Int, Int, A) thin -> B](scene: A):
    comptime assert reflect[B].field_types()[0] == Vec4, "what goes between begins with `position: Vec4`"
    var out = corner(
        Int(external_call["__webgpu_vertex_idx", UInt32]()), Int(external_call["__webgpu_instance_idx", UInt32]()), scene
    )
    var p = Pointer(to=out).unsafe_bitcast[Vec4]()[]
    external_call["__webgpu_position", NoneType](p[0], p[1], p[2], p[3])
    _fields[True, B, -4, 1](out)


def raster[
    B: TrivialRegisterPassable, C: TrivialRegisterPassable, A: TrivialRegisterPassable, //,
    corner: def(Int, Int, A) thin -> B, colour: def(B, A) thin -> C,
](scene: A):
    """What the compiler prints as a vertex and a fragment shader."""
    if _is_vertex():
        _corner[corner](scene)
    else:
        var at: B
        __mlir_op.`lit.ownership.mark_initialized`(__get_mvalue_as_litref(at))
        comptime for i in range(4):
            Pointer(to=at).unsafe_bitcast[Float32]().unsafe_offset(i)[] = external_call["__webgpu_frag_coord", Float32](Int32(i))
        _fields[False, B, -4, 1](at)
        _give(colour(at, scene))


def shape[B: TrivialRegisterPassable, A: TrivialRegisterPassable, //, corner: def(Int, Int, A) thin -> B](scene: A):
    """`raster` of triangles without colours: only their depths are drawn, a light's view for shadows. The corners'
    function is the picture's own, and all of it that only colours needed is dropped."""
    if _is_vertex():
        _corner[corner](scene)


@always_inline
def grid(i: Int, across: Int) -> Vec2:
    """Corner `i` of a sheet of squares, `across` in a row and two triangles each: how many squares along the row it
    is, and which row. A sheet of `rows` has across * rows * 6 corners."""
    var k = i % 6  # A square's: 0 1 2, 2 1 3.
    var right = 1 if k == 1 or k == 4 or k == 5 else 0
    var on = 1 if k == 2 or k == 3 or k == 5 else 0
    return Vec2(Float32(i // 6 % across + right), Float32(i // 6 // across + on))


@always_inline
def discard():
    """This pixel is not drawn."""
    external_call["__webgpu_discard", NoneType]()


@always_inline
def is_front() -> Bool:
    """The pixel's triangle is seen from the side its corners go round against the clock."""
    return external_call["__webgpu_front_facing", UInt32]() != 0


@always_inline
def across(x: Float32) -> Float32:
    """How much `x` changes to the next pixel on the right."""
    return external_call["__webgpu_dpdx", Float32](x)


@always_inline
def down(x: Float32) -> Float32:
    """How much `x` changes to the next pixel below."""
    return external_call["__webgpu_dpdy", Float32](x)


struct Sampling:
    """How a texture is read between its pixels; the numbers are the printer's."""

    comptime smooth = 0
    comptime smooth_repeated = 1
    comptime nearest = 2
    comptime nearest_repeated = 3
    comptime slanted_repeated = 5  # As 1, sixteen samples along a slope.


@fieldwise_init
struct Texture(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """A picture a shader reads, with its smaller copies: 0 to 1 across and down."""

    comptime Handle = Pointer[UInt8, ImmUntrackedOrigin, address_space=AddressSpace(11)]
    var handle: Self.Handle

    @always_inline
    def sample[how: Int = Sampling.smooth_repeated](self, at: Vec2) -> Vec4:
        """In a fragment only: the copy whose pixels are as large as the screen's."""
        return external_call["__webgpu_sample", Vec4](self.handle, Int32(how), at[0], at[1])

    @always_inline
    def sample[how: Int = Sampling.smooth_repeated](self, at: Vec2, level: Float32) -> Vec4:
        return external_call["__webgpu_sample_level", Vec4](self.handle, Int32(how), at[0], at[1], level)

    @always_inline
    def pixel(self, x: Int, y: Int, level: Int = 0) -> Vec4:
        return external_call["__webgpu_texel", Vec4](self.handle, Int32(x), Int32(y), Int32(level))


@fieldwise_init
struct DepthTexture(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """The depths another pass drew: a light's view, for shadows."""

    comptime Handle = Pointer[UInt8, ImmUntrackedOrigin, address_space=AddressSpace(12)]
    var handle: Self.Handle

    @always_inline
    def lit(self, at: Vec2, depth: Float32) -> Float32:
        """How much of the four pixels around the point is no nearer than `depth`: 0 to 1."""
        return external_call["__webgpu_sample_compare", Float32](self.handle, Int32(4), at[0], at[1], depth)

    @always_inline
    def pixel(self, x: Int, y: Int) -> Float32:
        return external_call["__webgpu_texel", Float32](self.handle, Int32(x), Int32(y), Int32(0))
