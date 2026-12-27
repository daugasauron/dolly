"""What a hand does to a window, natively: click, drag, edge, double click, the marks, the menu, the finder. Checks where windows
come to be and writes a frame of each step, RGBA, to the file named
(built with -D LOGIC: only checks, and compiles in a minute).  Usage: hands WIDTH HEIGHT FILE SCALE"""

from std.ffi import external_call
from std.sys import argv, is_defined

from finder import PACKAGE, Entry
from front import Front, told_by_amy
from hall import HOLD, LIFT, ROOM, Hall, Wish, wrapped
from look import add
from shakira import act, label, room_menu, signs, window_menu
from space import length, vec
from stage import Sheet, Stage
from supply import AGAIN, Need, Supply
from told import command
from tina import CLOSE, FOCUS, KEY, NEW, POINTER, PRESS, RELEASE, RESIZE, SCROLL, Change, Record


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
    var pictures: List[Sheet]  # What each window shows as long as it has its first size.

    def __init__(out self, width: Int, height: Int, scale: Int, path: String) raises:
        self.hall = Hall(width, height)
        self.stage = Stage(width, height)
        self.front = Front()
        self.out = open(path, "w")
        self.frames = 0
        self.pictures = List[Sheet]()
        self.hall.resized(width, height, UInt32(scale))

    @inline(.never)
    def settle(mut self, steps: Int = 300) raises:
        for _ in range(steps):
            self.hall.now += 16
            _ = self.hall.step(1.0 / 60)
            self.answer()
        self.set()

    @inline(.never)
    def set(mut self) raises:
        self.stage.floor = self.hall.floor()
        self.stage.here = self.hall.room
        self.stage.columns = self.hall.columns
        self.stage.floors = self.hall.floors
        self.stage.housed = self.hall.housed
        self.stage.pointed = self.hall.pointed if self.hall.out or self.hall.doll.held else self.hall.room
        self.stage.model = self.hall.doll.pose.copy()
        self.stage.nested = self.hall.doll.rest.copy()
        self.stage.lights = self.hall.lights()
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
        self.pictures.append(sheet.copy())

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

    @inline(.never)
    def shoot(mut self, begun: Bool = False) raises:
        for i in range(len(self.hall.windows)):
            if self.hall.sheets[i].stale:
                self.stage.room_for(self.hall.sheets[i])
                if self.pictures[i].width == self.hall.sheets[i].width and self.pictures[i].height == self.hall.sheets[i].height:
                    self.stage.device.copy(self.stage.pixels, self.hall.sheets[i].place, self.stage.pixels, self.pictures[i].place, self.pictures[i].width * self.pictures[i].height)
                else:
                    var plain = List[UInt32](length=self.hall.sheets[i].width * self.hall.sheets[i].height, fill=0xFF8090A0)
                    self.stage.device.write(self.stage.pixels, self.hall.sheets[i].place, plain.unsafe_ptr(), len(plain))
                self.stage.halves(self.hall.sheets[i])
                self.hall.windows[i].relabel = True
            if self.hall.windows[i].relabel:
                label(self.stage, self.hall, i)
                self.hall.windows[i].relabel = False
        _ = self.front.update(self.stage, self.hall, begun)
        self.set()
        self.frames += 1
        comptime if is_defined["LOGIC"]():
            return
        self.stage.draw()
        self.stage.device.synchronize()
        var row = List[UInt32](length=self.hall.width * self.hall.height, fill=0)
        self.stage.device.read(self.stage.screen, 0, row.unsafe_ptr(), len(row))
        self.out.write_bytes(Span(unsafe_ptr=row.unsafe_ptr().unsafe_bitcast[UInt8](), length=len(row) * 4))

    @inline(.never)
    def film(mut self, pictures: Int) raises:
        for _ in range(pictures):
            self.settle(15)
            self.shoot()

    @inline(.never)
    def point(self, id: UInt64, u: Float32, v: Float32) -> Point:
        """Where the window's point is on the screen: U, V from its middle in halves of its picture, y up; past 1 in V its strip."""
        var i = self.hall.find(id)
        ref s = self.hall.sheets[i]
        var y = v * Float32(s.height) / 2 if v <= 1 else Float32(s.height) / 2 + (v - 1) * Float32(s.strip)
        var at = s.at + s.turn.of_vec(vec(u * Float32(s.width) / 2, y, 0) * s.scale)
        var to = self.hall.eye.turn.back().of_vec(at - self.hall.eye.at)
        var part = self.stage.focal() / -to[2]
        return (Float32(self.hall.width) / 2 + to[0] * part, Float32(self.hall.height) / 2 - to[1] * part)

    @inline(.never)
    def press(mut self, at: Point, button: UInt32 = 0) raises:
        var record = Record.of(POINTER, PRESS)
        record.flags = 1 | button << 8
        self.set()
        self.hall.down(self.stage, 0, at[0], at[1], record^, False)

    @inline(.never)
    def move(mut self, at: Point) raises:
        self.set()
        self.hall.drag(self.stage, 0, at[0], at[1], Record.of(POINTER, 2))

    @inline(.never)
    def release(mut self, at: Point) raises:
        self.set()
        self.hall.up(self.stage, 0, at[0], at[1], Record.of(POINTER, RELEASE))

    @inline(.never)
    def wheel(mut self, at: Point, by: Int) raises:
        """The wheel turned by BY thousandths of a pixel, down where that is above 0."""
        self.set()
        self.hall.pointer_x = at[0]
        self.hall.pointer_y = at[1]
        var record = Record.of(SCROLL)
        record.y = Int32(by)
        self.hall.scroll(self.stage, record^, False)

    def sent(self, id: UInt64) -> Bool:
        for one in self.hall.outbox:
            if one.id == id and one.record.type == SCROLL:
                return True
        return False

    @inline(.never)
    def click(mut self, at: Point) raises:
        self.press(at)
        self.release(at)

    @inline(.never)
    def pull(mut self, from_: Point, to: Point) raises:
        self.press(from_)
        for n in range(1, 11):
            var part = Float32(n) / 10
            self.move(there(from_[0] + (to[0] - from_[0]) * part, from_[1] + (to[1] - from_[1]) * part))
            self.settle(2)

    @inline(.never)
    def near(self, a: Point, b: Point, most: Float32, what: String) raises:
        expect(abs(a[0] - b[0]) <= most and abs(a[1] - b[1]) <= most, String(what, ": ", a[0], ",", a[1], " not ", b[0], ",", b[1]))


