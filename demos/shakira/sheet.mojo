"""The scene as the kernel reads it and the one question everything asks of it: where a ray meets a
window. A window is a sheet, flat or bent: heights over its plane at GRID_X by GRID_Y points, between
them a smooth surface (a quadratic B-spline). The picture is drawn with `hit`, and a finger is found
on the sheet with `hit`, so what is under the finger is what answers it, through any bend.

The scene's words, floats but where said: HEAD for the eye and the room, then SHEET a window, then
the heights of the bent ones."""

from std.math import floor, tan
from std.memory import bitcast

from space import Vec, cross, dot, length, vec
from tina.device import ReadWords

comptime LENS: Float32 = 0.72  # The view's height as an angle.
comptime HEAD = 56
comptime SHEET = 40
comptime GRID_X = 25
comptime GRID_Y = 17
comptime SHEETS = 40  # Drawn at once at most.
comptime NOWHERE: Float32 = 1e9

# The head's words.
comptime EYE = 0  # The eye's place, then its right, up and forward, four words each.
comptime ACROSS = 3  # Where the eye is before the screen, from its middle: pixels to the right and up.
comptime RISE = 7
comptime DAY = 11  # 0 the night with its moon, 1 the evening with its sun.
comptime WIDTH = 16
comptime HEIGHT = 17
comptime COUNT = 18
comptime FOCAL = 19  # Pixels.
comptime FOCUS = 20  # The distance that is sharp.
comptime APERTURE = 21  # How fast it blurs beside that.
comptime FLOOR = 22  # The floor's height.
comptime TIME = 23  # Seconds.
comptime LAMP = 24  # The lamp's place across.
comptime HERE = 27  # The room the eye's place is told from, its number in the house (integers to HOUSED).
comptime DEPTH = 26  # 0 a flat desktop, 1 the room.
comptime COARSE = 25  # Pixels a side of the screen for one of what is behind the windows.

comptime SIDES = 28  # The room's walls, from its middle: how far to the left and right,
comptime FRONT = 29  # its far wall's z, open to the night,
comptime REAR = 30  # the z of the one behind the seat,
comptime ROOF = 31  # and the ceiling's height.

comptime COLUMNS = 32  # The house: so many rooms side by side,
comptime FLOORS = 33  # and so many over each other, the first at the water.
comptime HOUSED = 34  # 1: the eye is outside, before the house, which is cut open there.
comptime POINTED = 35  # The room under the pointer, or the one last left.

# A sheet's words.
# The house as a model of itself in each of its rooms.
comptime MODEL = 36  # The middle of its foot, told from the room's middle;
comptime SMALL = 39  # its size to the house's, 0: there is none;
comptime TURNED = 40  # how it is turned: the cosine and the sine of that.
comptime LIGHTS = 42  # Two lights: a place and a size, 0: none. Where the eye is in the model, and where a hand in the model is in the room.
comptime NESTED = 50  # The model again, as MODEL to TURNED: how it stands in the rooms of the model.
comptime CENTRE = 0  # Of its pixels, the title's strip left out; then its x (right), y (up) and normal.
comptime HALF_W = 16
comptime HALF_H = 17
comptime STRIP = 18  # The title's strip over it, its height.
comptime LIT = 19  # 1 the one that has the keys.
comptime PIXELS = 20  # A word's place in the pixels: its picture, with its halves after it (integers to LABEL_H).
comptime WIDE = 21
comptime HIGH = 22
comptime LEVELS = 23
comptime LABEL = 24
comptime LABEL_W = 25
comptime LABEL_H = 26
comptime LABEL_LEVELS = 5  # A strip and its halves, one after the other.
comptime HEIGHTS = 27  # A word's place in the scene, 0 for a flat one.
comptime LOWEST = 28
comptime HIGHEST = 29
comptime GLOW = 30  # A word's place in the pixels: its picture's last half, one pixel, its mean colour.
comptime SEEN = 33  # 0 not there, 1 wholly.
comptime MATERIAL = 34
comptime ROOM = 37  # The room it hangs in; OUTSIDE where a hand carries it before the house.
comptime SCALE = 35  # A pixel of its picture's in the room.

