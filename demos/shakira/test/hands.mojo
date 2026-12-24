"""What a hand does to a window, natively: click, drag, edge, double click, the marks, the menu, the finder. Checks where windows
come to be and writes a frame of each step, RGBA, to the file named.  Usage: hands WIDTH HEIGHT FILE SCALE"""

from std.ffi import external_call
from std.sys import argv

from front import Front
from hall import Hall, Wish
from look import add
from shakira import act, label, room_menu, signs, window_menu
from space import length, vec
from stage import Sheet, Stage
from tina import NEW, POINTER, PRESS, RELEASE, RESIZE, Change, Record


def expect(met: Bool, what: String) raises:
    if not met:
        raise Error(what)


comptime Point = Tuple[Float32, Float32]


def there(x: Float32, y: Float32) -> Point:
    return (x, y)


struct Room(Movable):
    var hall: Hall
    var stage: Stage
    var front: Front
    var out: FileHandle
    var frames: Int

    def __init__(out self, width: Int, height: Int, scale: Int, path: String) raises:
        self.hall = Hall(width, height)
        self.stage = Stage(width, height)
        self.front = Front()
        self.out = open(path, "w")
        self.frames = 0
        self.hall.resized(width, height, UInt32(scale))

    def settle(mut self, steps: Int = 300) raises:
        for _ in range(steps):
            self.hall.now += 16
            _ = self.hall.step(1.0 / 60)
            self.answer()
        self.set()

    def set(mut self) raises:
        self.stage.floor = self.hall.floor()
        self.stage.here = self.hall.room
        self.stage.columns = self.hall.columns
        self.stage.floors = self.hall.floors
        self.stage.housed = self.hall.housed
        self.stage.pointed = self.hall.pointed if self.hall.out else self.hall.room
        self.stage.day = self.hall.day
        self.stage.set(self.hall.shown(), self.hall.eye, 0, 0.1)

    @inline(.never)
    def open(mut self, there: Int, id: UInt64, sheet: Sheet, name: String) raises:
        """A program's window in the room THERE, with the picture of the SHEET; the second takes no size but its own."""
        var wish = Wish(there, name)
        wish.began = 1
        self.hall.wishes.append(wish^)
        self.hall.open(Change(NEW, id, sheet.width, sheet.height, 0, 0, id != 2, "text", 0, name))
        self.hall.sheets[Int(id) - 1].strip = self.hall.strip()
        self.hall.sheets[Int(id) - 1].stale = True

    @inline(.never)
    def answer(mut self) raises:
        """The programs do what they are told: a RESIZE is a new size."""
        var sent = self.hall.outbox.copy()
        self.hall.outbox.clear()
        for one in sent:
            var i = self.hall.find(one.id)
            if one.record.type != RESIZE or i < 0 or not self.hall.windows[i].fill:
                continue
            self.hall.state(i, Change(NEW, one.id, Int(one.record.x), Int(one.record.y), 0, 0, True, "text", 0, self.hall.windows[i].title))

    def shoot(mut self, begun: Bool = False) raises:
        for i in range(len(self.hall.windows)):
            if self.hall.sheets[i].stale:
                self.stage.room_for(self.hall.sheets[i])
                self.hall.windows[i].relabel = True
            if self.hall.windows[i].relabel:
                label(self.stage, self.hall, i)
                self.hall.windows[i].relabel = False
        _ = self.front.update(self.stage, self.hall, begun)
        self.set()
        self.stage.draw()
        self.stage.device.synchronize()
        var row = List[UInt32](length=self.hall.width * self.hall.height, fill=0)
        self.stage.device.read(self.stage.screen, 0, row.unsafe_ptr(), len(row))
        self.out.write_bytes(Span(unsafe_ptr=row.unsafe_ptr().unsafe_bitcast[UInt8](), length=len(row) * 4))
        self.frames += 1

    def point(self, id: UInt64, u: Float32, v: Float32) -> Point:
        """Where the window's point is on the screen: U, V from its middle in halves of its picture, y up; past 1 in V its strip."""
        var i = self.hall.find(id)
        ref s = self.hall.sheets[i]
        var y = v * Float32(s.height) / 2 if v <= 1 else Float32(s.height) / 2 + (v - 1) * Float32(s.strip)
        var at = s.at + s.turn.of_vec(vec(u * Float32(s.width) / 2, y, 0) * s.scale)
        var to = self.hall.eye.turn.back().of_vec(at - self.hall.eye.at)
        var part = self.stage.focal() / -to[2]
        return (Float32(self.hall.width) / 2 + to[0] * part, Float32(self.hall.height) / 2 - to[1] * part)

    def press(mut self, at: Point, button: UInt32 = 0) raises:
        var record = Record.of(POINTER, PRESS)
        record.flags = 1 | button << 8
        self.set()
        self.hall.down(self.stage, 0, at[0], at[1], record^, False)

    def move(mut self, at: Point) raises:
        self.set()
        self.hall.drag(self.stage, 0, at[0], at[1], Record.of(POINTER, 2))

    def release(mut self, at: Point) raises:
        self.set()
        self.hall.up(self.stage, 0, at[0], at[1], Record.of(POINTER, RELEASE))

    def click(mut self, at: Point) raises:
        self.press(at)
        self.release(at)

    def pull(mut self, from_: Point, to: Point) raises:
        self.press(from_)
        for n in range(1, 11):
            var part = Float32(n) / 10
            self.move(there(from_[0] + (to[0] - from_[0]) * part, from_[1] + (to[1] - from_[1]) * part))
            self.settle(2)

    def near(self, a: Point, b: Point, most: Float32, what: String) raises:
        expect(abs(a[0] - b[0]) <= most and abs(a[1] - b[1]) <= most, String(what, ": ", a[0], ",", a[1], " not ", b[0], ",", b[1]))


