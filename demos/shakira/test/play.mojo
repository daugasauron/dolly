"""The hall driven by a hand, natively: a window carried and thrown, one tapped, the room turned, the cards.
Checks on the way that a point of a bent sheet is found again where it is seen, and writes the frames,
RGBA, to the file named.  Usage: play WIDTH HEIGHT PICTURES FILE"""

from std.ffi import external_call
from std.math import sin
from std.sys import argv

from hall import ARC, CARDS, ROW, Hall
from look import add
from sheet import DOOR, HEAD, SHEET, height as rise
from space import dot, vec
from stage import Sheet, Stage
from tina import NEW, POINTER, PRESS, PRIMARY, RELEASE, Change, Record
from tina.device import ReadWords


def pointer(action: UInt32) -> Record:
    var record = Record.of(POINTER, action)
    record.flags = PRIMARY
    return record^


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var hall = Hall(width, height)
    var stage = Stage(width, height)
    var sheets = List[Sheet]()
    add(stage, sheets, "ocean", 960, 540, "sailing.mp4")
    add(stage, sheets, "fluid", 960, 540, "fluid")
    add(stage, sheets, "web", 640, 720, "Ladybird")
    add(stage, sheets, "blocks", 900, 660, "ClassiCube")
    add(stage, sheets, "airtime", 960, 540, "Airtime")
    add(stage, sheets, "term", 960, 600, "terminal")
    for i in range(6):
        hall.open(Change(NEW, UInt64(i + 1), sheets[i].width, sheets[i].height, 0, 0, False, "default", 0, "window"))
        var kept = hall.sheets[i].copy()
        hall.sheets[i] = sheets[i].copy()
        hall.sheets[i].at = kept.at
        hall.sheets[i].seen = 0
        hall.sheets[i].lit = kept.lit
        hall.fit(i)
        hall.windows[i].opened = True
    # A door: a still picture of a canyon, every pixel of it twelve metres away.
    add(stage, sheets, "gorge", width, height, "gorge")
    hall.open(Change(NEW, UInt64(7), width, height, 0, 0, False, "default", 0, "window"))
    hall.sheets[6] = sheets[6].copy()
    hall.sheets[6].seen = 0
    hall.sheets[6].material = DOOR
    stage.room_for(hall.sheets[6])
    stage.device.copy(stage.pixels, hall.sheets[6].place, stage.pixels, sheets[6].place, sheets[6].taken)
    var fars = List[Float32](length=width * height, fill=12)
    stage.device.write(stage.pixels, hall.sheets[6].place + hall.sheets[6].fars, fars.unsafe_ptr().unsafe_bitcast[UInt32](), len(fars))
    hall.fit(6)
    hall.windows[6].opened = True
    for n in range(4):
        var x = Float32(n) * 260 - 420
        hall.walls.extend([x, Float32(40), Float32(-2600), Float32(0.94), Float32(0), Float32(0.34), Float32(0), Float32(1), Float32(0), Float32(230), Float32(150)])
    hall.focus(UInt64(4))
    hall.arrange()
    var out = open(String(argv()[4]), "w")
    var row = List[UInt32](length=width * height, fill=0)
    var w = Float32(width)
    var h = Float32(height)
    var worst: Float32 = 0
    var bent = 0
    for f in range(1380):
        var t = Float32(f)
        # A flat desktop; one drag on it tips it over; then the front window by its strip, swung and thrown.
        if f == 60:
            hall.down(stage, 0, w * 0.5, h * 0.994, pointer(PRESS), False)
        elif 60 < f < 100:
            hall.drag(stage, 0, w * (0.5 - 0.004 * (t - 60)), h * 0.994, pointer(2))
        elif f == 100:
            hall.up(stage, 0, w * 0.4, h * 0.994, pointer(RELEASE))
            hall.home()
        elif f == 220:
            for y in range(20, 60):
                if hall.hand(0) < 0 or hall.hands[0].does != 1:
                    hall.up(stage, 0, w * 0.45, h * 0.17, pointer(RELEASE))
                    hall.down(stage, 0, w * 0.45, h * Float32(y) * 0.005, pointer(PRESS), False)
            print("holds", hall.hands[0].does)
        elif 220 < f < 300:
            hall.drag(stage, 0, w * (0.45 + 0.16 * sin((t - 220) * 0.12)), h * (0.22 + 0.10 * sin((t - 220) * 0.07)), pointer(2))
        elif 300 <= f < 310:
            hall.drag(stage, 0, w * (0.45 + (t - 300) * 0.045), h * 0.24, pointer(2))
        elif f == 310:
            hall.up(stage, 0, w * 0.9, h * 0.24, pointer(RELEASE))
        elif f == 330:
            hall.focus(6)
        elif f == 400:
            hall.glaze()
        elif f == 460:
            hall.to_yaw = 0.7
            hall.to_pitch = -0.2
            hall.moving = True
        elif f == 520:
            hall.lay(CARDS)
        elif f == 600:
            hall.lay(ARC)
            hall.glaze()
            for n in range(5):
                hall.past.keep(stage, 6, hall.sheets[n], n * 4000)
        elif f == 640:
            hall.remember()
        elif f == 710:
            hall.past.pull(2)
        elif f == 760:
            hall.lay(ROW)
        elif f == 840:
            hall.knock(hall.order[0])
        elif f == 930:
            hall.lay(ARC)
        elif f == 990:
            hall.pointer_x = w * 0.45
            hall.pointer_y = h * 0.45
            hall.gone(hall.focused(), stage)
        elif f == 1130:
            hall.lay(ARC)
            hall.focus(7)
        elif f == 1200:
            hall.enter()
        _ = hall.step(1.0 / 60)
        stage.floor = hall.floor()
        stage.inside = hall.inside_of()
        stage.metre = hall.metre()
        stage.set(hall.shown(), hall.eye, t / 60, hall.yaw * 0.6 + 0.1)
        # What is under a point of the screen, taken out into the room and seen from the eye again, is that point.
        var x = w * (0.5 + 0.3 * sin(t * 0.7))
        var y = h * (0.42 + 0.2 * sin(t * 1.3))
        var under = stage.under(hall.eye, x, y, hall.sheets)
        if under[0] >= 0:
            ref s = hall.sheets[under[0]]
            var z = rise(ReadWords(unsafe_from_address=Int(stage.written.unsafe_ptr())), HEAD + under[0] * SHEET, under[1].x, under[1].y)[0]
            var seen = hall.eye.turn.back().of_vec(s.world(under[1].x, under[1].y, z) - hall.eye.at)
            var off = max(abs(w / 2 - seen[0] / seen[2] * stage.focal() - x), abs(h / 2 + seen[1] / seen[2] * stage.focal() - y))
            worst = max(worst, off)
            bent += 1 if s.heights else 0
        stage.draw()
        stage.device.read(stage.screen, 0, row.unsafe_ptr(), width * height)
        out.write_bytes(Span(unsafe_ptr=row.unsafe_ptr().unsafe_bitcast[UInt8](), length=width * height * 4))
    out.close()
    print("a point found again within", worst, "pixels,", bent, "of the times on a bent sheet")
    if worst > 1.5:
        raise Error("the pointer and the picture disagree")
