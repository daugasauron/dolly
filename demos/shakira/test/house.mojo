"""The room's walls and its floor, natively: windows hung on both walls and one thrown down, seen from three sides. Checks where the eye and the windows come to rest and writes a frame of each,
RGBA, to the file named.  Usage: house WIDTH HEIGHT FILE"""

from std.ffi import external_call
from std.sys import argv

from hall import ARC, CARRY, FLAT, Hall, Hand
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
    stage.metre = hall.metre()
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
    stage.built = False
    note(stage, hall, False)
    still(hall, stage, out)
    hall.tip()
    still(hall, stage, out)
    stage.built = True
    note(stage, hall, False)
    still(hall, stage, out)
    hall.to_yaw = 0.35
    hall.to_day = 1
    still(hall, stage, out)
    hall.home()
    hall.to_near = 1.2
    hall.focus(1)
    hall.onto_wall()
    still(hall, stage, out)
    expect(hall.before == 1 and hall.focused() == 1 and hall.stood == 1, "the eye stands before the window it hung")
    hall.go_out()
    still(hall, stage, out)
    hall.to_yaw = 2.6
    still(hall, stage, out)
    hall.straight()
    expect(not hall.windows[0].walled and hall.before == 0, "and it comes back before the seat")
    # Outside, looked away from, another taken out and onto a wall: the eye stands before the one with the keys.
    hall.go_out()
    hall.turn_round()
    hall.turn_round()
    expect(hall.focused() != 1, "the one left outside has not the keys")
    hall.go_out()
    hall.onto_wall()
    expect(hall.before == hall.focused() and not hall.windows[hall.find(hall.before)].outside, "it hangs in the room, and the eye goes to it")
    # Two pictures hang side by side on one wall; `h` leaves them there, and so does the flat desktop.
    hall.lay(FLAT)
    hall.kind(0, "picture")
    hall.kind(1, "picture")
    for id in range(1, 3):
        hall.focus(UInt64(id))
        hall.onto_wall()
        expect(hall.before == UInt64(id) and hall.focused() == UInt64(id), "the eye stands before the picture just hung")
    for again in range(2):
        still(hall, stage, out)
        var apart = abs(hall.sheets[0].at[2] - hall.sheets[1].at[2])
        expect(hall.sheets[0].at[0] * hall.sheets[1].at[0] > 0 and apart > Float32(hall.sheets[0].width + hall.sheets[1].width) * 0.4 * hall.sheets[0].scale, "side by side on one wall")
        if again == 0:
            hall.straight()
            expect(hall.focused() > 2 and hall.windows[0].walled and hall.windows[1].walled, "a program is before the eye, the pictures hang")
            hall.lay(FLAT)
            hall.lay(ARC)
            hall.to_yaw = 0.75
    hall.kind(0, "")
    hall.kind(1, "")
    hall.lay(ARC)
    hall.focus(1)
    hall.onto_wall()
    hall.focus(2)
    hall.onto_wall()
    hall.focus(3)
    hall.onto_pile()
    hall.focus(4)
    still(hall, stage, out)
    expect(hall.windows[0].walled and hall.windows[1].walled and hall.windows[2].piled and hall.focused() == 4, "two hang on walls, one lies")
    expect(hall.sheets[0].at[0] * hall.sheets[1].at[0] < 0, "on different walls")
    hall.to_yaw = -0.75
    hall.to_near = 1.6
    hall.to_pitch = -0.12
    hall.to_day = 0
    still(hall, stage, out)
    hall.turn_round()
    still(hall, stage, out)
    expect(hall.stood == 0 and hall.about > 3, "turned round to the fire, not to a wall")
    hall.turn_round()
    # Thrown by the hand: to the right onto that wall, down onto the pile.
    hall.focus(2)
    still(hall, stage, out)
    hall.hands.append(Hand(0, CARRY, 2, 0, 0, 0, 0, 0, 0, 0, 0))
    hall.hung[1].held = True
    hall.hung[1].speed = vec(Float32(height) * 4, 0, 0)
    hall.let_go(0)
    expect(hall.windows[1].walled and hall.hung[1].home[0] > 0, "thrown to the right it hangs on the right wall")
    expect(hall.hung[1].home[2] > hall.hung[0].home[2], "beside the one there")
    hall.focus(2)
    hall.hung[1].held = True
    hall.hung[1].speed = vec(0, -Float32(height) * 4, 0)
    hall.let_go(0)
    expect(hall.windows[1].piled and hall.hung[1].home[1] > hall.hung[2].home[1], "thrown down it lies on the one there")
    _ = hall.hands.pop(0)
    # The front one closed: the next one there comes to the front.
    hall.focus(1)
    hall.focus(4)
    hall.gone(4, stage)
    expect(hall.focused() == 1 and hall.sheets[0].lit, "the next one has the keys")
    # A window asks to fill what it is given with its first line or a later one: it is told its size once.
    for late in range(2):
        var fresh = Hall(width, height)
        fresh.open(Change(NEW, 1, 640, 480, 0, 0, late == 0, "default", 0, "terminal"))
        fresh.state(0, Change(NEW, 1, 640, 480, 0, 0, True, "default", 0, "terminal"))
        var told = 0
        for sent in fresh.outbox:
            told += 1 if sent.record.type == RESIZE else 0
        expect(told == 1, "told its size once")
    out.close()
    print("house passed")