@inline(.never)
def clicked(mut room: Room) raises:
    # A click on a window at the side: it has the keys, and nothing has moved.
    var other = room.hall.order[1]
    var was = room.point(other, 0, 0)
    room.click(room.point(other, 0.2, 0.2))
    room.settle()
    expect(room.hall.focused() == other, "clicked, it has the keys")
    room.near(room.point(other, 0, 0), was, 3, "clicked, it stays")
    room.shoot()


@inline(.never)
def carried(mut room: Room) raises:
    var other = room.hall.focused()
    # Dragged by its title it goes with the hand and stays where it is let go.
    var hold = room.point(other, -0.3, 1.5)
    var to = there(hold[0] + 160, hold[1] + 90)
    room.pull(hold, to)
    room.settle(30)
    room.near(room.point(other, -0.3, 1.5), to, 6, "carried, it is under the hand")
    room.shoot()
    room.release(to)
    room.settle()
    room.near(room.point(other, -0.3, 1.5), to, 6, "let go, it stays")


@inline(.never)
def pulled_at(mut room: Room) raises:
    var other = room.hall.focused()
    # Its lower right edge pulled: the corner goes with the hand, the opposite one stays.
    var i = room.hall.find(other)
    var corner = room.point(other, 1, -1)
    var kept = room.point(other, -1, 1)
    print("shape at the corner:", room.hall.pointer_shape(room.stage, corner[0], corner[1]))
    expect(room.hall.pointer_shape(room.stage, corner[0], corner[1]) == "nwse-resize", "the corner's cursor")
    var pulled = there(corner[0] - 130, corner[1] - 70)
    room.pull(corner, pulled)
    room.settle(80)
    room.near(room.point(other, 1, -1), pulled, 14, "the corner goes with the hand")
    room.near(room.point(other, -1, 1), kept, 14, "the opposite one stays")
    room.release(pulled)
    room.shoot()


@inline(.never)
def doubled(mut room: Room) raises:
    var other = room.hall.focused()
    var i: Int
    var width = room.hall.width
    # A second press on its title soon after the first: as large as the screen, sharp; again: as it was.
    var before = room.point(other, 0, 0)
    room.click(room.point(other, -0.2, 1.5))
    room.click(room.point(other, -0.2, 1.5))
    room.settle()
    i = room.hall.find(other)
    expect(room.hall.windows[i].large, "a double click makes it large")
    var left = room.point(other, -1, 1)
    var right = room.point(other, 1, -1)
    print("large from", left[0], left[1], "to", right[0], right[1], "size", room.hall.sheets[i].width, room.hall.sheets[i].height)
    expect(left[0] < 12 and right[0] > Float32(width) - 12, "it fills the screen's width")
    room.shoot()
    room.click(room.point(other, -0.2, 1.5))
    room.click(room.point(other, -0.2, 1.5))
    room.settle()
    print("as it was", room.point(other, 0, 0)[0], before[0], "large", room.hall.windows[room.hall.find(other)].large)
    room.shoot()


@inline(.never)
def looked(mut room: Room) raises:
    var width = room.hall.width
    # Beside the windows the room turns with the hand.
    var x = Float32(width) * 0.5
    var free = there(x, Float32(12))
    var yaw = room.hall.to_yaw
    room.pull(free, there(x + 300, 12))
    room.shoot()
    room.release(there(x + 300, 12))
    expect(room.hall.to_yaw > yaw + 0.1, "the room turns")
    room.settle()


@inline(.never)
def boards(mut room: Room) raises:
    # What lies on the screen: the leader's keys, a window's menu, the room's, the finder.
    room.shoot(True)
    room.front.open_menu(window_menu(room.hall, 0), 500, 200)
    room.shoot()
    room.front.shut()
    act("programs", room.hall, room.front)
    room.shoot()
    _ = room.front.finder.key("b", False)
    _ = room.front.finder.key("l", False)
    room.shoot()
    room.front.shut()
    # Put away by its mark, and closed by another.
    room.hall.home()
    room.settle()
    print("frames", room.frames)


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var room = Room(width, height, Int(argv()[4]), String(argv()[3]))
    room.front.read_icons("/tmp/shakira-icons")
    var sheets = List[Sheet]()
    add(room.stage, sheets, "term", 960, 600, "terminal")
    add(room.stage, sheets, "web", 640, 720, "Ladybird")
    add(room.stage, sheets, "blocks", 900, 660, "ClassiCube")
    add(room.stage, sheets, "ocean", 960, 540, "sailing.mp4")
    add(room.stage, sheets, "grid", 960, 540, "a table")
    var rooms: List[Int] = [0, 0, 0, 1, 2]
    var names: List[String] = ["terminal", "Ladybird", "ClassiCube", "sailing.mp4", "a table"]
    room.hall.begin()
    for i in range(len(sheets)):
        room.open(rooms[i], UInt64(i + 1), sheets[i], names[i])
    signs(room.stage, room.hall)
    room.settle()
    room.shoot()
    room.hall.enter(0)
    room.settle()
    room.hall.tidy(0)
    room.settle()
    room.shoot()
    if width < height:
        act("programs", room.hall, room.front)
        room.shoot()
        act("menu", room.hall, room.front)
        room.shoot()
        print("frames", room.frames)
        return
    clicked(room)
    carried(room)
    pulled_at(room)
    doubled(room)
    looked(room)
    boards(room)
