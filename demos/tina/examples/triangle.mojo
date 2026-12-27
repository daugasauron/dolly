from std.math import cos, sin
from tina.stage import Stage
from tina.vectors import Camera, Vec3, Vec4, dot, normalize


@fieldwise_init
struct Scene(TrivialRegisterPassable):  # What both functions read, the same for a whole draw.
    var camera: Camera
    var sun: Vec3
    var turn: Float32


@fieldwise_init
struct Between(TrivialRegisterPassable):  # What goes from the corners to the pixels.
    var position: Vec4  # Where on the screen: always first.
    var normal: Vec3


def corner(i: Int, instance: Int, scene: Scene) -> Between:
    var corners = [Vec3(-1, -0.8, 0), Vec3(1, -0.8, 0), Vec3(0, 1, 0)]
    var p = corners[i]
    var c = cos(scene.turn)
    var s = sin(scene.turn)
    return Between(scene.camera.point(Vec3(p.x * c, p.y, p.x * s)), Vec3(-s, 0, c))


def colour(at: Between, scene: Scene) -> Vec4:
    var light = 0.15 + 0.85 * abs(dot(normalize(at.normal), scene.sun))
    return (Vec3(0.9, 0.7, 0.2) * light).with_w(1)


def main() raises:
    var stage = Stage("triangle", 960, 600)
    while stage.open():
        var camera = Camera.around(Vec3(0), 4, 0, 0.12, stage.shape())
        var drawing = stage.begin()
        drawing.draw[corner, colour](Scene(camera, normalize(Vec3(1, 1, 2)), stage.seconds()), vertices=3)
        stage.show(drawing)