def title_at(room: Room) -> Float32:
    """Where a title is held: left of its marks, which are wider for a finger."""
    return Float32(-0.8) if room.hall.fingers else -0.3


@inline(.never)
def clicked(mut room: Room) raises:
    # A click on what is seen of a window at the side: it has the keys, and most of it is seen.
    var other = room.hall.mine()[1]
    var side: Float32 = -0.8 if room.point(other, 0, 0)[0] > Float32(room.hall.width) / 2 else 0.8
    room.click(room.point(other, side, 0.2))
    room.settle()
    expect(room.hall.focused() == other, "clicked, it has the keys")
    var middle = room.point(other, 0, 0)[0]
    expect(middle > 0 and middle < Float32(room.hall.width), "clicked, most of it is seen")
    room.shoot()


@inline(.never)
def carried(mut room: Room) raises:
    var other = room.hall.focused()
    # Dragged by its title it goes with the hand and stays where it is let go.
    var at = title_at(room)
    var hold = room.point(other, at, 1.5)
    var to = there(hold[0] + 160, hold[1] + 90)
    room.pull(hold, to)
    room.settle(30)
    room.near(room.point(other, at, 1.5), to, 6, "carried, it is under the hand")
    room.shoot()
    room.release(to)
    room.settle()
    room.near(room.point(other, at, 1.5), to, 6, "let go, it stays")


@inline(.never)
def pulled_at(mut room: Room) raises:
    room.hall.focus(3)
    room.hall.tidy(0)
    room.settle()
    var other = room.hall.focused()
    # Its lower right edge pulled: the corner goes with the hand, the opposite one stays.
    var i = room.hall.find(other)
    var corner = room.point(other, 1, -1)
    var kept = room.point(other, -1, 1)
    print("shape at the corner:", room.hall.pointer_shape(room.stage, corner[0], corner[1]))
    expect(room.hall.pointer_shape(room.stage, corner[0], corner[1]) == "nwse-resize", "the corner's cursor")
    print("corner", corner[0], corner[1], "size", room.hall.sheets[i].width, room.hall.sheets[i].height, room.hall.windows[i].size, "fixed", room.hall.windows[i].fixed, "large", room.hall.windows[i].large)
    var pulled = there(corner[0] - 130, corner[1] - 70)
    room.pull(corner, pulled)
    room.settle(80)
    print("now", room.hall.sheets[i].width, room.hall.sheets[i].height, room.hall.windows[i].size, room.hall.windows[i].sent_w, room.hall.windows[i].fixed)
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
    room.click(room.point(other, title_at(room), 1.5))
    room.click(room.point(other, title_at(room), 1.5))
    room.settle()
    i = room.hall.find(other)
    expect(room.hall.windows[i].large, "a double click makes it large")
    var left = room.point(other, -1, 1)
    var right = room.point(other, 1, -1)
    print("large from", left[0], left[1], "to", right[0], right[1], "size", room.hall.sheets[i].width, room.hall.sheets[i].height)
    expect(not room.hall.windows[i].fill or (left[0] < 12 and right[0] > Float32(width) - 12), "it fills the screen's width")
    room.shoot()
    room.click(room.point(other, title_at(room), 1.5))
    room.click(room.point(other, title_at(room), 1.5))
    room.settle()
    print("as it was", room.point(other, 0, 0)[0], before[0], "large", room.hall.windows[room.hall.find(other)].large)
    room.shoot()


