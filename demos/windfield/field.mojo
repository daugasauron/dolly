"""A field of cut paper at the end of a day: what its kernels compute and its triangles draw.

Every strip of grass, pinwheel and crane is a few triangles made from its number: `sow` chooses the
strips in view each frame, and the corners' functions bend and turn them in the wind. Lengths are
metres, y is up, and depth is 1 near the eye and 0 at the horizon.
"""

from std.atomic import Atomic
from std.math import cos, floor, pi, sin, sqrt
from std.memory import bitcast
from tina.draw import DepthTexture, Texture, across, down, is_front
from tina.vectors import *

comptime Words = Pointer[UInt32, MutUntrackedOrigin]
comptime ReadWords = Pointer[UInt32, ImmUntrackedOrigin]

# --- numbers without pattern ------------------------------------------------------------------------


@always_inline
def mixed(x: UInt32) -> UInt32:
    var s = x * 747796405 + 2891336453
    var w = ((s >> ((s >> 28) + 4)) ^ s) * 277803737
    return (w >> 22) ^ w


@always_inline
def number(x: Int32, z: Int32, salt: UInt32) -> UInt32:
    return mixed(bitcast[DType.uint32](x) + mixed(bitcast[DType.uint32](z) + salt * 7919))


@always_inline
def unit(h: UInt32, part: Int) -> Float32:
    """One of four numbers from 0 to 1 in `h`."""
    return Float32((h >> UInt32(part * 8)) & 255) * (1.0 / 255)


@always_inline
def fraction(x: Float32) -> Float32:
    return x - floor(x)


@always_inline
def bumps(x: Float32, z: Float32) -> Float32:
    """Smooth noise, 0 to 1, a bump a metre."""
    var fx = floor(x)
    var fz = floor(z)
    var ix = Int32(fx)
    var iz = Int32(fz)
    var u = x - fx
    var v = z - fz
    u = u * u * (3 - 2 * u)
    v = v * v * (3 - 2 * v)
    var a = unit(number(ix, iz, 1), 0)
    var b = unit(number(ix + 1, iz, 1), 0)
    var c = unit(number(ix, iz + 1, 1), 0)
    var d = unit(number(ix + 1, iz + 1, 1), 0)
    return mix(mix(a, b, u), mix(c, d, u), v)


# --- the land and the wind ----------------------------------------------------------------------------


@always_inline
def land(x: Float32, z: Float32) -> Float32:
    """The ground's height."""
    return bumps(x * 0.021, z * 0.021) * 7 + bumps(x * 0.06 + 9, z * 0.06) * 1.7 - 4


def path_at(z: Float32) -> Float32:
    """Where the trodden path runs, as x: it winds away from the first look into the hills."""
    return 1.5 * sin(z * 0.16 + 0.4) + 5.5 * sin(z * 0.047) + z * 0.06


@always_inline
def trodden(x: Float32, z: Float32) -> Float32:
    """1 on the path, 0 in the grass."""
    return 1 - smoothstep(0.32, 0.95, abs(x - path_at(z)) + (bumps(x * 1.7, z * 1.7) - 0.5) * 0.5)


@always_inline
def wind(x: Float32, z: Float32, time: Float32) -> Vec2:
    """How hard the air leans on something at a place, x and z: slow gusts that cross the field, and flutter."""
    var gust = bumps(x * 0.045 - time * 0.55, z * 0.045 - time * 0.16)
    var small = bumps(x * 0.31 - time * 1.9, z * 0.31 - time * 0.7) - 0.5
    var push = 0.12 + 1.25 * gust * gust + small * 0.3
    return Vec2(push, push * 0.32 + small * 0.25)


