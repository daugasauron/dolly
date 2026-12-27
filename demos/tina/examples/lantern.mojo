# A lantern of coloured glass in a dark round room: a kernel grows the openings, and what comes through them is all the light
# there is. Drag to look around; 1 to 4 choose how the openings grow, and any key starts them anew.
from std.math import asin, cos, sin, sqrt
from std.memory import bitcast
from tina.device import ReadWords, Words, read_words, words
from tina.draw import Texture, grid
from tina.passes import Format, Picture, run
from tina.stage import Stage
from tina.vectors import Camera, Vec2, Vec3, Vec4, atan2, dot, grain, length, mix, normalize, reflect, saturate, smoothstep

comptime WIDE = 320  # The glass's cells around the lantern,
comptime HIGH = 112  # and from its lower metal cap to the upper.
comptime TURN: Float32 = 6.2831853
comptime BAND: Float32 = 1.0995574  # The upper cap's latitude: cells are as high as wide.
comptime LAMP = Vec3(0, 1.75, 0)
comptime SIZE: Float32 = 0.8
comptime BALLS = 6
comptime ROUND = 64  # A ball's squares around, and half as many up.


@fieldwise_init
struct Growth(TrivialRegisterPassable):
    var old: ReadWords
    var new: Words
    var feed: Float32
    var kill: Float32


@fieldwise_init
struct Scene(TrivialRegisterPassable):
    var camera: Camera
    var turned: Float32
    var amber: Vec3
    var blue: Vec3
    var glass: Texture


@fieldwise_init
struct Between(TrivialRegisterPassable):
    var position: Vec4
    var place: Vec3
    var normal: Vec3
    var which: Int32  # 0 the lantern, then the balls, then its cord.


def cell(glass: ReadWords, x: Int, y: Int, k: Int) -> Float32:
    return bitcast[DType.float32](glass.unsafe_offset(((y + HIGH) % HIGH * WIDE + (x + WIDE) % WIDE) * 2 + k)[])


def around(glass: ReadWords, x: Int, y: Int, k: Int) -> Float32:  # How much more there is around a cell than in it.
    var sum = -cell(glass, x, y, k)
    for i in range(-1, 2):
        sum += (cell(glass, x + i, y - 1, k) + cell(glass, x + i, y + 1, k)) * (0.2 - 0.15 * Float32(abs(i)))
    return sum + (cell(glass, x - 1, y, k) + cell(glass, x + 1, y, k)) * 0.2


def grow(x: Int, y: Int, g: Growth):  # Gray and Scott's two substances: the second eats the first and decays.
    var a = cell(g.old, x, y, 0)
    var b = cell(g.old, x, y, 1)
    var eaten = a * b * b
    var i = (y * WIDE + x) * 2
    g.new.unsafe_offset(i)[] = bitcast[DType.uint32](a + around(g.old, x, y, 0) - eaten + g.feed * (1 - a))
    g.new.unsafe_offset(i + 1)[] = bitcast[DType.uint32](b + 0.5 * around(g.old, x, y, 1) + eaten - (g.kill + g.feed) * b)