@inline(.never)
def waited(mut room: Room) raises:
    # The house as it was kept: the eye's room first, the others when nothing else is at work, and what is asked for now before all.
    var here = room.hall.room
    var before = len(room.hall.windows)
    var focused = room.hall.focused()
    for n in [(here + 1) % 4, here]:
        var wish = Wish(n, String("later ", n))
        wish.waits = True
        room.hall.wishing(wish^)
    room.hall.still_for(1, "later, not open yet", 400, 300)
    var still = room.hall.wishes[1].still
    expect(room.hall.find(still) >= 0 and room.hall.focused() == focused, "a still hangs and has no keys")
    expect("later" in room.hall.kept(), "what has not opened is kept")
    expect(room.hall.next_wish(False) and room.hall.wishes[0].room == here, "the eye's room first")
    room.hall.windows[room.hall.find(still)].room = here
    room.hall.wishes[0].began = 1
    room.hall.open(Change(NEW, 99, 400, 300, 0, 0, True, "text", 0, "later"))
    expect(room.hall.find(still) < 0 and room.hall.find(99) >= 0, "the program hangs, its still doesn't")
    expect(not room.hall.next_wish(False), "another room's waits while something is at work")
    var held = room.hall.held
    room.hall.held = False
    room.hall.wishes[0].stops = True
    room.hall.stirred = room.hall.now - 60000
    expect(not room.hall.next_wish(True), "one that stops the picture waits until one comes into its room")
    room.hall.wishes[0].stops = False
    expect(room.hall.next_wish(True), "and comes then")
    room.hall.held = True
    expect(not room.hall.next_wish(True), "on a phone it waits until one enters")
    room.hall.held = held
    room.hall.wishes.append(Wish((here + 1) % 4, "now"))
    expect(room.hall.next_wish(False) and room.hall.wishes[0].command == "now", "what is asked for does not wait")
    _ = room.hall.wishes.pop(0)
    room.hall.still_for(0, "other, not open yet", 400, 300)
    room.hall.send(room.hall.wishes[0].still, Record.of(CLOSE))
    room.hall.refuse()
    expect(len(room.hall.wishes) == 0, "a still that is closed takes its program with it")
    var film = Wish((here + 1) % 4, "/etc/shakira/film")
    film.waits = True
    film.began = 1
    room.hall.wishes.append(film^)
    room.hall.ask(Wish(here, "view a.txt"))
    expect(room.hall.beside() < 0, "a program whose window could be the film's waits for that")
    room.hall.ask(Wish(here, "/etc/shakira/edit 'a.txt'"))
    var beside = room.hall.beside()
    expect(beside > 0 and room.hall.wishes[beside].titled == "terminal", "the editor does not")
    room.hall.wishes[beside].began = 2
    room.hall.wishes.insert(0, room.hall.wishes.pop(beside))
    room.hall.ask(Wish(here, "SHELL=/etc/dolly/notes terminal"))
    expect(room.hall.beside() < 0, "of two terminals the second waits")
    _ = room.hall.wishes.pop(2)
    room.hall.open(Change(NEW, 98, 400, 300, 0, 0, False, "text", 0, "terminal"))
    expect(room.hall.windows[room.hall.find(98)].room == here and room.hall.focused() == 98, "the editor's window comes here, though the film was first")
    room.hall.open(Change(NEW, 97, 400, 300, 0, 0, False, "text", 0, "play"))
    expect(room.hall.windows[room.hall.find(97)].room != here and room.hall.focused() == 98, "and the film's in its own room")
    room.hall.wishes.clear()
    room.hall.awaits("The editor")
    room.hall.ask(Wish(here, "/etc/shakira/edit 'a.txt'"))
    room.hall.wishes[0].began = 3
    room.hall.wishes[0].pid = 41
    room.hall.exited(40, 256)
    room.hall.exited(41, 0)
    expect(len(room.hall.wishes) == 1 and not room.hall.missed, "one that left its window to another process is waited for")
    room.hall.exited(41, 256)
    expect(len(room.hall.wishes) == 0 and "did not open" in room.hall.missed, "one that failed is not, and that is said at once")
    room.hall.awaits(String())
    room.hall.gone(98, room.stage)
    room.hall.gone(97, room.stage)
    supplies(room)
    room.hall.gone(99, room.stage)
    room.hall.focus(focused)
    expect(len(room.hall.windows) == before and room.hall.focused() == focused, "all as before")
    room.settle()


