"""Light brighter than a screen's 1, as `Stage` shows it: some of it spills around its place, as in an eye or a lens."""

from std.math import sqrt

from .device import Device
from .draw import Sampling, Texture
from .passes import Format, Picture
from .vectors import Vec2, Vec4

comptime _HALVES = 5  # The widest is 32 times smaller than the picture.


@fieldwise_init
struct _Look(TrivialRegisterPassable):
    var light: Texture
    var spilt: Texture
    var step: Vec2  # From a pixel to the next, where the whole picture is 1.
    var amount: Float32


def _around(at: Vec2, look: _Look) -> Vec4:  # The mean of a pixel's surroundings.
    var middle = at * look.step
    var sum = Vec4(0)
    for i in range(4):
        var to = Vec2(Float32(i % 2) * 2 - 1, Float32(i // 2) * 2 - 1) * look.step * look.amount
        sum += look.light.sample[Sampling.smooth](middle + to, 0)
    return sum / 4


def _seen(at: Vec2, look: _Look) -> Vec4:
    var middle = at * look.step
    var light = look.light.sample[Sampling.smooth](middle, 0)
    var spilt = look.spilt.sample[Sampling.smooth](middle, 0) / _HALVES
    var all = light + (spilt - light) * look.amount
    return Vec4(_curve(all[0]), _curve(all[1]), _curve(all[2]), 1)


def _curve(light: Float32) -> Float32:  # White is never reached, only approached; the root is the screen's.
    var x = max(light, 0)
    return sqrt(x / (1 + x))


struct Glow(Movable):
    """What a stage with a glow keeps: the light its frame is drawn in, and smaller copies of it."""

    var light: Picture
    var amount: Float32
    var halves: List[Picture]

    def __init__(out self, device: Device, width: Int, height: Int, amount: Float32) raises:
        self.light = Picture(device, width, height, Format.LIGHT)
        self.amount = amount
        self.halves = []
        for i in range(1, _HALVES + 1):
            self.halves.append(Picture(device, max(width >> i, 1), max(height >> i, 1), Format.LIGHT))

    def finish(self, device: Device, onto: Picture) raises:
        """The light and its spill on `onto`, in a screen's colours."""
        self.halves[0].fill[_around](device, _look(self.halves[0], self.light, self.light, 0.5))
        for i in range(1, _HALVES):
            self.halves[i].fill[_around](device, _look(self.halves[i], self.halves[i - 1], self.light, 0.5))
        for i in range(_HALVES - 1, 0, -1):  # Each gathers the wider ones'.
            self.halves[i - 1].fill[_around](device, _look(self.halves[i - 1], self.halves[i], self.light, 1), add=True)
        onto.fill[_seen](device, _look(onto, self.light, self.halves[0], self.amount))


def _look(onto: Picture, light: Picture, spilt: Picture, amount: Float32) -> _Look:
    return _Look(light.texture(), spilt.texture(), Vec2(1 / Float32(onto.width), 1 / Float32(onto.height)), amount)
