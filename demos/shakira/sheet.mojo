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
comptime HEAD = 32
comptime SHEET = 40
comptime GRID_X = 25
comptime GRID_Y = 17
comptime SHEETS = 14  # Drawn at once at most.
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
comptime INSIDE = 27  # A door's sheet's place in the scene, where the eye has gone through it; 0 none.
comptime DEPTH = 26  # 0 a flat desktop, 1 the room.
comptime COARSE = 25  # Pixels a side of the screen for one of what is behind the windows; 1: they are seen in each other too.

comptime SIDES = 28  # The room's walls, from its middle: how far to the left and right,
comptime FRONT = 29  # its far wall's z, open to the night,
comptime REAR = 30  # the z of the one behind the seat,
comptime ROOF = 31  # and the ceiling's height.

# A sheet's words.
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
comptime HEIGHTS = 27  # A word's place in the scene, 0 for a flat one.
comptime LOWEST = 28
comptime HIGHEST = 29
comptime GLOW = 30  # A word's place in the pixels: its picture's last half, one pixel, its mean colour.
comptime SEEN = 33  # 0 not there, 1 wholly.
comptime MATERIAL = 34
comptime FARS = 36  # A door's: a word's place in the pixels, how far along the ray, in metres, each pixel of its picture is.
comptime BEYOND = 37  # 1: it hangs behind the door, seen only through it.
comptime METRE = 38  # The room's pixels to a metre.
comptime SCALE = 35  # A pixel of its picture's in the room.

comptime PAPER = 0
comptime GLASS = 1
comptime OBJECT = 2  # No sheet: a thing drawn for the eye where it is, nothing where its picture is clear.

comptime SHARDED = 4  # In pieces: SHARDS of them, SHARD words each, where HEIGHTS says: a seed, a place, a right and an up.
comptime SHARDS = 24
comptime SHARD = 12
comptime REACH = 39  # A broken one's: how far its pieces are from CENTRE.
comptime DOOR = 3  # Its picture is the whole screen's, seen from the room's eye, and has depth.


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
def hit(scene: ReadWords, sheet: Int, eye: Vec, ray: Vec, margin: Float32) -> Hit:
    """Where the ray from EYE meets the sheet or the MARGIN around it."""
    var none = Hit(NOWHERE, 0, 0, 0)
    if whole(scene, sheet + MATERIAL) == SHARDED:
        return _pieces(scene, sheet, eye, ray)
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
    if whole(scene, sheet + HEIGHTS) == 0:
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
