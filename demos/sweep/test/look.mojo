"""look ROOT TEXT WIDTH HEIGHT VIEW SECONDS OUT: the city drawn natively, SECONDS into a search slowed to three seconds."""

from std.ffi import external_call
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns, sleep

from space import vec
from stage import Stage
from tina.device import ReadWords


def main() raises:
    var root = String(argv()[1]) + "\0"
    var text = String(argv()[2]) + "\0"
    var width = Int(argv()[3])
    var height = Int(argv()[4])
    var view = Int(argv()[5])
    var now = Float32(Float64(argv()[6]))
    _ = external_call["text_open", Int32]()
    var side = 2048
    var files = Int(external_call["tree_open", Int32](root.unsafe_ptr(), Int32(side)))
    external_call["tree_search", NoneType](text.unsafe_ptr(), Int32(2))
    sleep(6.0)
    # The search as it would be seen over three seconds.
    var states = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=Int(external_call["tree_states", ReadWords]()))
    var last: Float32 = 0
    for i in range(files):
        last = max(last, bitcast[DType.float32](states.unsafe_offset(i * 2)[]))
    for i in range(files):
        states.unsafe_offset(i * 2)[] = bitcast[DType.uint32](bitcast[DType.float32](states.unsafe_offset(i * 2)[]) * 3 / last)
    var stage = Stage(files, side, width, height, len(argv()) > 8)
    if view == 0:
        stage.look(vec(1000, 0, 1060), 0.62, 0.50, 2350)
    elif view == 1:
        stage.look(vec(900, 10, 900), 0.8, 0.30, 620)
    elif view == 2:
        stage.look(vec(700, 60, 880), 0.35, 0.36, 170)
    else:
        stage.look(vec(1024, 0, 1050), 0.0, 1.05, 3600)
    stage.words_over(1, String(argv()[2]) + "_", "16,705 in 2,257 of 140,813 files", "llvm/lib/Support/raw_ostream.cpp   1 here", "12: a line", -1, 0xFF5CD4F2, 0xFFC8D2D6)
    var began = perf_counter_ns()
    var frames = 3 if len(argv()) > 8 else 24
    for i in range(frames):
        stage.draw(now, 1, Float32(i) / Float32(i + 1), -1)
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
