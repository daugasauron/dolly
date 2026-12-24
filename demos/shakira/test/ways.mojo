"""What a flat desktop has no room for, natively: a window pushed off to the shelf and brought back, one put behind
the seat, and the turn round to it. Checks where the eye and the windows come to rest and writes a frame of each,
RGBA, to the file named.  Usage: ways WIDTH HEIGHT FILE"""

from std.ffi import external_call
from std.sys import argv

from hall import ARC, Hall
from look import add
from shakira import note
from space import dot, length, vec
from stage import Sheet, Stage
from tina import NEW, SCROLL, Change, Record


def expect(met: Bool, what: String) raises:
    if not met:
        raise Error(what)


def still(mut hall: Hall, mut stage: Stage, mut out: FileHandle) raises:
    """The room come to rest, and its picture."""
    for _ in range(400):
        _ = hall.step(1.0 / 60)
    stage.floor = hall.floor()
    stage.metre = hall.metre()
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
    var out = open(String(argv()[3]), "w")
    note(stage, hall, False)
    still(hall, stage, out)
    hall.tip()
    note(stage, hall, False)
    still(hall, stage, out)
    # The ocean and the page to the shelf.
    hall.shelve(1)
    hall.shelve(2)
    note(stage, hall, True)
    still(hall, stage, out)
    expect(hall.sheets[0].scale < 0.4 and hall.sheets[1].scale < 0.4, "two stand small on the shelf")
    expect(hall.focused() == 4, "the keys stay with the front one")
    ref front = hall.sheets[3]
    var low = hall.eye.turn.back().of_vec(front.world(0, -Float32(front.height) * front.scale / 2) - hall.eye.at)
    ref tile = hall.sheets[0]
    var top = hall.eye.turn.back().of_vec(tile.world(0, Float32(tile.height + 2 * tile.strip) * tile.scale / 2) - hall.eye.at)
    expect(top[1] / -top[2] < low[1] / -low[2] + 0.02, "they are seen under it")
    # A press on the one that is small brings it back.
    var turned = hall.eye.turn.back().of_vec(hall.sheets[0].at - hall.eye.at)
    var x = Float32(width) / 2 - turned[0] / turned[2] * stage.focal()
    var y = Float32(height) / 2 + turned[1] / turned[2] * stage.focal()
    var under = stage.under(hall.eye, x, y, hall.sheets)
    expect(under[0] == 0, "it is met where it is seen")
    hall.down(stage, 0, x, y, Record.of(1), False)
    hall.up(stage, 0, x, y, Record.of(1))
    still(hall, stage, out)
    expect(hall.focused() == 1 and not hall.windows[0].shelved, "a press brings it to the front")
    # Pushed by the wheel until it is on the shelf.
    for _ in range(40):
        hall.push(0, 1.1)
    still(hall, stage, out)
    expect(hall.windows[0].shelved and hall.focused() == 4, "pushed far enough it is on the shelf")
    # The blocks behind the seat; then round to them, and back.
    hall.put_behind(3)
    still(hall, stage, out)
    expect(ahead(hall, 2) < 0 and hall.focused() == 4, "it hangs behind and the eye stayed")
    hall.turn_round()
    for _ in range(14):
        _ = hall.step(1.0 / 60)
    stage.set(hall.shown(), hall.eye, 0, 0.1)
    stage.draw()
    still(hall, stage, out)
    expect(hall.focused() == 3, "the one there has the keys")
    expect(abs(ahead(hall, 2) - hall.far()) < 1 and abs(hall.sheets[2].scale - hall.windows[2].scale) < 0.001, "it is sharp to the pixel there")
    hall.focus(4)
    still(hall, stage, out)
    expect(not hall.behind and abs(ahead(hall, 3) - hall.far()) < 1, "the one before is chosen and the eye turns back to it")
    out.close()
    print("ways passed")
