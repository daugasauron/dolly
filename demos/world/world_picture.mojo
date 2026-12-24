"""The world's picture: its buffers on the device, and what is done for each."""

from std.ffi import external_call
from std.math import ceildiv
from std.memory import bitcast

import bronze
import stone
import world
from tina.device import Buffer, Device, read_words, words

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


struct Picture(Movable):
    var device: Device
    var width: Int  # The screen's.
    var height: Int
    var part: Float32  # Of its pixels a side, how many are found.
    var head: List[UInt32]
    var frame: Int
    var drawn: Int
    var head_at: Buffer
    var field: Buffer
    var shadow: Buffer
    var screen: Buffer
    var letters: Buffer
    var quarter: Buffer
    var small: Buffer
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
        self.head = List[UInt32](length=stone.HEAD, fill=0)
        self.head_at = self.device.buffer(stone.HEAD)
        self.field = self.device.buffer(2 * world.LEVELS * world.POINTS)
        self.shadow = self.device.buffer(world.LEVELS * world.POINTS)
        self.screen = self.device.buffer(1)
        self.letters = self.device.buffer(1)
        self.quarter = self.device.buffer(1)
        self.small = self.device.buffer(1)
        self.rough = self.device.buffer(1)
        self.colours = self.device.buffer(1)
        self.mean = self.device.buffer(1)
        self.mean_before = self.device.buffer(1)
        self.glow = self.device.buffer(1)
        self.glow_too = self.device.buffer(1)
        self.resize(width, height, part)

    def resize(mut self, width: Int, height: Int, part: Float32) raises:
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
        self.screen = self.device.buffer(width * height)
        self.letters = self.device.buffer(width * height)
        var qw = ceildiv(width, 4)
        var qh = ceildiv(height, 4)
        self.quarter = self.device.buffer(qw * qh * 3)
        self.small = self.device.buffer(ceildiv(qw, 4) * ceildiv(qh, 4) * 3)
        self.rough = self.device.buffer(ceildiv(w, world.ROUGH) * ceildiv(h, world.ROUGH))
        self.colours = self.device.buffer(w * h * 4)
        self.mean = self.device.buffer(w * h * 3)
        self.mean_before = self.device.buffer(w * h * 3)
        var little = ceildiv(w, stone.GLOW) * ceildiv(h, stone.GLOW) * 3
        self.glow = self.device.buffer(little)
        self.glow_too = self.device.buffer(little)

    def draw(mut self, new_words: Bool) raises:
        external_call["words_layout", NoneType](self.head.unsafe_ptr())
        # words.c counts the screen's pixels.
        comptime for at in range(2):
            self.head[at * 16 + 7] = bitcast[DType.uint32](bitcast[DType.float32](self.head[at * 16 + 7]) * self.part)
            self.head[at * 16 + 11] = bitcast[DType.uint32](bitcast[DType.float32](self.head[at * 16 + 11]) * self.part)
        for i in range(world.CODE, world.CODE + 4):
            self.head[i] = bitcast[DType.uint32](bitcast[DType.float32](self.head[i]) * self.part)
        self.head[stone.FRAME] = UInt32(self.frame)
        self.head[stone.JITTER] = bitcast[DType.uint32](beside(self.frame % 16 + 1, 2))
        self.head[stone.JITTER + 1] = bitcast[DType.uint32](beside(self.frame % 16 + 1, 3))
        var heights = Host(unsafe_from_address=8)
        while True:
            var level = Int(external_call["land_level", Int32](Pointer(to=heights)))
            if level < 0:
                break
            self.device.write(self.field, level * world.POINTS, heights, world.POINTS)
        self.device.write(self.head_at, 0, self.head.unsafe_ptr(), stone.HEAD)
        var head = read_words(self.head_at)
        if new_words or self.frame == 0:
            self.device.write(self.letters, 0, external_call["words_pixels", Host](), self.width * self.height)
            var qw = ceildiv(self.width, 4)
            var qh = ceildiv(self.height, 4)
            self.device.submit[bronze.first_small, lanes=1](qw, qh, words(self.quarter), read_words(self.letters), head)
            self.device.submit[bronze.next_small, lanes=1](ceildiv(qw, 4), ceildiv(qh, 4), words(self.small), read_words(self.quarter), head)
        var w = Int(self.head[stone.W])
        var h = Int(self.head[stone.H])
        # Two levels' shadows a picture, one after the other: they change slowly.
        comptime for k in range(2):
            self.device.submit[world.darken, lanes=1](world.ACROSS, world.ACROSS, words(self.shadow), read_words(self.field), head, Int32((self.drawn * 2 + k) % world.LEVELS))
        self.device.submit[world.rough, lanes=1](ceildiv(w, world.ROUGH), ceildiv(h, world.ROUGH), words(self.rough), read_words(self.field), head)
        self.device.submit[world.look, lanes=1](w, h, words(self.colours), read_words(self.field), read_words(self.shadow), read_words(self.rough), read_words(self.quarter), read_words(self.small), head)
        self.device.submit[world.steady, lanes=1](w, h, words(self.mean), read_words(self.colours), read_words(self.mean_before), head)
        var gw = ceildiv(w, stone.GLOW)
        var gh = ceildiv(h, stone.GLOW)
        self.device.submit[stone.shrink, lanes=1](gw, gh, words(self.glow), read_words(self.mean), head)
        self.device.submit[stone.spread, lanes=1](gw, gh, words(self.glow_too), read_words(self.glow), head, Int32(1))
        self.device.submit[stone.spread, lanes=1](gw, gh, words(self.glow), read_words(self.glow_too), head, Int32(0))
        self.device.submit[stone.show, lanes=1](self.width, self.height, words(self.screen), read_words(self.mean), read_words(self.glow), read_words(self.letters), head)
        swap(self.mean, self.mean_before)
        self.frame += 1
        self.drawn += 1