comptime PAPER = 0
comptime GLASS = 1
comptime OBJECT = 2  # No sheet: a thing drawn for the eye where it is, nothing where its picture is clear.

comptime SHARDED = 4  # In pieces: SHARDS of them, SHARD words each, where HEIGHTS says: a seed, a place, a right and an up.
comptime SHARDS = 24
comptime SHARD = 12
comptime REACH = 39  # A broken one's: how far its pieces are from CENTRE.
comptime OUTSIDE = 99


@fieldwise_init
struct Walls(Copyable, Movable):
    var sides: Float32
    var front: Float32
    var rear: Float32
    var roof: Float32


def walls_of(width: Int, height: Int) -> Walls:
    """The room about a screen's windows, in the screen's pixels: the front one hangs at 0, 0, 0."""
    var h = Float32(height)
    var seat = h / 2 / tan(LENS / 2)
    return Walls(max(h * 0.95, Float32(width) * 1.02), -h * 2.4, seat * 2 + h * 2.4, h * 1.32)


comptime CUT: Float32 = 1.75  # Where the house is cut open, before the front window, in screens' heights.
comptime WALL: Float32 = 0.075  # A wall between two rooms, and a floor between two others, the same measure.
comptime PLINTH: Float32 = 0.09  # The lowest floor over the water.


@always_inline
def number(scene: ReadWords, at: Int) -> Float32:
    return bitcast[DType.float32](scene.unsafe_offset(at)[])


@always_inline
def whole(scene: ReadWords, at: Int) -> Int:
    return Int(scene.unsafe_offset(at)[])


@always_inline
def vector(scene: ReadWords, at: Int) -> Vec:
    return vec(number(scene, at), number(scene, at + 1), number(scene, at + 2))


@always_inline
def _spline(t: Float32) -> Vec:
    """The weights of three points around one at T (-0.5 to 0.5) of the middle one."""
    return vec(0.5 * (0.5 - t) * (0.5 - t), 0.75 - t * t, 0.5 * (0.5 + t) * (0.5 + t))


@always_inline
def height(scene: ReadWords, sheet: Int, x: Float32, y: Float32) -> Vec:
    """The sheet's height over its plane at X, Y of its own (from its middle, y up), and how it rises
    along x and along y."""
    var heights = whole(scene, sheet + HEIGHTS)
    if heights == 0:
        return vec(0, 0, 0)
    var cell_x = 2 * number(scene, sheet + HALF_W) / Float32(GRID_X - 1)
    var cell_y = 2 * number(scene, sheet + HALF_H) / Float32(GRID_Y - 1)
    var gx = (x / cell_x + Float32(GRID_X - 1) / 2).clamp(0, Float32(GRID_X - 1))
    var gy = (Float32(GRID_Y - 1) / 2 - y / cell_y).clamp(0, Float32(GRID_Y - 1))
    var ix = Int(floor(gx + 0.5))
    var iy = Int(floor(gy + 0.5))
    var tx = gx - Float32(ix)
    var ty = gy - Float32(iy)
    var wx = _spline(tx)
    var wy = _spline(ty)
    var sx = vec(tx - 0.5, -2 * tx, tx + 0.5)
    var sy = vec(ty - 0.5, -2 * ty, ty + 0.5)
    var h: Float32 = 0
    var along_x: Float32 = 0
    var along_y: Float32 = 0
    comptime for j in range(3):
        var row = max(0, min(GRID_Y - 1, iy + j - 1)) * GRID_X + heights
        var a = number(scene, row + max(0, ix - 1))
        var b = number(scene, row + ix)
        var c = number(scene, row + min(GRID_X - 1, ix + 1))
        var across = a * wx[0] + b * wx[1] + c * wx[2]
        h += across * wy[j]
        along_y += across * sy[j]
        along_x += (a * sx[0] + b * sx[1] + c * sx[2]) * wy[j]
    return vec(h, along_x / cell_x, -along_y / cell_y)


@fieldwise_init
struct Hit(Copyable, Movable, TrivialRegisterPassable):
    """Where a ray meets a sheet: how far along the ray (NOWHERE: it does not), and the point in the
    sheet's own measure from its middle, y up."""

    var far: Float32
    var x: Float32
    var y: Float32
    var shard: Int  # Its piece's words, 0 where it is whole.


