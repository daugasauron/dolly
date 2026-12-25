"""The room drawn to a picture, natively: a few invented placements, to look at."""

from std.ffi import external_call
from std.math import cos, sin
from std.sys import argv
from std.time import perf_counter_ns

from sheet import GRID_X, GRID_Y
from space import Turn, vec
from stage import Eye, Sheet, Stage


def load(path: String, width: Int, height: Int) raises -> List[UInt32]:
    var bytes: List[UInt8]
    with open(path, "r") as f:
        bytes = f.read_bytes()
    var out = List[UInt32](length=width * height, fill=0)
    for i in range(width * height):
        out[i] = UInt32(bytes[i * 4]) | UInt32(bytes[i * 4 + 1]) << 8 | UInt32(bytes[i * 4 + 2]) << 16 | 0xFF000000
    return out^


def label(width: Int, height: Int, title: String, lit: Bool) -> List[UInt32]:
    var pixels = List[UInt32](length=width * height, fill=0xFF1F1F1F)
    var text = title + "\0"
    _ = external_call["text_draw", NoneType](pixels.unsafe_ptr(), UInt32(width), UInt32(height), Int32(12), Int32(6), Float32(20),
        text.unsafe_ptr(), UInt32(0xFF5CD4F2) if lit else UInt32(0xFFA8A8A8))
    return pixels^


def add(mut stage: Stage, mut sheets: List[Sheet], name: String, width: Int, height: Int, title: String) raises:
    var sheet = Sheet(width, height, 34)
    var picture = load("/home/daug/dev/dolly/work/swarm/scratch-01/room/" + name + ".rgba", width, height)
    sheet.lit = len(sheets) == 0
    stage.room_for(sheet)
    stage.device.write(stage.pixels, sheet.place, picture.unsafe_ptr(), width * height)
    var strip = label(width, 34, title, sheet.lit)
    stage.device.write(stage.pixels, sheet.place + sheet.mark, strip.unsafe_ptr(), width * 34)
    stage.halves(sheet)
    sheets.append(sheet^)


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    var kind = String(argv()[3])
    _ = external_call["text_open", Int32]()
    var stage = Stage(width, height)
    if len(argv()) > 4:
        stage.spare(Int(argv()[4]))
    var sheets = List[Sheet]()
    add(stage, sheets, "term", 960, 600, "terminal")
    add(stage, sheets, "game", 800, 600, "xonotic")
    add(stage, sheets, "video", 880, 496, "sailing.mp4")
    add(stage, sheets, "grid", 960, 540, "sales.xlsx")
    var focal = stage.focal()
    stage.floor = -Float32(height) * 0.262
    sheets[0].at = vec(-60, 30, 0)
    sheets[0].turn = Turn.of(0.10, 0.02)
    sheets[1].at = vec(-900, 60, -520)
    sheets[1].turn = Turn.of(0.62, 0)
    sheets[2].at = vec(860, 90, -420)
    sheets[2].turn = Turn.of(-0.66, -0.05, 0.03)
    sheets[3].at = vec(330, 420, -1500)
    sheets[3].turn = Turn.of(-0.2, 0)
    if kind == "glass":
        sheets[0].material = 1
        sheets[0].at = vec(-240, 60, 120)
        sheets[1].at = vec(-620, 80, -420)
        sheets[1].turn = Turn.of(0.3, 0)
        sheets[2].at = vec(560, 40, -300)
        sheets[2].turn = Turn.of(-0.5, 0)
    if kind == "bend":
        for n in range(3):
            for j in range(GRID_Y):
                for i in range(GRID_X):
                    var u = Float32(i) / Float32(GRID_X - 1)
                    var v = Float32(j) / Float32(GRID_Y - 1)
                    sheets[n].heights.append(sin(u * 7 + v * 2 + Float32(n)) * 60 * v + cos(v * 5 + u * 3) * 24 * v)
    var eye = Eye(vec(0, 150, focal), Turn.of(0, -0.105), 0, 0, focal, 4, 1)
    stage.set(sheets, eye, 0, 0.1)
    stage.draw()
    stage.device.synchronize()
    var start = perf_counter_ns()
    for _ in range(20):
        stage.draw()
    stage.device.synchronize()
    print(stage.device.name(), "a frame in", Float64(perf_counter_ns() - start) / 20e6, "ms")
    var out = List[UInt32](length=width * height, fill=0)
    stage.device.read(stage.screen, 0, out.unsafe_ptr(), width * height)
    var bytes = Span(unsafe_ptr=out.unsafe_ptr().unsafe_bitcast[UInt8](), length=width * height * 4)
    with open("/home/daug/dev/dolly/work/swarm/scratch-01/room/out-" + kind + String(stage.thrift) + ".rgba", "w") as f:
        f.write_bytes(bytes)
