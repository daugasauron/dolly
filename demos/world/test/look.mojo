"""look FOLDER WIDTH HEIGHT SCALE PART NAME STEP...: the program on this machine, without Dolly: `w:SECONDS`, `s` a picture, `c:X:Y` a press,
`d:X:Y:X:Y` from one place to another, `k:KEY`, `t:TEXT`."""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns, sleep

from world_picture import Picture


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
            picture.draw(external_call["words_paint", Int32]() != 0)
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
            external_call["words_pointer", NoneType](Int32(1), Int32(0), x, y)
            if kind == "d":
                var tx = Float32(Float64(step[3]))
                var ty = Float32(Float64(step[4]))
                for k in range(1, 31):
                    external_call["words_pointer", NoneType](Int32(1), Int32(1), x + (tx - x) * Float32(k) / 30, y + (ty - y) * Float32(k) / 30)
                    go_on(0.01)
            external_call["words_pointer", NoneType](Int32(1), Int32(2), x, y)
        elif kind == "k":
            var key = String(step[1]) + "\0"
            external_call["words_key", NoneType](key.unsafe_ptr(), Int32(len(step) > 2))
        elif kind == "t":
            var typed = String(step[1]) + "\0"
            external_call["words_type", NoneType](typed.unsafe_ptr())
