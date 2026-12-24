"""The room's walls and its floor, natively: windows hung on both walls and one thrown down, seen from three sides. Checks where the eye and the windows come to rest and writes a frame of each,
RGBA, to the file named.  Usage: house WIDTH HEIGHT FILE"""

from std.ffi import external_call
from std.sys import argv

from hall import CARDS, Hall
from look import add
from shakira import note
from space import dot, length, vec
from stage import Sheet, Stage
from tina import NEW, RESIZE, SCROLL, Change, Record


def expect(met: Bool, what: String) raises:
    if not met:
        raise Error(what)


def still(mut hall: Hall, mut stage: Stage, mut out: FileHandle) raises:
    """The room come to rest, and its picture."""
    for _ in range(400):
        _ = hall.step(1.0 / 60)
    stage.floor = hall.floor()
    stage.day = hall.day
    stage.set(hall.shown(), hall.eye, 0, 0.1)
    stage.draw()
    var row = List[UInt32](length=hall.width * hall.height, fill=0)
    stage.device.read(stage.screen, 0, row.unsafe_ptr(), len(row))
    out.write_bytes(Span(unsafe_ptr=row.unsafe_ptr().unsafe_bitcast[UInt8](), length=len(row) * 4))


def ahead(hall: Hall, i: Int) -> Float32:
    """How far before the eye the window hangs, below 0 behind it."""
    return dot(hall.sheets[i].at - hall.eye.at, hall.eye.turn.of_vec(vec(0, 0, -1)))


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var hall = Hall(width, height)
    var stage = Stage(width, height)
    hall.resized(width, height, UInt32(Int(argv()[4])))
    expect(hall.fingers, "a phone has the buttons from the start")
    var size = hall.asked()
    var sheets = List[Sheet]()
    add(stage, sheets, "ocean", 960, 540, "sailing.mp4")
    add(stage, sheets, "web", 640, 720, "Ladybird")
    add(stage, sheets, "blocks", 900, 660, "ClassiCube")
    add(stage, sheets, "term", 960, 600, "terminal")
    for i in range(4):
        hall.open(Change(NEW, UInt64(i + 1), sheets[i].width, sheets[i].height, 0, 0, False, "default", 0, "window"))
        var kept = hall.sheets[i].copy()
        hall.sheets[i] = sheets[i].copy()
        hall.sheets[i].at = kept.at
        hall.sheets[i].lit = kept.lit
        hall.fit(i)
        hall.windows[i].opened = True
    hall.focus(4)
    print("asked", size[0], size[1], "bar", hall.bar(), "rows", hall.rows())
    var out = open(String(argv()[3]), "w")
    stage.built = True
    hall.arrange()
    note(stage, hall, False)
    still(hall, stage, out)
    var each = hall.across_bar()
    var keys = List[String]()
    for n in range(len(hall.buttons())):  # The middle of each, from the lower edge up.
        var x = (Float32(n % each) + 0.5) * Float32(width) / Float32(each)
        var y = Float32(hall.height - hall.bar()) + (Float32(n // each) + 0.5) * Float32(hall.css(44))
        keys.append(hall.pressed(1, x, y))
        expect(keys[n] == hall.buttons()[n][1], "the button under the finger")
        _ = hall.hands.pop(0)
    expect(hall.pressed(1, Float32(width) / 2, Float32(hall.height - hall.bar() - 2)) == "", "over the buttons is the room's")
    hall.programs = [(String("shell"), String("terminal")), (String("files"), String("adele")), (String("web"), String("ladybird"))]
    hall.menu = True
    note(stage, hall, False)
    still(hall, stage, out)
    expect(hall.pressed(1, 5, Float32(height - hall.bar() + 5)) == "1", "the first program is under the finger")
    _ = hall.hands.pop(0)
    expect(hall.pressed(1, Float32(width) - 5, Float32(height - 5)) == "e", "the last button leads back")
    _ = hall.hands.pop(0)
    hall.menu = False
    hall.tip()
    note(stage, hall, False)
    still(hall, stage, out)
    hall.onto_wall()
    note(stage, hall, False)
    still(hall, stage, out)
    expect(hall.buttons()[3][0] == "fetch", "a program hangs on the wall")
    hall.focus(1)
    hall.fetch()
    note(stage, hall, False)
    still(hall, stage, out)
    expect(hall.focused() == 4 and not hall.windows[3].walled and hall.buttons()[3][0] == "wall", "fetched home, though another had the keys")
    hall.turn_round()
    expect(hall.behind, "at the fire")
    hall.lay(CARDS)
    for _ in range(400):
        _ = hall.step(1.0 / 60)
    expect(not hall.behind and abs(hall.yaw) < 0.1, "the cards are before the eye")
    out.close()
    print("fingers passed")
