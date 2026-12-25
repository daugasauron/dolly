"""The picture: its buffers on the device, and what is done for each."""

from std.ffi import external_call
from std.math import ceildiv
from std.memory import bitcast

import stone
from tina.device import Buffer, Device, ReadWords, read_words, words

comptime Host = Pointer[UInt32, MutUntrackedOrigin]  # gravity.c's words.


def halton(index: Int, base: Int) -> Float32:
    var part: Float32 = 1
    var out: Float32 = 0
    var i = index
    while i > 0:
        part /= Float32(base)
        out += part * Float32(i % base)
        i //= base
    return out


struct Picture(Movable):
    var device: Device
    var width: Int  # The screen's.
    var height: Int
    var part: Float32  # Of its pixels a side, how many are found.
    var bounce: Bool
    var head: List[UInt32]
    var frame: Int
    var bricks: Int
    var scene_words: List[UInt32]
    var head_at: Buffer
    var scene: Buffer
    var text: Buffer
    var away: Buffer
    var small: Buffer
    var screen: Buffer
    var letters: Buffer
    var places: Buffer
    var places_before: Buffer
    var shines: Buffer
    var light: Buffer
    var soft: Buffer
    var kept: Buffer
    var kept_before: Buffer
    var steady: Buffer
    var steady_before: Buffer
    var glow: Buffer
    var glow_too: Buffer

    def __init__(out self, bricks: Int, width: Int, height: Int, part: Float32, cpu: Bool = False) raises:
        self.device = Device(cpu)
        self.width = width
        self.height = height
        self.part = part
        self.bounce = True
        self.bricks = bricks
        self.frame = 0
        self.head = List[UInt32](length=stone.HEAD, fill=0)
        self.scene_words = List[UInt32](length=stone.SCENE, fill=0)
        self.head_at = self.device.buffer(stone.HEAD)
        self.scene = self.device.buffer(stone.SCENE)
        self.text = self.device.buffer(bricks * stone.TEXT_WORDS)
        self.away = self.device.buffer(bricks * stone.FAR_WORDS)
        self.small = self.device.buffer(stone.GLYPHS + 96 * stone.GLYPH_W * stone.GLYPH_H)
        self.screen = self.device.buffer(1)
        self.letters = self.device.buffer(1)
        self.places = self.device.buffer(1)
        self.places_before = self.device.buffer(1)
        self.shines = self.device.buffer(1)
        self.light = self.device.buffer(1)
        self.soft = self.device.buffer(1)
        self.kept = self.device.buffer(1)
        self.kept_before = self.device.buffer(1)
        self.steady = self.device.buffer(1)
        self.steady_before = self.device.buffer(1)
        self.glow = self.device.buffer(1)
        self.glow_too = self.device.buffer(1)
        self._letters()
        self.resize(width, height, part)

    def _letters(mut self) raises:
        var all = List[UInt32](length=stone.GLYPHS + 96 * stone.GLYPH_W * stone.GLYPH_H, fill=0)
        for sign in range(1, 96):
            var picture = List[UInt8](length=stone.GLYPH_W * stone.GLYPH_H, fill=0)
            var c = String(chr(sign + 32)) + "\0"
            external_call["text_coverage", NoneType](picture.unsafe_ptr(), UInt32(stone.GLYPH_W), UInt32(stone.GLYPH_H), Int32(0), Int32(0), Float32(stone.GLYPH_W * 2), c.unsafe_ptr())
            var sum = 0
            for i in range(stone.GLYPH_W * stone.GLYPH_H):
                all[stone.GLYPHS + sign * stone.GLYPH_W * stone.GLYPH_H + i] = UInt32(Int(picture[i]))
                sum += Int(picture[i])
            all[stone.MEANS + sign] = bitcast[DType.uint32](Float32(sum) / Float32(255 * stone.GLYPH_W * stone.GLYPH_H))
        var inks = List[Float32](length=27, fill=0)
        external_call["ui_inks", NoneType](inks.unsafe_ptr())
        for i in range(27):
            all[stone.INKS + i] = bitcast[DType.uint32](inks[i])
        self.device.write(self.small, 0, all.unsafe_ptr(), len(all))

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
        self.places = self.device.buffer(w * h * 3)
        self.places_before = self.device.buffer(w * h * 3)
        self.shines = self.device.buffer(w * h * 4)
        self.light = self.device.buffer(w * h * 3)
        self.soft = self.device.buffer(w * h * 3)
        self.kept = self.device.buffer(w * h * 4)
        self.kept_before = self.device.buffer(w * h * 4)
        self.steady = self.device.buffer(w * h * 3)
        self.steady_before = self.device.buffer(w * h * 3)
        var small = ceildiv(w, stone.GLOW) * ceildiv(h, stone.GLOW) * 3
        self.glow = self.device.buffer(small)
        self.glow_too = self.device.buffer(small)

    def _put(mut self, at: Int, value: Float32):
        self.head[at] = bitcast[DType.uint32](value)

    def draw(mut self, eye: List[Float32], new_words: Bool, state: Int, moving: Bool) raises:
        """EYE: ui.c's sixteen words. STATE: gravity.h's."""
        for i in range(16):
            self.head[stone.BEFORE + i] = self.head[i]
        for i in range(16):
            self._put(i, eye[i] * (self.part if i == stone.ASIDE or i == stone.ABOVE or i == stone.FOCAL else Float32(1)))
        if self.frame == 0:
            for i in range(16):
                self.head[stone.BEFORE + i] = self.head[i]
        self._put(stone.JITTER, halton(self.frame % 16 + 1, 2))
        self._put(stone.JITTER + 1, halton(self.frame % 16 + 1, 3))
        self.head[stone.FRAME] = UInt32(self.frame)
        self._put(stone.FOCUS_ROW, Float32(Int(external_call["ui_focus_row", Int32]())))
        self._put(stone.KEEPS, Float32(14 if moving else 48))
        self._put(stone.DEAD, Float32(1 if state == 3 else 0))
        external_call["gravity_dust", NoneType](self.head.unsafe_ptr().unsafe_offset(stone.DUST))
        self._put(stone.CLEAR, external_call["ui_clear", Float32]())
        self.head[stone.BOUNCE] = 1 if self.bounce else 0
        var scene = self.scene_words.unsafe_ptr()
        var nodes = Int(external_call["gravity_tree", Int32](scene))
        self.head[stone.NODES] = UInt32(nodes)
        self.device.write(self.scene, 0, scene, nodes * stone.NODE)
        self.device.write(self.scene, stone.ITEMS_AT, scene.unsafe_offset(stone.ITEMS_AT), Int(external_call["gravity_bodies", Int32]()) * stone.ITEM)
        self.device.write(self.head_at, 0, self.head.unsafe_ptr(), stone.HEAD)
        var first: Int32 = 0
        var count: Int32 = 0
        if external_call["gravity_fresh", Int32](Pointer(to=first), Pointer(to=count)) != 0:
            var text = external_call["gravity_text", Host]()
            self.device.write(self.text, Int(first) * stone.TEXT_WORDS, text.unsafe_offset(Int(first) * stone.TEXT_WORDS), Int(count) * stone.TEXT_WORDS)
            var away = external_call["gravity_far", Host]()
            self.device.write(self.away, Int(first) * stone.FAR_WORDS, away.unsafe_offset(Int(first) * stone.FAR_WORDS), Int(count) * stone.FAR_WORDS)
        if new_words:
            self.device.write(self.letters, 0, external_call["ui_pixels", Host](), self.width * self.height)
        var w = Int(self.head[stone.W])
        var h = Int(self.head[stone.H])
        var head = read_words(self.head_at)
        self.device.submit[stone.look, lanes=1](w, h, words(self.places), words(self.shines), words(self.light), read_words(self.scene), read_words(self.text), read_words(self.away), read_words(self.small), head)
        self.device.submit[stone.keep, lanes=1](w, h, words(self.kept), read_words(self.light), read_words(self.places), read_words(self.kept_before), read_words(self.places_before), read_words(self.scene), head)
        self.device.submit[stone.smooth, lanes=1](w, h, words(self.light), read_words(self.kept), read_words(self.places), head, Int32(1), Int32(4))
        self.device.submit[stone.smooth, lanes=1](w, h, words(self.soft), read_words(self.light), read_words(self.places), head, Int32(2), Int32(3))
        self.device.submit[stone.smooth, lanes=1](w, h, words(self.light), read_words(self.soft), read_words(self.places), head, Int32(5), Int32(3))
        self.device.submit[stone.join, lanes=1](w, h, words(self.soft), read_words(self.light), read_words(self.shines), head)
        self.device.submit[stone.steady, lanes=1](w, h, words(self.steady), read_words(self.soft), read_words(self.steady_before), read_words(self.places), read_words(self.scene), head)
        var gw = ceildiv(w, stone.GLOW)
        var gh = ceildiv(h, stone.GLOW)
        self.device.submit[stone.shrink, lanes=1](gw, gh, words(self.glow), read_words(self.steady), head)
        self.device.submit[stone.spread, lanes=1](gw, gh, words(self.glow_too), read_words(self.glow), head, Int32(1))
        self.device.submit[stone.spread, lanes=1](gw, gh, words(self.glow), read_words(self.glow_too), head, Int32(0))
        self.device.submit[stone.show, lanes=1](self.width, self.height, words(self.screen), read_words(self.steady), read_words(self.glow), read_words(self.letters), head)
        swap(self.kept, self.kept_before)
        swap(self.places, self.places_before)
        swap(self.steady, self.steady_before)
        self.frame += 1