@always_inline
def _pieces(scene: ReadWords, sheet: Int, eye: Vec, ray: Vec) -> Hit:
    """Where the ray meets the nearest of a broken sheet's pieces."""
    var met = Hit(NOWHERE, 0, 0, 0)
    var first = whole(scene, sheet + HEIGHTS)
    for n in range(SHARDS):
        var shard = first + n * SHARD
        var right = vector(scene, shard + 6)
        var up = vector(scene, shard + 9)
        var normal = cross(right, up)
        var out = vector(scene, shard + 3) - eye
        var down = dot(ray, normal)
        if abs(down) < 1e-4:
            continue
        var far = dot(out, normal) / down
        if far < 1 or far > met.far:
            continue
        var at = ray * far - out
        var seed = vector(scene, shard)
        var x = seed[0] + dot(at, right)
        var y = seed[1] + dot(at, up)
        if abs(x) > number(scene, sheet + HALF_W) or y < -number(scene, sheet + HALF_H) or y > number(scene, sheet + HALF_H) + number(scene, sheet + STRIP):
            continue
        # Its own piece is where no other seed is nearer.
        var own = (x - seed[0]) * (x - seed[0]) + (y - seed[1]) * (y - seed[1])
        var mine = True
        for m in range(SHARDS):
            var other = vector(scene, first + m * SHARD)
            if (x - other[0]) * (x - other[0]) + (y - other[1]) * (y - other[1]) < own:
                mine = False
                break
        if mine:
            met = Hit(far, x, y, shard)
    return met


@always_inline
def border(scene: ReadWords, sheet: Int, shard: Int, x: Float32, y: Float32) -> Float32:
    """How far X, Y is from the edge of its piece."""
    var first = whole(scene, sheet + HEIGHTS)
    var seed = vector(scene, shard)
    var least = NOWHERE
    for m in range(SHARDS):
        var other = vector(scene, first + m * SHARD)
        var across = other - seed
        var wide = length(across)
        if wide > 0.01:
            var half = seed + across * 0.5
            least = min(least, ((half[0] - x) * across[0] + (half[1] - y) * across[1]) / wide)
    return least


@always_inline
def hit[close: Bool = True](scene: ReadWords, sheet: Int, eye: Vec, ray: Vec, margin: Float32) -> Hit:
    """Where the ray from EYE meets the sheet or the MARGIN around it. Not CLOSE: in the floor, where a bent sheet is as good as
    a flat one and a broken one's pieces are not missed."""
    var none = Hit(NOWHERE, 0, 0, 0)
    if whole(scene, sheet + MATERIAL) == SHARDED:
        comptime if close:
            return _pieces(scene, sheet, eye, ray)
        else:
            return none
    var from_centre = eye - vector(scene, sheet + CENTRE)
    var axis_x = vector(scene, sheet + CENTRE + 4)
    var axis_y = vector(scene, sheet + CENTRE + 8)
    var normal = vector(scene, sheet + CENTRE + 12)
    var o = vec(dot(from_centre, axis_x), dot(from_centre, axis_y), dot(from_centre, normal))
    var d = vec(dot(ray, axis_x), dot(ray, axis_y), dot(ray, normal))
    var right = number(scene, sheet + HALF_W) + margin
    var low = -number(scene, sheet + HALF_H) - margin
    var high = number(scene, sheet + HALF_H) + number(scene, sheet + STRIP) + margin
    if abs(d[2]) < 1e-5:
        d[2] = 1e-5
    var far: Float32
    if not close or whole(scene, sheet + HEIGHTS) == 0:
        far = -o[2] / d[2]
    else:
        # Between the lowest and the highest of its heights, and within its sides, the ray is walked.
        var a = (number(scene, sheet + HIGHEST) - o[2]) / d[2]
        var b = (number(scene, sheet + LOWEST) - o[2]) / d[2]
        var near = max(min(a, b), Float32(1))
        var last = max(a, b)
        if abs(d[0]) > 1e-5:
            a = (right - o[0]) / d[0]
            b = (-right - o[0]) / d[0]
            near = max(near, min(a, b))
            last = min(last, max(a, b))
        if abs(d[1]) > 1e-5:
            a = (high - o[1]) / d[1]
            b = (low - o[1]) / d[1]
            near = max(near, min(a, b))
            last = min(last, max(a, b))
        if near >= last:
            return none
        comptime WALK = 9
        var step = (last - near) / Float32(WALK)
        var t0 = near
        var f0 = o[2] + d[2] * t0 - height(scene, sheet, o[0] + d[0] * t0, o[1] + d[1] * t0)[0]
        far = NOWHERE
        for _ in range(WALK):
            var t1 = t0 + step
            var f1 = o[2] + d[2] * t1 - height(scene, sheet, o[0] + d[0] * t1, o[1] + d[1] * t1)[0]
            if (f0 <= 0) != (f1 <= 0) or abs(f1) < 1e-3:
                # Crossed: closer by the straight line between the two, three times.
                for _ in range(3):
                    var t = t0 + (t1 - t0) * (f0 / (f0 - f1)) if abs(f0 - f1) > 1e-6 else t1
                    var f = o[2] + d[2] * t - height(scene, sheet, o[0] + d[0] * t, o[1] + d[1] * t)[0]
                    if (f <= 0) == (f0 <= 0):
                        t0 = t
                        f0 = f
                    else:
                        t1 = t
                        f1 = f
                    far = t
                break
            t0 = t1
            f0 = f1
    if far < 1 or far >= NOWHERE:
        return none
    var x = o[0] + d[0] * far
    var y = o[1] + d[1] * far
    if abs(x) > right or y < low or y > high:
        return none
    return Hit(far, x, y, 0)


