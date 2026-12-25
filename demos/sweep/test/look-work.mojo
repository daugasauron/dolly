"""look-work ROOT ACTS SPEED WIDTH HEIGHT SECONDS OUT [cpu]: those at work in the city, drawn natively SECONDS into their record."""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns

from acts import Acts
from space import vec
from stage import Stage


def main() raises:
    var root = String(argv()[1]) + "\0"
    var width = Int(argv()[4])
    var height = Int(argv()[5])
    var seconds = Float32(Float64(argv()[6]))
    var slow = len(argv()) > 8
    _ = external_call["text_open", Int32]()
    var side = 1024
    var acts = Acts(String(argv()[2]), Float32(Float64(argv()[3])), String(argv()[1]))
    var files = Int(external_call["tree_open", Int32](root.unsafe_ptr(), Int32(side)))
    external_call["tree_search", NoneType]("\0".unsafe_ptr(), Int32(1))
    var stage = Stage(files, side, width, height, slow)
    while acts.now < seconds:
        _ = acts.step(1.0 / 60, stage)
    stage.look(vec(520, 0, 545), 0.62, 0.52, 1130)
    stage.words_over(1, acts.title, String(acts.reads, " reads, ", acts.writes, " writes"), "", "", -1, 0xFF5CD4F2, 0xFFC8D2D6)
    var began = perf_counter_ns()
    var frames = 3 if slow else 24
    for i in range(frames):
        stage.draw(acts.now, 1, Float32(i) / Float32(i + 1), -1)
    stage.device.synchronize()
    print(files, "files; a frame", Float64(perf_counter_ns() - began) / Float64(frames) / 1e6, "ms;", stage.device.name())
    var out = List[UInt32](length=width * height, fill=0)
    stage.device.read(stage.screen, 0, out.unsafe_ptr(), width * height)
    var bytes = List[UInt8](capacity=width * height * 4)
    for word in out:
        for shift in range(4):
            bytes.append(UInt8((word >> UInt32(8 * shift)) & 0xFF))
    with open(String(argv()[7]), "w") as f:
        f.write_bytes(bytes)
