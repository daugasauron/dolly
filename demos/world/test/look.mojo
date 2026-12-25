"""look FOLDER WIDTH HEIGHT SCALE PART NAME STEP...: the program on this machine, without Dolly: `w:SECONDS`, `s` a picture, `c:X:Y` a press,
`d:X:Y:X:Y` from one place to another, `k:KEY`, `t:TEXT`."""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns, sleep

from world_picture import Host, Picture
import stone
import world
from std.math import ceildiv
from tina.device import read_words, words


def main() raises:
    var folder = String(argv()[1])
    var land = folder + "/land.c\0"
    folder += "\0"
    var width = Int(argv()[2])
    var height = Int(argv()[3])
    var scale = Float32(Float64(argv()[4]))
    var name = String(argv()[6])
    _ = external_call["text_open", Int32]()
    _ = external_call["land_open", Int32](folder.unsafe_ptr())
    _ = external_call["words_open", Int32](Int32(width), Int32(height), scale, land.unsafe_ptr())
    var picture = Picture(width, height, Float32(Float64(argv()[5])))
    print("on", picture.device.name())
    picture.open(external_call["words_opening", Host]())
    var last = perf_counter_ns()
    var start = last
    var shots = 0
    var frames = 0
    var worked: Float64 = 0

    def go_on(seconds: Float64) raises {mut}:
        var until = Float64(perf_counter_ns()) + seconds * 1e9
        while True:
            var now = perf_counter_ns()
            var dt = min(Float64(now - last) / 1e9, 0.05)
            last = now
            external_call["words_tick", NoneType](Float64(now - start) / 1e9, dt)
            var fresh = external_call["words_paint", Int32]() != 0
            picture.bring(fresh)
            picture.draw(fresh)
            picture.device.synchronize()
            frames += 1
            var took = Float64(perf_counter_ns() - now) / 1e9
            worked += took * 1e3
            if took < 0.0166:
                sleep(0.0166 - took)
            if Float64(perf_counter_ns()) >= until:
                return

    for i in range(7, len(argv())):
        var step = String(argv()[i]).split(":")
        var kind = String(step[0])
        if kind == "w":
            var before = frames
            worked = 0
            go_on(Float64(step[1]))
            print("  ", frames - before, "pictures, each", worked / Float64(frames - before), "ms")
        elif kind == "s":
            var pixels = List[UInt32](length=width * height, fill=0)
            picture.device.read(picture.screen, 0, pixels.unsafe_ptr(), width * height)
            with open(String(name, "-", shots, ".rgba"), "w") as f:
                f.write_bytes(Span(unsafe_ptr=pixels.unsafe_ptr().unsafe_bitcast[UInt8](), length=width * height * 4))
            shots += 1
        elif kind == "c" or kind == "d":
            var x = Float32(Float64(step[1]))
            var y = Float32(Float64(step[2]))
            external_call["words_pointer", NoneType](Int32(1), Int32(0), x, y, UInt32(0))
            if kind == "d":
                var tx = Float32(Float64(step[3]))
                var ty = Float32(Float64(step[4]))
                for k in range(1, 31):
                    external_call["words_pointer", NoneType](Int32(1), Int32(1), x + (tx - x) * Float32(k) / 30, y + (ty - y) * Float32(k) / 30, UInt32(k * 10))
                    go_on(0.01)
            external_call["words_pointer", NoneType](Int32(1), Int32(2), x, y, UInt32(300 if kind == "d" else 70))
        elif kind == "y":  # What is typed where the last tap was.
            var typed = String(step[1], "\0")
            external_call["words_type", NoneType](typed.unsafe_ptr())
        elif kind == "p" and len(step) == 5:  # The eye goes to X:Z:YAW:OVER, as a button brings it.
            external_call["land_to", NoneType](Float32(Float64(step[1])), Float32(Float64(step[2])), Float32(Float64(step[3])), Float32(Float64(step[4])))
        elif kind == "e":
            print("   eye", picture.head[0], picture.head[1], picture.head[2], "ahead", picture.head[12], picture.head[14])
        elif kind == "h" or kind == "t":  # t: a tap of 70 ms whose end comes SECONDS late, as when pictures stall.
            external_call["words_pointer", NoneType](Int32(1), Int32(0), Float32(Float64(step[1])), Float32(Float64(step[2])), UInt32(0))
            go_on(Float64(step[3]))
            external_call["words_pointer", NoneType](Int32(1), Int32(2), Float32(Float64(step[1])), Float32(Float64(step[2])), UInt32(70 if kind == "t" else Int(Float64(step[3]) * 1000)))
        elif kind == "g":
            # Each kernel alone, five at once, the least of twelve: others use the card as well.
            ref p = picture
            var head = read_words(p.head_at)
            var w = Int(p.head[stone.W])
            var h = Int(p.head[stone.H])
            var line = String("   ms:")
            var all: Float64 = 0
            for which in range(6):
                var least: Float64 = 1e9
                for _ in range(12):
                    p.device.synchronize()
                    var t = perf_counter_ns()
                    for k in range(5):
                        if which == 0:
                            p.device.submit[world.darken, lanes=1](world.ACROSS, world.ACROSS, words(p.shade), read_words(p.field), head, Int32(k + 1))
                        elif which == 1:
                            p.device.submit[world.dome, lanes=1](ceildiv(Int(p.head[world.DOME]), 16), ceildiv(Int(p.head[world.DOME]), 8), words(p.dome), head, Int32(k * 25))
                        elif which == 2:
                            p.device.submit[world.rough, lanes=1](ceildiv(w, world.ROUGH), ceildiv(h, world.ROUGH), words(p.rough), read_words(p.field), read_words(p.shade), head)
                        elif which == 3:
                            p.device.submit[world.look, lanes=1](w, h, words(p.colours), read_words(p.field), read_words(p.shade), read_words(p.rough), read_words(p.dome), head)
                        elif which == 4:
                            p.device.submit[world.steady, lanes=1](w, h, words(p.mean), read_words(p.colours), read_words(p.mean_before), head)
                        else:
                            p.device.submit[world.show, lanes=1](p.width, p.height, words(p.screen), read_words(p.mean), read_words(p.glow), read_words(p.letters), read_words(p.cover), head)
                    p.device.synchronize()
                    least = min(least, Float64(perf_counter_ns() - t) / 5e6)
                all += least
                line += String([" darken ", " dome ", " rough ", " look ", " steady ", " show "][which]) + String(least)[byte=0:5]
            print(line, " all", String(all)[byte=0:5])
        elif kind == "m":
            for level in range(8):
                var words = List[UInt32](length=512 * 512, fill=0)
                picture.device.read(picture.shade, (8 + level) * 512 * 512, words.unsafe_ptr(), 512 * 512)
                var wood = 0
                var some = 0
                for word in words:
                    wood += Int(word & 1023)
                    some += 1 if (word & 1023) > 100 else 0
                print("level", level, "wood", wood // (512 * 512), "over", some)
            print("walls", picture.head[50], "top", picture.head[48], "green", picture.head[47])
        elif kind == "p":
            external_call["land_go", NoneType](Float32(Float64(step[1])), Float32(Float64(step[2])), Float32(Float64(step[3])), Float32(Float64(step[4])))
        elif kind == "k":
            var key = String(step[1]) + "\0"
            external_call["words_key", NoneType](key.unsafe_ptr(), Int32(len(step) > 2))
        elif kind == "t":
            var typed = String(step[1]) + "\0"
            external_call["words_type", NoneType](typed.unsafe_ptr())