def closing(mut room: Room, id: UInt64) -> Bool:
    for one in room.hall.outbox:
        if one.id == id and one.record.type == CLOSE:
            return True
    return False


@inline(.never)
def once(mut room: Room) raises:
    # A program asked for twice has one window; the editor takes the viewer's place; what is closed leaves nothing.
    var windows = len(room.hall.windows)
    var focused = room.hall.focused()
    var here = room.hall.room
    room.hall.wants(Wish(here, "/etc/shakira/open '/w/it''s'"), "it")
    expect(len(room.hall.wishes) == 1, "a file is asked for")
    room.hall.wants(Wish(here, "/etc/shakira/open '/w/it''s'"), "it")
    expect(len(room.hall.wishes) == 1, "asked for again while it starts, it is one")
    room.hall.wishes[0].began = 1
    room.hall.open(Change(NEW, 90, 700, 400, 0, 0, False, "text", 0, "it's"))
    room.settle()
    expect(room.hall.focused() == 90, "it has the keys")
    var i = room.hall.find(90)
    var middle = room.point(90, 0, 0)
    for n in range(len(room.hall.sheets)):
        room.hall.sheets[n].seen = 1
    var first = room.stage.under(room.hall.eye, middle[0], middle[1], room.hall.sheets)[0]
    expect(first == i, String("in front of the others, not ", first, " for ", i, " at ", middle[0], " ", middle[1]))
    expect(middle[0] > Float32(room.hall.width) * 0.3 and middle[0] < Float32(room.hall.width) * 0.7, "and in view")
    room.hall.focus(focused)
    room.settle()
    room.hall.wants(Wish(here, "view '/w/it''s'"), "it")
    expect(room.hall.focused() == 90 and len(room.hall.wishes) == 0, "asked for in another way, its window comes to the front")
    room.hall.enter((here + 1) % 6)
    room.settle()
    room.hall.wants(Wish(room.hall.room, "view '/w/it''s'"), "it")
    room.settle()
    expect(room.hall.room == here and room.hall.focused() == 90, "from another room the eye goes to it")
    var angle = room.hall.windows[room.hall.find(90)].angle
    room.hall.wants(Wish(here, "/etc/shakira/edit '/w/it''s'"), "The editor")
    room.hall.wishes[0].began = 1
    room.hall.outbox.clear()
    room.hall.open(Change(NEW, 91, 700, 400, 0, 0, False, "text", 0, "terminal"))
    expect(closing(room, 90), "the viewer is told to close")
    expect(room.hall.windows[room.hall.find(91)].angle == angle, "the editor hangs where it hung")
    room.hall.gone(90, room.stage)
    expect(room.hall.focused() == 91, "and has the keys")
    room.hall.wants(Wish(here, "/etc/shakira/open '/w/it''s'"), "it")
    expect(len(room.hall.wishes) == 0 and room.hall.focused() == 91, "the file that is edited is shown where it is edited")
    room.hall.wants(Wish(here, "/etc/shakira/open '/w/other'"), "other")
    expect(len(room.hall.wishes) == 1, "another file is another window")
    room.hall.wishes.clear()
    room.hall.windows[room.hall.find(91)].wish.posted = True
    room.hall.gone(91, room.stage)
    if not room.hall.tall():
        var last = room.hall.find(room.hall.focused())
        var hole = abs(wrapped(room.hall.windows[last].angle - angle)) - room.hall.half_of(last)
        expect(hole < 0.1, String("no hole stays where it hung, but ", hole))
    room.settle()
    middle = room.point(room.hall.focused(), 0, 0)
    expect(middle[0] > Float32(room.hall.width) * 0.3 and middle[0] < Float32(room.hall.width) * 0.7, "the next one is in view")
    room.hall.awaits(String())
    expect(len(room.hall.windows) == windows and len(room.hall.wishes) == 0, "closed, it leaves nothing")
    # The wheel: over a window it is the window's, on its title too; beside the windows the eye goes nearer.
    room.hall.focus(focused)
    room.settle()
    var title = room.point(focused, title_at(room), 1.5)
    var near = room.hall.to_near
    room.wheel(title, 100000)
    expect(room.hall.to_near == near and room.sent(focused), "over a title it is the window's")
    room.wheel(there(Float32(room.hall.width) / 2, 4), -100000)
    expect(room.hall.to_near == near, "it goes on with what it began over")
    room.hall.now += 1000
    room.wheel(there(Float32(room.hall.width) / 2, 4), -100000)
    expect(room.hall.to_near < near, "beside the windows it goes nearer")
    room.settle()
    room.hall.now += 3000
    room.hall.outbox.clear()
    room.wheel(there(Float32(room.hall.width) / 2, 4), 100000)
    expect(abs(room.hall.to_near - near) < 0.01 and not room.sent(focused), "and back the same way, whatever came under the pointer meanwhile")
    for _ in range(12):
        room.hall.now += 50
        room.wheel(there(Float32(room.hall.width) / 2, 4), 100000)
    expect(room.hall.out and not room.hall.doll.held, "farther and farther it goes out of the house")
    room.settle()
    room.hall.enter(here)
    room.settle()
    room.hall.outbox.clear()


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
def scrolls(mut room: Room) raises:
    # Of a house taller than the screen a finger's drag from a window scrolls, however long a picture took meanwhile; one that has rested lifts it.
    var x = Float32(0)
    var y = Float32(0)
    for id in range(1, 6):  # The first window that is seen from outside, by its middle.
        var there = room.point(UInt64(id), 0, 0)
        room.hall.sheets[room.hall.find(UInt64(id))].seen = 1
        if room.stage.under(room.hall.eye, there[0], there[1], room.hall.sheets)[0] >= 0 and there[1] > 0 and there[1] < Float32(room.hall.height) * 0.8:
            x = there[0]
            y = there[1]
            break
    expect(y > 0, "a window is seen from outside")
    for rest in [40, HOLD + 50]:
        room.hall.touched_at = 5000
        room.hall.down(room.stage, 1, x, y, Record.of(POINTER, PRESS), False)
        room.hall.now += 2000
        room.hall.touched_at += rest
        room.hall.drag(room.stage, 1, x, y + 60 * Float32(room.hall.scale) / 1000, Record.of(POINTER, UInt32(2)))
        expect(room.hall.hands[0].does == (ROOM if rest < HOLD else LIFT), "a drag scrolls, a hold lifts")
        room.hall.up(room.stage, 1, x, y, Record.of(POINTER, RELEASE))
        room.settle()


