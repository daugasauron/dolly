"""The room's windows and who moves them: where each hangs, the hands that hold them, the eye that
goes among them. Input comes as records and fingers and leaves as records in a window's own pixels,
found by the ray that drew it."""

from std.math import asin, atan2, cos, exp, floor, pi, sin, sqrt

from hang import Hung, fall
from past import Past
from shards import Broken
from tilt import Tilt
from sheet import CUT, GLASS, OBJECT, OUTSIDE, PAPER, PLINTH, SHARDED, WALL, walls_of
from space import Turn, Vec, dot, length, unit, vec
from stage import Eye, Sheet, Stage
from tina import (
    CAPTURE, CAPTURED, CLOSE, FOCUS, KEY, MOTION, POINTER, PRESS, PRIMARY, RELEASE, RESIZE, SCROLL, SHOWN, Change, Record, Sent,
)
from tina import TEXT as TEXT_RECORD

comptime ARC = 0  # The windows about the eye.
comptime CARDS = 1  # One behind the other.
comptime FLAT = 2  # Side by side on a flat desktop, the room folded away.
comptime ROW = 3  # On their feet on the floor, one before the other: what falls knocks over the next.
comptime CONTENT = 0  # What a hand does: the window's own,
comptime CARRY = 1  # carries it by its strip,
comptime TURNS = 2  # turns it about its middle,
comptime ROOM = 3  # or turns the room.
comptime VISIT = 4  # Before the house: a press goes into the room there,
comptime SCRUB = 6  # through the house's past, to the left the earlier.
comptime LEAF = 7  # Through the past of the one window whose past is open.
comptime HOLD = 350  # ms a finger rests on a window before it lifts it, where a drag scrolls the house.
comptime LIFT = 5  # a drag takes the window out of its room, to be let go before another.
comptime ROOMS = 4
comptime NONE = -1


@fieldwise_init
struct Hand(Copyable, Movable):
    """The mouse (contact 0) or a finger while it is down."""

    var contact: Int
    var does: Int
    var id: UInt64
    var x: Float32
    var y: Float32
    var last_x: Float32
    var last_y: Float32
    var far: Float32  # Along the ray, where it took the sheet.
    var began_x: Float32
    var began_y: Float32
    var began: Int  # ms.


struct Window(Copyable, Movable):
    var id: UInt64  # 0: the panel, the room's own.
    var title: String
    var cursor: String
    var surface: UInt64
    var fill: Bool
    var opened: Bool  # It said its size or title: a window opens 1 by 1, with neither.
    var top: Int  # Its damaged rows, none where top >= bottom.
    var bottom: Int
    var relabel: Bool
    var owed: Bool  # Told FRAME once what it drew is on the page.
    var scale: Float32  # Its sheet's, in the room.
    var to_scale: Float32
    var stands: Vec  # A thing's own place in metres (x, over the floor, z), where TALL is not 0: it walks there itself.
    var tall: Float32
    var placed: Bool  # Thrown somewhere: the arc leaves it there.
    var behind: Bool  # It hangs behind the one who sits here.
    var shelved: Bool  # Small, on the floor before the others.
    var walled: Bool  # It hangs on a side wall.
    var outside: Bool  # Or on the terrace, WALLED as well.
    var framed: Bool  # A picture in its own frame: taken anywhere, it is carried.
    var piled: Bool  # It lies on the floor where it was thrown, on those that lay there.
    var low: Bool  # Of the two an upright screen shows, the lower.
    var room: Int
    var fed: Int  # ms, when it was last asked for a picture.
    var news: Bool  # Its past has not its last picture yet.

    def __init__(out self, id: UInt64, room: Int):
        self.fed = 0
        self.news = False
        self.id = id
        self.room = room
        self.title = String()
        self.cursor = "default"
        self.surface = 0
        self.fill = False
        self.opened = False
        self.top = 0
        self.bottom = 0
        self.relabel = True
        self.owed = False
        self.scale = 1
        self.to_scale = 1
        self.stands = vec(0, 0, 0)
        self.tall = 0
        self.placed = False
        self.behind = False
        self.shelved = False
        self.walled = False
        self.outside = False
        self.piled = False
        self.low = False
        self.framed = False

    def free(mut self):
        """Back where the layout has it."""
        self.placed = False
        self.walled = False
        self.outside = False
        self.piled = False


# What a finger presses: the word on it, and the leader's key it stands for.
comptime SMALL = 600  # A screen whose shorter side has fewer CSS pixels is a phone's: it has the buttons from the start.
comptime BACK: Float32 = 1.2  # How far back the eye stands to see them all; at 1 the front one is sharp to the pixel.


