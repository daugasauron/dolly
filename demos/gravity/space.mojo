"""Points, directions and turns in the room: x to the right, y up, z toward the eye, a unit a pixel of
the screen where a window hangs at rest, so that a window there is shown pixel for pixel."""

from std.math import acos, cos, sin, sqrt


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