@inline(.never)
def two_fingers(mut room: Room) raises:
    # One finger on a window is its program's; with a second one both are the room's, and the first was no click.
    var id = room.hall.focused()
    var i = room.hall.find(id)
    var to = room.point(id, 0, 0)
    var near = room.hall.to_near
    room.hall.outbox.clear()
    for contact in [1, 2]:
        var at = Record.of(POINTER, PRESS)
        room.hall.down(room.stage, contact, to[0] + Float32(contact) * 40, to[1], at^, False)
    ref last = room.hall.outbox[len(room.hall.outbox) - 1].record
    expect(last.action == RELEASE and last.x < 0, "let go beside it")
    for step in range(1, 5):
        for contact in [1, 2]:
            var by = Float32(step) * (Float32(-20) if contact == 1 else Float32(20))
            room.hall.drag(room.stage, contact, to[0] + Float32(contact) * 40 + by, to[1], Record.of(POINTER, UInt32(2)))
    expect(room.hall.to_near < near, "two fingers apart: nearer")
    for contact in [1, 2]:
        room.hall.up(room.stage, contact, to[0], to[1], Record.of(POINTER, RELEASE))
    expect(len(room.hall.hands) == 0 and room.hall.windows[i].opened, "and all is let go")
    # Of two fingers that come one after the other only the first is the primary pointer, and the next one down after it.
    expect(room.hall.leads(1, True, False) and not room.hall.leads(2, True, False), "the first finger leads, not the second")
    expect(room.hall.leads(1, False, True) and not room.hall.leads(2, False, False), "nor once the first has lifted")
    expect(room.hall.leads(3, True, False) and not room.hall.leads(2, False, True) and room.hall.leads(3, False, True), "but the next that comes down")
    room.hall.home()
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
    # A package that was installed goes when it is asked twice, by the keys and by its line's end; the line itself still opens it.
    for name in ["blue-tree", "blue-own"]:
        room.front.finder.entries.append(Entry(PACKAGE, String(name), String("shell ", name), String(), String(), String("here"), False, String()))
    room.front.finder.removable.append("blue-tree")
    _ = room.front.finder.key("u", True)
    for c in "blue-":
        _ = room.front.finder.key(String(c), False)
    room.shoot()
    var tree = 0 if room.front.finder.package(0) == "blue-tree" else 1
    room.front.finder.move(1 - 2 * tree)
    expect(room.front.finder.key("x", True) == "", "what is the image's own stays")
    room.front.finder.move(2 * tree - 1)
    act(room.front.finder.key("x", True), room.hall, room.front)
    expect(room.front.finder.open and room.front.finder.sure == "blue-tree", "it asks once more")
    room.shoot()
    room.front.finder.move(0)
    expect(room.front.finder.sure == "", "moving on forgets it")
    var c = room.front.finder.corner
    var row = room.front.finder.row
    var y = Float32(c[1] + room.front.finder.spots[tree].y + row // 2)
    var end = room.front.at(Float32(c[0] + c[2] - 6), y)
    expect(room.front.spots[end[0]][end[1]].says == "remove blue-tree", "its end removes")
    var line = room.front.at(Float32(c[0] + 60), y)
    expect(room.front.spots[line[0]][line[1]].says == "shell blue-tree", "the line opens")
    expect(not room.front.finder.remove("blue-tree") and room.front.finder.remove("blue-tree"), "twice removes")
    expect(room.front.finder.going[0] == "blue-tree" and not room.front.finder.goes(tree), "and not a third time")
    room.front.shut()
    # A fetch: no number before one moves, then a share of the size that the finder shows.
    expect(told_by_amy("Python", "python", (47.0, 174.0), "") == "Python is fetched: 47 MB", "nothing said yet")
    expect(told_by_amy("Python", "python", (47.0, 174.0), "amy: fetching zlib 4/4 MB\ramy: fetching python 83/170 MB\r") == "Python, 24 of 47 MB", "half of it")
    expect(told_by_amy("", "tree", (0.0, 0.0), "amy: no route") == "tree is asked for", "of unknown size")
    # Put away by its mark, and closed by another.
    room.hall.home()
    room.settle()
    print("frames", room.frames)


@inline(.never)
def in_model(room: Room, id: UInt64) -> Point:
    """Where the middle of a window's picture in the model is on the screen."""
    var i = room.hall.find(id)
    var at = room.hall.doll.of_house(room.hall.cell(room.hall.windows[i].room) + room.hall.sheets[i].at)
    var to = room.hall.eye.turn.back().of_vec(at - room.hall.eye.at)
    var part = room.stage.focal() / -to[2]
    return (Float32(room.hall.width) / 2 + to[0] * part, Float32(room.hall.height) / 2 - to[1] * part)


@inline(.never)
def room_in_model(room: Room, n: Int) -> Point:
    """Where the middle of the room N of the model is on the screen."""
    var at = room.hall.doll.of_house(room.hall.cell(n))
    var to = room.hall.eye.turn.back().of_vec(at - room.hall.eye.at)
    var part = room.stage.focal() / -to[2]
    return (Float32(room.hall.width) / 2 + to[0] * part, Float32(room.hall.height) / 2 - to[1] * part)


@inline(.never)
def modelled(mut room: Room) raises:
    # The house before the eye; a window carried in it into the room over this one, then out of it into this one; then into a room of it.
    room.hall.tidy(0)
    room.settle()
    act("house", room.hall, room.front)
    room.settle(12)
    room.shoot()
    room.settle()
    room.shoot()
    var id = room.hall.mine()[1]
    var from_ = in_model(room, id)
    var up = room_in_model(room, 2)
    room.pull(from_, up)
    room.settle(60)
    room.shoot()
    room.release(up)
    room.settle()
    print("in the model carried to room", room.hall.windows[room.hall.find(id)].room + 1)
    expect(room.hall.windows[room.hall.find(id)].room == 2, "carried in the model into the room above")
    from_ = in_model(room, id)
    var beside = there(Float32(room.hall.width) * 0.04, Float32(room.hall.height) * 0.5)
    room.pull(from_, beside)
    room.settle(60)
    room.shoot()
    room.release(beside)
    room.settle()
    expect(room.hall.windows[room.hall.find(id)].room == 0, "taken out of the model it is in this room")
    from_ = in_model(room, 4)
    room.click(from_)
    room.film(6)
    room.settle()
    room.shoot()
    expect(room.hall.room == 1, "in the room pressed in the model")
    act("house", room.hall, room.front)
    room.settle()
    var there_ = room_in_model(room, 2)
    room.hall.hold_model(False)
    room.settle()
    act("house", room.hall, room.front)
    room.settle(2)
    expect(room.hall.doll.part < 1, "it still rises")
    room.click(there_)
    room.settle()
    expect(room.hall.room == 1 and room.hall.doll.held, "a press while it rises neither puts it back nor goes anywhere yet")
    room.hall.press_late(room.stage)
    room.settle()
    expect(room.hall.room == 2, "and goes into the room it is on once the model stands")


def supplies(mut room: Room) raises:
    """What is fetched first, and that nothing starts before it is here."""
    var here = room.hall.room
    var supply = Supply()
    for one in ["far far none-far", "near near none-near", "last last none-last"]:
        supply.needs.append(Need(String(one)))
    for one in [((here + 1) % 4, "far"), (here, "near"), ((here + 2) % 4, "last")]:
        var wish = Wish(one[0], String(one[1]))
        wish.waits = True
        room.hall.wishes.append(wish^)
    expect(supply.step(room.hall, True) == "", "somebody's own fetch has the way")
    expect(supply.step(room.hall, False) == "", "nothing while the eye has just come")
    expect(not room.hall.next_wish(True), "nothing starts before it is here")
    supply.sizes["none-near"] = 49.3
    expect(supply.megabytes("none-near") == ", 49 MB" and supply.megabytes("none-far") == "", "its size, where that is known")
    room.hall.now += 2000
    room.hall.stirred = room.hall.now - 1500
    expect(supply.step(room.hall, False) == "" and not room.hall.rests(), "nothing unasked while somebody moves, nor right after")
    room.hall.now += 500
    expect(supply.step(room.hall, False) == "/etc/shakira/fetch none-near", "then the room of the eye")
    room.hall.still_for(2, "last, not open yet", 400, 300)
    var still = room.hall.wishes[2].still
    room.hall.send(still, Record.of(POINTER, PRESS))
    supply.pressed(room.hall)
    expect(room.hall.wishes[0].command == "last" and supply.step(room.hall, False) == "/etc/shakira/fetch stop none-near", "what is pressed comes first")
    supply.coming = "none-last"
    supply.stopped = False
    supply.said = "amy: fetching none-last from here: 3.0/12.0 MB"
    var lines = List[String]()
    supply.tell(room.hall, lines)
    expect(room.hall.windows[room.hall.find(still)].title == "last, 25 %" and lines[0] == "last, 3 of 12 MB", "how far it is")
    supply.coming = String()
    supply.failed.append("none-last")
    expect(supply.step(room.hall, False) == "/etc/shakira/fetch none-near", "what failed is not tried by itself")
    lines.clear()
    supply.tell(room.hall, lines)
    expect(room.hall.windows[room.hall.find(still)].title == "last" + AGAIN, "but says so")
    room.hall.send(still, Record.of(POINTER, PRESS))
    supply.pressed(room.hall)
    expect(supply.step(room.hall, False) == "/etc/shakira/fetch stop none-near", "and a press tries again")
    supply.coming = String()
    supply.stopped = False
    room.hall.out = True
    expect(supply.step(room.hall, False) == "/etc/shakira/fetch none-last", "what was pressed also from outside")
    room.hall.wishes[0].waits = True
    supply.coming = String()
    room.hall.now += 2000
    expect(supply.step(room.hall, False) == "/etc/shakira/fetch none-far", "and there the rest in the order of the needs")
    room.hall.out = False
    room.hall.unstill(still)
    room.hall.wishes.clear()


@inline(.never)
def in_turn(width: Int, height: Int, scale: Int) raises:
    """A room whose second program is still to be fetched is laid out without it, and it comes where its picture was."""
    var hall = Hall(width, height)
    hall.resized(width, height, UInt32(scale))
    hall.begin()
    var most = hall.asked()
    for name in ["shell", "web", "files"]:
        var wish = Wish(0, String(name))
        wish.waits = True
        wish.lacks = String("web") if name == "web" else String()
        hall.wishing(wish^)
        hall.still_for(len(hall.wishes) - 1, String(name), most[0], most[1])
    hall.enter(0)
    for one in [(901, "shell"), (903, "files"), (902, "web")]:
        if one[0] == 902:
            hall.wishes[0].lacks = String()
        hall.now += 1000
        expect(hall.next_wish(True) and hall.wishes[0].command == one[1], "what is here starts, in the house's order")
        hall.wishes[0].began = hall.now
        hall.open(Change(NEW, UInt64(one[0]), most[0], most[1], 0, 0, True, "text", 0, "program"))
        for _ in range(200):
            hall.now += 16
            _ = hall.step(1.0 / 60)
        if one[0] == 901:
            continue
        ref shell = hall.windows[hall.find(901)]
        expect(hall.focused() == 901, "the shell has the keys")
        expect(abs(shell.angle + hall.yaw) < 0.02, String("and is before the eye, not ", shell.angle + hall.yaw, " beside it"))
        var web = hall.find(902)
        if web < 0:
            for i in range(len(hall.windows)):
                web = i if hall.windows[i].title == "web" else web
        expect(abs(hall.windows[web].angle + hall.yaw) < (Float32(0.02) if hall.tall() else Float32(1.2)), "what is still fetched, or came, is in sight")


@inline(.never)
def typed_behind(mut room: Room) raises:
    # A program that was busy reads "e" (edit this) and what was typed behind it at once: that is the editor's, not its own.
    var typed = List[Record]()
    for name in ["x", "e", "f", "i"]:
        for action in [PRESS, RELEASE]:
            typed.append(Record.of(KEY, action))
            typed[len(typed) - 1].data[0] = name.as_bytes()[0]
            typed[len(typed) - 1].key_length = 1
    var asker = room.hall.focused()
    for record in typed:
        room.hall.send(asker, record.copy())
    room.hall.outbox.clear()
    command(room.hall, "run 3 The editor | edit it")  # It had read x, its release, and e.
    expect(room.hall.awaited == "The editor" and room.hall.wishes[0].command == "edit it", "the name without the number")
    expect(len(room.hall.early) == 4 and String(room.hall.early[0].key()) == "f" and String(room.hall.early[2].key()) == "i", "what was typed behind e is kept, without e's release")
    ref last = room.hall.outbox[len(room.hall.outbox) - 1]
    expect(last.id == asker and last.record.type == FOCUS and last.record.action == 1, "and the program told up to where the keys are not its own")
    command(room.hall, "run The editor | edit it")
    expect(len(room.hall.early) == 0, "without a number nothing is taken back")
    room.hall.awaits(String())
    expect(len(room.hall.wishes) == 1, "asked for twice, it comes once")
    _ = room.hall.wishes.pop(0)
    room.hall.outbox.clear()


@inline(.never)
def fed(mut room: Room) raises:
    # The used window draws with every picture, the others in turn, and what is not seen not at all.
    var used = room.hall.find(room.hall.focused())
    var counts: List[Int] = [0, 0, 0]
    var others = List[Int]()
    for i in range(len(room.hall.windows)):
        if i != used and len(others) < 2:
            others.append(i)
    room.hall.takes = 50
    for _ in range(40):
        room.hall.now += 50
        counts[0] += 1 if room.hall.feeds(used, True) else 0
        for n in range(2):
            counts[n + 1] += 1 if room.hall.feeds(others[n], True) else 0
    expect(counts[0] == 40, "the used one always")
    expect(counts[1] >= 18 and counts[2] >= 18 and counts[1] + counts[2] <= 40, "the two others in turn")
    room.hall.now += 5000
    expect(not room.hall.feeds(others[0], False), "one that is not seen draws nothing")
    room.hall.windows[others[0]].wish.stops = True
    room.hall.windows[others[0]].opened = True
    room.hall.windows[others[0]].pictures = 1
    room.hall.opened_at = room.hall.now
    expect(room.hall.settles(), "nothing starts beside one that has shown nothing yet")
    room.hall.windows[others[0]].pictures = 3
    expect(not room.hall.settles(), "and then the next")
    room.hall.windows[others[0]].wish.stops = False
    room.hall.takes = 16


def covered(mut room: Room) raises:
    """The picture of a program whose shaders take long stays in its window until the program has drawn."""
    room.hall.wishes.clear()
    var slow = Wish(room.hall.room, "slow")
    slow.stops = True
    slow.began = 1
    room.hall.wishes.append(slow^)
    room.hall.still_for(0, "slow, not open yet", 420, 300)
    var windows = len(room.hall.windows)
    room.hall.open(Change(NEW, 95, 700, 400, 0, 0, False, "text", 0, "slow"))
    var i = room.hall.find(95)
    expect(len(room.hall.windows) == windows and room.hall.shown()[i].width == 420, "its picture is seen in its stead")
    room.hall.windows[i].pictures = 3
    _ = room.hall.step(0.016)
    expect(len(room.hall.covers) == 0 and room.hall.shown()[i].width == 700, "until it has drawn")
    room.hall.gone(95, room.stage)


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var room = Room(width, height, Int(argv()[4]), String(argv()[3]))
    room.front.read_icons("/tmp/shakira-icons")
    in_turn(width, height, Int(argv()[4]))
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
    if room.hall.above > 0:  # Six rooms fit most phones.
        scrolls(room)
    room.hall.enter(0)
    room.settle()
    room.hall.tidy(0)
    room.settle()
    two_fingers(room)
    typed_behind(room)
    fed(room)
    room.shoot()
    if width < height:
        act("programs", room.hall, room.front)
        room.shoot()
        act("menu", room.hall, room.front)
        room.shoot()
        room.front.shut()
        act("house", room.hall, room.front)
        room.settle()
        room.shoot()
        act("room 3", room.hall, room.front)
        room.film(3)
        room.settle()
        room.shoot()
        expect(room.hall.room == 2, "by its button into the room of the held house")
        print("frames", room.frames)
        return
    clicked(room)
    carried(room)
    if not room.hall.fingers:  # A finger has no edges to pull.
        pulled_at(room)
    doubled(room)
    looked(room)
    waited(room)
    if not room.hall.fingers:
        once(room)
    boards(room)
    modelled(room)
    covered(room)
