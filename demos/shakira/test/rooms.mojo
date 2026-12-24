"""The house, natively: its rooms from outside, a flight into one, a window carried from one to another. Checks where eye, windows
and keys come to be and writes a frame of each, RGBA, to the file named.  Usage: rooms WIDTH HEIGHT FILE SCALE"""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns

from hall import FLAT, Hall
from look import add
from shakira import note, signs
from space import length, vec
from stage import Sheet, Stage
from tina import FOCUS, NEW, POINTER, PRESS, RELEASE, Change, Record


def expect(met: Bool, what: String) raises:
    if not met:
        raise Error(what)


def seen(mut hall: Hall, mut stage: Stage) raises:
    """The scene as the next picture and the next press have it."""
    stage.floor = hall.floor()
    stage.here = hall.room
    stage.columns = hall.columns
    stage.floors = hall.floors
    stage.housed = hall.housed
    stage.pointed = hall.pointed if hall.out else hall.room
    stage.day = hall.day
    stage.set(hall.shown(), hall.eye, 0, 0.1)


def shoot(mut hall: Hall, mut stage: Stage, mut out: FileHandle, steps: Int = 400) raises:
    for _ in range(steps):
        _ = hall.step(1.0 / 60)
    note(stage, hall, False)
    seen(hall, stage)
    stage.draw()
    stage.device.synchronize()
    var start = perf_counter_ns()
    for _ in range(10):
        stage.draw()
    stage.device.synchronize()
    print("a frame", Float64(perf_counter_ns() - start) / 1e7, "ms, eye", hall.eye.at[0], hall.eye.at[1], hall.eye.at[2], "housed", hall.housed)
    var row = List[UInt32](length=hall.width * hall.height, fill=0)
    stage.device.read(stage.screen, 0, row.unsafe_ptr(), len(row))
    out.write_bytes(Span(unsafe_ptr=row.unsafe_ptr().unsafe_bitcast[UInt8](), length=len(row) * 4))


def keyed(hall: Hall) -> UInt64:
    """The window the programs were last told has the keys, 0 none."""
    var id = UInt64(0)
    for sent in hall.outbox:
        if sent.record.type == FOCUS:
            id = sent.id if sent.record.action == 1 else (UInt64(0) if id == sent.id else id)
    return id