struct Hall(Movable):
    var width: Int
    var height: Int
    var scale: UInt32
    var fingers: Bool  # The buttons are shown.
    var windows: List[Window]
    var sheets: List[Sheet]  # Beside them, each its window's.
    var hung: List[Hung]
    var order: List[UInt64]  # The one last used first.
    var layout: Int
    var before: UInt64  # The window on a wall the eye stands before; 0 none, it sits in its place.
    var stood: Float32  # How far it has gone there.
    var stand_at: Vec
    var stand_turn: Turn
    var day: Float32  # Outside: 0 the night, 1 the evening; and what it is going to be.
    var to_day: Float32
    var hands: List[Hand]
    var outbox: List[Sent]
    var eye: Eye
    var yaw: Float32  # The eye about the room's middle, as it is and as it is going to be.
    var pitch: Float32
    var near: Float32
    var behind: Bool  # The eye looks the other way, at the windows that hang there.
    var about: Float32  # How far it has turned about itself.
    var to_yaw: Float32
    var to_pitch: Float32
    var to_near: Float32
    var now: Int  # ms
    var pointer_x: Float32
    var pointer_y: Float32
    var moving: Bool
    var changed: Bool  # The room is to be drawn, though nothing in it moves.
    var spread: Float32  # Two fingers' last distance.
    var capture: UInt64
    var glass: Bool
    var past: Past
    var tilt: Tilt
    var broken: List[Broken]
    var ended: List[Sheet]  # Those that have faded: their pixels are to be given back.
    var room: Int  # The one the eye is in, or was in last.
    var columns: Int  # The house's rooms side by side, and over each other.
    var floors: Int
    var layouts: List[Int]  # Each other room's.
    var opens: Int  # Where windows open, -1 in the eye's room.
    var out: Bool  # The eye is to be before the house,
    var gone_out: Float32  # and how far it is on its way there.
    var part_out: Float32  # That, eased at both ends.
    var way: Vec  # From one room to the next: where it began, told from the new one,
    var trip: Float32  # and how much of it is left.
    var housed: Bool  # It is outside now.
    var pointed: Int  # The room marked from there.
    var names: List[String]  # The rooms', on SIGNS over their windows, seen from outside.
    var signs: List[Sheet]
    var renamed: Bool
    var programs: List[Tuple[String, String]]  # What a room may open: its name, and the command.
    var icons: List[Tuple[String, List[Float32]]]  # Their small pictures, by name.
    var menu: Bool  # They are offered at the lower edge.
    var keeps: Bool  # The picture looked at in a window's past is to be kept as a file, and hung.
    var awaited: String  # The one chosen there that has no window yet, and
    var awaited_since: Int  # since when, ms.
    var still: Bool  # The page may stand at any picture for seconds: what opens is in its place at once.
    var due: List[Int]  # So many windows are to open in each room before its sign no longer says that its programs start.
    var climb: Float32  # Before a house higher than the screen: 0 its foot, 1 its roof, and where it is going to be.
    var to_climb: Float32
    var above: Float32  # So much of it does not fit, in the room's measure,
    var out_scale: Float32  # and what a pixel is there.
    var offered: Int  # ms, since when the house's past is offered: 0 not yet, -1 no more.
    var leans: List[Float32]  # In the row: each one's angle and its speed, the front one first.
    var falls: List[Float32]

    def __init__(out self, width: Int, height: Int):
        self.width = width
        self.height = height
        self.scale = 0
        self.fingers = False
        self.windows = List[Window]()
        self.sheets = List[Sheet]()
        self.hung = List[Hung]()
        self.order = List[UInt64]()
        self.layout = FLAT
        self.before = 0
        self.stood = 0
        self.stand_at = vec(0, 0, 0)
        self.stand_turn = Turn.none()
        self.day = 0
        self.to_day = 0
        self.hands = List[Hand]()
        self.outbox = List[Sent]()
        self.eye = Eye(vec(0, 0, 1000), Turn.none(), 0, 0, 1000, 0, 0)
        self.yaw = 0
        self.pitch = 0
        self.near = 1
        self.behind = False
        self.about = 0
        self.to_yaw = 0
        self.to_pitch = 0
        self.to_near = 1
        self.now = 0
        self.pointer_x = Float32(width) / 2
        self.pointer_y = Float32(height) / 2
        self.moving = True
        self.changed = True
        self.spread = 0
        self.capture = 0
        self.glass = False
        self.past = Past()
        self.tilt = Tilt()
        self.broken = List[Broken]()
        self.ended = List[Sheet]()
        self.room = 0
        self.columns = 2
        self.floors = 2
        self.layouts = List[Int](length=ROOMS, fill=ARC)
        self.opens = -1
        self.out = False
        self.gone_out = 0
        self.part_out = 0
        self.way = vec(0, 0, 0)
        self.trip = 0
        self.housed = False
        self.pointed = 0
        self.names = [String("desk"), String("agents"), String("play"), String("film")]
        self.signs = List[Sheet]()
        self.renamed = True
        self.still = False
        self.keeps = False
        self.icons = List[Tuple[String, List[Float32]]]()
        self.programs = List[Tuple[String, String]]()
        self.menu = False
        self.awaited = String()
        self.awaited_since = 0
        self.due = List[Int](length=ROOMS, fill=0)
        self.climb = 0
        self.to_climb = 0
        self.above = 0
        self.out_scale = 0
        self.offered = 0
        self.leans = List[Float32]()
        self.falls = List[Float32]()

    def css(self, pixels: Float32) -> Int:
        """So many CSS pixels in the screen's own."""
        return Int(pixels * Float32(max(Int(self.scale), 1000)) / 1000)

    def offer(mut self, since: Int):
        """Before the house, a minute after its beginning, its past is offered once, for some seconds."""
        if self.offered == 0 and self.out and self.gone_out == 1 and not self.past.whole and self.now - since > 60_000:
            self.offered = self.now
        elif self.offered > 0 and (not self.out or self.now - self.offered > 24_000):
            self.offered = -1

    def glow(self) -> Int:
        """How bright what is offered is, 0 to 6; -1 where nothing is."""
        if self.offered <= 0:
            return -1
        var step = (self.now - self.offered) // 90 % 12
        return step if step <= 6 else 12 - step

    def buttons(self) -> List[Tuple[String, String]]:
        """The rarer ones last: the page's note of the GPU lies over them at first."""
        if self.menu:
            var all = List[Tuple[String, String]]()
            for n in range(len(self.programs)):
                all.append((self.programs[n][0], String(n + 1)))
            all.append((String("back"), String("e")))
            return all^
        return [
            ("into" if self.out else "house", "v"), ("next", "n"), ("front", "h"), ("fetch" if self.hanging() != 0 else "wall", "W" if self.hanging() != 0 else "w"), ("terrace", "x"),
            ("evening" if self.to_day < 0.5 else "night", "o"), ("desktop" if self.layout != FLAT else "room", " "), ("fire", "b"), ("hang it" if self.past.open != 0 else "picture", "i"), ("now" if self.past.whole else "past", "p"), ("cards", "s"), ("glass", "g"),
        ]

    def started(self, room: Int) -> Int:
        var count = 0
        for w in self.windows:
            count += 1 if w.room == room and w.opened else 0
        return count

    def called(self, room: Int) -> String:
        """What the room's sign says."""
        var name = String(room + 1, "  ", self.names[room])
        return name if self.due[room] == 0 else String(name, "   starting, ", self.started(room), " of ", self.due[room])

    def rows(self) -> Int:
        """The buttons' rows: one across a phone on its side, two upright, three there for many programs; 0 where none are shown."""
        if not (self.fingers or self.menu):
            return 0
        return 1 if not self.tall() else (3 if self.menu and len(self.programs) > 7 else 2)

    def across_bar(self) -> Int:
        """The buttons in a row."""
        return (len(self.buttons()) + self.rows() - 1) // self.rows()

    def under_bar(self) -> Int:
        """What the screen keeps free under the buttons."""
        return self.height // 90

    def bar(self) -> Int:
        """What the buttons take from the room, with what is under them; a mouse's come and go over it."""
        return self.buttons_high() if self.fingers else 0

    def buttons_high(self) -> Int:
        return self.rows() * self.row_high() + self.under_bar()

    def row_high(self) -> Int:
        """A row of buttons: a finger's, or under a mouse as high as its larger letters ask."""
        return self.css(44) if self.fingers else self.height // 13

    def head(self) -> Int:
        """What is written over the buttons: a line, two on an upright phone."""
        return self.css(Float32(42) if self.tall() else Float32(24)) if self.fingers else self.height // 24

    def pressed(mut self, contact: Int, x: Float32, y: Float32) -> String:
        """The key of the button there; the hand has nothing else until it is lifted. Empty where there is none."""
        var down = Int(y) - (self.height - self.buttons_high())
        if self.rows() == 0 or down < 0:
            return String()
        var each = self.across_bar()
        var n = min(down // self.row_high(), self.rows() - 1) * each + min(max(Int(x) * each // self.width, 0), each - 1)
        self.hands.append(Hand(contact, NONE, 0, x, y, x, y, 0, x, y, self.now))
        return self.buttons()[n][1] if n < len(self.buttons()) else String("e")

    def tall(self) -> Bool:
        """A phone held upright."""
        return self.height > self.width

    def strip(self) -> Int:
        """A title strip's height: a finger's on a phone."""
        var css = Float32(max(Int(self.scale), 1000)) / 1000
        return Int(max((Float32(40) if self.tall() else Float32(30)) * css, Float32(0) if self.fingers else Float32(self.height) * 0.036))

    def find(self, id: UInt64) -> Int:
        for i in range(len(self.windows)):
            if self.windows[i].id == id:
                return i
        return -1

    def focused(self) -> UInt64:
        """The one that has the keys; 0 where the room is empty."""
        return self.order[0] if self.order and self.windows[self.find(self.order[0])].room == self.room else UInt64(0)

    def cell(self, room: Int) -> Vec:
        """The room's place in the house."""
        var h = Float32(self.height)
        var walls = walls_of(self.width, self.height)
        return vec(
            Float32(room % self.columns) * (2 * walls.sides + WALL * h), Float32(room // self.columns) * (walls.roof - self.floor_there() + WALL * h), 0
        )

    def shows(self, i: Int) -> Bool:
        """Whether the window's room is one the eye sees."""
        return self.windows[i].room == self.room or self.out or self.gone_out > 0 or self.trip > 0

    def go(mut self, room: Int):
        """The eye to another room, out before the house and in again; from the flat desktop to that room's own."""
        if room == self.room or room < 0 or room >= ROOMS:
            return
        self.way = (self.cell(self.room) - self.cell(room)) * (1 - self.part_out)
        self.trip = 1 if self.layout != FLAT else 0
        for i in range(len(self.sheets)):
            if self.sheets[i].room == OUTSIDE:
                self.sheets[i].at += self.cell(self.room) - self.cell(room)
        if self.focused() != 0:
            var i = self.find(self.focused())
            self.send(self.focused(), Record.of(FOCUS, 0))
            self.sheets[i].lit = False
            self.windows[i].relabel = True
        self.layouts[self.room] = CARDS if self.layout == CARDS else ARC
        if self.layout != FLAT:
            self.layout = self.layouts[room]
        self.room = room
        self.pointed = room
        self.behind = False
        self.past.open = 0
        self.home()
        self.front_here(turned=True)

    def leave(mut self):
        """Out before the house: every room is seen, and goes on."""
        self.menu = False
        if self.layout == FLAT or self.layout == ROW:
            self.lay(ARC)
        self.home()
        self.behind = False
        self.past.open = 0
        self.past.whole = False
        self.pointed = self.room
        self.out = True
        self.to_climb = Float32(self.room // self.columns) / Float32(max(self.floors - 1, 1))
        self.climb = self.to_climb
        self.arrange()

    def begin(mut self):
        """The house is what is seen first."""
        self.leave()
        self.gone_out = 1
        self.eye.depth = 1

    def enter(mut self, room: Int):
        """From there into a room."""
        self.go(room)
        self.home()
        self.out = False
        self.past.whole = False
        self.arrange()

    def beside(mut self, by: Int, along: Bool):
        """To the room BY rooms on, with the front window (ALONG)."""
        var room = (self.room + by + ROOMS) % ROOMS
        var id = self.focused()
        if along and id != 0:
            self.settle(self.find(id), room)
        self.go(room)
        if along and id != 0:
            self.focus(id)

    def settle(mut self, i: Int, room: Int):
        """The window into the ROOM, the front one there."""
        var id = self.windows[i].id
        if room != self.windows[i].room:
            var from_: Vec = self.cell(self.room) if self.sheets[i].room == OUTSIDE else self.cell(self.windows[i].room)
            self.sheets[i].at += from_ - self.cell(room)
            if id == self.focused():
                self.send(id, Record.of(FOCUS, 0))
                self.sheets[i].lit = False
                self.windows[i].relabel = True
        elif self.sheets[i].room == OUTSIDE:
            self.sheets[i].at += self.cell(self.room) - self.cell(room)
        self.windows[i].room = room
        self.sheets[i].room = room
        self.sheets[i].at[2] = min(self.sheets[i].at[2], CUT * Float32(self.height) - 1)
        self.windows[i].free()
        self.windows[i].behind = False
        self.windows[i].shelved = False
        for n in range(len(self.order)):
            if self.order[n] == id:
                _ = self.order.pop(n)
                break
        self.order.insert(0, id)
        if room != self.room:  # The keys stay in the eye's room.
            for n in range(len(self.order)):
                if self.windows[self.find(self.order[n])].room == self.room:
                    var front = self.order.pop(n)
                    self.order.insert(0, front)
                    if not self.sheets[self.find(front)].lit:
                        self.focus(front)
                    break
        self.arrange()

    def mine(self) -> List[UInt64]:
        """The windows in the eye's room, the one last used first."""
        var ids = List[UInt64]()
        for id in self.order:
            if self.windows[self.find(id)].room == self.room:
                ids.append(id)
        return ids^

    def step_out(mut self, dt: Float32) -> Bool:
        """The eye on its way out before the house, or into a room, or past the wall between two."""
        var h = Float32(self.height)
        var moves = self.trip > 0 or self.gone_out != (Float32(1) if self.out else Float32(0))
        self.gone_out = (self.gone_out + (dt / 1.5 if self.out else -dt / 1.15)).clamp(0, 1)
        self.trip = max(self.trip - dt / 1.25, Float32(0))
        var e = self.gone_out
        e = e * e * e * (e * (e * 6 - 15) + 10)
        self.part_out = e
        if self.trip > 0:
            var rest = self.trip * self.trip * self.trip * (self.trip * (self.trip * 6 - 15) + 10)
            var far = length(self.way)
            var by = min(far * rest, far * (1 - rest))
            var t = (by / (h * 0.24)).clamp(0, 1)
            t = t * t * (3 - 2 * t)
            self.eye.at += self.way * rest
            self.eye.at[2] += (CUT * h + h * 0.8 + far * 0.3 - self.eye.at[2]) * t * (1 - e)
        if e > 0:
            var walls = walls_of(self.width, self.height)
            var wide = Float32(self.columns) * (2 * walls.sides + WALL * h)
            var one = walls.roof - self.floor_there() + WALL * h
            var high = Float32(self.floors) * one + PLINTH * h
            var view = (h - Float32(self.bar())) / h  # The buttons are under it.
            var lens = h / 2 / self.far()
            var away = max(wide / 2 / (lens * Float32(self.width) / h) * 1.07, high / 2 / (lens * view) * 1.13)
            if self.tall():
                # Wide enough to see into; what does not fit is scrolled to.
                away = min(away, wide / 2 / (lens * Float32(self.width) / h) * 1.30)
            self.out_scale = 2 * lens * away / h
            self.above = max(high * 1.13 - self.out_scale * (h - Float32(self.bar())), Float32(0))
            for hand in self.hands:  # A window held at the edge goes on to the floors out of sight.
                if hand.does == LIFT and self.above > 0:
                    var y = hand.y / (h - Float32(self.bar()))
                    self.to_climb += dt * (Float32(0.7) if y < 0.14 else (Float32(-0.7) if y > 0.88 else Float32(0)))
                    moves = True
            self.to_climb = self.to_climb.clamp(0, 1)
            var climbed = (self.to_climb - self.climb) * (1 - exp(-dt * 14))
            self.climb += climbed
            if abs(self.to_climb - self.climb) * self.above > self.out_scale / 2:
                moves = True
            for n in range(len(self.hands)):
                var i = self.find(self.hands[n].id)
                if self.hands[n].does == LIFT and i >= 0:
                    self.hung[i].pull[1] += climbed * self.above
            # So far aside that the house's own sides stay out of sight.
            var most = (wide * 0.42 / away).clamp(0, 0.5)
            self.to_yaw = self.to_yaw.clamp(-most, most) if self.out else self.to_yaw
            self.to_pitch = self.to_pitch.clamp(-0.16, 0.05) if self.out else self.to_pitch
            var turn = Turn.of(self.yaw, self.pitch)
            var middle = vec(wide / 2 - (2 * walls.sides + WALL * h) / 2, self.floor_there() + (high - PLINTH * h) / 2 - PLINTH * h * 1.6, CUT * h) - self.cell(self.room)
            middle[1] -= Float32(self.bar()) / 2 * self.out_scale
            middle[1] += (self.climb - 0.5) * self.above
            var there = middle + turn.of_vec(vec(0, 0, away))
            self.eye.at = self.eye.at * (1 - e) + there * e
            self.eye.across *= 1 - e
            self.eye.rise *= 1 - e
            var by = self.eye.turn.toward(turn)
            var angle = length(by)
            if angle > 1e-4:
                self.eye.turn = (Turn.about(by * (1 / angle), angle * e) * self.eye.turn).whole()
        self.housed = self.eye.at[2] > CUT * h + 1 and (e > 0 or self.trip > 0)
        return moves

    def send(mut self, id: UInt64, var record: Record):
        self.outbox.append(Sent(id, record^))

    def asked(self) -> Tuple[Int, Int]:
        """The size a window that fills what it is given is asked to take."""
        if self.tall():
            return (Int(Float32(self.width) * 0.88) // 16 * 16, Int(Float32(self.height) * 0.345))
        return (Int(Float32(self.width) * 0.42) // 16 * 16, Int(Float32(self.height) * 0.48))

    def fit(mut self, i: Int):
        """A picture larger than the room for it hangs smaller."""
        var most = self.asked()
        ref s = self.sheets[i]
        self.windows[i].scale = min(
            Float32(1), min(Float32(most[0]) * 1.12 / Float32(s.width), Float32(most[1]) * 1.12 / Float32(s.height))
        )

    def open(mut self, change: Change):
        var w = Window(change.id, self.room if self.opens < 0 else self.opens)
        self.windows.append(w^)
        var sheet = Sheet(max(change.width, 1), max(change.height, 1), self.strip())
        sheet.seen = 0
        sheet.room = self.room if self.opens < 0 else self.opens
        sheet.material = GLASS if self.glass else PAPER
        self.sheets.append(sheet^)
        self.hung.append(Hung())
        self.order.append(change.id)
        self.state(len(self.windows) - 1, change)

    def state(mut self, i: Int, change: Change):
        """A window's own line: its size, title, cursor, surface."""
        ref w = self.windows[i]
        w.cursor = change.cursor
        w.surface = change.surface
        if change.title != w.title:
            w.title = change.title
            w.relabel = True
        var fills = change.fill and not w.fill  # Said with the first line or a later one.
        w.fill = change.fill
        ref s = self.sheets[i]
        if change.width != s.width or change.height != s.height or s.place < 0:
            s.width = max(change.width, 1)
            s.height = max(change.height, 1)
            s.stale = True
            w.relabel = True
            w.top = 0
            w.bottom = s.height
            self.fit(i)
        if fills:
            var size = self.asked()
            self.send(change.id, Record.of_resize(size[0], size[1], self.scale))
        if not self.windows[i].opened and (change.width > 1 or change.height > 1 or change.title or change.fill):
            self.windows[i].opened = True
            var there = self.windows[i].room
            self.awaited = String()
            if self.due[there] > 0:
                self.due[there] = 0 if self.started(there) >= self.due[there] else self.due[there]
                self.renamed = True
            var id = change.id
            self.send(id, Record.of(SHOWN, 1))
            if self.windows[i].room == self.room:
                self.focus(id)
            else:
                self.settle(i, self.windows[i].room)
            self.arrange()
            # It comes up where it will hang, never through the others.
            self.sheets[i].at = self.hung[i].home - self.hung[i].home_turn.of_vec(vec(0, 0, Float32(self.height) * 0.12))
            self.sheets[i].turn = self.hung[i].home_turn
            self.sheets[i].scale = self.windows[i].to_scale
            return
        self.arrange()

    def gone(mut self, id: UInt64, mut stage: Stage):
        var i = self.find(id)
        if i < 0:
            return
        self.past.forget(stage, id)
        var struck_x: Float32 = 0
        var struck_y: Float32 = 0
        var broken = self.layout != FLAT and self.sheets[i].material < OBJECT and self.sheets[i].seen > 0.5
        if broken:
            # Where the pointer last was on it, if it was: the hand that closed it struck it.
            var under = stage.under(self.eye, self.pointer_x, self.pointer_y, self.sheets)
            if under[0] == i:
                struck_x = under[1].x
                struck_y = under[1].y
        _ = self.windows.pop(i)
        var last = self.sheets.pop(i)
        if broken:
            last.material = SHARDED
            last.lit = False
            last.heights.clear()
            last.shape.clear()
            self.broken.append(Broken(last^, struck_x, struck_y, Float32(self.height)))
        else:
            stage.release(last)
        _ = self.hung.pop(i)
        for n in range(len(self.order)):
            if self.order[n] == id:
                _ = self.order.pop(n)
                break
        for n in reversed(range(len(self.hands))):
            if self.hands[n].id == id:
                _ = self.hands.pop(n)
        self.front_here()

    def focus(mut self, id: UInt64):
        var i = self.find(id)
        if i < 0 or id == 0:
            return
        if self.order and self.order[0] == id and self.sheets[i].lit and not self.windows[i].shelved and (self.behind == self.windows[i].behind or self.layout == FLAT) and self.windows[i].room == self.room:
            return
        self.go(self.windows[i].room)
        if self.order and self.order[0] != id:
            self.send(self.order[0], Record.of(FOCUS, 0))
        for n in range(len(self.order)):
            if self.order[n] == id:
                _ = self.order.pop(n)
                break
        self.order.insert(0, id)
        self.windows[i].shelved = False
        if self.layout == FLAT or not self.windows[i].walled:
            self.windows[i].free()
            self.before = 0
        if self.layout != FLAT:
            self.behind = self.windows[i].behind
        self.send(id, Record.of(FOCUS, 1))
        for n in range(len(self.windows)):
            var lit = self.windows[n].id == id
            if self.sheets[n].lit != lit:
                self.sheets[n].lit = lit
                self.windows[n].relabel = True
        self.arrange()

    def place(mut self, i: Int, at: Vec, turn: Turn):
        self.hung[i].home = at
        self.hung[i].home_turn = turn

    def across(self, at: Vec) -> Vec:
        """The same place on the other side of the one who sits here."""
        return vec(-at[0], at[1], 2 * self.far() - at[2])

    def hang(mut self, i: Int, at: Vec, turn: Turn):
        """Its place among those on its side of the room, given as before the eye."""
        if self.windows[i].behind:
            self.place(i, self.across(at), Turn.of(pi, 0) * turn)
        else:
            self.place(i, at, turn)

    def arrange(mut self):
        """Each window's place in the layout."""
        self.moving = True
        if self.out:
            for room in range(ROOMS):
                self.show_front(room)
            return
        if self.layout == FLAT:
            self.tile()
        elif self.layout == ROW:
            self.stand()
        for room in range(ROOMS):
            if room == self.room and (self.layout == FLAT or self.layout == ROW):
                continue
            self.shelve_all(room)
            for behind in [False, True]:
                self.arc(behind, room)

    def show_front(mut self, room: Int):
        """Seen from outside: the room's windows side by side in its opening, as large as it lets them be."""
        var ids = List[Int]()
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.room == room and w.opened and w.tall == 0 and not (w.walled or w.framed):
                ids.append(i)
        if len(ids) == 0:
            return
        var h = Float32(self.height)
        var walls = walls_of(self.width, self.height)
        var wide = walls.sides * (Float32(1.98) if self.tall() else Float32(1.90))
        var high = walls.roof - self.floor_there() - h * (Float32(0.145) if self.tall() else Float32(0.22))
        var low = self.floor_there() + h * 0.05
        var gap = h * (Float32(0.018) if self.tall() else Float32(0.035))
        # In rows, each as high as its windows' widths let it be, or the one used last large and the others in a column
        # beside it: whichever shows the most of them.
        var rows = 0
        var best: Float32 = -1
        for tried in range(min(len(ids), 4) + 1):
            var score = self.fill(ids, tried, wide, high, low, gap, False)
            if score > best:
                best = score
                rows = tried
        _ = self.fill(ids, rows, wide, high, low, gap, True)

    def fill(mut self, ids: List[Int], rows: Int, wide: Float32, high: Float32, low: Float32, gap: Float32, hang: Bool) -> Float32:
        """The windows in ROWS (0: one large, a column beside it) within WIDE by HIGH: how much of them is seen, the sum of
        their sizes' roots. HANG: and there they go."""
        var seen: Float32 = 0
        if rows == 0:
            if len(ids) < 3:
                return -1
            var main = 0
            for id in reversed(self.order):
                for n in range(len(ids)):
                    main = n if self.windows[ids[n]].id == id else main
            var shape = self.shape(ids[main])
            var others: Float32 = 0  # The column's height for a width of 1.
            for n in range(len(ids)):
                others += 1 / self.shape(ids[n]) if n != main else 0
            var between = gap * Float32(len(ids) - 2)
            var tall = min(high, (wide - gap + between / others) / (shape + 1 / others))
            var aside = (tall - between) / others
            var left = -(tall * shape + gap + aside) / 2
            var top = low + (high + tall) / 2
            seen += tall * sqrt(shape)
            if hang:
                self.put(ids[main], left, top, tall)
            for n in range(len(ids)):
                if n == main:
                    continue
                var own = aside / self.shape(ids[n])
                seen += sqrt(own * aside)
                if hang:
                    self.put(ids[n], left + tall * shape + gap, top, own)
                top -= own + gap
            return seen
        var most = (high - gap * Float32(rows - 1)) / Float32(rows)
        var top = low + high
        for row in range(rows):
            var first = len(ids) * row // rows
            var after = len(ids) * (row + 1) // rows
            var shapes: Float32 = 0
            for n in range(first, after):
                shapes += self.shape(ids[n])
            var between = gap * Float32(after - first - 1)
            var tall = min(most, (wide - between) / shapes)
            var x = -(shapes * tall + between) / 2
            for n in range(first, after):
                var own = tall * self.shape(ids[n])
                seen += sqrt(tall * own)
                if hang:
                    self.put(ids[n], x, top - (most - tall) / 2, tall)
                x += own + gap
            top -= most + gap
        return seen

    def shape(self, i: Int) -> Float32:
        """How much wider than high the window is, with its strip."""
        ref s = self.sheets[i]
        return Float32(s.width) / Float32(s.height + s.strip)

    def put(mut self, i: Int, left: Float32, top: Float32, tall: Float32):
        """The window near the room's opening, its corner at LEFT and TOP, TALL with its strip."""
        ref s = self.sheets[i]
        var scale = tall / Float32(s.height + s.strip)
        var at = left + Float32(s.width) * scale / 2
        var aside = at / walls_of(self.width, self.height).sides
        self.windows[i].to_scale = scale
        self.place(
            i, vec(at, top - Float32(s.strip) * scale - Float32(s.height) * scale / 2, Float32(self.height) * (1.5 - 0.10 * abs(aside))),
            Turn.of(-aside * 0.10, 0),
        )

    def shelve_all(mut self, room: Int):
        """Those on the shelf stand small on the floor, side by side, so near that they are seen under the front one."""
        var near = Float32(self.height) * (Float32(0.62) if self.tall() else Float32(0.47))
        var gap = Float32(self.height) * 0.03
        for behind in [False, True]:
            var wide = -gap
            for w in range(2):  # First how wide they are together, then each its place.
                var x = -wide / 2
                for i in range(len(self.windows)):
                    if not self.windows[i].shelved or self.windows[i].behind != behind or self.windows[i].room != room:
                        continue
                    ref s = self.sheets[i]
                    var scale = min(Float32(self.height) * 0.115 / Float32(s.height + s.strip), Float32(self.width) * 0.11 / Float32(s.width))
                    var own = Float32(s.width) * scale
                    if w == 0:
                        wide += own + gap
                        continue
                    self.windows[i].to_scale = scale
                    self.hang(i, vec(x + own / 2, self.floor_there() + Float32(s.height) * scale / 2 + 2, near), Turn.of(0, -0.16))
                    x += own + gap

    def arc(mut self, behind: Bool, room: Int):
        """The windows of one side about the eye, or one behind the other."""
        var layout = self.layout if room == self.room else self.layouts[room]
        var h = Float32(self.height)
        var base = -h * 0.02
        var far = self.far()
        var n = -1
        var front = -1
        var count = 0
        var pair = List[Int]()
        for w in self.windows:
            count += 1 if w.room == room and w.behind == behind and not (w.shelved or w.walled or w.piled) else 0
        for id in self.order.copy():
            var i = self.find(id)
            if i < 0 or self.windows[i].room != room or self.windows[i].behind != behind or self.windows[i].shelved or self.windows[i].walled or self.windows[i].piled:
                continue
            n += 1
            if n == 0:
                front = i
            if self.windows[i].placed:
                continue
            self.windows[i].to_scale = self.windows[i].scale
            var k = Float32(n)
            var side: Float32 = 1 if n % 2 == 1 else -1
            if self.tall() and layout == ARC:
                if n < 2:
                    pair.append(i)
                    continue
                # Beside those two, an edge of them in sight: a finger turns the eye there.
                var own = Float32(self.sheets[i].width) * self.windows[i].scale / 2
                var angle = side * (Float32(self.width) * 0.45 / far + 0.03 + own / far)
                self.hang(i, vec(sin(-angle) * far, h * (Float32(0.20) if n < 4 else Float32(-0.14)), far - cos(angle) * far), Turn.of(angle, 0))
            elif n == 0:
                self.hang(i, self.sharp(i, vec(0, base, 0)), Turn.none())
            elif layout == CARDS:
                self.hang(i, vec(sin(k * 2.4) * h * 0.03, base + k * h * 0.085, -k * h * 0.26), Turn.of(sin(k * 1.7) * 0.05, -0.06))
            else:
                # About the eye and turned to it: two at its sides, clear of it, two behind and over
                # those, one over the front one, the rest farther round.
                var half = Float32(self.sheets[front].width) * self.windows[front].scale / 2
                var own = Float32(self.sheets[i].width) * self.windows[i].scale / 2
                var radius = far * 1.25
                if n < 3:
                    # Its outer edge stays in the picture: a wide one is drawn smaller, then hangs farther in.
                    var most = atan2(Float32(self.width) / 2, far) * 1.08
                    var fits = ((most - half / far - 0.015) * radius / 2 / own).clamp(0.6, 1)
                    self.windows[i].to_scale = self.windows[i].scale * fits
                    own *= fits
                var angle = side * (half / far + 0.015 + own / radius)
                if n < 3:
                    var most = atan2(Float32(self.width) / 2, far) * 1.08
                    angle = side * min(abs(angle), most - own / radius)
                var up = base + h * 0.015
                if n == 3 or n == 4:
                    angle = side * own / (far * 1.75) * 1.12
                    radius = far * 1.75
                    up = base + h * 0.60
                    self.windows[i].to_scale = self.windows[i].scale * 0.82
                elif n > 4:
                    angle = side * (0.62 + 0.28 * Float32((n - 5) // 2))
                    radius = far * 1.9
                    up = base + h * 0.52
                if n == 3 and count == 4:
                    # The only one up there: over the front one, a little nearer.
                    angle = 0
                    radius = far * 1.45
                    up = base + h * 0.50
                self.hang(i, vec(sin(angle) * radius, up, far - cos(angle) * radius), Turn.of(-angle, 0))
        self.two(pair)

    def two(mut self, pair: List[Int]):
        """The front window and the one before it over each other, as an upright screen has room for; each keeps its place while it is one
        of them. One whose past is open has the room to itself."""
        if len(pair) == 0:
            return
        var h = Float32(self.height)
        var gap = h * 0.012
        var top = h * 0.485
        var high = top - self.floor_there() - h * 0.012
        var alone = len(pair) == 1 or self.past.open == self.windows[pair[0]].id
        if not alone and self.windows[pair[0]].low == self.windows[pair[1]].low:
            self.windows[pair[0]].low = not self.windows[pair[1]].low
        var talls = List[Float32]()
        var all: Float32 = 0 if alone else gap
        for n in range(1 if alone else 2):
            ref s = self.sheets[pair[n]]
            talls.append(Float32(s.height + s.strip) * self.windows[pair[n]].scale)
            all += talls[n]
        var part = min(Float32(1), high / all)
        top -= (high - all * part) / 2
        if not alone and self.windows[pair[0]].low:
            self.stack(pair[1], top, part)
            self.stack(pair[0], top - (talls[1] + gap) * part, part)
        else:
            self.stack(pair[0], top, part)
            if not alone:
                self.stack(pair[1], top - (talls[0] + gap) * part, part)
        if alone and len(pair) == 2:  # Away behind the seat's side, till the past is closed.
            self.hang(pair[1], vec(Float32(self.width) * 0.98, h * 0.05, h * 0.1), Turn.of(-0.4, 0))

    def stack(mut self, i: Int, top: Float32, part: Float32):
        """The window straight before the eye, its strip's upper edge at TOP."""
        ref s = self.sheets[i]
        var scale = self.windows[i].scale * part
        var at = top - (Float32(s.strip) + Float32(s.height) / 2) * scale
        self.windows[i].to_scale = scale
        self.hang(i, self.sharp(i, vec(0, at, 0)), Turn.none())

    def stand(mut self):
        var ids = self.mine()
        self.leans = List[Float32](length=len(ids), fill=0)
        self.falls = List[Float32](length=len(ids), fill=0)
        for id in ids:
            self.windows[self.find(id)].to_scale = self.windows[self.find(id)].scale * 0.8
        self.to_yaw = 0.95
        self.to_pitch = -0.12
        self.to_near = 1.15

    def topple(mut self, dt: Float32) -> Bool:
        """The row a step on: each window a board on its lower edge, held there by the floor."""
        var gap = Float32(self.height) * 0.30
        var tall = List[Float32]()
        var ids = self.mine()
        if len(ids) != len(self.leans):
            self.stand()
        for id in ids:
            ref s = self.sheets[self.find(id)]
            tall.append(Float32(s.height + s.strip) * self.windows[self.find(id)].to_scale)
        var moves = fall(self.leans, self.falls, tall, gap, dt)
        for n in range(len(ids)):
            var i = self.find(ids[n])
            var turn = Turn.of(0, -self.leans[n])
            var foot = vec(0, self.floor() + 2, gap * (1.6 - Float32(n)))
            var middle = Float32(self.sheets[i].height) * self.windows[i].to_scale / 2
            self.place(i, foot + turn.of_vec(vec(0, middle, 0)), turn)
        return moves

    def sharp(self, i: Int, at: Vec) -> Vec:
        """The place moved under a pixel, so that the window's pixels fall on the screen's."""
        var x = Float32((self.width + self.sheets[i].width) % 2) / 2
        var y = Float32((self.height + self.sheets[i].height) % 2) / 2
        return vec(floor(at[0]) + x, floor(at[1]) + y, at[2])

    def tile(mut self):
        """The windows side by side, in the order they opened: an ordinary desktop."""
        var count = 0
        for w in self.windows:
            count += 1 if w.opened and w.tall == 0 and w.room == self.room else 0
        if count == 0:
            return
        # As many columns as show the windows largest.
        var gap = Float32(self.height) * 0.018
        var full = Float32(self.height) * (Float32(1) if self.tall() else Float32(0.975)) - (Float32(self.bar() + self.head()) if self.fingers else Float32(0))  # What is written stands under them.
        var columns = 1
        var best: Float32 = 0
        for tried in range(1, count + 1):
            var wide = (Float32(self.width) - gap) / Float32(tried) - gap
            var high = (full - gap) / Float32((count + tried - 1) // tried) - gap
            var sum: Float32 = 0
            for i in range(len(self.windows)):
                if self.windows[i].opened and self.windows[i].tall == 0 and self.windows[i].room == self.room:
                    ref s = self.sheets[i]
                    sum += min(min(wide / Float32(s.width), high / Float32(s.height + s.strip)), Float32(1))
            if sum > best:
                best = sum
                columns = tried
        var rows = (count + columns - 1) // columns
        var w = (Float32(self.width) - gap) / Float32(columns)
        var h = (full - gap) / Float32(rows)
        var n = 0
        for i in range(len(self.windows)):
            if not self.windows[i].opened or self.windows[i].tall > 0 or self.windows[i].room != self.room:
                continue
            ref s = self.sheets[i]
            var across = (w - gap) / Float32(s.width)
            var down = (h - gap) / Float32(s.height + s.strip)
            var scale = min(min(across, down), Float32(1))
            self.windows[i].to_scale = scale
            self.windows[i].free()
            var x = gap + Float32(n % columns) * w + (w - gap) / 2 - Float32(self.width) / 2
            var y = Float32(self.height) / 2 - gap - Float32(n // columns) * h - (h - gap) / 2 - Float32(s.strip) * scale / 2
            self.place(i, self.sharp(i, vec(x, y, 0)) if scale == 1 else vec(x, y, 0), Turn.none())
            n += 1

    def floor(self) -> Float32:
        """The floor's height: under the windows in the room, sunk out of sight of a flat desktop."""
        return self.floor_there() - Float32(self.height) * (0.75 * (1 - self.eye.depth))

    def tip(mut self):
        """The flat desktop tipped into the room, or the room folded flat again."""
        self.lay(ARC if self.layout == FLAT else FLAT)
        if self.layout == ARC:
            self.to_near = 1.12 if self.tall() else BACK

    def far(self) -> Float32:
        """The eye's distance at rest: what hangs in the middle is shown pixel for pixel."""
        return Float32(self.height) / 2 / 0.37640  # tan(LENS / 2)

    def step(mut self, dt: Float32) -> Bool:
        """The room a step on; whether anything in it moves."""
        var moves = self.layout == ROW and self.topple(dt)
        for i in range(len(self.windows)):
            if self.still and self.out and not self.hung[i].held:
                self.sheets[i].at = self.hung[i].home
                self.sheets[i].turn = self.hung[i].home_turn
                self.sheets[i].scale = self.windows[i].to_scale
                self.sheets[i].seen = 1 if self.windows[i].opened and self.sheets[i].place >= 0 else 0
                self.hung[i].speed = vec(0, 0, 0)
            if self.hung[i].move(self.sheets[i], dt):
                moves = True
            # One about to pass the eye is let through; one just opened comes out of the dark.
            var from_ = self.eye.at if self.sheets[i].room == OUTSIDE else self.eye.at + self.cell(self.room) - self.cell(self.sheets[i].room)
            var ahead = -self.eye.turn.back().of_vec(self.sheets[i].at - from_)[2]
            var seen = ((ahead - self.far() * 0.16) / (self.far() * 0.2)).clamp(0, 1)
            if not self.windows[i].opened or self.sheets[i].place < 0:
                seen = 0
            var size = self.sheets[i].scale
            self.sheets[i].scale += (self.windows[i].to_scale - size) * (1 - exp(-dt * 9))
            if abs(self.windows[i].to_scale - self.sheets[i].scale) < 0.0004:
                self.sheets[i].scale = self.windows[i].to_scale
            else:
                moves = True
            var was = self.sheets[i].seen
            self.sheets[i].seen += (seen - was) * (1 - exp(-dt * 12))
            if abs(seen - self.sheets[i].seen) < 0.004:
                self.sheets[i].seen = seen
            elif abs(was - self.sheets[i].seen) > 0.0005:
                moves = True
        var part = 1 - exp(-dt * 16)
        var way = abs(self.to_yaw - self.yaw) + abs(self.to_pitch - self.pitch) + abs(self.to_near - self.near)
        self.yaw += (self.to_yaw - self.yaw) * part
        self.pitch += (self.to_pitch - self.pitch) * part
        self.near += (self.to_near - self.near) * part
        if way < 0.0004:
            self.yaw = self.to_yaw
            self.pitch = self.to_pitch
            self.near = self.to_near
        else:
            moves = True
        if self.day != self.to_day:
            var by = dt / 2.5
            self.day = min(self.day + by, self.to_day) if self.to_day > self.day else max(self.day - by, self.to_day)
            moves = True
        moves = self.tilt.step(dt) or moves
        var yaw = self.yaw
        var pitch = self.pitch
        var side: Float32 = pi if self.behind else 0
        self.about += (side - self.about) * (1 - exp(-dt * 7))
        if abs(side - self.about) < 0.001:
            self.about = side
        else:
            moves = True
        var turned = Turn.of(self.about, 0)
        var turn = turned * Turn.of(yaw, pitch)
        self.eye.turn = turn
        var deep: Float32 = 0 if self.layout == FLAT else 1
        self.eye.depth += (deep - self.eye.depth) * (1 - exp(-dt * 6))
        if abs(deep - self.eye.depth) < 0.002:
            self.eye.depth = deep
        else:
            moves = True
        self.eye.aperture = 2.6 * self.eye.depth
        # About the middle of the side it looks at; from side to side about where it sits.
        var seat = vec(0, 0, self.far())
        self.eye.at = seat + turned.of_vec(Turn.of(yaw, pitch).of_vec(vec(0, 0, self.far() * self.near)) - seat)
        self.eye.across = 0
        self.eye.rise = 0
        var most = Float32(self.height) * 0.6
        var least = min(self.floor_there() + Float32(self.height) * 0.05 - self.eye.at[1], Float32(0))
        self.eye.across = (self.tilt.eye[0] * self.far()).clamp(-most, most) * self.eye.depth
        self.eye.rise = max((self.tilt.eye[1] * self.far()).clamp(-most, most) * self.eye.depth, least)
        self.eye.at += turn.of_vec(vec(self.eye.across, self.eye.rise, 0))
        # The eye stays over the floor.
        self.eye.at[1] = max(self.eye.at[1], self.floor_there() + Float32(self.height) * 0.05)
        var most_x = walls_of(self.width, self.height).sides - Float32(self.height) * 0.12
        self.eye.at[0] = self.eye.at[0].clamp(-most_x, most_x)  # And between the walls.
        moves = self.walk(dt) or moves
        turn = self.eye.turn
        var focus = self.far() * self.near
        var i = self.find(self.focused())
        if i >= 0:
            focus = max(dot(self.sheets[i].at - self.eye.at, turn.of_vec(vec(0, 0, -1))), self.far() * 0.3)
        moves = self.step_out(dt) or moves
        if self.part_out > 0:
            focus = focus * (1 - self.part_out) + (self.eye.at[2] + Float32(self.height) * 0.4) * self.part_out
        self.eye.focus += (focus - self.eye.focus) * (1 - exp(-dt * 9))
        if abs(focus - self.eye.focus) > 0.5:
            moves = True
        else:
            self.eye.focus = focus
        if i >= 0:
            var of = self.find(self.past.open)
            moves = self.past.step(self.sheets[of if of >= 0 else i], dt) or moves
        for n in reversed(range(len(self.broken))):
            moves = True
            if not self.broken[n].step(dt, self.floor(), Float32(self.height)):
                self.ended.append(self.broken.pop(n).sheet.copy())
        # What walks by itself stands where it says, its pane turned to the eye.
        for n in range(len(self.windows)):
            ref w = self.windows[n]
            if w.tall > 0:
                var metre = self.metre()
                self.sheets[n].at = vec(w.stands[0] * metre, self.floor() + w.stands[1] * metre, w.stands[2] * metre)
                self.sheets[n].turn = self.eye.turn
                self.sheets[n].scale = w.tall * metre / Float32(self.sheets[n].height)
                self.sheets[n].seen = self.eye.depth if self.sheets[n].place >= 0 else 0
                self.sheets[n].heights.clear()
        self.moving = moves
        return moves

    def metre(self) -> Float32:
        """The room's size: the screen is 1.6 m high where the front window hangs."""
        return Float32(self.height) / 1.6

    def floor_there(self) -> Float32:
        return -Float32(self.height) * (Float32(0.335) if self.tall() else Float32(0.31))

    def walk(mut self, dt: Float32) -> Bool:
        """The eye on its way to a window on a wall, straight before it, or back to its seat."""
        var i = self.find(self.before)
        if i < 0 or not self.windows[i].walled:
            self.before = 0
        else:
            if self.windows[i].outside:
                # There one looks round from where one stands.
                self.stand_turn = Turn.of(self.yaw, self.pitch)
                self.stand_at = vec(0, 0, walls_of(self.width, self.height).front - Float32(self.height) * 0.42)
            else:
                self.stand_turn = self.hung[i].home_turn
                self.stand_at = self.hung[i].home + self.stand_turn.of_vec(vec(0, Float32(self.height) * 0.02, self.far()))
        var to: Float32 = 1 if self.before != 0 else 0
        self.stood += (to - self.stood) * (1 - exp(-dt * 5))
        if abs(to - self.stood) < 0.0005:
            self.stood = to
        if self.stood > 0:
            self.eye.at = self.eye.at * (1 - self.stood) + self.stand_at * self.stood
            var by = self.eye.turn.toward(self.stand_turn)
            var angle = length(by)
            if angle > 1e-4:
                self.eye.turn = (Turn.about(by * (1 / angle), angle * self.stood) * self.eye.turn).whole()
        return self.stood != to

    def shown(self) -> List[Sheet]:
        """All that hangs: the windows, then the moments of the one whose past is open."""
        var all = self.sheets.copy()
        if self.past.whole and self.past.ago > 0:
            for i in range(len(all)):
                var n = self.past.then(self.windows[i].id)
                if n < 0:
                    all[i].seen = 0  # Not open yet, then.
                    continue
                var was = self.past.moments[n].sheet.copy()
                was.at = all[i].at
                was.turn = all[i].turn
                was.room = all[i].room
                was.scale = all[i].scale * Float32(all[i].width) / Float32(was.width)
                was.material = all[i].material
                was.seen = all[i].seen
                all[i] = was^
        for n in range(len(self.past.moments)):
            if self.past.moments[n].sheet.seen > 0:
                all.append(self.past.moments[n].sheet.copy())
        for n in range(len(self.broken)):
            all.append(self.broken[n].sheet.copy())
        for room in range(ROOMS if self.part_out > 0.02 and len(self.signs) > ROOMS else 0):
            var sign = self.signs[room].copy()
            var h = Float32(self.height)
            var walls = walls_of(self.width, self.height)
            sign.scale = h * (Float32(0.12) if self.tall() else Float32(0.16)) / Float32(sign.height)
            sign.at = vec(-walls.sides + h * 0.07 + Float32(sign.width) * sign.scale / 2, walls.roof - h * (Float32(0.09) if self.tall() else Float32(0.10)), CUT * h - h * 0.02)
            sign.room = room
            sign.seen = self.part_out
            all.append(sign^)
            if self.due[room] > 0 and self.started(room) == 0:
                var starting = self.signs[ROOMS].copy()
                starting.scale = min(walls.sides * 1.2 / Float32(starting.width), h * 0.16 / Float32(starting.height))
                starting.at = vec(0, (walls.roof + self.floor_there()) / 2, h * 1.5)
                starting.room = room
                starting.seen = self.part_out
                all.append(starting^)
        return all^

    def remember(mut self):
        """The past of the window that has the keys, or away again."""
        if self.out:
            self.offered = -1
            self.past.look(self.now)
            self.moving = True
            return
        var i = self.find(self.focused())
        if i >= 0:
            self.past.show(self.focused(), self.sheets[i], not self.windows[i].news)
            self.arrange()
            self.moving = True

    def moment(self, stage: Stage, x: Float32, y: Float32) -> Int:
        """How many moments ago the picture at X, Y is, where it is one of the open past; 0 not."""
        var shown = self.shown()
        var under = stage.under(self.eye, x, y, shown)[0]
        var n = len(self.sheets)
        for m in range(len(self.past.moments)):
            if self.past.moments[m].sheet.seen > 0:
                if n == under:
                    return self.past.back(m)
                n += 1
        return 0

    def hand(self, contact: Int) -> Int:
        for n in range(len(self.hands)):
            if self.hands[n].contact == contact:
                return n
        return -1

    def into(self, stage: Stage, i: Int, x: Float32, y: Float32) -> Tuple[Int, Int]:
        """The screen's point in the window's own pixels, on its sheet as it hangs and bends; past its
        edges where the hand has left it, for a drag that goes on."""
        var hit = stage.meet(i, self.sheets[i], self.eye.at, stage.ray(self.eye, x, y), 4000)
        ref s = self.sheets[i]
        return (
            Int(hit.x / s.scale + Float32(s.width) / 2), Int(Float32(s.height) / 2 - hit.y / s.scale)
        )

    def forward(mut self, stage: Stage, i: Int, var record: Record, x: Float32, y: Float32):
        var at = self.into(stage, i, x, y)
        record.x = Int32(at[0].clamp(-32000, 32000))
        record.y = Int32(at[1].clamp(-32000, 32000))
        self.send(self.windows[i].id, record^)

    def down(mut self, mut stage: Stage, contact: Int, x: Float32, y: Float32, var record: Record, turns: Bool):
        """A hand comes down: on a window's picture it is the window's, on its strip it takes the
        window, elsewhere the room."""
        self.pointer_x = x
        self.pointer_y = y
        self.menu = False
        if not self.fingers and self.layout != FLAT and stage.note_h > 0 and y > Float32(self.height - stage.note_h - self.height // 90) and abs(x - Float32(self.width) / 2) < Float32(stage.note_w) / 2:
            # The line at the lower edge says so.
            if self.out and self.offered > 0:
                self.remember()
            elif not self.out:
                self.leave()
            self.hands.append(Hand(contact, NONE, 0, x, y, x, y, 0, x, y, self.now))
            self.moving = True
            return
        if self.gone_out > 0 or self.trip > 0:
            if self.out and self.past.whole:
                self.hands.append(Hand(contact, SCRUB, 0, x, y, x, y, Float32(self.past.ago), x, y, self.now))
            elif self.out:
                var under = stage.under(self.eye, x, y, self.sheets)
                self.pointed = stage.room_at(self.eye, x, y)
                self.hands.append(Hand(contact, VISIT, self.windows[under[0]].id if under[0] >= 0 else UInt64(0), x, y, x, y, under[1].far, x, y, self.now))
                self.moving = True
            return
        var under = stage.under(self.eye, x, y, self.sheets)
        if self.past.open != 0:  # Also on the window itself: its program is out of reach until its past is closed.
            self.hands.append(Hand(contact, LEAF, 0, x, y, x, y, Float32(self.past.pulled), x, y, self.now))
            self.moving = True
            return
        var i = under[0]
        var hand = Hand(contact, ROOM, 0, x, y, x, y, 0, x, y, self.now)
        if contact > 0 and len(self.hands) == 1 and self.hands[0].does != CONTENT:
            # A second finger: both have the room, whatever the first had taken.
            self.let_go(0)
            self.hands[0].does = ROOM
            self.hands[0].id = 0
        elif i >= 0 and self.windows[i].id != 0 and not (contact > 0 and len(self.hands) > 0 and self.hands[0].does == ROOM):
            hand.id = self.windows[i].id
            hand.far = under[1].far
            var half_h = Float32(self.sheets[i].height) * self.sheets[i].scale / 2
            var small = (self.windows[i].shelved or self.windows[i].piled) and self.layout != FLAT
            if self.layout != ROW:
                self.focus(hand.id)
            if small:
                hand.does = NONE  # It comes; the next press is its own.
            elif self.layout == ROW:
                hand.does = NONE
                self.knock(hand.id)
            elif turns:
                hand.does = TURNS
                self.hung[i].spin = vec(0, 0, 0)
            elif self.windows[i].framed and self.windows[i].walled and self.before != hand.id and self.layout != FLAT:
                hand.does = NONE
                self.before = hand.id
            elif under[1].y > half_h or self.windows[i].framed:
                hand.does = CARRY
                var half_w = Float32(self.sheets[i].width) * self.sheets[i].scale / 2
                if not self.windows[i].framed and under[1].x > half_w - Float32(self.sheets[i].strip) * self.sheets[i].scale * 1.3:
                    self.send(hand.id, Record.of(CLOSE))
                    hand.does = NONE
                else:
                    self.take(stage, i, hand, under[1].x, under[1].y)
            elif self.windows[i].walled and self.before != hand.id and self.layout != FLAT:
                hand.does = NONE  # The eye goes there; the next press is its own.
                self.before = hand.id
            else:
                hand.does = CONTENT
                self.hung[i].poke(self.sheets[i], under[1].x, under[1].y, Float32(260) if self.glass else Float32(420))
                self.forward(stage, i, record^, x, y)
        self.hands.append(hand^)
        self.moving = True

    def knock(mut self, id: UInt64):
        var ids = self.mine()
        for n in range(min(len(ids), len(self.falls))):
            if ids[n] == id:
                self.falls[n] += 1.5
        self.moving = True

    def take(mut self, stage: Stage, i: Int, hand: Hand, x: Float32, y: Float32):
        ref h = self.hung[i]
        h.held = True
        h.by = vec(x, y, 0)
        h.pull = self.eye.at + stage.ray(self.eye, hand.x, hand.y) * hand.far

    def let_go(mut self, n: Int):
        """The hand's window flies on from where it is let go."""
        var i = self.find(self.hands[n].id)
        if i < 0 or not self.hung[i].held:
            return
        ref h = self.hung[i]
        h.held = False
        var flung = length(h.speed)
        if self.layout == CARDS and flung > Float32(self.height) * 1.1:
            # A card flicked away goes to the back of the pile.
            for m in range(len(self.order)):
                if self.order[m] == self.hands[n].id and len(self.mine()) > 1:
                    var id = self.order.pop(m)
                    self.order.append(id)
                    self.send(id, Record.of(FOCUS, 0))
                    self.sheets[i].lit = False
                    self.windows[i].relabel = True
                    self.front_here()
                    break
            self.arrange()
            return
        var h_room = Float32(self.height)
        var w_room = Float32(self.width)
        var rear = self.windows[i].behind
        var to = self.sheets[i].at + h.speed * 0.42
        if rear:
            to = self.across(to)
        if h.speed[1] > h_room * 2 and h.speed[1] > abs(h.speed[0]):
            # Thrown up and away: onto the far wall.
            self.hang(i, vec((to[0] * 1.6).clamp(-w_room * 1.1, w_room * 1.1), h_room * 0.62, walls_of(self.width, self.height).front + 12), Turn.none())
            self.windows[i].placed = True
            return
        if h.speed[1] < -h_room * 1.5 and -h.speed[1] > abs(h.speed[0]) * 1.2:
            self.lie(i, to[0], to[2])
            return
        if abs(h.speed[0]) > h_room * 2.2:
            self.pin(i, Float32(1) if h.speed[0] > 0 else Float32(-1), to[1])
            return
        to[0] = to[0].clamp(-w_room * 1.4, w_room * 1.4)
        to[1] = to[1].clamp(-h_room * 0.02, h_room * 0.75)
        to[2] = to[2].clamp(-h_room * 2.4, h_room * 0.4)
        # It settles turned to the room's middle, where the eye is.
        var toward = vec(0, 0, self.far()) - to
        self.hang(i, to, Turn.of(atan2(toward[0], toward[2]) * 0.8, 0))
        self.windows[i].placed = True

    def pin(mut self, i: Int, side: Float32, y: Float32):
        """The window onto the wall at the SIDE (1 the right one), beside what hangs there."""
        var h = Float32(self.height)
        self.windows[i].free()
        self.windows[i].placed = True
        self.windows[i].walled = True
        var x = (walls_of(self.width, self.height).sides - 12) * side
        var half = Float32(self.sheets[i].width) * self.windows[i].to_scale / 2
        # The first one as far in as is seen from the seat, the next nearer, beside it.
        var at = vec(x, y.clamp(h * 0.04, h * 0.55), -h * 1.15 - half)
        for n in range(len(self.windows)):
            if n != i and self.windows[n].walled and self.windows[n].behind == self.windows[i].behind and self.windows[n].room == self.windows[i].room:
                var there = self.across(self.hung[n].home) if self.windows[i].behind else self.hung[n].home
                if there[0] * side > 0:
                    at[2] = max(at[2], there[2] + Float32(self.sheets[n].width) * self.windows[n].to_scale / 2 + half + h * 0.09)
        self.hang(i, at, Turn.of(-side * pi / 2, 0))

    def lie(mut self, i: Int, x: Float32, z: Float32):
        """The window flat on the floor, on top of those that lie there."""
        var h = Float32(self.height)
        var under = 0
        for n in range(len(self.windows)):
            under += 1 if n != i and self.windows[n].piled and self.windows[n].room == self.windows[i].room else 0
        self.windows[i].free()
        self.windows[i].placed = True
        self.windows[i].piled = True
        self.windows[i].to_scale = self.windows[i].scale * 0.72
        var k = Float32(under)
        var at = vec(x.clamp(-h * 0.7, h * 0.7) if under == 0 else sin(k * 2.2) * h * 0.05, self.floor_there() + h * (0.006 + 0.010 * k), z.clamp(-h * 0.35, h * 0.05))
        if under > 0:
            for n in range(len(self.windows)):
                if n != i and self.windows[n].piled and self.windows[n].room == self.windows[i].room:
                    at[0] += self.hung[n].home[0] / k
        self.hang(i, at, Turn.of(sin(k * 1.9 + 0.6) * 0.34, -pi / 2))

    def side_for(self, i: Int) -> Float32:
        """The wall for a window: a picture's is the one with the pictures, any other's the one that has fewer."""
        var there = 0
        for n in range(len(self.windows)):
            if self.windows[n].walled and not self.windows[n].outside and n != i and self.windows[n].room == self.windows[i].room:
                var side = 1 if self.hung[n].home[0] > 0 else -1
                if self.windows[i].framed and self.windows[n].framed:
                    return Float32(side)
                there += side
        return Float32(-1) if there > 0 else Float32(1)

    def hanging(self) -> UInt64:
        """A program on a wall, the front window before others; 0 none. Pictures stay where they hang."""
        for id in self.order:
            ref w = self.windows[self.find(id)]
            if w.room == self.room and w.walled and not w.outside and not w.framed and not w.behind:
                return id
        return 0

    def fetch(mut self):
        """That program home before the eye."""
        var id = self.hanging()
        if id != 0:
            self.focus(id)
            self.straight()

    def onto_wall(mut self):
        """The front window onto a wall; the eye goes there with it, and it keeps the keys."""
        var id = self.focused()
        if self.layout == FLAT:
            self.lay(ARC)
            self.focus(id)
        var i = self.find(id)
        if i < 0 or self.layout == ROW:
            return
        self.pin(i, self.side_for(i), 0)
        self.home()
        self.before = self.windows[i].id
        self.arrange()

    def go_out(mut self):
        """Onto the terrace with the front window, which hangs before the rail there; or back in with it."""
        if self.layout == FLAT or self.layout == ROW:
            self.lay(ARC)
        var i = self.find(self.focused())
        if i < 0:
            return
        if self.windows[i].outside:
            self.straight()
            return
        var h = Float32(self.height)
        var there = 0
        for n in range(len(self.windows)):
            there += 1 if self.windows[n].outside and self.windows[n].room == self.room else 0
        self.windows[i].free()
        self.windows[i].placed = True
        self.windows[i].walled = True
        self.windows[i].outside = True
        self.behind = False
        self.windows[i].behind = False
        self.windows[i].to_scale = self.windows[i].scale
        # Beside the middle, so that the sea is seen; the next one on the other side, more behind those. The sun stands over its upper edge.
        var tall = Float32(self.sheets[i].height) * self.windows[i].scale
        var side: Float32 = -1 if there % 2 == 0 else 1
        var half = Float32(self.sheets[i].width) * self.windows[i].scale / 2
        var at = vec(side * min(half + h * 0.05, Float32(self.width) / 2 - half - h * 0.03), min(h * 0.03, h * 0.21 - tall / 2) + h * 0.3 * Float32(there // 2), walls_of(self.width, self.height).front - h * 0.42 - self.far() - h * 0.1 * Float32(there // 2))
        self.hang(i, at, Turn.none())
        self.home()
        self.before = self.windows[i].id
        self.arrange()

    def onto_pile(mut self):
        var i = self.find(self.focused())
        if i < 0 or self.layout == FLAT or self.layout == ROW:
            return
        self.lie(i, Float32(self.height) * 0.1, 0)
        self.last(self.windows[i].id)

    def drag(mut self, stage: Stage, contact: Int, x: Float32, y: Float32, var record: Record):
        self.pointer_x = x
        self.pointer_y = y
        var n = self.hand(contact)
        if n < 0 and self.gone_out > 0:
            var room = stage.room_at(self.eye, x, y)
            if self.out and room >= 0 and room != self.pointed:
                self.pointed = room
                self.changed = True
            return
        if n < 0:
            # The mouse over the front window is that one's to know; a game among the others would look round after it.
            var under = stage.under(self.eye, x, y, self.sheets)
            if under[0] >= 0 and self.windows[under[0]].id == self.focused():
                if under[1].y <= Float32(self.sheets[under[0]].height) * self.sheets[under[0]].scale / 2:
                    self.forward(stage, under[0], record^, x, y)
            return
        var dx = x - self.hands[n].x
        var dy = y - self.hands[n].y
        self.hands[n].last_x = self.hands[n].x
        self.hands[n].last_y = self.hands[n].y
        self.hands[n].x = x
        self.hands[n].y = y
        var i = self.find(self.hands[n].id)
        var does = self.hands[n].does
        if does == VISIT:
            var fx = x - self.hands[n].began_x
            var fy = y - self.hands[n].began_y
            if fx * fx + fy * fy > Float32(self.css(7) * self.css(7)):
                var lifts = i >= 0 and (self.above == 0 or self.now - self.hands[n].began >= HOLD)
                self.hands[n].does = LIFT if lifts else ROOM
                if lifts:
                    # Out of its room, by the point it is held at.
                    var at = self.eye.at + stage.ray(self.eye, self.hands[n].began_x, self.hands[n].began_y) * self.hands[n].far
                    self.sheets[i].at += self.cell(self.windows[i].room) - self.cell(self.room)
                    self.sheets[i].room = OUTSIDE
                    self.hung[i].by = self.sheets[i].turn.back().of_vec(at - self.sheets[i].at)
                    self.hung[i].held = True
                    self.hung[i].home_turn = Turn.none()
                    does = LIFT
        if does == SCRUB:
            # The screen's width is the whole past.
            var across = (x - self.hands[n].began_x) / Float32(self.width)
            self.past.back_to(Int(self.hands[n].far - across * Float32(self.past.reach()) * 1.3))
            self.moving = True
        elif does == LEAF:
            self.past.pulled = 0
            self.past.pull(Int(self.hands[n].far - (x - self.hands[n].began_x) / Float32(self.css(26))))
            self.moving = True
        elif does == CONTENT and i >= 0:
            self.forward(stage, i, record^, x, y)
        elif does == LIFT and i >= 0:
            var ray = stage.ray(self.eye, x, y)
            self.hung[i].pull = self.eye.at + ray * (((CUT + 0.5) * Float32(self.height) - self.eye.at[2]) / ray[2])
            var room = stage.room_at(self.eye, x, y)
            self.pointed = room if room >= 0 else self.pointed
        elif does == CARRY and i >= 0:
            self.hung[i].pull = self.eye.at + stage.ray(self.eye, x, y) * self.hands[n].far
        elif does == TURNS and i >= 0:
            var by = Turn.about(self.eye.turn.of_vec(vec(0, 1, 0)), dx * 0.006) * Turn.about(
                self.eye.turn.of_vec(vec(1, 0, 0)), dy * 0.006
            )
            self.hung[i].home_turn = (by * self.hung[i].home_turn).whole()
            self.windows[i].placed = True
        elif does == ROOM:
            if self.layout == FLAT:
                self.tip()  # A hand on the desktop itself tips it over.
                self.hands[n].began = NONE  # This one only turns it to the sides.
            var rooms = 0
            for hand in self.hands:
                rooms += 1 if hand.does == ROOM else 0
            var part = 1 / Float32(rooms)
            var there = self.find(self.before)
            if there < 0 or not self.windows[there].outside:
                self.before = 0
            self.to_yaw -= dx / Float32(self.width) * 2.2 * part
            if self.out and self.above > 0:
                self.to_climb = (self.to_climb + dy * self.out_scale / self.above).clamp(0, 1)
            elif self.hands[n].began != NONE:
                self.to_pitch = (self.to_pitch - dy / Float32(self.height) * 1.2 * part).clamp(-0.5, 0.12)
            if rooms == 2:
                self.pinch()
        self.moving = True

    def pinch(mut self):
        var a = -1
        var b = -1
        for n in range(len(self.hands)):
            if self.hands[n].does == ROOM:
                if a < 0:
                    a = n
                else:
                    b = n
        if b < 0:
            return
        var dx = self.hands[a].x - self.hands[b].x
        var dy = self.hands[a].y - self.hands[b].y
        var apart = sqrt(dx * dx + dy * dy)
        if self.spread > 0:
            self.dolly(self.spread / max(apart, Float32(1)))
        self.spread = apart

    def dolly(mut self, by: Float32):
        if self.out:
            if by < 0.97 and self.gone_out == 1:
                self.enter(self.pointed if self.pointed >= 0 else self.room)
            return
        self.before = 0
        self.to_near = (self.to_near * by).clamp(0.12, 2.6)
        if self.to_near > 1.45 and self.layout != ROW:
            self.leave()
            return
        if self.layout == FLAT and by != 1:
            self.tip()
        self.moving = True

    def up(mut self, stage: Stage, contact: Int, x: Float32, y: Float32, var record: Record):
        var n = self.hand(contact)
        if n < 0:
            return
        var i = self.find(self.hands[n].id)
        if self.hands[n].does == CONTENT and i >= 0:
            self.forward(stage, i, record^, x, y)
        if self.hands[n].does == SCRUB:
            var off = abs(x - self.hands[n].began_x) + abs(y - self.hands[n].began_y)
            if off < Float32(self.css(7)):
                self.past.whole = False  # Pressed: now again.
        elif self.hands[n].does == VISIT:
            var room = stage.room_at(self.eye, x, y)
            if i < 0:
                i = self.nearest(stage, room, x, y)
            if i >= 0 or room >= 0:
                self.enter(self.windows[i].room if i >= 0 else room)
                if i >= 0:
                    self.focus(self.windows[i].id)
        elif self.hands[n].does == LIFT and i >= 0:
            self.hung[i].held = False
            self.settle(i, self.pointed if self.pointed >= 0 else self.windows[i].room)
        elif self.hands[n].does == LEAF:
            if abs(x - self.hands[n].began_x) + abs(y - self.hands[n].began_y) < Float32(self.css(7)):
                # A picture pressed comes before the others; beside them, it is now again.
                var ago = self.moment(stage, x, y)
                if ago > 0:
                    self.past.pulled = 0 if ago == self.past.pulled else ago
                else:
                    self.past.open = 0
                    self.arrange()
        elif self.hands[n].does == ROOM and self.out:
            self.to_climb = (self.to_climb + (y - self.hands[n].last_y) * 5 * self.out_scale / max(self.above, Float32(1))).clamp(0, 1)
        else:
            self.let_go(n)
        _ = self.hands.pop(n)
        self.spread = 0
        self.moving = True

    def nearest(self, stage: Stage, room: Int, x: Float32, y: Float32) -> Int:
        """The window of the room there that the ray of X, Y passes closest to; -1 none."""
        var found = -1
        var least: Float32 = 1e30
        var ray = stage.ray(self.eye, x, y)
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.room != room or not w.opened or w.walled or w.shelved or w.behind:
                continue
            ref s = self.sheets[i]
            var at = s.at + self.cell(room) - self.cell(self.room) - self.eye.at
            var there = ray * (at[2] / ray[2]) - at
            var off = max(abs(there[0]) - Float32(s.width) * s.scale / 2, Float32(0)) + max(abs(there[1]) - Float32(s.height) * s.scale / 2, Float32(0))
            if off < least:
                least = off
                found = i
        return found

    def scroll(mut self, stage: Stage, var record: Record, room: Bool):
        """The wheel is the window's under the pointer; over the strips and the room it moves the eye."""
        if self.out or self.gone_out > 0:
            if self.past.whole:
                self.past.back_to(self.past.ago + (self.past.reach() // 24 + 500) * (-1 if record.y < 0 else 1))
                self.moving = True
            elif self.out and self.gone_out == 1 and record.y < 0:
                var room = stage.room_at(self.eye, self.pointer_x, self.pointer_y)
                self.enter(room if room >= 0 else self.room)
            return
        if self.past.open != 0 and not room:
            self.past.pull(1 if record.y < 0 else -1)
            self.moving = True
            return
        var under = stage.under(self.eye, self.pointer_x, self.pointer_y, self.sheets)
        var i = under[0]
        if i >= 0 and not room and under[1].y <= Float32(self.sheets[i].height) * self.sheets[i].scale / 2:
            self.send(self.windows[i].id, record^)
            return
        if i >= 0 and not room and self.layout == ARC and self.windows[i].id != 0:
            self.push(i, exp(-Float32(record.y) / 1000 * (Float32(0.0012) if record.action == 0 else Float32(0.03))))
            return
        self.dolly(exp(Float32(record.y) / 1000 * (Float32(0.0012) if record.action == 0 else Float32(0.03))))

    def home(mut self):
        """The eye back where it began."""
        self.to_yaw = 0
        self.to_pitch = 0
        self.to_near = 1
        self.before = 0
        self.moving = True

    def push(mut self, i: Int, by: Float32):
        """The window BY as far from the eye as it was; past the far end it goes to the shelf, near enough it comes to the front."""
        var id = self.windows[i].id
        if self.windows[i].shelved:
            if by < 1:
                self.focus(id)
            return
        var out = self.hung[i].home - self.eye.at
        var far = length(out) * by
        if far > self.far() * self.near * 2.4:
            self.shelve(id)
        elif by < 1 and far < self.far() * self.near and self.focused() != id:
            self.focus(id)
        else:
            self.hung[i].home = self.eye.at + out * by
            self.windows[i].placed = True
            # What is pushed stays over the floor.
            self.hung[i].home[1] = max(
                self.hung[i].home[1], self.floor_there() + Float32(self.sheets[i].height) * self.windows[i].to_scale / 2
            )
        self.moving = True

    def last(mut self, id: UInt64):
        """The window behind all others in the order; the keys go to the next one that hangs before the eye."""
        for n in range(len(self.order)):
            if self.order[n] == id:
                _ = self.order.pop(n)
                break
        self.order.append(id)
        self.send(id, Record.of(FOCUS, 0))
        var i = self.find(id)
        self.sheets[i].lit = False
        self.windows[i].relabel = True
        self.front_here()

    def front_here(mut self, turned: Bool = False):
        for id in self.order.copy():
            ref w = self.windows[self.find(id)]
            if w.room == self.room and (self.layout == FLAT or (w.behind == self.behind and not (w.shelved or w.walled or w.piled))):
                self.focus(id)
                self.arrange()
                return
        # None hangs before the seat: to one on a wall, unless what is behind was asked for.
        for id in self.order.copy():
            if not self.behind and not turned and self.windows[self.find(id)].walled and self.windows[self.find(id)].room == self.room:
                self.focus(id)
                self.before = id
                break
        self.arrange()

    def shelve(mut self, id: UInt64):
        """The window small on the shelf, or from there to the front."""
        var i = self.find(id)
        if i < 0 or self.layout == FLAT or self.layout == ROW:
            return
        if self.windows[i].shelved:
            self.focus(id)
            return
        self.windows[i].shelved = True
        self.windows[i].free()
        self.last(id)

    def turn_round(mut self):
        """To what hangs behind, and back."""
        if self.layout == FLAT:
            self.lay(ARC)
        if self.layout == ROW:
            return
        self.behind = not self.behind
        self.home()
        self.front_here(turned=True)

    def put_behind(mut self, id: UInt64):
        """The window to the other side of the room; the eye stays."""
        var i = self.find(id)
        if i < 0 or self.layout == FLAT or self.layout == ROW:
            return
        self.windows[i].behind = not self.windows[i].behind
        self.windows[i].free()
        self.windows[i].shelved = False
        self.last(id)

    def straight(mut self):
        """The front window back before the eye, and the eye where it began. A picture on its wall stays: the window before it comes."""
        var i = self.find(self.focused())
        if i >= 0 and self.windows[i].framed and self.windows[i].walled and not self.windows[i].outside:
            self.last(self.windows[i].id)
        elif i >= 0:
            self.windows[i].free()
        self.home()
        self.arrange()

    def lay(mut self, layout: Int):
        self.layout = layout
        var some = False  # Whether windows hang behind the seat; before the fire alone there is nothing to lay out.
        for w in self.windows:
            some = some or (w.behind and w.room == self.room)
        if layout == FLAT or layout == ROW or not some:
            self.behind = False
        for i in range(len(self.windows)):
            if self.windows[i].room == self.room:
                self.windows[i].free()
        self.past.open = 0
        self.home()
        self.arrange()
        if layout == FLAT or layout == ROW:
            return
        for i in range(len(self.windows)):  # Pictures go back to their wall.
            if self.windows[i].framed and not self.windows[i].behind and self.windows[i].room == self.room:
                self.pin(i, self.side_for(i), 0)
        var i = self.find(self.focused())
        if i >= 0 and self.windows[i].framed:
            self.last(self.windows[i].id)
        self.arrange()

    def front(mut self, n: Int):
        """The Nth window that opened, flat before the eye."""
        if 0 < n <= len(self.windows):
            if self.layout != FLAT:
                self.home()
            self.focus(self.windows[n - 1].id)
            if self.windows[n - 1].walled:
                self.before = self.windows[n - 1].id

    def next(mut self):
        # The one on the shelf, on a wall or on the floor stays there.
        for n in reversed(range(1, len(self.order))):
            ref w = self.windows[self.find(self.order[n])]
            if w.room == self.room and (not (w.shelved or w.walled or w.piled) or self.layout == FLAT):
                self.focus(self.order[n])
                return

    def kind(mut self, i: Int, kind: String):
        """What the window is made of: `glass`, `object` (its strip and rim gone, clear where its picture is), `picture` (that, and
        carried wherever it is taken) or paper."""
        self.windows[i].framed = kind == "picture"
        self.sheets[i].material = OBJECT if kind == "object" or kind == "picture" else (GLASS if kind == "glass" or (self.glass and kind == "") else PAPER)
        self.sheets[i].stale = True
        self.windows[i].top = 0
        self.windows[i].bottom = self.sheets[i].height
        self.windows[i].relabel = True
        self.changed = True

    def glaze(mut self):
        """Every window of glass, or of paper again."""
        self.glass = not self.glass
        for i in range(len(self.sheets)):
            if self.sheets[i].material < OBJECT:
                self.sheets[i].material = GLASS if self.glass else PAPER
        self.changed = True

    def resized(mut self, width: Int, height: Int, scale: UInt32):
        self.width = width
        self.height = height
        self.scale = scale
        self.columns = 1 if self.tall() else 2
        self.floors = ROOMS // self.columns
        self.fingers = self.fingers or min(width, height) * 1000 < SMALL * Int(scale)
        var size = self.asked()
        for i in range(len(self.windows)):
            if self.windows[i].fill and self.windows[i].id != 0:
                self.send(self.windows[i].id, Record.of_resize(size[0], size[1], scale))
            if self.sheets[i].strip != self.strip():
                self.sheets[i].strip = self.strip()
                self.sheets[i].stale = True
                self.windows[i].relabel = True
                self.windows[i].top = 0
                self.windows[i].bottom = self.sheets[i].height
            self.fit(i)
        self.arrange()
