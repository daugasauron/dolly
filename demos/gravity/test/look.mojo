"""look ROOT BUILD WIDTH HEIGHT SCALE PART NAME STEP...: the program on this machine, without Dolly. A step: `wait SECONDS` as `w2`, `shot` as `s`,
`c X Y [SECONDS]` a shot, held so long, `d X Y` a look around by so much, `k KEY SECONDS` a key held, `z STEPS` the wheel, each written KIND:WORDS."""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns, sleep

from picture import Picture


def main() raises:
    var root = String(argv()[1]) + "\0"
    var build = String(argv()[2]) + "\0"
    var width = Int(argv()[3])
    var height = Int(argv()[4])
    var scale = Float32(Float64(argv()[5]))
    var part = Float32(Float64(argv()[6]))
    var name = String(argv()[7])
    _ = external_call["text_open", Int32]()
    var began = perf_counter_ns()
    var bricks = Int(external_call["gravity_open", Int32](root.unsafe_ptr(), build.unsafe_ptr()))
    print(bricks, "bricks in", (perf_counter_ns() - began) // 1_000_000, "ms")
    _ = external_call["ui_open", Int32](Int32(width), Int32(height), scale)
    var picture = Picture(bricks, width, height, part)
    print("on", picture.device.name())
    var eye = List[Float32](length=16, fill=0)
    var last = perf_counter_ns()
    var start = last
    var shots = 0
    var frames = 0
    var worked: Float64 = 0
    var submitted: Float64 = 0

    def go_on(seconds: Float64) raises {mut}:
        var until = Float64(perf_counter_ns()) + seconds * 1e9
        while True:
            var now = perf_counter_ns()
            var dt = min(Float64(now - last) / 1e9, 0.05)
            last = now
            external_call["gravity_tick", NoneType](Float64(now - start) / 1e9, dt)
            var fresh = external_call["ui_frame", Int32](Float32(dt), eye.unsafe_ptr())
            picture.draw(eye, fresh != 0, external_call["ui_moving", Int32]() != 0)
            submitted += Float64(perf_counter_ns() - now) / 1e6
            picture.device.synchronize()
            frames += 1
            var took = Float64(perf_counter_ns() - now) / 1e9
            worked += took * 1e3
            if took < 0.0166:
                sleep(0.0166 - took)
            if Float64(perf_counter_ns()) >= until:
                return

    for i in range(8, len(argv())):
        var step = String(argv()[i]).split(":")
        var kind = String(step[0])
        if kind == "w":
            var before = frames
            worked = 0
            submitted = 0
            var at = perf_counter_ns()
            go_on(Float64(step[1]))
            print("  ", frames - before, "pictures in", Float64(perf_counter_ns() - at) / 1e9, "s, each", worked / Float64(frames - before), "ms, before the card", submitted / Float64(frames - before))
        elif kind == "s":
            var pixels = List[UInt32](length=width * height, fill=0)
            picture.device.read(picture.screen, 0, pixels.unsafe_ptr(), width * height)
            with open(String(name, "-", shots, ".rgba"), "w") as f:
                f.write_bytes(Span(unsafe_ptr=pixels.unsafe_ptr().unsafe_bitcast[UInt8](), length=width * height * 4))
            shots += 1
        elif kind == "c":
            var x = Float32(Float64(step[1]))
            var y = Float32(Float64(step[2]))
            external_call["ui_pointer", NoneType](Int32(0), Int32(0), Int32(0), x, y)
            if len(step) > 3:
                go_on(Float64(step[3]))
            external_call["ui_pointer", NoneType](Int32(0), Int32(0), Int32(2), x, y)
        elif kind == "k":
            var key = String(step[1]) + "\0"
            external_call["ui_key", NoneType](key.unsafe_ptr(), Int32(1))
            go_on(Float64(step[2]))
            external_call["ui_key", NoneType](key.unsafe_ptr(), Int32(0))
        elif kind == "z":
            external_call["ui_scroll", NoneType](Float32(Float64(step[1])))
        elif kind == "d":
            external_call["ui_pointer", NoneType](Int32(0), Int32(2), Int32(0), Float32(0), Float32(0))
            external_call["ui_pointer", NoneType](Int32(0), Int32(2), Int32(1), Float32(Float64(step[1])), Float32(Float64(step[2])))
            external_call["ui_pointer", NoneType](Int32(0), Int32(2), Int32(2), Float32(0), Float32(0))