def sow(x: Int, y: Int, g: Growth):
    var some: Float32 = 0.5 if grain(Float32(x // 10), Float32(y // 10)) > 0.9 else 0
    var i = (y * WIDE + x) * 2
    g.new.unsafe_offset(i)[] = bitcast[DType.uint32](1 - some)
    g.new.unsafe_offset(i + 1)[] = bitcast[DType.uint32](some)


def opening(at: Vec2, g: Growth) -> Vec4:  # What grew, as a picture, which the card reads smoothly.
    return Vec4(cell(g.old, Int(at[0]), Int(at[1]), 1))


def shining(scene: Scene, way: Vec3) -> Vec3:  # The light that leaves the lamp this way.
    var up = asin(way.y)
    var open = smoothstep(BAND, BAND - 0.03, abs(up))  # The metal caps are shut.
    var turn = atan2(way.z, way.x) / TURN + scene.turned
    var glass = scene.glass.sample(Vec2(turn + 0.5 / WIDE, up / BAND * 0.5 + 0.5 + 0.5 / HIGH), 0)[0]
    var colour = mix(scene.amber, scene.blue, smoothstep(-0.2, 1, sin(turn * TURN * 3 + way.y * 3)))
    return colour * open * smoothstep(0.17, 0.29, glass)


def ball(i: Int) -> Vec4:  # Where it lies, and how large.
    var turn = Float32(i) * 2.4
    var size = 0.24 + 0.07 * Float32(i * 5 % 4)
    return Vec4(cos(turn) * (1.3 + 0.22 * Float32(i)), size, sin(turn) * (1.3 + 0.22 * Float32(i)), size)


def lit(scene: Scene, place: Vec3, normal: Vec3) -> Vec3:  # What a dull white surface gives back.
    var to = LAMP - place
    var far = length(to)
    to = to / far
    var free: Float32 = 1
    for i in range(BALLS):
        var b = ball(i)
        var middle = Vec3(b[0], b[1], b[2]) - place
        var along = dot(middle, to)
        free *= smoothstep(0.93, 1.05, length(middle - to * along) / b[3]) if along > 0.01 else 1
    var bounced = Vec3(0.050, 0.030, 0.022) * (0.7 - 0.3 * normal.y)
    return shining(scene, -to) * (saturate(dot(normal, to)) * free * 9 / (far * far)) + bounced


def bright(scene: Scene, way: Vec3, facing: Float32) -> Vec3:  # The lantern's own face.
    return shining(scene, way) * (3 + 6 * facing * facing) + Vec3(0.030, 0.017, 0.010)


def met(scene: Scene, start: Vec3, way: Vec3) -> Vec3:  # What a mirror sees: the lantern, the floor or the wall.
    var to = LAMP - start
    var along = dot(to, way)
    var beside = dot(to, to) - along * along
    if along > 0 and beside < SIZE * SIZE:
        var normal = normalize(start + way * (along - sqrt(SIZE * SIZE - beside)) - LAMP)
        return bright(scene, normal, -dot(normal, way))
    var down = start.y / max(-way.y, Float32(0.001))
    if down < 7:
        return lit(scene, start + way * down, Vec3(0, 1, 0)) * 0.5
    return lit(scene, start + way * 5, -way) * 0.4


def through_dust(scene: Scene, at: Between, seen: Vec3) -> Vec4:  # Light that dust turns to the eye, in equal angles seen from the lamp.
    var eye = scene.camera.eye
    var way = normalize(at.place - eye)
    var nearest = dot(LAMP - eye, way)
    var beside = max(length(eye + way * nearest - LAMP), Float32(0.05))
    var first = atan2(-nearest, beside)
    var step = (atan2(length(at.place - eye) - nearest, beside) - first) / 28
    var sum = Vec3(0)
    for i in range(28):
        var angle = first + step * (Float32(i) + grain(at.position[0], at.position[1]))
        var far = beside / cos(angle)
        if far > SIZE:
            sum += shining(scene, normalize(eye + way * (nearest + far * sin(angle)) - LAMP))
    return (seen + sum * (step / beside * 0.13)).with_w(1)


def body(i: Int, instance: Int, scene: Scene) -> Between:
    var s = grid(i, ROUND) * (TURN / ROUND)
    var normal = Vec3(cos(s[0]) * sin(s[1]), -cos(s[1]), sin(s[0]) * sin(s[1]))
    var place = LAMP + normal * SIZE
    if instance > BALLS:
        place = LAMP + Vec3(normal.x * 0.012, 3 + normal.y * 3, normal.z * 0.012)
    elif instance > 0:
        var b = ball(instance - 1)
        place = Vec3(b[0], b[1], b[2]) + normal * b[3]
    return Between(scene.camera.point(place), place, normal, Int32(instance))


def body_colour(at: Between, scene: Scene) -> Vec4:
    var normal = normalize(at.normal)
    var way = normalize(at.place - scene.camera.eye)
    var facing = -dot(normal, way)
    var mirrored = reflect(way, normal)
    var glance = (1 - saturate(facing)) ** 3
    if at.which == 0:
        var metal = smoothstep(BAND - 0.02, BAND, abs(asin(normal.y)))
        var skin = mix(Vec3(0.04 + 0.5 * glance), Vec3(1.0, 0.72, 0.36), metal)
        return through_dust(scene, at, bright(scene, normal, facing) + met(scene, at.place, mirrored) * skin)
    var skin = Vec3(0.75, 0.70, 0.64) if at.which % 2 == 0 else Vec3(0.05, 0.05, 0.06)
    return through_dust(scene, at, lit(scene, at.place, normal) * skin + met(scene, at.place, mirrored) * (0.10 + 0.8 * glance))


def room(i: Int, instance: Int, scene: Scene) -> Between:  # The floor runs up into the wall.
    var s = grid(i, ROUND * 2) * (TURN / (ROUND * 2))
    var out = s[1] / TURN * ROUND * 2 / 96 * 14
    var bend = saturate((out - 6) / 2.4) * TURN / 4
    var ring = min(out, Float32(6)) + 1.6 * sin(bend)
    var high = 1.6 * (1 - cos(bend)) + max(out - 8.4, 0) * 1.6
    var place = Vec3(cos(s[0]) * ring, high, sin(s[0]) * ring)
    return Between(scene.camera.point(place), place, Vec3(-cos(s[0]) * sin(bend), cos(bend), -sin(s[0]) * sin(bend)), 0)


def room_colour(at: Between, scene: Scene) -> Vec4:
    var normal = normalize(at.normal)
    var way = normalize(at.place - scene.camera.eye)
    var seen = lit(scene, at.place, normal) * Vec3(0.62, 0.55, 0.50)
    return through_dust(scene, at, seen + met(scene, at.place, reflect(way, normal)) * (0.05 + 0.5 * (1 - saturate(-dot(normal, way))) ** 3))


def main() raises:
    var stage = Stage("lantern", 960, 600, glow=0.25, pixels=600_000)
    var cells = [stage.device.buffer(WIDE * HIGH * 2), stage.device.buffer(WIDE * HIGH * 2)]
    var glass = Picture(stage.device, WIDE, HIGH, Format.LIGHT)
    var ways = [Vec4(0.055, 0.062, 0, 0), Vec4(0.0367, 0.0649, 0, 0), Vec4(0.029, 0.057, 0, 0), Vec4(0.039, 0.058, 0, 0)]
    var way = 0
    var anew = True
    var turned: Float32 = -0.6
    var lifted: Float32 = 0.2
    while stage.open():
        var pull = stage.drag()
        turned += pull[0] * 3
        lifted = max(Float32(-0.1), min(Float32(1.2), lifted + pull[1] * 2))
        for key in stage.keys():
            anew = True  # What grew one way mostly dies in another.
            for i in range(4):
                way = i if key == String(i + 1) else way
        if anew:
            run[sow](stage.device, Growth(read_words(cells[1]), words(cells[0]), 0, 0), WIDE, HIGH)
        for i in range(700 if anew else 16):
            run[grow](stage.device, Growth(read_words(cells[i % 2]), words(cells[1 - i % 2]), ways[way][0], ways[way][1]), WIDE, HIGH)
        glass.fill[opening](stage.device, Growth(read_words(cells[0]), words(cells[1]), 0, 0))
        anew = False
        var camera = Camera.around(Vec3(0, 1.25, 0), 5.6, turned, lifted, stage.shape())
        var amber = stage.tune("amber", Vec3(1.0, 0.46, 0.10))  # `echo amber 1 0.1 0.1 > tune` while it runs: red.
        var blue = stage.tune("blue", Vec3(0.16, 0.62, 0.72))
        var scene = Scene(camera, stage.seconds() * 0.012, amber, blue, glass.texture())
        var drawing = stage.begin()
        drawing.draw[room, room_colour](scene, vertices=ROUND * 2 * 96 * 6)
        drawing.draw[body, body_colour](scene, vertices=ROUND * ROUND // 2 * 6, instances=BALLS + 2)
        stage.show(drawing)
