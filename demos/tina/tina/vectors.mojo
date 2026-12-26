"""Points, directions, colours and the matrices that move them, for what a device draws (`tina.draw`)
and for the program beside it: the same functions on both."""

from std.math import atan, cos, sin, sqrt, tan
from std.sys import is_gpu, llvm_intrinsic

comptime Vec2 = SIMD[DType.float32, 2]
comptime Vec4 = SIMD[DType.float32, 4]


@fieldwise_init
struct Vec3(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var x: Float32
    var y: Float32
    var z: Float32

    @implicit
    def __init__(out self, all: Float32):
        self.x = all
        self.y = all
        self.z = all

    @always_inline
    def __add__(self, b: Self) -> Self:
        return Self(self.x + b.x, self.y + b.y, self.z + b.z)

    @always_inline
    def __sub__(self, b: Self) -> Self:
        return Self(self.x - b.x, self.y - b.y, self.z - b.z)

    @always_inline
    def __mul__(self, b: Self) -> Self:
        return Self(self.x * b.x, self.y * b.y, self.z * b.z)

    @always_inline
    def __mul__(self, b: Float32) -> Self:
        return Self(self.x * b, self.y * b, self.z * b)

    @always_inline
    def __truediv__(self, b: Float32) -> Self:
        return self * (1 / b)

    @always_inline
    def __neg__(self) -> Self:
        return Self(-self.x, -self.y, -self.z)

    @always_inline
    def __iadd__(mut self, b: Self):
        self = self + b

    @always_inline
    def with_w(self, w: Float32) -> Vec4:
        return Vec4(self.x, self.y, self.z, w)


@always_inline
def dot(a: Vec3, b: Vec3) -> Float32:
    return a.x * b.x + a.y * b.y + a.z * b.z


@always_inline
def cross(a: Vec3, b: Vec3) -> Vec3:
    return Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)


@always_inline
def length(a: Vec3) -> Float32:
    return sqrt(dot(a, a))


@always_inline
def normalize(a: Vec3) -> Vec3:
    return a * (1 / length(a))


@always_inline
def reflect(way: Vec3, normal: Vec3) -> Vec3:
    """Where a mirror sends what comes along `way`."""
    return way - normal * (2 * dot(way, normal))


@always_inline
def mix(a: Vec2, b: Vec2, t: Float32) -> Vec2:
    return a + (b - a) * t


@always_inline
def mix(a: Vec3, b: Vec3, t: Float32) -> Vec3:
    return a + (b - a) * t


@always_inline
def mix(a: Float32, b: Float32, t: Float32) -> Float32:
    return a + (b - a) * t


@always_inline
def saturate(x: Float32) -> Float32:
    return max(Float32(0), min(Float32(1), x))


@always_inline
def smoothstep(low: Float32, high: Float32, x: Float32) -> Float32:
    var t = saturate((x - low) / (high - low))
    return t * t * (3 - 2 * t)


@always_inline
def atan2(y: Float32, x: Float32) -> Float32:
    """The angle of (x, y), to a millionth of a turn, 0 for (0, 0): `std.math`'s is exact and takes a shader some
    hundred steps more."""
    var a = min(abs(x), abs(y)) / max(max(abs(x), abs(y)), Float32(1e-30))
    var s = a * a
    var r = ((((((-0.0040540580 * s + 0.0218612288) * s - 0.0559098861) * s + 0.0964200441) * s - 0.1390853351) * s + 0.1994653599) * s - 0.3332985605) * s * a + a
    r = 1.5707963 - r if abs(y) > abs(x) else r
    r = 3.1415927 - r if x < 0 else r
    return -r if y < 0 else r


@always_inline
def exp(x: Float32) -> Float32:
    """`std.math`'s, `exp2` and `log2` too, by the graphics card's own functions, whose last digits are each card's own:
    the standard library writes its steps into the shader at every call."""
    return llvm_intrinsic["llvm.exp", Float32, has_side_effect=False](x)