comptime TO_ROOM = 0  # What a ray from before the house comes to: a room, through where the house is cut open,
comptime TO_WALL = 1  # a wall or a floor, cut through,
comptime TO_SKY = 2  # nothing, beside the house,
comptime TO_WATER = 3  # or the water before it.
comptime TO_SHELL = 4  # The model's sides, its roof and its back: AT is the way they face, LIP how near their edge is.


@fieldwise_init
struct Arrival(Copyable, Movable, TrivialRegisterPassable):
    """Where a ray enters the house, AT a point told from ROOM's own middle; or what else it comes to."""

    var kind: Int
    var far: Float32
    var room: Int
    var at: Vec
    var lip: Float32  # From the nearest room's edge, on the cut.


@always_inline
def arrive(scene: ReadWords, eye: Vec, ray: Vec) -> Arrival:
    """The way into the house of a ray from before it: rooms side by side and over each other, all the same but for what hangs there."""
    var here = whole(scene, HERE)
    var columns = whole(scene, COLUMNS)
    var h = number(scene, HEIGHT)
    var sides = number(scene, SIDES)
    var ground = number(scene, FLOOR)
    var tall = number(scene, ROOF) - ground
    var wide = 2 * sides + WALL * h
    var high = tall + WALL * h
    var across = Float32(here % columns) * wide
    var up = Float32(here // columns) * high - ground
    var water = -PLINTH * h
    if ray[2] > -1e-5:
        return Arrival(TO_SKY, NOWHERE, here, eye, NOWHERE)
    var far = (CUT * h - eye[2]) / ray[2]
    var x = eye[0] + ray[0] * far + across
    var y = eye[1] + ray[1] * far + up
    if y < water:
        far = (water - eye[1] - up) / ray[1]
        return Arrival(TO_WATER, far, here, eye + ray * far, NOWHERE)
    var column = Int(floor(x / wide + 0.5 + 64)) - 64
    var row = Int(floor(y / high + 64)) - 64
    var in_x = x - Float32(column) * wide
    var in_y = y - Float32(row) * high
    var beside = max(max(-x - wide / 2, x - (Float32(columns) - 0.5) * wide), y - Float32(whole(scene, FLOORS)) * high)
    if beside > 0:
        return Arrival(TO_SKY, far, here, eye, beside)
    var lip = max(abs(in_x) - sides, max(-in_y, in_y - tall)) if row >= 0 else -y
    var room = max(row, 0) * columns + column
    if lip > 0 or row < 0:
        return Arrival(TO_WALL, far, room, vec(in_x, in_y + ground, CUT * h), lip)
    return Arrival(TO_ROOM, far, room, vec(in_x, in_y + ground, CUT * h), lip)


@always_inline
def moved(scene: ReadWords, room: Int, at: Vec) -> Vec:
    """AT, told from the eye's room, told from ROOM."""
    if room == OUTSIDE:
        return at
    var here = whole(scene, HERE)
    var columns = whole(scene, COLUMNS)
    var h = number(scene, HEIGHT)
    return vec(
        at[0] + Float32(here % columns - room % columns) * (2 * number(scene, SIDES) + WALL * h),
        at[1] + Float32(here // columns - room // columns) * (number(scene, ROOF) - number(scene, FLOOR) + WALL * h), at[2],
    )


@fieldwise_init
struct Entry(Copyable, Movable, TrivialRegisterPassable):
    """Where a ray comes to the model: `to.far` in the room's own measure, and the ray as it is in the model."""

    var to: Arrival
    var ray: Vec


@always_inline
def entered(scene: ReadWords, model: Int, eye: Vec, from_ray: Vec) -> Entry:
    """The MODEL that stands in the room: a block, cut open before as the house is."""
    var none = Entry(Arrival(TO_SKY, NOWHERE, 0, eye, NOWHERE), from_ray)
    var small = number(scene, model + SMALL - MODEL)
    if small <= 0:
        return none
    var h = number(scene, HEIGHT)
    var tall = number(scene, ROOF) - number(scene, FLOOR)
    var wide = 2 * number(scene, SIDES) + WALL * h
    var high = tall + WALL * h
    var c = number(scene, model + TURNED - MODEL)
    var s = number(scene, model + TURNED - MODEL + 1)
    var out = (eye - vector(scene, model)) * (1 / small)
    var ray = vec(from_ray[0] * c - from_ray[2] * s, from_ray[1], from_ray[0] * s + from_ray[2] * c)
    # Told from the middle of its block.
    var half = vec(Float32(whole(scene, COLUMNS)) * wide / 2, (Float32(whole(scene, FLOORS)) * high + PLINTH * h) / 2, (CUT * h - number(scene, FRONT)) / 2)
    var from_ = vec(out[0] * c - out[2] * s, out[1] - half[1], out[0] * s + out[2] * c)
    var near: Float32 = 0
    var last = NOWHERE
    var axis = -1
    comptime for n in range(3):
        var d = ray[n] if abs(ray[n]) > 1e-6 else Float32(1e-6)
        var a = (-half[n] - from_[n]) / d
        var b = (half[n] - from_[n]) / d
        if min(a, b) > near:
            near = min(a, b)
            axis = n
        last = min(last, max(a, b))
    if axis < 0 or near >= last:
        return none
    var at = from_ + ray * near
    if axis != 2 or ray[2] > 0:
        var one = 1 if axis == 0 else 0
        var two = 1 if axis == 2 else 2
        var lip = min(half[one] - abs(at[one]), half[two] - abs(at[two]))
        var normal = vec(0, 0, 0)
        normal[axis] = Float32(-1) if ray[axis] > 0 else Float32(1)
        return Entry(Arrival(TO_SHELL, near * small, 0, vec(normal[0] * c + normal[2] * s, normal[1], normal[2] * c - normal[0] * s), lip), ray)
    var x = at[0] + half[0]
    var y = at[1] + half[1] - PLINTH * h
    var column = min(Int(x / wide), whole(scene, COLUMNS) - 1)
    var row = Int(floor(y / high + 1)) - 1
    var in_x = x - (Float32(column) + 0.5) * wide
    var in_y = y - Float32(row) * high
    var lip = max(abs(in_x) - number(scene, SIDES), max(-in_y, in_y - tall)) if row >= 0 else -y
    var there = Arrival(TO_WALL if lip > 0 or row < 0 else TO_ROOM, near * small, max(row, 0) * whole(scene, COLUMNS) + column, vec(in_x, in_y + number(scene, FLOOR), CUT * h), lip)
    return Entry(there, ray)
