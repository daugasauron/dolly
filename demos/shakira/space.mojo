"""Points, directions and turns in the room: x to the right, y up, z toward the eye, a unit a pixel of
the screen where a window hangs at rest, so that a window there is shown pixel for pixel."""

from std.math import acos, cos, sin, sqrt
from std.sys.intrinsics import llvm_intrinsic


@fieldwise_init
struct Vec(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """A point, a direction or a light's red, green and blue: three numbers of their own, not a SIMD
    value, which a WebGPU kernel cannot hold."""

    var x: Float32
    var y: Float32
    var z: Float32

    @always_inline
    def __getitem__(self, at: Int) -> Float32:
        return self.x if at == 0 else (self.y if at == 1 else self.z)

    @always_inline
    def __setitem__(mut self, at: Int, value: Float32):
        if at == 0:
            self.x = value
        elif at == 1:
            self.y = value
        else:
            self.z = value

    @always_inline
    def __add__(self, o: Self) -> Self:
        return Self(self.x + o.x, self.y + o.y, self.z + o.z)

    @always_inline
    def __sub__(self, o: Self) -> Self:
        return Self(self.x - o.x, self.y - o.y, self.z - o.z)

    @always_inline
    def __mul__(self, o: Self) -> Self:
        return Self(self.x * o.x, self.y * o.y, self.z * o.z)

    @always_inline
    def __mul__(self, by: Float32) -> Self:
        return Self(self.x * by, self.y * by, self.z * by)

    @always_inline
    def __neg__(self) -> Self:
        return Self(-self.x, -self.y, -self.z)

    @always_inline
    def __iadd__(mut self, o: Self):
        self = self + o

    @always_inline
    def __isub__(mut self, o: Self):
        self = self - o


@always_inline
def exp(x: Float32) -> Float32:
    """The card's own: the library's writes a polynomial into the kernel at each place."""
    return llvm_intrinsic["llvm.exp", Float32](x)


@always_inline
def log2(x: Float32) -> Float32:
    return llvm_intrinsic["llvm.log2", Float32](x)


@always_inline
def atan(x: Float32) -> Float32:
    """To 0.001, short for the same reason."""
    var a = abs(x)
    var t = min(a, 1 / max(a, Float32(1e-6)))
    var s = t * t
    var angle = ((-0.0464964749 * s + 0.15931422) * s - 0.327622764) * s * t + t
    if a > 1:
        angle = 1.57079637 - angle
    return angle if x >= 0 else -angle


@always_inline
def vec(x: Float32, y: Float32, z: Float32) -> Vec:
    return Vec(x, y, z)


@always_inline
def dot(a: Vec, b: Vec) -> Float32:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


@always_inline
def cross(a: Vec, b: Vec) -> Vec:
    return vec(a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


@always_inline
def length(a: Vec) -> Float32:
    return sqrt(dot(a, a))


@always_inline
def unit(a: Vec) -> Vec:
    return a * (1 / max(length(a), Float32(1e-6)))


@fieldwise_init
struct Turn(Copyable, Movable, TrivialRegisterPassable):
    """A rotation: a unit quaternion."""

    var x: Float32
    var y: Float32
    var z: Float32
    var w: Float32

    @staticmethod
    def none() -> Self:
        return Self(0, 0, 0, 1)

    @staticmethod
    def about(axis: Vec, angle: Float32) -> Self:
        var s = sin(angle / 2)
        return Self(axis[0] * s, axis[1] * s, axis[2] * s, cos(angle / 2))

    @staticmethod
    def of(yaw: Float32, pitch: Float32, roll: Float32 = 0) -> Self:
        """Turned about the vertical, then tilted about its own horizontal, then rolled."""
        return Self.about(vec(0, 1, 0), yaw) * Self.about(vec(1, 0, 0), pitch) * Self.about(vec(0, 0, 1), roll)

    @staticmethod
    def with_axes(right: Vec, up: Vec) -> Self:
        """The turn that has x along RIGHT and y along UP."""
        var back = cross(right, up)
        var w = right[0] + up[1] + back[2]
        if w > 0:
            var s = sqrt(w + 1) * 2
            return Self((up[2] - back[1]) / s, (back[0] - right[2]) / s, (right[1] - up[0]) / s, s / 4).whole()
        if right[0] > up[1] and right[0] > back[2]:
            var s = sqrt(1 + right[0] - up[1] - back[2]) * 2
            return Self(s / 4, (up[0] + right[1]) / s, (back[0] + right[2]) / s, (up[2] - back[1]) / s).whole()
        if up[1] > back[2]:
            var s = sqrt(1 + up[1] - right[0] - back[2]) * 2
            return Self((up[0] + right[1]) / s, s / 4, (back[1] + up[2]) / s, (back[0] - right[2]) / s).whole()
        var s = sqrt(1 + back[2] - right[0] - up[1]) * 2
        return Self((back[0] + right[2]) / s, (back[1] + up[2]) / s, s / 4, (right[1] - up[0]) / s).whole()

    def __mul__(self, o: Self) -> Self:
        return Self(
            self.w * o.x + self.x * o.w + self.y * o.z - self.z * o.y,
            self.w * o.y - self.x * o.z + self.y * o.w + self.z * o.x,
            self.w * o.z + self.x * o.y - self.y * o.x + self.z * o.w,
            self.w * o.w - self.x * o.x - self.y * o.y - self.z * o.z,
        )

    def back(self) -> Self:
        return Self(-self.x, -self.y, -self.z, self.w)

    def of_vec(self, v: Vec) -> Vec:
        var q = vec(self.x, self.y, self.z)
        var t = cross(q, v) * 2
        return v + t * self.w + cross(q, t)

    def whole(self) -> Self:
        """Its length made one again."""
        var n = 1 / max(sqrt(self.x * self.x + self.y * self.y + self.z * self.z + self.w * self.w), Float32(1e-6))
        return Self(self.x * n, self.y * n, self.z * n, self.w * n)

    def toward(self, target: Self) -> Vec:
        """The turn from this one to the target, the short way, as an axis times its angle."""
        var d = target * self.back()
        if d.w < 0:
            d = Self(-d.x, -d.y, -d.z, -d.w)
        var axis = vec(d.x, d.y, d.z)
        var s = length(axis)
        if s < 1e-5:
            return axis * 2
        return axis * (2 * acos(min(d.w, Float32(1))) / s)
