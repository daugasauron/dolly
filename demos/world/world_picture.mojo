"""The world's picture: its buffers on the device, and what is done for each."""

from std.ffi import external_call
from std.math import ceildiv
from std.memory import bitcast

import stone
import world
from tina.device import Buffer, Device, read_words, words

comptime FADES = 40
comptime Host = Pointer[UInt32, MutUntrackedOrigin]


def beside(i: Int, base: Int) -> Float32:
    var at = i
    var part: Float32 = 1
    var out: Float32 = 0
    while at > 0:
        part /= Float32(base)
        out += part * Float32(at % base)
        at //= base
    return out


def grow(device: Device, mut buffer: Buffer, words: Int) raises:
    """Room for the words. At first just that; where the window grows, a quarter more: one that is dragged has a new size each picture."""
    if len(buffer) < words:
        buffer = device.buffer(words if len(buffer) == 1 else words + words // 4)


struct Picture(Movable):
    var device: Device
    var width: Int  # The screen's.
    var height: Int
    var part: Float32  # Of its pixels a side, how many are found.
    var head: List[UInt32]
    var frame: Int
    var drawn: Int
    var opened: Int  # Pictures since the opening, which they take over from bit by bit.
    var skies: Int  # Of the sky's 128 parts, how many were worked out.
    var sky_part: Int
    var sun: UInt32  # And under which sun, which clouds.
    var clouds: UInt32
    var head_at: Buffer
    var field: Buffer
    var shade: Buffer
    var dome: Buffer
    var screen: Buffer
    var letters: Buffer
    var cover: Buffer
    var halo: Buffer
    var rough: Buffer
    var colours: Buffer
    var mean: Buffer
    var mean_before: Buffer
    var glow: Buffer
    var glow_too: Buffer

    def __init__(out self, width: Int, height: Int, part: Float32) raises:
        self.device = Device(False)
        self.width = width
        self.height = height
        self.part = part
        self.frame = 0
        self.drawn = 0
        self.opened = FADES
        self.skies = 0
        self.sky_part = 0
        self.sun = 0
        self.clouds = 0
        self.head = List[UInt32](length=stone.HEAD, fill=0)
        self.head_at = self.device.buffer(stone.HEAD)
        self.field = self.device.buffer(world.FIELD)
        self.shade = self.device.buffer(world.SHADE)
        self.dome = self.device.buffer(1)
        self.screen = self.device.buffer(1)
        self.letters = self.device.buffer(1)
        self.cover = self.device.buffer(1)
        self.halo = self.device.buffer(1)
        self.rough = self.device.buffer(1)
        self.colours = self.device.buffer(1)
        self.mean = self.device.buffer(1)
        self.mean_before = self.device.buffer(1)
        self.glow = self.device.buffer(1)
        self.glow_too = self.device.buffer(1)
        self.resize(width, height, part)
        self.device.fill(self.field, 0, world.FIELD, bitcast[DType.uint32](Float32(-0.03)))  # No land yet: a shallow sea's ground.

    def open(mut self, pixels: Host) raises:
        """The screen shows this at first."""
        self.device.write(self.screen, 0, pixels, self.width * self.height)
        self.opened = 0

    def resize(mut self, width: Int, height: Int, part: Float32) raises:
        if width != self.width or height != self.height or self.frame == 0:
            self.screen = self.device.buffer(width * height)  # Another buffer: by it a window's manager learns the size.
        self.width = width
        self.height = height
        self.part = part
        var w = Int(Float32(width) * part)
        var h = Int(Float32(height) * part)
        self.head[stone.W] = UInt32(w)
        self.head[stone.H] = UInt32(h)
        self.head[stone.SCREEN_W] = UInt32(width)
        self.head[stone.SCREEN_H] = UInt32(height)
        self.frame = 0
        self.opened = FADES
        grow(self.device, self.letters, width * height)
        grow(self.device, self.cover, ceildiv(width, 8) * ceildiv(height, 8))
        grow(self.device, self.halo, ceildiv(width, 8) * ceildiv(height, 8))
        # The sky's texels are about as fine as two of the picture's pixels.
        var side = 2048 if w * h > 1300000 else 1024
        if UInt32(side) != self.head[world.DOME]:
            self.dome = self.device.buffer(side * side)
            self.head[world.DOME] = UInt32(side)
            self.skies = 0
        grow(self.device, self.rough, ceildiv(w, world.ROUGH) * ceildiv(h, world.ROUGH))
        grow(self.device, self.colours, w * h * 4)
        grow(self.device, self.mean, w * h * 3)
        grow(self.device, self.mean_before, w * h * 3)
        var little = ceildiv(w, stone.GLOW) * ceildiv(h, stone.GLOW) * 3
        grow(self.device, self.glow, little)
        grow(self.device, self.glow_too, little)

    def bring(mut self, new_words: Bool) raises:
        """What the program worked out, into the device's buffers: the head, new heights, new words. Large; whoever draws in a tab sends it
        off before `draw`, so that no batch of kernels begins half full."""
        external_call["words_layout", NoneType](self.head.unsafe_ptr())
        # words.c counts the screen's pixels.
        comptime for at in range(2):
            self.head[at * 16 + 7] = bitcast[DType.uint32](bitcast[DType.float32](self.head[at * 16 + 7]) * self.part)
            self.head[at * 16 + 11] = bitcast[DType.uint32](bitcast[DType.float32](self.head[at * 16 + 11]) * self.part)
        self.head[stone.FRAME] = UInt32(self.frame)
        self.head[world.TAKES] = bitcast[DType.uint32](Float32(0.12) if self.opened < FADES else Float32(1))
        self.head[stone.JITTER] = bitcast[DType.uint32](beside(self.frame % 16 + 1, 2))
        self.head[stone.JITTER + 1] = bitcast[DType.uint32](beside(self.frame % 16 + 1, 3))
        var heights = Host(unsafe_from_address=8)
        while True:
            var level = Int(external_call["land_level", Int32](Pointer(to=heights)))
            if level < 0:
                break
            self.device.write(self.field, level * world.POINTS, heights, world.POINTS)
            comptime few = world.SIDE * world.SIDE
            self.device.write(self.field, world.HIGHS + level * few, external_call["land_highs", Host](Int32(level)), few)
        self.device.write(self.head_at, 0, self.head.unsafe_ptr(), stone.HEAD)
        if new_words or self.frame == 0:
            self.device.write(self.letters, 0, external_call["words_pixels", Host](), self.width * self.height)

    def draw(mut self, new_words: Bool) raises:
        var head = read_words(self.head_at)
        if new_words or self.frame == 0:
            var cw = ceildiv(self.width, 8)
            var ch = ceildiv(self.height, 8)
            self.device.submit[world.covered, lanes=1](cw, ch, words(self.cover), read_words(self.letters), head)
            self.device.submit[world.halo, lanes=1](cw, ch, words(self.halo), read_words(self.cover), head, Int32(1))
            self.device.submit[world.halo, lanes=1](cw, ch, words(self.cover), read_words(self.halo), head, Int32(0))
        var w = Int(self.head[stone.W])
        var h = Int(self.head[stone.H])
        # A level's shadows a picture, one after the other: they change slowly.
        self.device.submit[world.darken, lanes=1](world.ACROSS, world.ACROSS, words(self.shade), read_words(self.field), head, Int32(self.drawn % world.LEVELS))
        # The sky likewise; under another sun all of it soon.
        if self.head[world.SUN + 1] != self.sun or self.head[world.CLOUDS] != self.clouds:
            self.sun = self.head[world.SUN + 1]
            self.clouds = self.head[world.CLOUDS]
            self.skies = min(self.skies, 1)
        var side = Int(self.head[world.DOME])
        for _ in range(128 if self.skies == 0 else (8 if self.skies < 128 else 1)):
            self.device.submit[world.dome, lanes=1](ceildiv(side, 16), ceildiv(side, 8), words(self.dome), head, Int32(self.sky_part % 128))
            self.sky_part += 1
            self.skies += 1
        self.device.submit[world.rough, lanes=1](ceildiv(w, world.ROUGH), ceildiv(h, world.ROUGH), words(self.rough), read_words(self.field), read_words(self.shade), head)
        self.device.submit[world.look, lanes=1](w, h, words(self.colours), read_words(self.field), read_words(self.shade), read_words(self.rough), read_words(self.dome), head)
        self.device.submit[world.steady, lanes=1](w, h, words(self.mean), read_words(self.colours), read_words(self.mean_before), head)
        var gw = ceildiv(w, stone.GLOW)
        var gh = ceildiv(h, stone.GLOW)
        self.device.submit[stone.shrink, lanes=1](gw, gh, words(self.glow), read_words(self.mean), head)
        self.device.submit[stone.spread, lanes=1](gw, gh, words(self.glow_too), read_words(self.glow), head, Int32(1))
        self.device.submit[stone.spread, lanes=1](gw, gh, words(self.glow), read_words(self.glow_too), head, Int32(0))
        self.device.submit[world.show, lanes=1](self.width, self.height, words(self.screen), read_words(self.mean), read_words(self.glow), read_words(self.letters), read_words(self.cover), head)
        swap(self.mean, self.mean_before)
        self.frame += 1
        self.drawn += 1
        self.opened += 1
