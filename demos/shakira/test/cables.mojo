"""What a hand does with a cable, natively: it pulls one out of a window, lets go in the air, where a box is wished for, plugs it into the
box, pulls it out again. The programs are played by files in /tmp/cable. A frame of each step goes to the file named.
Usage: cables WIDTH HEIGHT FILE SCALE"""

from std.ffi import external_call
from std.os import makedirs
from std.os.path import exists
from std.sys import argv

from cable import socket
from hands import Point, Room, expect
from look import add
from stage import Sheet, Stage

comptime PHOTO = 901
comptime EDGES = 902


def said(number: Int, name: String, text: String) raises:
    makedirs(String("/tmp/cable/", number), exist_ok=True)
    with open(String("/tmp/cable/", number, "/", name), "w") as f:
        f.write(text)


def plug(room: Room, id: UInt64, pours: Bool) -> Point:
    var there = room.stage.on_screen(socket(room.hall.sheets[room.hall.find(id)], pours))
    return (there[0], there[1])


def listened(mut room: Room) raises:
    room.hall.now += 200
    _ = room.hall.cables.look(room.hall.now)


def shoot(mut room: Room) raises:
    room.stage.strands = room.hall.strands()
    room.shoot()


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var room = Room(width, height, Int(argv()[4]), String(argv()[3]))
    var pictures = List[Sheet]()
    add(room.stage, pictures, "ocean", 960, 540, "ocean")
    add(room.stage, pictures, "grid", 960, 540, "grid")
    said(PHOTO, "run", "1 ended 0 0 2354187 /workspace/great-wave.jpg\n")
    said(EDGES, "line", "0\nmagick - -edge 1 png:-\n")
    said(EDGES, "run", "1 ended 0 0 0 /tmp/cable/902/out.1\n")
    room.hall.begin()
    room.open(0, 1, pictures[0], "great-wave.jpg")
    room.hall.cables.open(PHOTO, 1)
    room.settle(1)
    room.hall.enter(0)
    room.settle()
    listened(room)
    room.settle(60)
    shoot(room)
    room.settle(60)
    # Out of the photograph, into the air.
    var from_ = plug(room, 1, True)
    var air: Point = (min(from_[0] + Float32(width) * 0.16, Float32(width) * 0.94), Float32(height) * 0.62)
    room.press(from_)
    expect(room.hall.cables.pulled == 1, "a press on the socket takes the cable")
    for n in range(12):
        var part = Float32(n + 1) / 12
        room.move((from_[0] + (air[0] - from_[0]) * part, from_[1] + (air[1] - from_[1]) * part))
        room.settle(2)
    shoot(room)
    room.release(air)
    expect(len(room.hall.wishes) == 1 and room.hall.wishes[0].command == String("box --from ", PHOTO), "let go in the air, a box is wished for")
    room.hall.wishes[0].began = 1
    room.open(0, 2, pictures[1], "edges")
    room.hall.wishes.clear()  # The one the test itself added.
    room.hall.cables.open(EDGES, 2)
    room.settle()
    shoot(room)
    room.settle(200)
    if width > height:  # Beside each other, the source left, and both seen.
        expect(plug(room, 1, True)[0] < plug(room, 2, False)[0], "the box hangs on its source's right")
        expect(plug(room, 1, False)[0] > 0 and plug(room, 2, True)[0] < Float32(width), "and both are seen")
    listened(room)
    expect(room.hall.cables.rope(1, 0) >= 0 and room.hall.cables.rope(1, 2) < 0, "nothing is plugged into it yet: the cable hangs loose")
    # From the one into the other.
    from_ = plug(room, 1, True)
    var to = room.point(2, 0.1, 0.1)
    room.press(from_)
    for n in range(12):
        var part = Float32(n + 1) / 12
        room.move((from_[0] + (to[0] - from_[0]) * part, from_[1] + (to[1] - from_[1]) * part))
        room.settle(3)
    expect(room.hall.cables.over == 2, "over the box it is about to go in")
    room.release(to)
    expect(exists("/tmp/cable/902/want"), "the box is told")
    with open("/tmp/cable/902/want", "r") as f:
        expect(f.read() == String("from ", PHOTO, "\n"), "whose output it reads")
    said(EDGES, "line", String(PHOTO, "\nmagick - -edge 1 png:-\n"))
    said(EDGES, "run", "2 ended 0 2354187 52597 /tmp/cable/902/out.2\n")
    listened(room)
    room.settle(20)
    shoot(room)
    room.settle(400)
    expect(room.hall.cables.rope(1, 2) >= 0 and room.hall.cables.rope(1, 0) < 0, "one cable hangs between them")
    expect(not room.hall.moving, "and it comes to rest")
    shoot(room)
    # As the house is left, so it is opened again.
    var kept = room.hall.cables.kept(EDGES, "box --from 5")
    expect(kept == String("CABLE=", EDGES, " box --from ", PHOTO, " 'magick - -edge 1 png:-'"), "a box is kept with its line and its cable: " + kept)
    expect(room.hall.cables.given(kept) == EDGES and kept.startswith("box --from") and room.hall.cables.next == EDGES + 1, "and is opened with its number")
    # Not in a ring: what the box puts out cannot be what it reads.
    expect(room.hall.cables.feeds(1, 2) and not room.hall.cables.feeds(2, 1), "who feeds whom")
    # Out again.
    var end = plug(room, 2, False)
    room.press(end)
    var away: Point = (end[0], end[1] + Float32(height) * 0.2)
    room.move(away)
    room.settle(20)
    shoot(room)
    room.release(away)
    said(EDGES, "line", "0\nmagick - -edge 1 png:-\n")
    listened(room)
    room.settle(200)
    expect(room.hall.cables.rope(1, 2) < 0 and len(room.hall.wishes) == 0, "pulled out, and no new box for it")
    print("cables: all as it should be")