@always_inline
def exp2(x: Float32) -> Float32:
    return llvm_intrinsic["llvm.exp2", Float32, has_side_effect=False](x)


@always_inline
def log2(x: Float32) -> Float32:
    return llvm_intrinsic["llvm.log2", Float32, has_side_effect=False](x)


@always_inline
def grain(x: Float32, y: Float32) -> Float32:
    """0 to 1, as if thrown, the same for the same place."""
    var s = sin(x * 12.99 + y * 78.23) * 43758.5
    return abs(s - Float32(Int(s)))


@fieldwise_init
struct Mat4(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """Four rows: `m * p` is each row's product with the point."""

    var a: Vec4
    var b: Vec4
    var c: Vec4
    var d: Vec4

    @always_inline
    def __mul__(self, p: Vec4) -> Vec4:
        return Vec4(_row(self.a, p), _row(self.b, p), _row(self.c, p), _row(self.d, p))

    @always_inline
    def point(self, p: Vec3) -> Vec4:
        return self * p.with_w(1)

    def __mul__(self, m: Self) -> Self:
        """First `m`, then this."""
        return Self(_combine(self.a, m), _combine(self.b, m), _combine(self.c, m), _combine(self.d, m))

    @staticmethod
    def look(eye: Vec3, at: Vec3) -> Self:
        """The world as seen from `eye`: x to the right, y up, z towards the viewer."""
        var back = normalize(eye - at)
        var right = normalize(cross(Vec3(0, 1, 0), back))
        var up = cross(back, right)
        return Self(right.with_w(-dot(right, eye)), up.with_w(-dot(up, eye)), back.with_w(-dot(back, eye)), Vec4(0, 0, 0, 1))

    @staticmethod
    def perspective(fov: Float32, aspect: Float32, near: Float32) -> Self:
        """Depth 1 at `near` and 0 at infinity, which spreads a float's precision over the distance."""
        var f = 1 / tan(fov / 2)
        return Self(Vec4(f / aspect, 0, 0, 0), Vec4(0, f, 0, 0), Vec4(0, 0, 0, near), Vec4(0, 0, -1, 0))

    @staticmethod
    def orthographic(half_width: Float32, half_height: Float32, near: Float32, far: Float32) -> Self:
        """Depth 1 at `near`, 0 at `far`."""
        var k = 1 / (far - near)
        return Self(Vec4(1 / half_width, 0, 0, 0), Vec4(0, 1 / half_height, 0, 0), Vec4(0, 0, k, far * k), Vec4(0, 0, 0, 1))


@fieldwise_init
struct Camera(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """An eye and what it sees, for a scene."""

    var view: Mat4
    var eye: Vec3

    @staticmethod
    def around(at: Vec3, away: Float32, turned: Float32, lifted: Float32, shape: Float32) -> Self:
        """It looks at `at` from a distance, gone round it by `turned` and up by `lifted`, both angles, on a picture of
        that `shape` (`Stage.shape`): an upright one shows as much from side to side as a square one, and more above
        and below."""
        var eye = at + Vec3(sin(-turned) * cos(lifted), sin(lifted), cos(turned) * cos(lifted)) * away
        return Self(Mat4.perspective(0.8 if shape >= 1 else 2 * atan(tan(Float32(0.4)) / shape), shape, 0.1) * Mat4.look(eye, at), eye)

    @always_inline
    def point(self, p: Vec3) -> Vec4:
        """Where on the screen the point is."""
        return self.view.point(p)


@always_inline
def _row(a: Vec4, p: Vec4) -> Float32:
    return a[0] * p[0] + a[1] * p[1] + a[2] * p[2] + a[3] * p[3]


def _combine(row: Vec4, m: Mat4) -> Vec4:
    return m.a * row[0] + m.b * row[1] + m.c * row[2] + m.d * row[3]
