# A knot of polished gold: a tube of triangles bent and lit on the graphics card. Drag it with the mouse or a finger.
from std.math import cos, sin
from tina.draw import grid
from tina.stage import Stage
from tina.vectors import Camera, Vec3, Vec4, cross, dot, mix, normalize, saturate

comptime ALONG = 480  # Squares along the tube,
comptime AROUND = 32  # and around it, two triangles each.
comptime TURN: Float32 = 6.2831853


@fieldwise_init
struct Scene(TrivialRegisterPassable):  # What both functions read, the same for a whole draw.
    var camera: Camera
    var copper: Vec3
    var gold: Vec3
    var seconds: Float32


@fieldwise_init
struct Between(TrivialRegisterPassable):  # What goes from the corners to the pixels.
    var position: Vec4  # Where on the screen: always first.
    var place: Vec3
    var normal: Vec3
    var along: Float32


def knot(t: Float32) -> Vec3:  # The tube's middle: twice around the axis, three times through the hole.
    var out = 1.6 + 0.6 * cos(3 * t)
    return Vec3(out * cos(2 * t), 0.75 * sin(3 * t), out * sin(2 * t))


def corner(i: Int, instance: Int, scene: Scene) -> Between:
    var s = grid(i, AROUND)
    var along = s[1] / ALONG
    var around = s[0] / AROUND * TURN
    var middle = knot(along * TURN)
    var ahead = knot(along * TURN + 0.01)
    var side = normalize(cross(ahead - middle, ahead + middle))
    var out = normalize(cross(side, ahead - middle))
    var normal = out * cos(around) + side * sin(around)
    var thick = 0.34 + 0.05 * sin(along * TURN * 6 - scene.seconds * 2)  # A slow wave runs through it.
    var place = middle + normal * thick
    return Between(scene.camera.point(place), place, normal, along)


def shine(normal: Vec3, eye: Vec3, sun: Vec3) -> Float32:
    var s = saturate(dot(normal, normalize(eye + sun)))
    s = s * s
    s = s * s
    s = s * s
    s = s * s
    return s * s * s


def colour(at: Between, scene: Scene) -> Vec4:
    var normal = normalize(at.normal)
    var eye = normalize(scene.camera.eye - at.place)
    var sun = normalize(Vec3(0.6, 1, 0.5))
    var sky = normalize(Vec3(-0.9, 0.1, -0.4))
    var gold = mix(scene.copper, scene.gold, 0.5 + 0.5 * sin(at.along * TURN * 3))
    var edge = 1 - saturate(dot(normal, eye))
    var lit = gold * (0.08 + 0.75 * saturate(dot(normal, sun)))
    lit += Vec3(0.12, 0.22, 0.42) * (saturate(dot(normal, sky)) * 0.6 + edge * edge * edge)
    lit += Vec3(1.0, 0.9, 0.7) * (shine(normal, eye, sun) * 0.9)
    var near = saturate(0.6 + 0.25 * dot(at.place, normalize(scene.camera.eye)))  # The far side is darker.
    return (lit * near).with_w(1)


def main() raises:
    var stage = Stage("knot", 960, 600)
    var turned: Float32 = 0
    var lifted: Float32 = 0.5
    var spin: Float32 = 0.005
    while stage.open():
        var pull = stage.drag()
        if pull[0] != 0 or pull[1] != 0:
            spin = pull[0] * 3
            lifted = max(Float32(-1.4), min(Float32(1.4), lifted + pull[1] * 3))
        turned += spin
        spin += (0.005 - spin) * 0.03  # A throw runs out into a slow turn.
        var camera = Camera.around(Vec3(0), 7, turned, lifted, stage.shape())
        var drawing = stage.begin(Vec4(0.02, 0.025, 0.04, 1))
        var copper = stage.tune("copper", Vec3(0.85, 0.32, 0.05))  # Both colours can be changed while it runs: the file `tune`.
        var gold = stage.tune("gold", Vec3(1.0, 0.74, 0.18))
        drawing.draw[corner, colour](Scene(camera, copper, gold, stage.seconds()), vertices=ALONG * AROUND * 6)
        stage.show(drawing)