def screen_of(hall: Hall, stage: Stage, i: Int) -> Tuple[Float32, Float32]:
    """Where the middle of a window is on the screen."""
    var to = hall.eye.turn.back().of_vec(hall.sheets[i].at + hall.cell(hall.windows[i].room) - hall.cell(hall.room) - hall.eye.at)
    var part = stage.focal() / -to[2]
    return (Float32(hall.width) / 2 + to[0] * part, Float32(hall.height) / 2 - to[1] * part)


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var hall = Hall(width, height)
    var stage = Stage(width, height)
    hall.resized(width, height, UInt32(Int(argv()[4])))
    var sheets = List[Sheet]()
    add(stage, sheets, "ocean", 960, 540, "sailing.mp4")
    add(stage, sheets, "web", 640, 720, "Ladybird")
    add(stage, sheets, "blocks", 900, 660, "ClassiCube")
    add(stage, sheets, "term", 960, 600, "terminal")
    add(stage, sheets, "term", 960, 600, "notes.txt")
    add(stage, sheets, "grid", 960, 540, "a table")
    add(stage, sheets, "fluid", 960, 540, "fluid")
    add(stage, sheets, "gorge", 1280, 720, "gorge.jpg")
    add(stage, sheets, "airtime", 960, 540, "airtime")
    add(stage, sheets, "video", 880, 496, "a film")
    add(stage, sheets, "term", 960, 600, "log")
    var rooms: List[Int] = [0, 0, 0, 0, 1, 1, 2, 2, 2, 3, 3]
    for i in range(len(sheets)):
        hall.opens = rooms[i]
        hall.open(Change(NEW, UInt64(i + 1), sheets[i].width, sheets[i].height, 0, 0, False, "default", 0, "window"))
        var kept = hall.sheets[i].copy()
        hall.sheets[i] = sheets[i].copy()
        hall.sheets[i].at = kept.at
        hall.sheets[i].room = kept.room
        hall.sheets[i].lit = kept.lit
        hall.fit(i)
        hall.windows[i].opened = True
    hall.opens = -1
    hall.focus(4)
    expect(hall.room == 0 and hall.focused() == 4 and keyed(hall) == 4, "windows opened in other rooms take neither eye nor keys")
    var out = open(String(argv()[3]), "w")
    signs(stage, hall)
    hall.tip()
    shoot(hall, stage, out)
    hall.leave()
    shoot(hall, stage, out, 45)
    shoot(hall, stage, out)
    expect(hall.housed and hall.gone_out == 1, "the eye is outside")
    # A window of another room lifted out and let go before a third.
    var from_ = screen_of(hall, stage, 7)
    var to = screen_of(hall, stage, 10)
    print("lifted at", from_[0], from_[1], "to", to[0], to[1])
    hall.down(stage, 0, from_[0], from_[1], Record.of(POINTER, PRESS), False)
    expect(hall.hands[0].id == 8 or hall.hands[0].id == 9 or hall.hands[0].id == 7, "a window of the third room is under the hand")
    var held = hall.hands[0].id
    hall.now += 400  # A finger rests before it lifts.
    var h = hall.find(held)
    for k in range(1, 11):
        var part = Float32(k) / 10 * 0.6
        hall.drag(stage, 0, from_[0] + (to[0] - from_[0]) * part, from_[1] + (to[1] - from_[1]) * part, Record.of(POINTER, 2))
        for _ in range(3):
            _ = hall.step(1.0 / 60)
    shoot(hall, stage, out, 60)
    expect(hall.hung[h].held, "it hangs from the hand")
    hall.drag(stage, 0, to[0], to[1], Record.of(POINTER, 2))
    hall.up(stage, 0, to[0], to[1], Record.of(POINTER, RELEASE))
    expect(hall.windows[h].room == 3 and hall.sheets[h].room == 3 and hall.focused() == 4 and hall.out, "it is in the fourth room now, and the keys stayed")
    shoot(hall, stage, out)
    # Pressed, it is gone to.
    var there = screen_of(hall, stage, h)
    hall.down(stage, 0, there[0], there[1], Record.of(POINTER, PRESS), False)
    hall.up(stage, 0, there[0], there[1], Record.of(POINTER, RELEASE))
    shoot(hall, stage, out, 40)
    shoot(hall, stage, out)
    expect(hall.room == 3 and hall.focused() == held and keyed(hall) == held and not hall.housed, "the eye is in the fourth room, before the window pressed, which has the keys")
    expect(length(hall.eye.at - vec(0, hall.eye.at[1], hall.far())) < 2, "at its seat")
    # Whichever window of a room is pressed is the front one inside; on the wall beside them, the nearest.
    for i in range(4):
        hall.leave()
        for _ in range(300):
            _ = hall.step(1.0 / 60)
        seen(hall, stage)
        var at = screen_of(hall, stage, i)
        hall.down(stage, 0, at[0], at[1], Record.of(POINTER, PRESS), False)
        hall.up(stage, 0, at[0], at[1], Record.of(POINTER, RELEASE))
        expect(hall.room == 0 and hall.focused() == UInt64(i + 1), String("the window pressed is the front one: ", i + 1, ", not ", hall.focused(), " at ", at[0], " ", at[1]))
    shoot(hall, stage, out)
    hall.focus(1)
    shoot(hall, stage, out)
    hall.go(3)
    hall.focus(held)
    for _ in range(200):
        _ = hall.step(1.0 / 60)
    hall.beside(1, True)
    shoot(hall, stage, out, 38)
    shoot(hall, stage, out)
    expect(hall.room == 0 and hall.windows[h].room == 0 and hall.focused() == held and not hall.housed, "with the eye it went on to the first")
    hall.lay(FLAT)
    hall.go(1)
    shoot(hall, stage, out)
    expect(hall.layout == FLAT and hall.focused() == 6, "the second room's own desktop")
    # The house's past: ten minutes of it, a window opened in the middle of them, and pictures that differ.
    for k in range(200):
        _ = hall.past.keep(stage, 4, hall.sheets[4 + k // 50], k * 3000)
        if k >= 100:
            _ = hall.past.keep(stage, 2, hall.sheets[1], k * 3000)
    var before = len(hall.past.moments)
    expect(hall.past.keep(stage, 9, hall.sheets[8], 700000) and hall.past.keep(stage, 9, hall.sheets[8], 701000), "a new window's first picture gives way to its next")
    expect(len(hall.past.moments) == before + 1 and not hall.past.keep(stage, 9, hall.sheets[8], 702900), "and is kept once")
    hall.past.forget(stage, 9)
    var own = List[Int]()
    for n in range(len(hall.past.moments)):
        if hall.past.moments[n].id == 4:
            own.append(hall.past.moments[n].at)
    expect(own[0] == 0 and own[len(own) - 1] == 597000 and len(own) <= 12, "the first moment and the last are kept")
    expect(own[len(own) - 1] - own[len(own) - 2] < 10000 and own[1] - own[0] > 30000, "the late ones close together, the early ones far apart")
    hall.leave()
    for _ in range(200):
        _ = hall.step(1.0 / 60)
    hall.now = 600000
    hall.remember()
    expect(hall.past.whole and hall.past.reach() == 600000, "all of it can be reached")
    hall.down(stage, 0, Float32(stage.width) * 0.9, Float32(stage.height) * 0.5, Record.of(POINTER, PRESS), False)
    hall.drag(stage, 0, Float32(stage.width) * 0.3, Float32(stage.height) * 0.5, Record.of(POINTER, 2))
    hall.up(stage, 0, Float32(stage.width) * 0.3, Float32(stage.height) * 0.5, Record.of(POINTER, RELEASE))
    expect(hall.out and hall.past.whole and hall.past.ago > 400000, "a drag to the left goes back, and stays there")
    var then = hall.shown()
    expect(then[1].seen == 0 and then[3].seen > 0 and then[3].place != hall.sheets[3].place, "one not open yet is away, another has its old picture")
    shoot(hall, stage, out)
    hall.down(stage, 0, 50, 50, Record.of(POINTER, PRESS), False)
    hall.up(stage, 0, 50, 50, Record.of(POINTER, RELEASE))
    expect(hall.out and not hall.past.whole and hall.shown()[1].seen > 0, "a press is now again")
    # A program's own past: a drag goes back in it, a press beside it closes it.
    hall.enter(0)
    if hall.layout == FLAT:
        hall.tip()
    hall.focus(4)
    for _ in range(300):
        _ = hall.step(1.0 / 60)
    hall.remember()
    for _ in range(200):
        _ = hall.step(1.0 / 60)
    seen(hall, stage)
    var on = screen_of(hall, stage, hall.find(4))
    hall.down(stage, 0, on[0], on[1], Record.of(POINTER, PRESS), False)
    hall.drag(stage, 0, on[0] - Float32(hall.css(60)), on[1], Record.of(POINTER, 2))
    hall.up(stage, 0, on[0] - Float32(hall.css(60)), on[1], Record.of(POINTER, RELEASE))
    expect(hall.past.open == 4 and hall.past.pulled == 2, "a drag on the window itself goes back, too")
    hall.past.pulled = 0
    var low = Float32(stage.height) * 0.05
    hall.down(stage, 0, Float32(stage.width) * 0.9, low, Record.of(POINTER, PRESS), False)
    hall.drag(stage, 0, Float32(stage.width) * 0.9 - Float32(hall.css(100)), low, Record.of(POINTER, 2))
    hall.up(stage, 0, Float32(stage.width) * 0.9 - Float32(hall.css(100)), low, Record.of(POINTER, RELEASE))
    expect(hall.past.open == 4 and hall.past.pulled == 3 and hall.past.when(hall.now) > 0, "a drag to the left pulls earlier pictures before it")
    shoot(hall, stage, out)
    hall.down(stage, 0, 6, Float32(stage.height) * 0.04, Record.of(POINTER, PRESS), False)
    hall.up(stage, 0, 6, Float32(stage.height) * 0.04, Record.of(POINTER, RELEASE))
    expect(hall.past.open == 0, "a press beside it closes it")
    hall.remember()
    var all = hall.past.count()
    for _ in range(200):
        _ = hall.step(1.0 / 60)
    for n in range(len(hall.past.moments)):
        if hall.past.moments[n].id == 4 and hall.past.back(n) == 0:
            expect(hall.past.moments[n].sheet.seen == 0, "a still window does not stand behind itself")
    expect(all == len(own) - 1, "its last moment is what it shows")
    hall.past.pull(1)
    hall.past.drew(4)
    expect(hall.past.count() == len(own) and hall.past.pulled == 2, "once it draws, that was its last moment")
    hall.remember()
    hall.due[1] = 9
    hall.renamed = True
    signs(stage, hall)
    hall.leave()
    for _ in range(400):
        _ = hall.step(1.0 / 60)
    # What is seen until the room's kernel is compiled: the processor's sketch, coarse at once and then finer.
    stage.built = False
    for look in range(2):
        var steps = List[Int]()
        var start = perf_counter_ns()
        while stage.sketch_step > 0 or len(steps) == 0:
            if stage.sketch():
                steps.append(stage.sketched)
                print("sketch of", stage.sketched, "after", Float64(perf_counter_ns() - start) / 1e6, "ms")
                if stage.sketched == 16 or stage.sketched == 2:
                    shoot(hall, stage, out, 1)
        expect(steps[0] == 16 and steps[len(steps) - 1] == 2, "it became finer step by step")
        hall.enter(0)
        for _ in range(200):
            _ = hall.step(1.0 / 60)
        stage.here = hall.room
        stage.housed = hall.housed
        stage.set(hall.shown(), hall.eye, 1, 0.1)
    out.close()
    print("rooms passed")