@fieldwise_init
struct View(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """What every kernel and shader of a frame reads."""

    var field: ReadWords  # The wind made by hand: x and z for each square metre, FIELD a side, repeated.
    var camera: Mat4  # The world to the screen.
    var near_light: Mat4  # The world to the sun's two pictures of it: near and wide.
    var wide_light: Mat4
    var eye: Vec3
    var time: Float32
    var sun: Vec3  # Towards it.
    var step: Float32  # Seconds since the last frame.
    var right: Vec3
    var aspect: Float32
    var up: Vec3
    var fov: Float32  # The tangent of half the view's height.
    var forward: Vec3
    var light: UInt32  # Which picture is drawn: 0 the screen's, 1 and 2 the sun's.
    var pixel: Float32  # How wide a pixel is a metre away.
    var awake: UInt32  # A bit for each mill along the path.
    var landed: Float32  # How far the cranes have come down, 0 to 1.

    @always_inline
    def place(self, p: Vec3) -> Vec4:
        if self.light == 0:
            return self.camera.point(p)
        if self.light == 1:
            return self.near_light.point(p)
        return self.wide_light.point(p)

    @always_inline
    def air(self, x: Float32, z: Float32) -> Vec2:
        """The wind at a place: the evening's own, and the hand's."""
        return wind(x, z, self.time) + self.by_hand(x, z)

    @always_inline
    def by_hand(self, x: Float32, z: Float32) -> Vec2:
        var fx = floor(x)
        var fz = floor(z)
        var a = mix(self.cell(fx, fz), self.cell(fx + 1, fz), x - fx)
        var b = mix(self.cell(fx, fz + 1), self.cell(fx + 1, fz + 1), x - fx)
        return mix(a, b, z - fz)

    @always_inline
    def cell(self, x: Float32, z: Float32) -> Vec2:
        var at = self.field.unsafe_offset(((Int(z) & (FIELD - 1)) * FIELD + (Int(x) & (FIELD - 1))) * 2)
        return Vec2(bitcast[DType.float32](at.unsafe_offset(0)[]), bitcast[DType.float32](at.unsafe_offset(1)[]))


# --- the wind made by hand, and what it carries -----------------------------------------------------------

comptime FIELD = 128
comptime WHEELS = 700
comptime BESIDE = 14  # The first pinwheels stand along the path.
comptime ASLEEP = 10  # Of them, those the hand's wind wakes.
comptime WHEEL_WORDS = 3  # A pinwheel's angle, its speed, and how far open it is.
comptime SCRAPS = 24576
comptime SCRAP_WORDS = 8  # Where, how far turned, how fast, its number.


@fieldwise_init
struct Blowing(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var view: View
    var next: Words  # The field a moment later.
    var wheels: Words  # WHEEL_WORDS each.
    var scraps: Words
    var from_x: Float32  # The line the hand drew since the last frame.
    var from_z: Float32
    var to_x: Float32
    var to_z: Float32
    var push_x: Float32
    var push_z: Float32


@always_inline
def put(at: Words, x: Float32):
    at[] = bitcast[DType.uint32](x)


def blow(x: Int, y: Int, b: Blowing):
    """One square metre of the field: what the wind brought there, a little weaker, and what the hand adds."""
    var half = Int32(FIELD // 2)
    # The copy of this square that is nearest the eye.
    var ex = Int32(floor(b.view.eye.x))
    var ez = Int32(floor(b.view.eye.z))
    var px = Float32(ex + ((Int32(x) - ex + half) & Int32(FIELD - 1)) - half)
    var pz = Float32(ez + ((Int32(y) - ez + half) & Int32(FIELD - 1)) - half)
    var here = b.view.by_hand(px, pz)
    var come = b.view.by_hand(px - here[0] * b.view.step * 7, pz - here[1] * b.view.step * 7)
    var v = come * exp(-b.view.step * 0.75)
    var lx = b.to_x - b.from_x
    var lz = b.to_z - b.from_z
    var t = saturate(((px - b.from_x) * lx + (pz - b.from_z) * lz) / (lx * lx + lz * lz + 1e-4))
    var dx = px - b.from_x - lx * t
    var dz = pz - b.from_z - lz * t
    v += Vec2(b.push_x, b.push_z) * exp(-(dx * dx + dz * dz) * 0.12)
    var strong = sqrt(v[0] * v[0] + v[1] * v[1])
    v = v * (min(strong, Float32(2.6)) / max(strong, Float32(1e-4)))
    var out = b.next.unsafe_offset((y * FIELD + x) * 2)
    put(out.unsafe_offset(0), v[0])
    put(out.unsafe_offset(1), v[1])


@always_inline
def wheel_place(instance: Int, h: UInt32) -> Vec2:
    """Around a spiral, so that no pinwheel stands on another."""
    if instance < BESIDE:
        # Beside the path, now right, now left: the first before the opening view, some behind it.
        var z = -24.3 - Float32(instance if instance < 10 else 9 - instance) * 5.5
        return Vec2(path_at(z) + (Float32(1.15) if instance % 2 == 0 else Float32(-1.35)) * (1 + 0.3 * unit(h, 0)), z)
    var turn = Float32(instance) * 2.39996
    var far = 8 + 2.7 * sqrt(Float32(instance)) * (1 + 0.2 * unit(h, 0))
    return Vec2(cos(turn) * far + 3, sin(turn) * far - 12)


@always_inline
def wheel_height(instance: Int, h: UInt32) -> Float32:
    return 1.62 if instance == 0 else 1.15 + 0.7 * unit(h, 1)


def spin(x: Int, y: Int, b: Blowing):
    """A pinwheel gathers speed in the wind and loses it slowly. One asleep is a closed bud."""
    if x >= WHEELS:
        return
    var h = mixed(UInt32(x) * 97 + 5)
    var at = wheel_place(x, h)
    var air = b.view.air(at[0], at[1])
    var push = sqrt(air[0] * air[0] + air[1] * air[1])
    var state = b.wheels.unsafe_offset(x * WHEEL_WORDS)
    var open = bitcast[DType.float32](state.unsafe_offset(2)[])
    var wakes = x == 0 or x >= ASLEEP or (b.view.awake >> UInt32(x)) & 1 == 1
    open += ((Float32(1) if wakes else Float32(0)) - open) * min(b.view.step * 2.2, Float32(1))
    put(state.unsafe_offset(2), open)
    var speed = bitcast[DType.float32](state.unsafe_offset(1)[])
    var wanted = push * (4 + 3 * unit(h, 1)) * open
    speed += (wanted - speed) * min(b.view.step * (2.5 if wanted > speed else Float32(0.6)), Float32(1))
    put(state.unsafe_offset(1), speed)
    put(state, bitcast[DType.float32](state[]) + speed * b.view.step)


def carry(x: Int, y: Int, b: Blowing):
    """A scrap of paper: it lies in the grass until the hand's wind lifts it, then drifts and sinks."""
    var at = b.scraps.unsafe_offset(x * SCRAP_WORDS)
    var p = Vec3(
        bitcast[DType.float32](at.unsafe_offset(0)[]),
        bitcast[DType.float32](at.unsafe_offset(1)[]),
        bitcast[DType.float32](at.unsafe_offset(2)[]),
    )
    var turned = bitcast[DType.float32](at.unsafe_offset(3)[])
    var v = Vec3(
        bitcast[DType.float32](at.unsafe_offset(4)[]),
        bitcast[DType.float32](at.unsafe_offset(5)[]),
        bitcast[DType.float32](at.unsafe_offset(6)[]),
    )
    var h = mixed(UInt32(x) * 53 + 11)
    var step = b.view.step
    # Round the eye: who leaves on one side comes back on the other, lying down.
    comptime around = Float32(72)
    var rx = p.x - b.view.eye.x
    var rz = p.z - b.view.eye.z
    var wx = rx - around * floor(rx / around + 0.5)
    var wz = rz - around * floor(rz / around + 0.5)
    var moved = abs(wx - rx) + abs(wz - rz) > 1
    p.x = b.view.eye.x + wx
    p.z = b.view.eye.z + wz
    var ground = land(p.x, p.z) + 0.16 + 0.2 * unit(h, 0)
    if moved or at.unsafe_offset(7)[] == 0:
        p.y = ground
        v = Vec3(0, 0, 0)
    var hand = b.view.by_hand(p.x, p.z)
    var push = sqrt(hand[0] * hand[0] + hand[1] * hand[1])
    var air = wind(p.x, p.z, b.view.time)
    var high = p.y - ground
    var loose = high > 0.02 or push > 0.35 + 0.8 * unit(h, 1)
    if loose:
        var flutter = b.view.time * (2 + 3 * unit(h, 2)) + unit(h, 3) * 40
        var want = Vec3(
            hand[0] * 6.5 + air[0] * 1.6 + sin(flutter) * 0.7,
            push * (3.2 * unit(h, 0) + 0.8) * exp(-high * 0.11) - 0.75 - 0.4 * unit(h, 1) + sin(flutter * 1.7) * 0.35,
            hand[1] * 6.5 + air[1] * 1.6 + cos(flutter * 0.8) * 0.7,
        )
        v = v + (want - v) * min(step * 2.8, Float32(1))
        p = p + v * step
        turned += step * (1.5 + length(v) * 1.6)
        if p.y < ground:
            p.y = ground
            v = Vec3(0, 0, 0)
    else:
        p.y = ground
    put(at.unsafe_offset(0), p.x)
    put(at.unsafe_offset(1), p.y)
    put(at.unsafe_offset(2), p.z)
    put(at.unsafe_offset(3), turned)
    put(at.unsafe_offset(4), v.x)
    put(at.unsafe_offset(5), v.y)
    put(at.unsafe_offset(6), v.z)
    at.unsafe_offset(7)[] = 1


# --- which strips grow this frame ------------------------------------------------------------------------

comptime KINDS = 3  # Near, middle and far strips, of 7, 3 and 1 rows of corners below the tip.
comptime ROOM: UInt32 = 400_000  # The strips of one kind.
comptime STRIP_WORDS = 8
comptime DRAW_WORDS = 5  # An indexed indirect draw.


@always_inline
def rows(kind: Int) -> Int:
    return 7 if kind == 0 else (3 if kind == 1 else 1)


@always_inline
def one_of(k: Int, a: Float32, b: Float32, c: Float32) -> Float32:
    return a if k == 0 else (b if k == 1 else c)


@always_inline
def spacing(kind: Int) -> Float32:
    return one_of(kind, 0.045, 0.085, 0.24)


@always_inline
def reach(kind: Int) -> Float32:
    return one_of(kind, 9, 34, 150)


comptime LEAST = 1.25  # Pixels: a narrower strip would flicker.


@always_inline
def strip_width(h: UInt32, far: Float32) -> Float32:
    """Farther strips are wider and fewer: the field stays as full."""
    return (0.007 + 0.009 * unit(h, 1)) * (1 + max(far - 5, Float32(0)) * 0.09)


@fieldwise_init
struct Sowing(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var view: View
    var strips: Words  # STRIP_WORDS each: x, height, z, its number, its lean along x and z, its colour, its size.
    var draws: Words  # DRAW_WORDS a kind.
    var kind: UInt32
    var side: UInt32  # The cells across.


def sow(x: Int, y: Int, s: Sowing):
    """One cell of the field: its strip, if it is in view, goes on the list."""
    var kind = Int(s.kind)
    var step = spacing(kind)
    var half = Int32(s.side) // 2
    var cx = Int32(floor(s.view.eye.x / step)) + Int32(x) - half
    var cz = Int32(floor(s.view.eye.z / step)) + Int32(y) - half
    var h = number(cx, cz, UInt32(kind) + 11)
    var px = (Float32(cx) + unit(h, 0)) * step
    var pz = (Float32(cz) + unit(h, 1)) * step
    var dx = px - s.view.eye.x
    var dz = pz - s.view.eye.z
    var far = sqrt(dx * dx + dz * dz)
    var luck = unit(h, 2)
    # Each kind thins out where the next one begins.
    if far > reach(kind) * (0.72 + 0.28 * luck):
        return
    if kind > 0 and far < reach(kind - 1) * (0.72 + 0.28 * luck):
        return
    # Bare on the path, and in a few clearings.
    var growth = bumps(px * 0.11 + 5, pz * 0.11)
    var bare = trodden(px, pz)
    if growth < 0.16 + luck * 0.12 or bare > 0.25 + luck * 0.6:
        return
    var ground = land(px, pz)
    # In view, a strip's height and lean allowed for.
    var to = Vec3(dx, ground + 0.3 - s.view.eye.y, dz)
    var ahead = dot(to, s.view.forward)
    var room = 0.9 + ahead * s.view.fov
    if ahead < -0.9 or abs(dot(to, s.view.up)) > room * 1.12 or abs(dot(to, s.view.right)) > room * s.view.aspect * 1.05 + 0.6:
        return
    # Where a strip is drawn wider than it is, so many fewer grow.
    h = mixed(h)
    if unit(mixed(h), 0) * LEAST * s.view.pixel * far > strip_width(h, far):
        return
    var at = Atomic[UInt32].fetch_add(s.draws.unsafe_offset(kind * DRAW_WORDS + 1), UInt32(1))
    if at >= ROOM:
        return
    var strip = s.strips.unsafe_offset((Int(at) + kind * Int(ROOM)) * STRIP_WORDS)
    strip.unsafe_offset(0)[] = bitcast[DType.uint32](px)
    strip.unsafe_offset(1)[] = bitcast[DType.uint32](ground)
    strip.unsafe_offset(2)[] = bitcast[DType.uint32](pz)
    strip.unsafe_offset(3)[] = h
    # Its own bend, and the wind's.
    var turn = unit(h, 2) * 6.2832
    var bend = 0.18 + 0.5 * unit(h, 3)
    var air = s.view.air(px, pz)
    strip.unsafe_offset(4)[] = bitcast[DType.uint32](sin(turn) * bend + air[0] * 0.85)
    strip.unsafe_offset(5)[] = bitcast[DType.uint32](-cos(turn) * bend + air[1] * 0.85)
    strip.unsafe_offset(6)[] = packed(strip_colour(px, pz, h, air))
    # Waves of tall and short, and low beside the path.
    var wave = smoothstep(0.28, 0.72, bumps(px * 0.085, pz * 0.085 + 30))
    var tall = (0.30 + 0.42 * unit(h, 0) * unit(h, 0) + 0.2 * unit(h, 3)) * (0.42 + 1.15 * wave)
    strip.unsafe_offset(7)[] = bitcast[DType.uint32](tall * smoothstep(0.12, 0.36, growth + 0.08) * (1 - 0.65 * bare))


def ready(x: Int, y: Int, s: Sowing):
    """Before `sow`: the three draws of no strip."""
    if x < KINDS:
        var draw = s.draws.unsafe_offset(x * DRAW_WORDS)
        draw.unsafe_offset(0)[] = UInt32(3 * (2 * rows(x) - 1))
        draw.unsafe_offset(1)[] = 0
        draw.unsafe_offset(2)[] = 0
        draw.unsafe_offset(3)[] = 0
        draw.unsafe_offset(4)[] = 0


def trim(x: Int, y: Int, s: Sowing):
    """After `sow`: no more than there is room for."""
    if x < KINDS:
        var count = s.draws.unsafe_offset(x * DRAW_WORDS + 1)
        count[] = min(count[], ROOM)


# --- light on paper ------------------------------------------------------------------------------------


@fieldwise_init
struct Scene(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var view: View
    var strips: ReadWords
    var wheels: ReadWords
    var scraps: ReadWords
    var near_shadow: DepthTexture
    var wide_shadow: DepthTexture
    var fibres: Texture  # A sheet's grain: brightness, and its slope across and down.


@always_inline
def sky(ray: Vec3, sun: Vec3) -> Vec3:
    """The air's colour in a direction, without its clouds."""
    var up = max(ray.y, Float32(0))
    var near_sun = max(dot(ray, sun), Float32(0))
    var c = mix(Vec3(1.02, 0.62, 0.36), Vec3(0.80, 0.56, 0.45), smoothstep(0.0, 0.15, up))
    c = mix(c, Vec3(0.30, 0.42, 0.47), smoothstep(0.10, 0.42, up))
    c = mix(c, Vec3(0.07, 0.17, 0.26), smoothstep(0.35, 0.95, up))
    var glow = near_sun * near_sun
    glow = glow * glow
    var narrow = glow * glow * glow * glow
    return c + Vec3(0.70, 0.28, 0.07) * (glow * 0.32) + Vec3(1.0, 0.68, 0.32) * (narrow * narrow * 0.55)


@always_inline
def sunlit(world: Vec3, normal: Vec3, scene: Scene) -> Float32:
    """How much of the sun reaches a place: from its near picture where that has it, else the wide one."""
    var p = world + scene.view.sun * 0.03
    var a = scene.view.near_light.point(p)
    var u = Vec2(a[0] * 0.5 + 0.5, 0.5 - a[1] * 0.5)
    var edge = max(abs(a[0]), abs(a[1]))
    if edge < 0.96:
        comptime step = Float32(1.1 / 2048)
        return (
            scene.near_shadow.lit(u + Vec2(-step, -step * 0.4), a[2] + 0.0006)
            + scene.near_shadow.lit(u + Vec2(step * 0.4, -step), a[2] + 0.0006)
            + scene.near_shadow.lit(u + Vec2(step, step * 0.4), a[2] + 0.0006)
            + scene.near_shadow.lit(u + Vec2(-step * 0.4, step), a[2] + 0.0006)
        ) * 0.25
    var b = scene.view.wide_light.point(p)
    if max(abs(b[0]), abs(b[1])) > 0.98:
        return 1
    return scene.wide_shadow.lit(Vec2(b[0] * 0.5 + 0.5, 0.5 - b[1] * 0.5), b[2] + 0.0015)


@always_inline
def paper(
    sheet: Vec3, normal: Vec3, world: Vec3, grain: Vec2, through: Float32, shade: Float32, scene: Scene
) -> Vec3:
    """A sheet's colour in this light: what it throws back, what shines through it, and the air before it.
    `through` is how thin it is, `shade` how open to the sky."""
    var fibres = scene.fibres.sample(grain)
    var n = normalize(normal + Vec3(fibres[1] - 0.5, 0, fibres[2] - 0.5) * 0.5)
    var colour = sheet * (0.8 + 0.4 * fibres[0])
    var toward = scene.view.eye - world
    var far = length(toward)
    var eye = toward * (1 / far)
    var facing = dot(n, scene.view.sun)
    var light = sunlit(world, normal, scene)
    var warm = Vec3(2.15, 1.36, 0.74)
    var front = max(facing, Float32(0))
    # Light that came through is the sheet's colour twice over, and strongest against the sun.
    var against = max(-dot(eye, scene.view.sun), Float32(0))
    var back = max(-facing, Float32(0)) * through * (0.35 + 0.9 * against * against * against)
    var around = mix(Vec3(0.24, 0.19, 0.17), Vec3(0.26, 0.37, 0.50), n.y * 0.5 + 0.5) * shade
    # A soft sheen at a grazing look.
    var half = normalize(eye + scene.view.sun)
    var shine = max(dot(n, half), Float32(0))
    shine = shine * shine
    shine = shine * shine
    shine = shine * shine * 0.10
    var lit = colour * (warm * (front * light) + around) + colour * colour * warm * (back * light * 1.6) + warm * (shine * light)
    return haze(lit, -eye, far, scene.view.sun)


@always_inline
def haze(colour: Vec3, ray: Vec3, far: Float32, sun: Vec3) -> Vec3:
    var thick = 1 - exp(-far * 0.0034)
    return mix(colour, sky(Vec3(ray.x, abs(ray.y) * 0.5 + 0.02, ray.z), sun), thick)


# --- strips of grass --------------------------------------------------------------------------------------


@fieldwise_init
struct Sheet(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """Between a corner and its pixels, for every sheet of paper in the field."""

    var position: Vec4
    var world: Vec3
    var normal: Vec3
    var colour: Vec3
    var other: Vec3  # Its back's colour.
    var grain: Vec2
    var shade: Float32
    var through: Float32
    var crease: Float32  # Across a sheet with a fold: -1 and 1 its edges, 0 the fold. 9: it has none.


@always_inline
def strip_colour(x: Float32, z: Float32, h: UInt32, air: Vec2) -> Vec3:
    """Sheets of a few colours, sown in drifts. Bent far over they show their pale backs: gusts run over the field
    as bands of light."""
    var drift = bumps(x * 0.075 + 20, z * 0.075) * 0.8 + bumps(x * 0.022 + 3, z * 0.022) * 0.2
    var fine = bumps(x * 0.17, z * 0.17 + 8)
    var gold = Vec3(0.74, 0.43, 0.10)
    var straw = Vec3(0.83, 0.71, 0.46)
    var young = Vec3(0.34, 0.47, 0.15)
    var sage = Vec3(0.17, 0.34, 0.24)
    var deep = Vec3(0.05, 0.19, 0.22)
    var loose = (unit(h, 0) - 0.5) * 0.3
    var c = mix(sage, young, smoothstep(0.30, 0.48, drift + loose))
    c = mix(c, gold, smoothstep(0.54, 0.72, drift + loose))
    c = mix(c, deep, smoothstep(0.55, 0.85, fine) * (1 - smoothstep(0.5, 0.65, drift)))
    c = mix(c, straw, 0.8 if unit(h, 1) > 0.88 else Float32(0))
    c = c * (0.7 + 0.5 * unit(h, 2))
    var over = sqrt(air[0] * air[0] + air[1] * air[1])
    return mix(c, c * 0.45 + Vec3(0.46, 0.43, 0.30), smoothstep(0.45, 1.5, over) * 0.8)


@always_inline
def packed(c: Vec3) -> UInt32:
    return UInt32(saturate(c.x) * 255 + 0.5) | UInt32(saturate(c.y) * 255 + 0.5) << 8 | UInt32(saturate(c.z) * 255 + 0.5) << 16


@always_inline
def unpacked(c: UInt32) -> Vec3:
    return Vec3(unit(c, 0), unit(c, 1), unit(c, 2))


def strip[kind: Int](i: Int, instance: Int, scene: Scene) -> Sheet:
    """A strip of paper, one edge in the ground, bent by the wind: rows of two corners, and a tip cut slantwise."""
    var record = scene.strips.unsafe_offset((instance + kind * Int(ROOM)) * STRIP_WORDS)
    var root = Vec3(
        bitcast[DType.float32](record.unsafe_offset(0)[]),
        bitcast[DType.float32](record.unsafe_offset(1)[]),
        bitcast[DType.float32](record.unsafe_offset(2)[]),
    )
    var h = record.unsafe_offset(3)[]
    var lean = Vec3(bitcast[DType.float32](record.unsafe_offset(4)[]), 0, bitcast[DType.float32](record.unsafe_offset(5)[]))
    var colour = unpacked(record.unsafe_offset(6)[])
    var tall = bitcast[DType.float32](record.unsafe_offset(7)[])
    var row = i // 2
    var up = Float32(row) * (1.0 / Float32(rows(kind)))
    var edge = Float32(i & 1) * 2 - 1
    if i == 2 * rows(kind):
        edge = 0.8
    var far = length(root - scene.view.eye)
    var wide = max(strip_width(h, far), LEAST * scene.view.pixel * far)
    var turn = unit(h, 2) * 6.2832
    var face = Vec3(cos(turn), 0, sin(turn))
    var stand = 1 / sqrt(1 + (lean.x * lean.x + lean.z * lean.z) * 0.7)
    var tip = Vec3(lean.x * stand, stand, lean.z * stand) * tall
    # A curve that leaves the ground upright and ends along the lean.
    var middle = Vec3(0, tall * 0.55 * stand, 0) + tip * 0.12
    var spine = middle * (2 * up * (1 - up)) + tip * (up * up)
    var along = middle * (1 - up) + (tip - middle) * up
    var normal = normalize(cross(face, along))
    var p = root + spine + face * (edge * wide * 0.5 * (1 - 0.35 * up))
    return Sheet(
        scene.view.place(p), p, normal + face * (edge * 0.55), colour, colour * Vec3(1.12, 1.05, 0.9) + Vec3(0.03, 0.025, 0.02),
        Vec2(unit(h, 1) * 7 + edge * wide * 1.5, up * tall * 2.2), 0.10 + 0.90 * up * sqrt(up), 0.85,
        edge if kind == 0 else Float32(9),
    )


def sheet(at: Sheet, scene: Scene) -> Vec4:
    """A pixel of any sheet, seen from either side. A folded one is two planes, its cut edge pale."""
    var normal = at.normal
    var colour = at.colour
    var shade = at.shade
    if dot(normal, scene.view.eye - at.world) < 0:
        normal = -normal
        colour = at.other
    if at.crease < 2:
        var side = Float32(1) if at.crease > 0 else Float32(-1)
        shade *= 0.86 + 0.14 * side
        colour = mix(colour, Vec3(0.90, 0.84, 0.70), smoothstep(0.80, 0.92, abs(at.crease)) * 0.55)
        colour = colour * (1 - 0.35 * (1 - smoothstep(0.0, 0.16, abs(at.crease))))
    return paper(colour, normalize(normal), at.world, at.grain, at.through, shade, scene).with_w(1)


# --- pinwheels ----------------------------------------------------------------------------------------------

comptime WHEEL_CORNERS = 6 + 4 * 12  # A stick, and four vanes of four triangles.


def pinwheel(i: Int, instance: Int, scene: Scene) -> Sheet:
    """A square of paper cut and folded into four vanes on a stick; it turns as the wind blows."""
    var h = mixed(UInt32(instance) * 97 + 5)
    var place = wheel_place(instance, h)
    var x = place[0]
    var z = place[1]
    var tall = wheel_height(instance, h)
    var size = 0.60 if instance == 0 else 0.40 + 0.12 * unit(h, 0)
    var root = Vec3(x, land(x, z), z)
    var air = scene.view.air(x, z)
    var sway = Vec3(air[0], 0, air[1]) * 0.05
    var hub = root + Vec3(0, tall, 0) + sway
    # It faces the wind.
    var front = normalize(Vec3(-0.95 + 0.5 * (unit(h, 2) - 0.5), 0.12, -0.35 + 0.7 * (unit(h, 3) - 0.5)))
    var right = normalize(cross(Vec3(0, 1, 0), front))
    var above = cross(front, right)
    if i < 6:
        var corner = i if i < 3 else 6 - i  # 0 1 2, 3 2 1
        var end = root if corner < 2 else hub
        var p = end + right * (Float32(corner & 1) * 0.026 - 0.013) - front * 0.03
        return Sheet(scene.view.place(p), p, front, Vec3(0.62, 0.50, 0.36), Vec3(0.62, 0.50, 0.36), Vec2(0, 0), 0.6, 0, 9)
    var part = i - 6
    var vane = part // 12
    var corner = part % 12
    var angle = Float32(vane) * 1.5708 + bitcast[DType.float32](scene.wheels.unsafe_offset(instance * WHEEL_WORDS)[]) + unit(h, 1) * 6
    var c = cos(angle)
    var s = sin(angle)
    # In the wheel's own plane: the middle, the sheet's corner, the half of its edge, and the point folded to the middle.
    var u: Float32
    var v: Float32
    var w: Float32
    var k = corner % 3
    var triangle = corner // 3
    # Along the fold the paper rises in a curve: 0 flat, 1 folded.
    if triangle == 0:
        u = one_of(k, 0, 1, 0.56)
        v = one_of(k, 0, 0, 0.42)
        w = one_of(k, 0, 0, 0.10)
    elif triangle == 1:
        u = one_of(k, 1, 1, 0.56)
        v = one_of(k, 0, 0.52, 0.42)
        w = one_of(k, 0, 0.20, 0.10)
    elif triangle == 2:
        u = one_of(k, 1, 0.55, 0.56)
        v = one_of(k, 0.52, 0.60, 0.42)
        w = one_of(k, 0.20, 0.42, 0.10)
    else:
        u = one_of(k, 0.55, 0.02, 0.56)
        v = one_of(k, 0.60, 0.02, 0.42)
        w = one_of(k, 0.42, 0.36, 0.10)
    # Asleep, the vanes stand together before the stick.
    var asleep = 1 - bitcast[DType.float32](scene.wheels.unsafe_offset(instance * WHEEL_WORDS + 2)[])
    var spread = size * (1 - 0.78 * asleep)
    var pu = (u * c - v * s) * spread
    var pv = (u * s + v * c) * spread
    var p = hub + right * pu + above * pv + front * ((w + asleep * 0.9 * sqrt(u * u + v * v)) * size)
    var folded = Float32(triangle) * 0.33
    var radial = right * c + above * s
    var normal = normalize(front * (1 - folded * 0.7) - radial * (folded * 0.8) + (above * c - right * s) * (0.5 - folded))
    var red = Vec3(0.86, 0.17, 0.09)
    var cream = Vec3(0.94, 0.88, 0.74)
    var teal = Vec3(0.06, 0.40, 0.42)
    var yellow = Vec3(0.97, 0.72, 0.10)
    var outside = red if unit(h, 3) < 0.5 or instance == 0 else (teal if unit(h, 3) < 0.72 else yellow)
    # A bud glows slowly.
    outside = mix(outside, Vec3(1.0, 0.70, 0.16) * (1.4 + 0.5 * sin(scene.view.time * 2.4 + Float32(instance))), asleep)
    return Sheet(scene.view.place(p), p, normal, outside if triangle < 3 else cream, outside * 0.85 if triangle < 2 else cream, Vec2(u, v) * 0.5, 1, 0.75, 9)


# --- what shows the mills asleep ------------------------------------------------------------------------------

comptime STREAMER_CORNERS = 6 + 12 * 6


def streamer(i: Int, instance: Int, scene: Scene) -> Sheet:
    """A ribbon of bright paper high over a mill asleep; it goes as the mill wakes."""
    var h = mixed(UInt32(instance) * 97 + 5)
    var place = wheel_place(instance, h)
    var asleep = 1 - bitcast[DType.float32](scene.wheels.unsafe_offset(instance * WHEEL_WORDS + 2)[])
    var root = Vec3(place[0], land(place[0], place[1]), place[1])
    var top = root + Vec3(0, wheel_height(instance, h) + 1.9 * asleep, 0)
    var air = scene.view.air(place[0], place[1])
    var along = normalize(Vec3(air[0] + 0.15, 0, air[1] + 0.1))
    var aside = Vec3(-along.z, 0, along.x)
    if i < 6:
        var corner = i if i < 3 else 6 - i  # 0 1 2, 3 2 1
        var p = (root if corner < 2 else top) + scene.view.right * ((Float32(corner & 1) * 0.024 - 0.012) * asleep)
        return Sheet(scene.view.place(p), p, along, Vec3(0.62, 0.50, 0.36), Vec3(0.62, 0.50, 0.36), Vec2(0, 0), 0.8, 0, 9)
    var corner = (i - 6) % 6
    var s = Float32((i - 6) // 6 + (1 if corner == 1 or corner >= 3 and corner < 5 else 0)) * (1.0 / 12)
    var edge = Float32(1) if corner == 2 or corner >= 4 else Float32(-1)
    var phase = s * 8 - scene.view.time * 6 + Float32(instance)
    var p = top + (along * (s * 1.9) + aside * (sin(phase) * 0.16 * s) + Vec3(0, sin(phase * 0.8 + 1) * 0.13 * s - 0.35 * s * s + (edge - 1) * (0.085 - 0.05 * s), 0)) * asleep
    var normal = normalize(aside - along * (cos(phase) * 0.5))
    var c = Vec3(1.0, 0.66, 0.08) * (0.95 + 0.1 * sin(scene.view.time * 2.4 + Float32(instance)))
    return Sheet(scene.view.place(p), p, normal, c, c, Vec2(s * 2, edge * 0.1), 1, 0.9, 9)


# --- poppies --------------------------------------------------------------------------------------------------

comptime POPPIES = 270
comptime PETALS = 6
comptime POPPY_CORNERS = 12 + PETALS * 9  # A stalk of two pieces, and a bowl.


@always_inline
def bowl(k: Int, high: Int) -> Vec3:
    """A corner of the folded bowl: its foot, its waist, and its rim, whose points stand between the waist's."""
    if high == 0:
        return Vec3(0, 0, 0)
    var turn = (Float32(k) + (0.5 if high == 2 else Float32(0))) * (6.2832 / Float32(PETALS))
    var out = 0.72 if high == 1 else Float32(1.12)
    return Vec3(cos(turn) * out, 0.30 if high == 1 else Float32(0.95), sin(turn) * out)


def poppy(i: Int, instance: Int, scene: Scene) -> Sheet:
    """A small red bowl of folded paper on a thin stalk; they stand in groups beside the path."""
    var h = mixed(UInt32(instance) * 211 + 19)
    var g = mixed(h)
    var group = mixed(UInt32(instance // 9) * 389 + 7)
    var z = 1 - Float32(instance // 9) * 3.4 + (unit(h, 0) - 0.5) * 2.2
    var side = Float32(1) if unit(group, 0) > 0.45 else Float32(-1)
    var x = path_at(z) + side * (1.3 + 3.2 * unit(group, 1) + (unit(h, 1) - 0.5) * 1.5)
    var root = Vec3(x, land(x, z), z)
    var air = scene.view.air(x, z)
    var turn = unit(h, 2) * 6.2832
    var lean = Vec3(air[0] * 0.5 + cos(turn) * 0.16, 0, air[1] * 0.5 + sin(turn) * 0.16)
    var stand = 1 / sqrt(1 + dot(lean, lean))
    var tall = 0.72 + 0.34 * unit(h, 3)
    var head = root + (lean + Vec3(0, 1, 0)) * (stand * tall)
    if i < 12:
        var corner = i % 6
        corner = corner if corner < 3 else 6 - corner
        var up = Float32(i // 6 + corner // 2) * 0.5
        var far = length(root - scene.view.eye)
        var p = root + Vec3(0, up * stand * tall, 0) + lean * (up * up * stand * tall)
        p = p + scene.view.right * ((Float32(corner & 1) - 0.5) * max(Float32(0.009), LEAST * scene.view.pixel * far))
        var green = Vec3(0.16, 0.27, 0.10)
        return Sheet(scene.view.place(p), p, -scene.view.forward, green, green, Vec2(0, up), 0.4 + 0.6 * up, 0.5, 9)
    var petal = (i - 12) // 9
    var triangle = ((i - 12) % 9) // 3
    var k = (i - 12) % 3
    var a: Vec3
    var b: Vec3
    var c: Vec3
    var high: Int
    if triangle == 0:
        a = bowl(0, 0)
        b = bowl(petal, 1)
        c = bowl(petal + 1, 1)
        high = 0 if k == 0 else 1
    elif triangle == 1:
        a = bowl(petal, 1)
        b = bowl(petal, 2)
        c = bowl(petal + 1, 1)
        high = 2 if k == 1 else 1
    else:
        # Between two points the rim is cut lower.
        a = bowl(petal + 1, 1)
        b = bowl(petal, 2) * 0.93
        c = bowl(petal + 1, 2) * 0.93
        high = 1 if k == 0 else 2
    var above = normalize(lean * 0.7 + Vec3(0, 1, 0))
    var right = normalize(cross(above, Vec3(sin(turn), 0, cos(turn))))
    var front = cross(right, above)
    var size = 0.055 + 0.022 * unit(g, 0)
    var q = a if k == 0 else (b if k == 1 else c)
    var n = normalize(cross(b - a, c - a))
    var p = head + (right * q.x + above * q.y + front * q.z) * size
    # Dark within its foot, red to the rim.
    var red = Vec3(0.90, 0.13, 0.06) * (0.85 + 0.3 * unit(g, 1))
    var colour = Vec3(0.05, 0.02, 0.03) if high == 0 else red
    return Sheet(
        scene.view.place(p), p, right * n.x + above * n.y + front * n.z, colour, colour * Vec3(1.0, 0.9, 0.9), Vec2(q.x, q.z) * 0.2, 1, 0.9, 9,
    )


# --- cranes ---------------------------------------------------------------------------------------------------

comptime CRANE_CORNERS = 14 * 3


@always_inline
def seat(instance: Int, g: UInt32) -> Vec3:
    """Where a crane comes to rest: on a pinwheel, or on the path and in the grass beside it."""
    if instance < WHEELS:
        var h = mixed(UInt32(instance) * 97 + 5)
        var at = wheel_place(instance, h)
        return Vec3(at[0], land(at[0], at[1]) + wheel_height(instance, h) + (0.62 if instance == 0 else Float32(0.48)), at[1])
    var z = 6 - Float32(instance - WHEELS) * 0.115
    var aside = unit(g, 0) * 2 - 1
    aside = aside * abs(aside) * 8
    var x = path_at(z) + aside
    return Vec3(x, land(x, z) + 0.1 + 0.4 * smoothstep(0.4, 1.4, abs(aside)), z)


def crane(i: Int, instance: Int, scene: Scene) -> Sheet:
    """A folded crane in a flock that follows a long loop over the field, or at rest."""
    var h = mixed(UInt32(instance) * 131 + 77)
    var g = mixed(h)
    var flock = Float32(instance % 5)
    var t = scene.view.time * (0.045 + flock * 0.004) + flock * 1.26 - unit(h, 0) * 0.55
    var middle = crane_way(t, flock)
    var next = crane_way(t + 0.01, flock)
    var forward = normalize(next - middle)
    var rest = smoothstep(0, 1, scene.view.landed * 1.7 - unit(h, 0) * 0.7)
    var looks = unit(g, 2) * 6.28
    var right = normalize(cross(forward, Vec3(0, 1, 0)))
    var above = cross(right, forward)
    # Its place in the flock, drifting.
    var wander = scene.view.time * 0.35 + unit(h, 1) * 40
    var offset = (
        right * ((unit(g, 0) - 0.5) * 30 + sin(wander) * 1.8)
        + above * ((unit(g, 1) - 0.5) * 11 + cos(wander * 1.3) * 1.2)
        + forward * ((unit(g, 2) - 0.5) * 8)
    )
    var at = mix(middle + offset, seat(instance, g), rest)
    forward = normalize(mix(forward, Vec3(sin(looks), 0.02, cos(looks)), rest))
    right = normalize(cross(forward, Vec3(0, 1, 0)))
    above = cross(right, forward)
    var hand = scene.view.by_hand(at.x, at.z)
    var lifted = smoothstep(0.1, 1.6, sqrt(hand[0] * hand[0] + hand[1] * hand[1]))
    at.y += (9 - 5 * rest) * lifted  # They ride it.
    var calm = rest * (1 - smoothstep(0.02, 0.2, lifted))
    var size = mix(0.8 + 0.5 * unit(g, 3), 0.34 + 0.12 * unit(g, 3), rest)
    var beat = sin(scene.view.time * (5.5 + 2.5 * unit(h, 2)) + unit(h, 3) * 6.28)
    # How high the wings' ends are: folded up at rest.
    var tip = mix(beat * 0.75 + 0.25, 1.3 + 0.08 * beat, calm)
    # Corners: right, above, forward.
    var k = i % 3
    var triangle = i // 3
    var side = Float32(1) if triangle % 2 == 0 else Float32(-1)
    var q: Vec3
    var pair = triangle // 2
    if pair == 0:  # The wing's front.
        q = Vec3(0.05, 0.1, 0.25) if k == 0 else (Vec3(1.0, 0.1 + tip * 0.55, -0.02) if k == 1 else Vec3(0.45, 0.13 + tip * 0.2, -0.16))
    elif pair == 1:  # Its back.
        q = Vec3(0.05, 0.1, 0.25) if k == 0 else (Vec3(0.45, 0.13 + tip * 0.2, -0.16) if k == 1 else Vec3(0.05, 0.1, -0.3))
    elif pair == 2:  # The body's upper side.
        q = Vec3(0, 0.2, 0) if k == 0 else (Vec3(0.09, 0.02, 0) if k == 1 else Vec3(0, 0.02, 0.42))
    elif pair == 3:
        q = Vec3(0, 0.2, 0) if k == 0 else (Vec3(0, 0.02, -0.42) if k == 1 else Vec3(0.09, 0.02, 0))
    elif pair == 4:  # Below.
        q = Vec3(0, -0.14, 0) if k == 0 else (Vec3(0, 0.02, 0.42) if k == 1 else Vec3(0.09, 0.02, 0))
    elif pair == 5:  # Neck and beak.
        q = Vec3(0.03, 0.02, 0.36) if k == 0 else (Vec3(0, 0.34, 0.74) if k == 1 else Vec3(0, 0.28, 0.92))
    else:  # Tail.
        q = Vec3(0.035, 0.02, -0.34) if k == 0 else (Vec3(0, 0.30, -0.86) if k == 1 else Vec3(0, 0.0, -0.30))
    q.x *= side * (1 - 0.6 * calm if pair < 2 else Float32(1))
    var p = at + (right * q.x + above * q.y + forward * q.z) * size
    var normal = above + right * (side * (Float32(0.3) - tip * 0.5) if pair < 2 else side * Float32(1.6))
    var white = Vec3(0.93, 0.90, 0.84)
    var c = white if unit(h, 3) < 0.8 else Vec3(0.88, 0.22, 0.12)
    return Sheet(scene.view.place(p), p, normalize(normal), c, c * Vec3(1.0, 0.93, 0.82), Vec2(q.x, q.z) * 0.7, 1, 0.9, 9)


@always_inline
def crane_way(t: Float32, flock: Float32) -> Vec3:
    return Vec3(
        sin(t * 2 + flock) * 62 + cos(t * 3.1) * 14, 11 + flock * 2.5 + sin(t * 4.3 + flock) * 5, cos(t * 2.3 + flock * 0.7) * 48 - 34
    )


# --- scraps of paper --------------------------------------------------------------------------------------------


def scrap(i: Int, instance: Int, scene: Scene) -> Sheet:
    """A small square with a fold from corner to corner, tumbling."""
    var at = scene.scraps.unsafe_offset(instance * SCRAP_WORDS)
    var p = Vec3(
        bitcast[DType.float32](at.unsafe_offset(0)[]),
        bitcast[DType.float32](at.unsafe_offset(1)[]),
        bitcast[DType.float32](at.unsafe_offset(2)[]),
    )
    var turned = bitcast[DType.float32](at.unsafe_offset(3)[]) + Float32(instance % 628) * 0.1
    var h = mixed(UInt32(instance) * 53 + 11)
    var g = mixed(h)
    var a = turned * (0.6 + unit(g, 0))
    var right = Vec3(cos(a), sin(a) * 0.6, sin(a) * 0.8)
    var b = turned * (0.5 + unit(g, 1)) + 1
    var up = normalize(cross(right, Vec3(sin(b), cos(b), 0.3)))
    var front = cross(right, up)
    var half = i // 3
    var k = i % 3
    var side = Float32(1) if half == 0 else Float32(-1)
    var size = 0.022 + 0.026 * unit(g, 2)
    # The fold runs along `up`; each half stands off it.
    var corner = up * (Float32(1) if k == 0 else (Float32(-1) if k == 1 else Float32(0)))
    if k == 2:
        corner = right * (side * 0.85) + front * 0.5
    var q = p + corner * size
    var normal = normalize(front * 0.85 - right * (side * 0.5))
    var pick = unit(g, 3)
    var c = Vec3(0.92, 0.88, 0.78)
    c = mix(c, Vec3(0.84, 0.18, 0.09), Float32(1) if pick > 0.6 else Float32(0))
    c = mix(c, Vec3(0.95, 0.66, 0.12), Float32(1) if pick > 0.76 else Float32(0))
    c = mix(c, Vec3(0.08, 0.42, 0.44), Float32(1) if pick > 0.9 else Float32(0))
    return Sheet(scene.view.place(q), q, normal, c, c * Vec3(0.96, 0.94, 0.9), Vec2(corner.x, corner.y), 1, 0.8, 9)


# --- the ground and the sky ----------------------------------------------------------------------------------------

comptime GROUND = 360  # Squares a side.


def ground(i: Int, instance: Int, scene: Scene) -> Sheet:
    """A crumpled sheet, its squares small near the eye and large far away."""
    var square = i // 6
    var corner = i % 6
    var gx = square % GROUND + (1 if corner == 1 or corner == 4 or corner == 3 else 0)
    var gz = square // GROUND + (1 if corner == 2 or corner == 4 or corner == 5 else 0)
    if corner == 3:
        gz = square // GROUND
    elif corner == 5:
        gx = square % GROUND
    var u = Float32(gx) * (2.0 / Float32(GROUND)) - 1
    var v = Float32(gz) * (2.0 / Float32(GROUND)) - 1
    var x = floor(scene.view.eye.x) + u * (18 + 1100 * u * u * u * u)
    var z = floor(scene.view.eye.z) + v * (18 + 1100 * v * v * v * v)
    var p = Vec3(x, land(x, z), z)
    var far = length(p - scene.view.eye)
    # Bare paper below the strips; beyond them, the field's own colours.
    var low = mix(mix(Vec3(0.13, 0.11, 0.075), Vec3(0.50, 0.38, 0.24), trodden(x, z)), strip_colour(x, z, 0x80408080, wind(x, z, scene.view.time)) * 0.8, smoothstep(50, 140, far))
    return Sheet(scene.view.place(p), p, Vec3(0, 1, 0), low, low, Vec2(x, z) * 0.7, 0.75, 0, 9)


def ground_sheet(at: Sheet, scene: Scene) -> Vec4:
    """The ground's pixels: each triangle flat, as folded paper is."""
    var a = Vec3(across(at.world.x), across(at.world.y), across(at.world.z))
    var b = Vec3(down(at.world.x), down(at.world.y), down(at.world.z))
    var normal = normalize(cross(b, a))
    return paper(at.colour, normal, at.world, at.grain, 0, at.shade, scene).with_w(1)


@fieldwise_init
struct Backdrop(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var position: Vec4
    var ray: Vec3


def backdrop(i: Int, instance: Int, scene: Scene) -> Backdrop:
    """One triangle over the whole picture, behind everything."""
    var x = Float32((i << 1) & 2) * 2 - 1
    var y = Float32(i & 2) * 2 - 1
    var v = scene.view
    return Backdrop(Vec4(x, y, 0, 1), v.forward + v.right * (x * v.fov * v.aspect) + v.up * (y * v.fov))


@always_inline
def cut(edge: Float32, at: Float32, behind: Vec3, sheet: Vec3, rim: Vec3) -> Vec3:
    """A sheet whose upper edge is at `edge`, before what is behind it: its shadow there, and its bright cut."""
    var over = at - edge
    var c = behind * (1 - 0.20 * (1 - smoothstep(0.0, 0.022, over)))
    var inside = 1 - smoothstep(-0.0006, 0.0006, over)
    var body = sheet + rim * (1 - smoothstep(0.0, 0.0035, -over)) + sheet * (0.10 * (1 - smoothstep(0.0, 0.05, -over)))
    return mix(c, body, inside)


@always_inline
def round(x: Float32, z: Float32) -> Float32:
    """A cloud's rounded heap, 0 to 1."""
    var a = 2 * bumps(x, z) - 1
    return 1 - a * a


def clouds(at: Backdrop, scene: Scene) -> Vec4:
    """The sky: its air, the sun as a disc of paper, and sheets one before the other: three of cloud, four of mountains."""
    var ray = normalize(at.ray)
    var sun = scene.view.sun
    var c = sky(ray, sun)
    var toward = max(dot(ray, sun), Float32(0))
    c = mix(c, Vec3(2.6, 1.9, 1.05), smoothstep(0.99885, 0.99900, toward))
    var flat = 1 / sqrt(ray.x * ray.x + ray.z * ray.z + 1e-6)
    var x = ray.x * flat
    var z = ray.z * flat
    var high = ray.y * flat  # The height over the horizon, as a slope.
    var near = toward * toward * toward
    comptime for layer in range(3):
        comptime n = Float32(layer)
        var drift = scene.view.time * (0.0012 + 0.0007 * n) + n * 13
        var heap = round(x * 2.1 + drift, z * 2.1 + n) * 0.60 + round(x * 5.3 + drift * 1.6, z * 5.3) * 0.27 + round(x * 13 + drift, z * 13) * 0.13
        var gap = smoothstep(0.32, 0.72, bumps(x * 1.6 + drift + 31, z * 1.6 + n * 3))
        var edge = 0.30 - 0.085 * n + (heap - 0.55) * 0.26 * gap - (1 - gap) * 0.2
        var body = mix(Vec3(0.58, 0.44, 0.42), Vec3(0.98, 0.60, 0.36), near * 0.8 + 0.12 * n)
        c = cut(edge, high, c, mix(body, sky(Vec3(ray.x, 0.03, ray.z), sun), 0.25 + 0.15 * n), Vec3(0.55, 0.34, 0.18) * (0.35 + near))
    comptime for layer in range(4):
        comptime n = Float32(layer)
        var ridge = 1 - abs(2 * bumps(x * (3.0 + n) + n * 9, z * (3.0 + n) + 4) - 1)
        var teeth = 1 - abs(2 * bumps(x * (11 + 3 * n) + 7, z * (11 + 3 * n) + n) - 1)
        var edge = 0.028 + 0.012 * (3 - n) + ridge * ridge * (0.135 - 0.027 * n) + teeth * 0.020
        var air = sky(Vec3(ray.x, 0.02, ray.z), sun)
        var body = mix(air * 0.86, Vec3(0.09, 0.20, 0.26), 0.26 + 0.21 * n)
        c = cut(edge, high, c, body, Vec3(0.30, 0.18, 0.09) * (0.3 + near))
    return c.with_w(1)


# --- the finished picture -------------------------------------------------------------------------------------------


@fieldwise_init
struct Finish(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var picture: Texture  # The field's light, not yet a screen's colours.
    var wide: UInt32
    var high: UInt32


@fieldwise_init
struct Whole(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var position: Vec4


def whole(i: Int, instance: Int, f: Finish) -> Whole:
    return Whole(Vec4(Float32((i << 1) & 2) * 2 - 1, Float32(i & 2) * 2 - 1, 0, 1))


@always_inline
def film(x: Float32) -> Float32:
    """Light to a screen's brightness, the bright end bent over as film does it."""
    var a = max(x, Float32(0)) * 0.82
    var y = (a * (2.51 * a + 0.03)) / (a * (2.43 * a + 0.59) + 0.14)
    return sqrt(sqrt(saturate(y)) * saturate(y) * 0.5 + saturate(y) * 0.5) if y < 0.0031 else 1.055 * power(saturate(y)) - 0.055


@always_inline
def power(x: Float32) -> Float32:
    return exp2(log2(max(x, Float32(1e-6))) * (1 / 2.4))


def finished(at: Whole, f: Finish) -> Vec4:
    var w = Float32(f.wide)
    var hh = Float32(f.high)
    var u = Vec2(at.position[0] / w, at.position[1] / hh)
    var c = f.picture.pixel(Int(at.position[0]), Int(at.position[1]))
    # Light spilling from the bright parts.
    var spill = Vec3(0)
    comptime for k in range(12):
        # Golden turns; `cos` and `sin` of them are the driver's to fold.
        var turn = Float32(k) * 2.4
        comptime far = Float32(k + 1) * 0.0042
        var s = f.picture.sample[0](u + Vec2(cos(turn) * far, sin(turn) * far * 1.6), 0)
        spill += Vec3(max(s[0] - 1.0, Float32(0)), max(s[1] - 1.0, Float32(0)), max(s[2] - 1.0, Float32(0)))
    var light = Vec3(c[0], c[1], c[2]) + spill * 0.035
    var x = u[0] - 0.5
    var y = u[1] - 0.5
    light = light * (1 - 0.55 * (x * x + y * y))
    return Vec4(film(light.x), film(light.y), film(light.z), 1)


# --- words over it ---------------------------------------------------------------------------------------------------


@fieldwise_init
struct Label(ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    var words: Texture  # How far a letter covers each pixel, in its first number.
    var across: Float32  # The screen's size, and the words' place on it, in pixels.
    var down: Float32
    var left: Float32
    var top: Float32
    var wide: Float32
    var high: Float32
    var strength: Float32


def label(i: Int, instance: Int, l: Label) -> Whole:
    """The words' place and a margin around it."""
    var margin = l.left * 0.5
    var x = l.left - margin + (l.wide + 2 * margin if i % 2 == 1 else Float32(0))
    var y = l.top - margin + (l.high + 2 * margin if i == 2 or i >= 4 else Float32(0))
    if i == 3:
        y = l.top - margin
    elif i == 4:
        x = l.left - margin
    return Whole(Vec4(x / l.across * 2 - 1, 1 - y / l.down * 2, 0, 1))


def letters(at: Whole, l: Label) -> Vec4:
    """Yellow on a dark sheet."""
    var x = at.position[0] - l.left
    var y = at.position[1] - l.top
    var ink: Float32 = 0
    if x >= 0 and y >= 0 and x < l.wide and y < l.high:
        ink = l.words.pixel(Int(x), Int(y))[0]
    var c = mix(Vec3(0.055, 0.055, 0.06), Vec3(1.0, 0.80, 0.18), ink)
    return c.with_w((0.72 + 0.28 * ink) * l.strength)
