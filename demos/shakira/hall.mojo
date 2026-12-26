"""The room's windows and who moves them: where each hangs, the hands that hold them, the eye that
goes among them. Input comes as records and fingers and leaves as records in a window's own pixels,
found by the ray that drew it."""

from std.math import atan2, cos, exp, floor, pi, sin, sqrt

from cable import Cables, Rope, leaves, socket
from hang import Hung
from doll import Doll
from same import shows, viewed
from past import Past
from shards import Broken
from tilt import Tilt
from sheet import CUT, GLASS, OBJECT, OUTSIDE, PAPER, PLINTH, SHARDED, TO_ROOM, TO_SKY, WALL, walls_of
from space import Turn, Vec, dot, length, unit, vec
from stage import Eye, Sheet, Stage, Strand
from tina import (
    CAPTURE, CAPTURED, CLOSE, FOCUS, KEY, MOTION, POINTER, PRESS, PRIMARY, RELEASE, RESIZE, SCROLL, SHOWN, Change, Record, Sent,
)
from tina import TEXT as TEXT_RECORD

comptime CONTENT = 0  # What a hand does: the window's own,
comptime CARRY = 1  # carries it by its title,
comptime TURNS = 2  # turns it about its middle,
comptime ROOM = 3  # or turns the eye.
comptime VISIT = 4  # Before the house: a press goes into the room there,
comptime LIFT = 5  # a drag takes the window out of its room, to be let go before another.
comptime SCRUB = 6  # Through the house's past, to the left the earlier.
comptime LEAF = 7  # Through the past of the one window whose past is open.
comptime TITLE = 8  # On a title and not moved yet.
comptime RESIZES = 9  # Pulls a window's edge.
comptime MODEL = 10  # In the model of the house: goes into the room there, or carries its window,
comptime SPIN = 11  # or turns the model.
comptime PLUG = 12  # Has a cable's end.
comptime RISES = 13  # On the model while it still rises: what it is on counts once that stands.
comptime WHEELS = 300  # ms after which a wheel that turns again is a new one.
comptime HOLD = 350  # ms a finger rests on a window before it lifts it, where a drag scrolls the house.
comptime ROOMS = 6
comptime SEEN = 30  # ms at least between two pictures of a window that is seen, but not used.
comptime SETTLES = 15_000  # ms at most that the next program waits for one whose shaders take long (Hall.settles).
comptime KEYS = 256  # So many records of keys are remembered for a window (Hall.behind).
comptime RESTS = 2000  # ms without a hand or a key, after which the house does what nobody asked for: it holds the picture up.
comptime NONE = -1

comptime IN_CONTENT = 0  # Of a window: its program's picture, its title, and the title's three marks from the right.
comptime IN_TITLE = 1
comptime IN_CLOSE = 2
comptime IN_LARGE = 3
comptime IN_SMALL = 4
comptime MARK: Float32 = 1.35  # A mark's width in strips' heights.
comptime NOTHING: UInt64 = 0xFFFFFFFF  # The menu asked for is the room's own.


def title_of(command: String) -> String:
    """What a command's window is called when it opens; empty: not known. The kernel tells no window's process."""
    for word in command.split(" "):
        if "=" in word:
            continue
        if word == "terminal" or word == "/etc/shakira/edit":
            return "terminal"
        return "adele" if word == "adele" else String()
    return String()


def instead(picture: Sheet, of: Sheet) -> Sheet:
    """A PICTURE where another one hangs, as wide."""
    var one = picture.copy()
    one.at = of.at
    one.turn = of.turn
    one.room = of.room
    one.scale = of.scale * Float32(of.width) / Float32(one.width)
    one.material = of.material
    one.seen = of.seen
    return one^


def wrapped(angle: Float32) -> Float32:
    """The angle within half a turn."""
    return angle - 2 * pi * floor((angle + pi) / (2 * pi))


@fieldwise_init
struct Grip(Copyable, Movable):
    """A window's edge: which one, 1 its right or upper one, -1 its left or lower, 0 neither."""

    var id: UInt64
    var x: Int
    var y: Int


def edge_shape(x: Int, y: Int) -> String:
    if x * y != 0:
        return "nesw-resize" if x * y > 0 else "nwse-resize"
    return "ew-resize" if x != 0 else "ns-resize"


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
    var hold_x: Float32  # The point of the sheet it holds.
    var hold_y: Float32
    var edge_x: Int  # The edge it pulls (Grip),
    var edge_y: Int
    var sheet: Sheet  # the window as it was then, and its size on the screen.
    var wide: Float32
    var high: Float32

    def __init__(out self, contact: Int, does: Int, id: UInt64, x: Float32, y: Float32, far: Float32, now: Int):
        self.contact = contact
        self.does = does
        self.id = id
        self.x = x
        self.y = y
        self.last_x = x
        self.last_y = y
        self.far = far
        self.began_x = x
        self.began_y = y
        self.began = now
        self.hold_x = 0
        self.hold_y = 0
        self.edge_x = 0
        self.edge_y = 0
        self.sheet = Sheet(1, 1, 0)
        self.wide = 1
        self.high = 1


comptime STILLS: UInt64 = 1 << 62  # From here on a window's number is a still's: a picture, with no program behind it.


@fieldwise_init
struct Stood(ImplicitlyCopyable, Movable):
    """Where a window that another program opened hung in the house before this one (`Hall.opened`)."""

    var id: UInt64
    var room: Int
    var angle: Float32
    var rise: Float32  # A part of the screen's height.


struct Wish(Copyable, Movable):
    """A window that is to open: its command, the room for it, and where and how large it hung when the house was last left. Lengths are
    parts of the screen's height."""

    var room: Int
    var command: String
    var began: Int  # ms, when the command was started; 0: not yet.
    var pid: Int32  # The process of that command.
    var titled: String  # What its window is called when it opens, where that is known: by this the window is told from another's.
    var given: Bool  # It has a place:
    var angle: Float32
    var rise: Float32
    var wide: Float32
    var high: Float32
    var how: String  # `large`, `shelf`, `left`, `right`, `terrace`, or `free`.
    var still: UInt64  # The still that hangs for it until it opens (Hall.still_for), 0 none.
    var was: UInt64  # Its window, still open from the house before this one (`shakira.again`), 0 none.
    var waits: Bool  # Of the house as it was kept: its turn comes. What somebody asks for now does not wait.
    var lacks: String  # The package that is still to be fetched for it (Supply.look), empty: it can start.
    var stops: Bool  # Its shaders stop every picture for seconds while the browser makes them (/etc/shakira/stops): it starts when nobody has done anything for long, or once the eye is in its room.
    var typed: Bool  # Somebody has typed into another window since it was asked for.
    var hung: Bool  # Its picture hung at ANGLE and RISE, where the window comes.
    var takes: UInt64  # The window whose place it takes: that one closes when this one is there. 0 none.
    var poster: Bool  # Only its picture hangs, until that is pressed; and it was one (POSTED): it is again if it does not start.
    var posted: Bool
    var source: UInt64  # The window whose cable it was let go from, 0: none.
    var cable: Int  # The number its box has among the cables, 0 none.

    def __init__(out self, room: Int, command: String):
        self.still = 0
        self.cable = 0
        self.source = 0
        self.takes = 0
        self.poster = False
        self.posted = False
        self.was = 0
        self.waits = False
        self.stops = False
        self.typed = False
        self.lacks = String()
        self.hung = False
        self.room = room
        self.command = command
        self.titled = title_of(command)
        self.began = 0
        self.pid = 0
        self.given = False
        self.angle = 0
        self.rise = 0
        self.wide = 0
        self.high = 0
        self.how = "free"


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
    var angle: Float32  # Where it hangs about the seat: how far round to the right,
    var rise: Float32  # how high its middle is over the eye, and how large a pixel of it is, both as seen at the eye's distance at rest.
    var size: Float32
    var twist: Turn  # A hand turned it so.
    var near: Float32  # How near it is for what it hangs before: a part of that distance.
    var has_place: Bool
    var large: Bool  # As large as the screen; before, it was so:
    var kept_angle: Float32
    var kept_rise: Float32
    var kept_size: Float32
    var kept_w: Int
    var kept_h: Int
    var want_w: Int  # The size it is to take, 0 none; the one it was last asked for, when, and whether it has taken another since.
    var want_h: Int
    var sent_w: Int
    var sent_h: Int
    var asked_at: Int
    var answered: Bool
    var fixed: Bool  # It takes no size but its own.
    var alone: Bool  # It was the only one in its room when it was first asked for a size.
    var pull_x: Int  # The side it grows at (Grip).
    var pull_y: Int
    var scale: Float32  # The size it is first given.
    var to_scale: Float32  # Its sheet's, in the room.
    var stands: Vec  # A thing's own place in metres (x, over the floor, z), where TALL is not 0: it walks there itself.
    var tall: Float32
    var placed: Bool  # Its place was given in the room itself: a wall, the terrace, a command's.
    var shelved: Bool  # Small, on the floor before the others.
    var walled: Bool  # It hangs on a side wall.
    var outside: Bool  # Or on the terrace, WALLED as well.
    var framed: Bool  # A picture in its own frame: taken anywhere, it is carried.
    var room: Int
    var fed: Int  # ms, when it was last asked for a picture,
    var pictures: Int  # and how often in all.
    var news: Bool  # Its past has not its last picture yet.
    var wish: Wish  # What it was opened by; without a command: by another program.
    var keys: List[Record]  # What was last typed into it,
    var keyed: Int  # and how many such records it has been sent in all.

    def __init__(out self, id: UInt64, room: Int):
        self.keys = List[Record]()
        self.keyed = 0
        self.fed = 0
        self.pictures = 0
        self.news = False
        self.wish = Wish(room, String())
        self.id = id
        self.room = room
        self.title = String()
        self.cursor = "default"
        self.surface = 0
        self.fill = False
        self.opened = False
        self.alone = False
        self.top = 0
        self.bottom = 0
        self.relabel = True
        self.owed = False
        self.angle = 0
        self.rise = 0
        self.size = 1
        self.twist = Turn.none()
        self.near = 1
        self.has_place = False
        self.large = False
        self.kept_angle = 0
        self.kept_rise = 0
        self.kept_size = 1
        self.kept_w = 0
        self.kept_h = 0
        self.want_w = 0
        self.want_h = 0
        self.sent_w = 0
        self.sent_h = 0
        self.asked_at = 0
        self.answered = True
        self.fixed = False
        self.pull_x = 0
        self.pull_y = 0
        self.scale = 1
        self.to_scale = 1
        self.stands = vec(0, 0, 0)
        self.tall = 0
        self.placed = False
        self.shelved = False
        self.walled = False
        self.outside = False
        self.framed = False

    def free(mut self):
        """Back among the others, where it was."""
        self.placed = False
        self.walled = False
        self.outside = False


comptime SMALL = 600  # A screen whose shorter side has fewer CSS pixels is a phone's.


struct Hall(Movable):
    var width: Int
    var height: Int
    var scale: UInt32
    var fingers: Bool  # The buttons are shown.
    var held: Bool  # A phone or a tablet: a finger has touched it, or its first screen was a phone's. A small window is neither.
    var windows: List[Window]
    var sheets: List[Sheet]  # Beside them, each its window's.
    var hung: List[Hung]
    var order: List[UInt64]  # The one last used first.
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
    var doll: Doll
    var late: Optional[Tuple[Float32, Float32]]  # Where a press was let go while the model still rose.
    var stirred: Int  # ms, when a hand or a key last did something.
    var passed: Float32  # Seconds since the last picture, also where a step is shorter.
    var broken: List[Broken]
    var cables: Cables
    var ended: List[Sheet]  # Those that have faded: their pixels are to be given back.
    var room: Int  # The one the eye is in, or was in last.
    var columns: Int  # The house's rooms side by side, and over each other.
    var floors: Int
    var stilled: Int  # How many stills there were,
    var unwanted: UInt64  # and one that was closed: its program is not to open,
    var pressed: UInt64  # and one that was pressed: its program is wanted now.
    var opened_at: Int  # ms, when a window last opened.
    var takes: Int  # ms from a picture of the house to when the page shows it, lately.
    var fed: Int  # ms, when one of the windows that are only seen was last asked for a picture.
    var others: List[Stood]  # Of the house before this one, until they are here again.
    var wishes: List[Wish]  # What is still to open; first those that have been started (`under_way`).
    var out: Bool  # The eye is to be before the house,
    var gone_out: Float32  # and how far it is on its way there.
    var part_out: Float32  # That, eased at both ends.
    var way: Vec  # From one room to the next: where it began, told from the new one,
    var trip: Float32  # and how much of it is left.
    var housed: Bool  # It is outside now.
    var leader: Int  # The finger that is the primary pointer (`leads`), -1 none.
    var pointed: Int  # The room marked from there.
    var names: List[String]  # The rooms', on SIGNS over their windows, seen from outside.
    var signs: List[Sheet]
    var renamed: Bool
    var keeps: Bool  # The picture looked at in a window's past is to be kept as a file, and hung.
    var awaited: String  # The one chosen there that has no window yet, and
    var touched_at: Int  # ms of the page's clock, when the touch being handled was made: a picture that took long is not a finger's rest.
    var awaited_since: Int  # since when, ms.
    var missed: String  # The one that did not open, said for a while.
    var early: List[Record]  # What has been typed for it since,
    var early_at: UInt64  # while this window still had the keys (0: none had),
    var catches: Bool  # and whether that is kept for it.
    var still: Bool  # The page may stand at any picture for seconds: what opens is in its place at once.
    var due: List[Int]  # So many windows are to open in each room before its sign no longer says that its programs start.
    var climb: Float32  # Before a house higher than the screen: 0 its foot, 1 its roof, and where it is going to be.
    var to_climb: Float32
    var above: Float32  # So much of it does not fit, in the room's measure,
    var out_scale: Float32  # and what a pixel is there.
    var looks: List[Float32]  # Which way the eye last looked in each room.
    var bar_high: Int  # What the bar takes of the screen (front.mojo).
    var text: Int  # The programs' text, in hundredths of its size.
    var struck: UInt64  # The title last pressed, and when: a second press soon after makes it large.
    var struck_at: Int
    var hovered: UInt64  # The window that was last told where the mouse is.
    var over: Tuple[UInt64, Int]  # The title the mouse is over, and which part of it.
    var menu_of: UInt64  # A menu is asked for, of this window or NOTHING; 0: none.
    var left_at: Int  # ms, when the wheel last went out or in: it still turns.
    var did_look: Bool  # What the hints speak of has been done.
    var did_wheel: Bool
    var wheeled: Int  # ms, when the wheel last turned, and the window it was over then, 0 the room: it stays that one's until it rests.
    var covers: List[Tuple[UInt64, Sheet]]  # Shown in a window's stead until its program has drawn: what hung there before it.
    var wheel_of: UInt64
    var wheel_at: Tuple[Float32, Float32]  # Where the pointer was when the eye last went nearer or farther: as long as it rests there, the wheel is the eye's.
    var did_scroll: Bool
    var brings: List[Tuple[String, String]]  # What programs have asked of amy (told.mojo): `bring` or `shell`, and the package.

    def __init__(out self, width: Int, height: Int):
        self.width = width
        self.height = height
        self.scale = 0
        self.fingers = False
        self.held = False
        self.windows = List[Window]()
        self.sheets = List[Sheet]()
        self.hung = List[Hung]()
        self.order = List[UInt64]()
        self.before = 0
        self.stood = 0
        self.stand_at = vec(0, 0, 0)
        self.stand_turn = Turn.none()
        self.day = 0
        self.to_day = 0
        self.hands = List[Hand]()
        self.outbox = List[Sent]()
        self.eye = Eye(vec(0, 0, 1000), Turn.none(), 0, 0, 1000, 0, 1)
        self.yaw = 0
        self.pitch = 0
        self.near = 1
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
        self.doll = Doll()
        self.late = None
        self.stirred = 0
        self.passed = 0
        self.broken = List[Broken]()
        self.cables = Cables()
        self.ended = List[Sheet]()
        self.room = 0
        self.columns = 2 if height > width else 3
        self.floors = ROOMS // self.columns
        self.stilled = 0
        self.unwanted = 0
        self.pressed = 0
        self.opened_at = 0
        self.takes = 16
        self.fed = 0
        self.wishes = List[Wish]()
        self.others = List[Stood]()
        self.out = False
        self.gone_out = 0
        self.part_out = 0
        self.way = vec(0, 0, 0)
        self.trip = 0
        self.housed = False
        self.leader = -1
        self.pointed = 0
        self.names = [String("home"), String("amy"), String("office"), String("pictures"), String("demos"), String("workshop")]
        self.signs = List[Sheet]()
        self.renamed = True
        self.still = False
        self.keeps = False
        self.awaited = String()
        self.awaited_since = 0
        self.missed = String()
        self.early = List[Record]()
        self.early_at = 0
        self.catches = False
        self.touched_at = 0
        self.due = List[Int](length=ROOMS, fill=0)
        self.climb = 0
        self.to_climb = 0
        self.above = 0
        self.out_scale = 0
        self.looks = List[Float32](length=ROOMS, fill=0)
        self.bar_high = 0
        self.text = 100
        self.struck = 0
        self.struck_at = 0
        self.hovered = 0
        self.over = (UInt64(0), IN_CONTENT)
        self.menu_of = 0
        self.left_at = 0
        self.did_look = False
        self.did_wheel = False
        self.wheeled = -WHEELS
        self.covers = List[Tuple[UInt64, Sheet]]()
        self.wheel_of = 0
        self.wheel_at = (Float32(-1000), Float32(-1000))
        self.did_scroll = False
        self.brings = List[Tuple[String, String]]()

    def css(self, pixels: Float32) -> Int:
        """So many CSS pixels in the screen's own."""
        return Int(pixels * Float32(max(Int(self.scale), 1000)) / 1000)

    def started(self, room: Int) -> Int:
        var count = 0
        for w in self.windows:
            count += 1 if w.room == room and w.opened and w.id < STILLS else 0
        return count

    def lacking(self, room: Int) -> Int:
        """How many of the room's programs are still to be fetched."""
        var count = 0
        for wish in self.wishes:
            count += 1 if wish.room == room and wish.lacks and not wish.poster else 0
        return count

    def begins(self, room: Int) -> Bool:
        """Whether the room's programs are being started now, not later."""
        for n in range(self.under_way()):
            if self.wishes[n].room == room:
                return True
        return False

    def under_way(self) -> Int:
        """How many have been started and have no window yet."""
        var count = 0
        while count < len(self.wishes) and self.wishes[count].began > 0:
            count += 1
        return count

    def ask(mut self, var wish: Wish):
        """It comes next."""
        self.wishes.insert(self.under_way(), wish^)

    def running(self, command: String) -> Int:
        """The window that the command would open once more; -1: none."""
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.id != 0 and w.id < STILLS and w.wish.command and shows(command, w.wish.command):
                return i
        return -1

    def wants(mut self, var wish: Wish, name: String, had: Int = -1):
        """Somebody asks for a program. One that is open comes to the front, one whose picture hangs starts there: never a second one.
        HAD: the window that asked had read so many records (`behind`)."""
        self.awaits(name)
        if had >= 0:
            self.behind(had)
        var i = self.running(wish.command)
        if i >= 0:
            var id = self.windows[i].id
            self.focus(id, see=False)
            self.look_at(self.find(id), straight=True)
            for record in self.early:
                self.send(id, record.copy())
            self.awaits(String())
            return
        for n in range(len(self.wishes)):
            if not shows(wish.command, self.wishes[n].command):
                continue
            self.go(self.wishes[n].room)
            if self.wishes[n].still != 0:
                self.pressed = self.wishes[n].still
            elif self.wishes[n].waits and self.wishes[n].began == 0:
                var same = self.wishes.pop(n)
                same.waits = False
                self.ask(same^)
            return
        for w in self.windows:
            if w.id != 0 and w.id < STILLS and viewed(wish.command, w.wish.command) and not self.cables.tied(w.id):
                wish.takes = w.id
        self.ask(wish^)

    def whose(self, title: String) -> Int:
        """The one of those under way that a new window belongs to: the one that calls its window so, else the one that has waited
        longest of those whose windows' names are not known; -1: nobody's."""
        var longest = -1
        for n in range(self.under_way()):
            if self.wishes[n].titled:
                if self.wishes[n].titled == title:
                    return n
            elif longest < 0 or self.wishes[n].began < self.wishes[longest].began:
                longest = n
        return longest

    def beside(self) -> Int:
        """One that somebody has just asked for and that can start while others are under way, its window told from theirs; -1: none."""
        var many = self.under_way()
        for n in range(many, len(self.wishes)):
            ref wish = self.wishes[n]
            if wish.waits or wish.lacks or wish.poster or not wish.titled:
                continue
            var told = True
            for other in range(many):
                told = told and self.wishes[other].titled != wish.titled
            if told:
                return n
        return -1

    def called(self, room: Int) -> String:
        """What the room's sign says."""
        var name = String(room + 1, "  ", self.names[room])
        var due = self.due[room] - self.lacking(room)
        return name if due <= 0 or not self.begins(room) else String(name, "   starting, ", self.started(room), " of ", due)

    def under_bar(self) -> Int:
        """What the screen keeps free under the lowest line of what is written."""
        return self.height // 90

    def bar(self) -> Int:
        """What the bar takes from the screen's lower edge."""
        return self.bar_high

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

    def awaits(mut self, name: String):
        """Somebody has asked for that program: what is typed until it opens is meant for it. No name: nothing is awaited any more."""
        self.missed = String()
        self.awaited = name
        self.awaited_since = self.now
        self.early.clear()
        self.early_at = self.focused()
        self.catches = name.byte_length() > 0
        self.changed = True

    def behind(mut self, had: Int):
        """The window with the keys had read HAD of them when it asked for the program that is awaited: what was typed behind
        them is that one's. The window leaves them, up to the FOCUS it is sent here (apps/kit.mojo)."""
        var i = self.find(self.focused())
        if i < 0:
            return
        ref w = self.windows[i]
        for n in range(max(len(w.keys) - max(w.keyed - had, 0), 0), len(w.keys)):
            if len(self.early) > 0 or w.keys[n].type != KEY or w.keys[n].action != RELEASE:  # The key that asked is let go there.
                self.early.append(w.keys[n].copy())
        w.keys.clear()
        self.send(self.focused(), Record.of(FOCUS, 1))

    def misses(mut self):
        """It does not come: what was typed for it is dropped, and that is said."""
        var missed = String(self.awaited, " did not open", ", what you typed is gone" if len(self.early) > 0 else "")
        self.awaits(String())
        self.missed = missed

    def caught(mut self, record: Record) -> Bool:
        """Whether the key is kept for the program that opens. Another window taken meanwhile has its own keys again."""
        self.catches = self.catches and self.focused() == self.early_at
        if self.catches and len(self.early) == 0 and record.type == KEY and record.action == RELEASE:
            return False  # The key that asked for the program is let go where it was pressed.
        if self.catches and len(self.early) < 1024:
            self.early.append(record.copy())
            self.changed = True
        return self.catches

    def typing(mut self):
        """Keys go to the window that has them: what opens after this leaves them there."""
        for ref wish in self.wishes:
            wish.typed = True
        for ref w in self.windows:
            if not w.opened:
                w.wish.typed = True

    def focused(self) -> UInt64:
        """The one that has the keys; 0 where the room has no program."""
        if len(self.order) == 0 or self.order[0] >= STILLS or self.windows[self.find(self.order[0])].room != self.room:
            return 0
        return self.order[0]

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
        """The eye to another room, out before the house and in again."""
        if room == self.room or room < 0 or room >= ROOMS:
            return
        self.way = (self.cell(self.room) - self.cell(room)) * (1 - self.part_out)
        self.trip = 1
        for i in range(len(self.sheets)):
            if self.sheets[i].room == OUTSIDE:
                self.sheets[i].at += self.cell(self.room) - self.cell(room)
        if self.focused() != 0:
            var i = self.find(self.focused())
            self.send(self.focused(), Record.of(FOCUS, 0))
            self.sheets[i].lit = False
            self.windows[i].relabel = True
        if not self.out:
            self.looks[self.room] = self.to_yaw
        self.room = room
        self.pointed = room
        self.past.open = 0
        self.home()
        self.front_here(see=False)

    def leave(mut self):
        """Out before the house: every room is seen, and goes on."""
        if not self.out:
            self.looks[self.room] = self.to_yaw
        self.home()
        self.to_yaw = 0
        self.yaw = wrapped(self.yaw)
        self.past.open = 0
        self.past.whole = False
        self.pointed = self.room
        self.out = True
        self.to_climb = Float32(self.room // self.columns) / Float32(max(self.floors - 1, 1))
        self.climb = self.to_climb
        self.arrange()
        self.left_at = self.now

    def begin(mut self):
        """The house is what is seen first."""
        self.leave()
        self.gone_out = 1
        self.eye.depth = 1

    def enter(mut self, room: Int):
        """From there into a room."""
        self.go(room)
        self.out = False
        self.home()
        self.past.whole = False
        self.arrange()
        self.left_at = self.now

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
            self.windows[i].has_place = False
        elif self.sheets[i].room == OUTSIDE:
            self.sheets[i].at += self.cell(self.room) - self.cell(room)
        if id >= STILLS:
            self.moved_still(id, room)
        self.windows[i].room = room
        self.sheets[i].room = room
        self.sheets[i].at[2] = min(self.sheets[i].at[2], CUT * Float32(self.height) - 1)
        self.windows[i].free()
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
                        self.focus(front, see=False)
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
            # Out of the room before it goes aside, and aside before it goes in: no wall passes close before the eye.
            var aside = ((self.trip - 0.2) / 0.6).clamp(0, 1)
            var rest = aside * aside * aside * (aside * (aside * 6 - 15) + 10)
            var far = length(self.way)
            var t = (min(self.trip, 1 - self.trip) / 0.32).clamp(0, 1)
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
        if id < STILLS:
            var i = self.find(id) if record.type == KEY or record.type == TEXT_RECORD else -1
            if i >= 0:
                self.windows[i].keyed += 1
                self.windows[i].keys.append(record.copy())
                if len(self.windows[i].keys) > KEYS:
                    _ = self.windows[i].keys.pop(0)
            self.outbox.append(Sent(id, record^))
        elif record.type == CLOSE:
            self.unwanted = id
        elif record.type == POINTER and record.action == PRESS:
            self.pressed = id

    def asked(self, alone: Bool = False) -> Tuple[Int, Int]:
        """The size a window that fills what it is given is asked to take, a larger one where it hangs ALONE in its room."""
        if self.tall():
            return (Int(Float32(self.width) * 0.92) // 16 * 16, Int(Float32(self.height) * (Float32(0.6) if alone else Float32(0.33))))
        return (Int(Float32(self.width) * (Float32(0.6) if alone else Float32(0.5))) // 16 * 16, Int(Float32(self.height) * (Float32(0.68) if alone else Float32(0.6))))

    def alone(self, room: Int) -> Bool:
        """Whether no more than one window hangs in the room, or is to."""
        var count = 0
        for w in self.windows:
            count += 1 if w.room == room and w.id != 0 else 0
        for wish in self.wishes:
            count += 1 if wish.room == room and wish.still == 0 else 0
        return count <= 1

    def fit(mut self, i: Int):
        """A picture larger than the room for it hangs smaller."""
        var most = self.asked(self.windows[i].alone)
        ref s = self.sheets[i]
        self.windows[i].scale = min(
            Float32(1), min(Float32(most[0]) * 1.03 / Float32(s.width), Float32(most[1]) * 1.05 / Float32(s.height))
        )

    def open(mut self, change: Change):
        var there = self.room
        var wish = Wish(there, String())
        var of = self.whose(change.title)
        for n in range(len(self.wishes)):
            if self.wishes[n].was == change.id:  # It outlived the house before this one.
                of = n
        var stood = -1
        for n in range(len(self.others)):
            if self.others[n].id == change.id:
                stood = n
        if stood >= 0:
            there = self.others[stood].room
        elif of >= 0:
            wish = self.wishes.pop(of)
            there = wish.room
        var w = Window(change.id, there)
        if stood >= 0:
            w.angle = self.others[stood].angle
            w.rise = self.others[stood].rise * Float32(self.height)
            w.has_place = True
        if wish.given:
            w.angle = wish.angle
            w.rise = wish.rise * Float32(self.height)
            w.has_place = True
        var before = len(self.order)  # How many are before it: the program takes its picture's place among them, too.
        var still = self.find(wish.still) if wish.still != 0 else -1
        if still >= 0 and wish.waits and not wish.given:
            wish.hung = True
            wish.angle = self.windows[still].angle
            wish.rise = self.windows[still].rise
            for n in range(len(self.order)):
                before = n if self.order[n] == wish.still else before
        self.unstill(wish.still, change.id if wish.stops else UInt64(0))
        var taken = self.find(wish.takes) if wish.takes != 0 else -1
        if taken >= 0 and self.windows[taken].room == there and self.windows[taken].has_place and not self.windows[taken].large:
            wish.hung = True
            wish.angle = self.windows[taken].angle
            wish.rise = self.windows[taken].rise
        before = min(before, len(self.order))
        self.opened_at = self.now
        self.cables.open(wish.cable, change.id)
        w.wish = wish^
        self.windows.append(w^)
        var sheet = Sheet(max(change.width, 1), max(change.height, 1), self.strip())
        sheet.seen = 0
        sheet.room = there
        sheet.material = GLASS if self.glass else PAPER
        self.sheets.append(sheet^)
        self.hung.append(Hung())
        self.order.insert(before, change.id)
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
            var wide = Float32(change.width - s.width) * w.size
            var high = Float32(change.height - s.height) * w.size
            s.width = max(change.width, 1)
            s.height = max(change.height, 1)
            s.stale = True
            w.relabel = True
            w.top = 0
            w.bottom = s.height
            w.answered = True
            var hangs = w.has_place
            self.fit(i)
            if hangs:
                self.grow(i, wide, high)
        if fills:
            self.windows[i].alone = self.alone(self.windows[i].room)
            var size = self.asked(self.windows[i].alone)
            if self.windows[i].wish.given:
                self.windows[i].size = 1  # It takes the size itself: nothing is left to enlarge.
                var h = Float32(self.height)
                size = (max(Int(self.windows[i].wish.wide * h), 160), max(Int(self.windows[i].wish.high * h), 100))
            self.windows[i].sent_w = size[0]
            self.windows[i].sent_h = size[1]
            self.windows[i].answered = change.width == size[0] and change.height == size[1]
            self.send(change.id, Record.of_resize(size[0], size[1], self.letters()))
        elif not self.windows[i].opened and change.width > 1 and self.letters() != 1000:
            # One that does not fill is told the screen's scale too, or its letters are a third as high on a phone, and
            # the size it wants there; one that was hung here before keeps its own.
            var most = self.asked()
            var by = Float32(1) if self.windows[i].wish.given else min(
                Float32(Int(self.letters())) / 1000, min(Float32(most[0]) / Float32(change.width), Float32(most[1]) / Float32(change.height)))
            self.send(change.id, Record.of_resize(Int(Float32(change.width) * by), Int(Float32(change.height) * by), self.letters()))
        if not self.windows[i].opened and (change.width > 1 or change.height > 1 or change.title or change.fill):
            self.windows[i].opened = True
            var there = self.windows[i].room
            var wish = self.windows[i].wish.copy()
            if wish.given and not change.fill:
                self.windows[i].size = wish.wide * Float32(self.height) / Float32(self.sheets[i].width)
            if not self.catches:
                self.awaited = String()
            var all = False
            if self.due[there] > 0:
                all = self.started(there) >= self.due[there] - self.lacking(there)
                self.due[there] = 0 if all else self.due[there]
                self.renamed = True
            var id = change.id
            self.send(id, Record.of(SHOWN, 1))
            var had = self.focused()
            if (wish.waits or wish.typed) and (self.windows[i].room != self.room or (had != 0 and had != id)):
                pass  # Nobody asked for it just now, or has typed into another since: it comes where its picture was, and the keys stay where they are.
            elif self.windows[i].room == self.room:
                self.focus(id, see=False)
                if self.catches and not wish.waits:
                    for record in self.early:
                        self.send(id, record.copy())
                    self.awaits(String())
                if not self.out and not all and (self.due[there] == 0 or not wish.waits):
                    if wish.source == 0 or not self.look_at_both(self.find(wish.source), i):
                        self.look_at(i, straight=True)
            else:
                self.settle(i, self.windows[i].room)
            self.arrange()
            if wish.typed and not wish.waits and had != 0 and self.windows[i].room == self.room:
                _ = self.look_at_both(self.find(had), i)  # Asked for, and typed elsewhere since: it is seen, and the keys stay.
            var taken = self.find(wish.takes) if wish.takes != 0 else -1
            if taken >= 0:
                self.sheets[taken].seen = 0  # No shards: the other one is there.
                self.send(wish.takes, Record.of(CLOSE))
            if all and not wish.given:
                self.tidy(there)
            if wish.how == "large":
                self.enlarge(i)
            elif wish.how == "shelf":
                self.shelve(id)
            elif wish.how == "left" or wish.how == "right":
                self.pin(i, Float32(1) if wish.how == "right" else Float32(-1), wish.rise * Float32(self.height))
            # It comes up where it will hang, never through the others.
            self.sheets[i].at = self.hung[i].home - self.hung[i].home_turn.of_vec(vec(0, 0, Float32(self.height) * 0.12))
            self.sheets[i].turn = self.hung[i].home_turn
            self.sheets[i].scale = self.windows[i].to_scale
            return
        self.arrange()

    def wishing(mut self, var wish: Wish):
        """A window that will open, after those before it. The room's sign says so until it is there."""
        if not wish.poster:
            self.one_due(wish.room)
        self.wishes.append(wish^)

    def rests(self) -> Bool:
        """Whether nobody has done anything for a while."""
        return len(self.hands) == 0 and self.now - self.stirred >= RESTS

    def filled(self) -> Bool:
        """Whether a window hides the sea."""
        var i = self.find(self.focused())
        return not self.out and i >= 0 and self.windows[i].large

    def feeds(mut self, i: Int, seen: Bool) -> Bool:
        """Whether the window is asked for its next picture now. The one somebody uses always is; one that is only SEEN at most with
        every second picture of the house, one of them a picture, so that many slow ones do not hold up the hand; the others not."""
        ref w = self.windows[i]
        if self.out or w.id != self.focused():
            if not seen or self.now - w.fed < max(SEEN, 2 * self.takes) or self.now - self.fed < self.takes:
                return False
            self.fed = self.now
        w.fed = self.now
        w.pictures += 1
        return True

    def blank(self, i: Int) -> Bool:
        """Whether the window's program, one whose shaders stop the picture, has shown nothing in it yet."""
        ref w = self.windows[i]
        return w.wish.stops and w.pictures < 3 and self.now - self.opened_at < SETTLES

    def settles(self) -> Bool:
        """Whether there is such a window: no program starts beside it."""
        for i in range(len(self.windows)):
            if self.windows[i].opened and self.blank(i):
                return True
        return False

    def next_wish(mut self, quiet: Bool) -> Bool:
        """The next window to open comes first in the list: one just asked for, one of the eye's room, then, where nothing else is
        at work (QUIET), of the others, but none there that stops the picture (Wish.stops): its picture hangs until one comes.
        On a phone only the programs of a room one enters start; none before it is here. False: none now."""
        for turn in range(3 if quiet and not self.held else 2):
            for n in range(len(self.wishes)):
                if self.wishes[n].lacks or self.wishes[n].poster:
                    continue
                var later = self.wishes[n].stops and (turn == 2 or self.trip > 0 or self.gone_out != (Float32(1) if self.out else Float32(0)))
                if not self.wishes[n].waits or (not later and (turn == 2 or (turn == 1 and self.wishes[n].room == self.room and not (self.held and self.out)))):
                    var wish = self.wishes.pop(n)
                    self.wishes.insert(0, wish^)
                    return True
        return False

    def still_for(mut self, n: Int, title: String, width: Int, height: Int):
        """The picture of a program that will open, WIDTH by HEIGHT, hangs where it will."""
        self.stilled += 1
        var id = STILLS + UInt64(self.stilled)
        self.wishes[n].still = id
        ref wish = self.wishes[n]
        var w = Window(id, wish.room)
        w.title = title
        w.opened = True
        w.fixed = True
        if wish.given:
            w.angle = wish.angle
            w.rise = wish.rise * Float32(self.height)
            w.size = wish.wide * Float32(self.height) / Float32(width)
            w.has_place = True
        var sheet = Sheet(width, height, self.strip())
        sheet.room = wish.room
        sheet.material = GLASS if self.glass else PAPER
        self.windows.append(w^)
        self.sheets.append(sheet^)
        self.hung.append(Hung())
        self.order.append(id)
        self.arrange()
        var i = len(self.windows) - 1
        self.sheets[i].at = self.hung[i].home
        self.sheets[i].turn = self.hung[i].home_turn
        self.sheets[i].scale = self.windows[i].to_scale

    def unstill(mut self, id: UInt64, covers: UInt64 = 0):
        """A still goes, without a word; 0 is none. COVERS: the window it is seen in until that one's program has drawn."""
        var i = self.find(id)
        if i < 0 or id == 0:
            return
        _ = self.windows.pop(i)
        if covers != 0:
            self.covers.append((covers, self.sheets.pop(i)))
        else:
            self.ended.append(self.sheets.pop(i))
        _ = self.hung.pop(i)
        for n in range(len(self.order)):
            if self.order[n] == id:
                _ = self.order.pop(n)
                break
        for n in reversed(range(len(self.hands))):
            if self.hands[n].id == id:
                _ = self.hands.pop(n)

    def moved_still(mut self, id: UInt64, room: Int):
        """A still hung into another ROOM, its program with it."""
        for n in range(len(self.wishes)):
            if self.wishes[n].still == id and self.wishes[n].room != room:
                if not self.wishes[n].poster:
                    self.not_due(self.wishes[n].room)
                    self.one_due(room)
                self.wishes[n].room = room
                return

    def one_due(mut self, room: Int):
        self.due[room] = (self.due[room] if self.due[room] > 0 else self.started(room)) + 1
        self.renamed = True

    def not_due(mut self, room: Int):
        self.due[room] -= 1
        if self.started(room) >= self.due[room]:
            self.due[room] = 0
        self.renamed = True

    def waive(mut self, n: Int = 0):
        """The Nth of them does not open."""
        var wish = self.wishes.pop(n)
        self.unstill(wish.still)
        if not wish.poster:
            self.not_due(wish.room)
        if wish.posted:
            self.post(wish)

    def exited(mut self, pid: Int32, status: Int32):
        """A command of the house's has ended. One that failed before its window came is not waited for."""
        for n in range(self.under_way()):
            if self.wishes[n].pid == pid and status != 0:
                var asked = not self.wishes[n].waits
                self.waive(n)
                if asked and self.awaited:
                    self.misses()
                return

    def post(mut self, was: Wish):
        """The picture of a program that did not open hangs again where it hung."""
        var wish = Wish(was.room, String(was.command))
        wish.poster = True
        wish.waits = True
        wish.given = was.given
        wish.angle = was.angle
        wish.rise = was.rise
        wish.wide = was.wide
        wish.high = was.high
        self.wishes.append(wish^)

    def refuse(mut self):
        """The still that was closed goes, and its program does not come."""
        for n in range(len(self.wishes)):
            if self.wishes[n].still == self.unwanted:
                self.wishes[n].posted = False
                self.waive(n)
                break
        self.unwanted = 0
        self.arrange()

    def kept(self) -> String:
        """The house as commands (told.mojo) that make it again: the windows whose programs were started from here, the front one last."""
        var h = Float32(self.height)
        var text = String("evening\n" if self.to_day > 0.5 else "night\n", "letters ", self.text, "\n")
        text += "glass\n" if self.glass else ""
        for wish in self.wishes:  # What has not opened yet.
            text += String("poster " if wish.poster or wish.posted else "window ", wish.room + 1, " ")
            if wish.given:
                text += String(wish.angle, " ", wish.rise, " ", wish.wide, " ", wish.high, " ", wish.how, " ")
            text += self.cables.kept(wish.cable, wish.command) + "\n"
        for id in reversed(self.order):
            var i = self.find(id)
            ref w = self.windows[i]
            ref s = self.sheets[i]
            if not w.wish.command or not w.opened:
                continue
            var how = String("free")
            if w.large:
                how = "large"
            elif w.shelved:
                how = "shelf"
            elif w.walled and not w.outside:
                how = "right" if self.hung[i].home[0] > 0 else "left"
            var angle = w.kept_angle if w.large else w.angle
            var rise = w.kept_rise if w.large else (self.hung[i].home[1] if how == "left" or how == "right" else w.rise)
            var wide = Float32(w.kept_w) * w.kept_size if w.large else Float32(s.width) * w.size
            var high = Float32(w.kept_h) * w.kept_size if w.large else Float32(s.height) * w.size
            text += String("poster " if w.wish.posted else "window ", w.room + 1, " ", angle, " ", rise / h, " ", wide / h, " ", high / h, " ", how, " ", self.cables.kept(w.wish.cable, w.wish.command), "\n")
        return text + ("house\n" if self.out else String("room ", self.room + 1, "\n"))

    def opened(self) -> String:
        """The windows of kept()'s `window` lines, a number a line; then those that other programs opened, which the house does
        not start again but knows if it is started again itself: number, room, angle and rise."""
        var text = String("0\n") * len(self.wishes)
        for id in reversed(self.order):
            ref w = self.windows[self.find(id)]
            if w.wish.command and w.opened:
                text += String(id, "\n")
        for w in self.windows:
            if w.id != 0 and w.id < STILLS and not w.wish.command and w.opened:
                text += String(w.id, " ", w.room, " ", w.angle, " ", w.rise / Float32(self.height), "\n")
        return text

    def leads(mut self, finger: Int, down: Bool, over: Bool) -> Bool:
        """Whether this finger is the primary pointer, for programs that know only one: the first that is down, until it lifts."""
        if down and self.leader < 0:
            self.leader = finger
        var leads = self.leader == finger
        if over and leads:
            self.leader = -1
        return leads

    def gone(mut self, id: UInt64, mut stage: Stage):
        var i = self.find(id)
        if i < 0:
            return
        var used = self.focused() == id
        self.past.forget(stage, id)
        self.cables.gone(id)
        var struck_x: Float32 = 0
        var struck_y: Float32 = 0
        var broken = self.sheets[i].material < OBJECT and self.sheets[i].seen > 0.5
        if broken:
            # Where the pointer last was on it, if it was: the hand that closed it struck it.
            var under = stage.under(self.eye, self.pointer_x, self.pointer_y, self.sheets)
            if under[0] == i:
                struck_x = under[1].x
                struck_y = under[1].y
        ref closed = self.windows[i]
        var hole = (closed.angle, self.half_of(i) if closed.has_place and not (closed.walled or closed.shelved or closed.placed or closed.large) else Float32(0))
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
        if used and self.focused() != 0 and len(self.hands) == 0:  # The one it hung before, not half of it.
            var next = self.find(self.focused())
            if hole[1] > 0 and not self.tall():
                self.close_up(next, hole[0], hole[1])
                self.arrange()
            self.look_at(next, straight=True)

    def focus(mut self, id: UInt64, see: Bool = True):
        """The window takes the keys and comes before those it hangs over; SEE: the eye turns until all of it is seen."""
        var i = self.find(id)
        if i < 0 or id == 0:
            return
        if self.order and self.order[0] == id and self.sheets[i].lit and not self.windows[i].shelved and self.windows[i].room == self.room:
            if see:
                self.look_at(i)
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
        if not self.windows[i].walled:
            self.before = 0
        self.send(id, Record.of(FOCUS, 1))
        for n in range(len(self.windows)):
            var lit = self.windows[n].id == id
            if self.sheets[n].lit != lit:
                self.sheets[n].lit = lit
                self.windows[n].relabel = True
        self.arrange()
        if see:
            self.look_at(i)

    def place(mut self, i: Int, at: Vec, turn: Turn):
        self.hung[i].home = at
        self.hung[i].home_turn = turn

    def arrange(mut self):
        """Each window's place."""
        self.moving = True
        for room in range(ROOMS):
            if self.out:
                self.show_front(room)
            else:
                self.dome(room)
                self.shelve_all(room)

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
        """The window's width to its height, its strip with it."""
        ref s = self.sheets[i]
        return Float32(s.width) / Float32(s.height + s.strip)

    def pointer_shape(mut self, stage: Stage, x: Float32, y: Float32) -> String:
        """The pointer's shape there, and what of a window it is over (`over`)."""
        self.over = (UInt64(0), IN_CONTENT)
        for hand in self.hands:
            if hand.does == CARRY or hand.does == LIFT:
                return "move"
            if hand.does == RESIZES:
                return edge_shape(hand.edge_x, hand.edge_y)
            if hand.does == ROOM or hand.does == PLUG or hand.does == SPIN or (hand.does == MODEL and hand.id != 0):
                return "move"
        if self.gone_out > 0:
            return "pointer" if self.out and stage.room_at(self.eye, x, y) >= 0 else "default"
        if self.doll.held:
            var there = stage.modelled(self.eye, x, y)
            if there.to.kind != TO_SKY:
                return "pointer" if there.to.kind == TO_ROOM else "ew-resize"
        if self.past.open != 0:
            return "ew-resize"
        if self.fingers:
            return "default"
        self.cables.hovered = self.plug_at(stage, x, y)
        if self.cables.hovered[0] != 0:
            return "pointer"
        var grip = self.grip(stage, x, y)
        if grip.id != 0:
            return edge_shape(grip.x, grip.y)
        var under = stage.under(self.eye, x, y, self.sheets)
        var i = under[0]
        if i < 0 or self.windows[i].id == 0:
            return "default"
        if self.windows[i].shelved or self.windows[i].framed:
            return "pointer"
        var part = self.part_at(i, self.onto(self.sheets[i], x, y))
        self.over = (self.windows[i].id, part)
        if part == IN_CONTENT:
            return self.windows[i].cursor
        return "default" if part == IN_TITLE else "pointer"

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
        var wide = -gap
        for w in range(2):  # First how wide they are together, then each its place.
            var x = -wide / 2
            for i in range(len(self.windows)):
                if not self.windows[i].shelved or self.windows[i].room != room:
                    continue
                ref s = self.sheets[i]
                var scale = min(Float32(self.height) * 0.115 / Float32(s.height + s.strip), Float32(self.width) * 0.11 / Float32(s.width))
                var own = Float32(s.width) * scale
                if w == 0:
                    wide += own + gap
                    continue
                self.windows[i].to_scale = scale
                self.place(i, vec(x + own / 2, self.floor_there() + Float32(s.height) * scale / 2 + 2, near), Turn.of(0, -0.16))
                x += own + gap

    def floor(self) -> Float32:
        """The floor's height, under the windows."""
        return self.floor_there()

    def far(self) -> Float32:
        """The eye's distance at rest: what hangs in the middle is shown pixel for pixel."""
        return Float32(self.height) / 2 / 0.37640  # tan(LENS / 2)

    def step(mut self, dt: Float32) -> Bool:
        """The room a step on; whether anything in it moves."""
        var moves = self.answers()
        for n in range(len(self.hands)):
            if self.hands[n].does == CARRY:
                # At the screen's edge the room goes on: the eye turns there, and the window with it.
                var x = self.hands[n].x / Float32(self.width)
                var by = Float32(-1) if x < 0.012 else (Float32(1) if x > 0.988 else Float32(0))
                if by != 0 and not self.out:
                    self.to_yaw -= by * dt * 1.5
                    moves = True
                self.carry(n)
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
            var seen = ((ahead - self.far() * 0.10) / (self.far() * 0.12)).clamp(0, 1) if self.sheets[i].room == self.room else Float32(1)
            if ahead < 0:  # Behind the eye it is still there, for the floor and the glass to show.
                seen = 1
            if not self.windows[i].opened or self.sheets[i].place < 0:
                seen = 0
            var size = self.sheets[i].scale
            self.sheets[i].scale += (self.windows[i].to_scale - size) * (1 - exp(-dt * 17))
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
        var part = 1 - exp(-dt * (Float32(30) if self.grabbed() else Float32(11)))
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
        var turn = Turn.of(self.yaw, self.pitch)
        self.eye.turn = turn
        self.eye.depth = 1
        self.eye.aperture = 2.6
        # It turns where it sits. While it turns the head goes that way first, so that the near passes the far; at rest it is in its place
        # and what is before it is shown pixel for pixel.
        var lean = (-(self.to_yaw - self.yaw) * self.far() * 0.30).clamp(-Float32(self.height) * 0.16, Float32(self.height) * 0.16)
        self.eye.at = vec(0, 0, self.far()) + turn.of_vec(vec(lean, 0, self.far() * (self.near - 1)))
        self.eye.across = 0
        self.eye.rise = 0
        var most = Float32(self.height) * 0.6
        var least = min(self.floor_there() + Float32(self.height) * 0.05 - self.eye.at[1], Float32(0))
        self.eye.across = (self.tilt.eye[0] * self.far()).clamp(-most, most)
        self.eye.rise = max((self.tilt.eye[1] * self.far()).clamp(-most, most), least)
        self.eye.at += turn.of_vec(vec(self.eye.across, self.eye.rise, 0))
        # The eye stays over the floor.
        self.eye.at[1] = max(self.eye.at[1], self.floor_there() + Float32(self.height) * 0.05)
        var walls = walls_of(self.width, self.height)
        var most_x = walls.sides - Float32(self.height) * 0.12
        self.eye.at[0] = self.eye.at[0].clamp(-most_x, most_x)  # And between the walls.
        self.eye.at[2] = self.eye.at[2].clamp(walls.front + Float32(self.height) * 0.2, walls.rear - Float32(self.height) * 0.2)
        moves = self.walk(dt) or moves
        turn = self.eye.turn
        var focus = self.far() * self.near
        var i = self.find(self.focused())
        if i >= 0:
            focus = max(dot(self.sheets[i].at - self.eye.at, turn.of_vec(vec(0, 0, -1))), self.far() * 0.3)
        moves = self.step_out(dt) or moves
        moves = self.step_doll(max(dt, self.passed)) or moves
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
        for n in reversed(range(len(self.covers))):
            var of = self.find(self.covers[n][0])
            if of < 0 or not self.blank(of):
                moves = True
                var cover = self.covers.pop(n)
                self.ended.append(cover[1].copy())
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
                self.sheets[n].seen = 1 if self.sheets[n].place >= 0 else 0
                self.sheets[n].heights.clear()
        moves = self.step_cables(dt) or moves
        self.moving = moves
        return moves

    def step_doll(mut self, dt: Float32) -> Bool:
        """The model where it stands or is held; and the eye, where it goes into it, until it is in the house itself."""
        if self.out or self.gone_out > 0:
            self.doll.held = False
            self.doll.part = 0
        var moves = self.doll.step(dt)
        self.doll.stand(self.width, self.height, self.columns, self.floors, self.floor_there(), self.far(), self.yaw)
        if self.doll.into < 0:
            return moves
        var h = Float32(self.height)
        self.doll.gone = min(self.doll.gone + dt / 1.5, Float32(1))
        var eye = self.doll.on_its_way(h)
        var seat = vec(0, 0, self.far())
        if not self.doll.inside and seat[2] + eye[0][2] < CUT * h * 1.06:
            # The room there fills the screen: it is this one from now on.
            self.doll.inside = True
            self.doll.held = False
            self.doll.part = 0
            self.go(self.doll.into)
            self.trip = 0
            self.housed = False
            self.yaw = self.to_yaw
            self.pitch = self.to_pitch
            self.near = self.to_near
        if self.doll.inside:
            self.eye.at = seat + eye[0]
            self.eye.turn = eye[1]
            self.eye.focus = length(eye[0]) + self.far()
            self.housed = self.eye.at[2] > CUT * h + 1
        else:
            self.eye.at = self.doll.of_house(self.cell(self.doll.into) + seat + eye[0])
            self.eye.turn = Turn.of(self.doll.pose.turned, 0) * eye[1]
            self.eye.focus = (length(eye[0]) + self.far()) * self.doll.pose.small
        if self.doll.gone == 1:
            self.doll.into = -1
        return True

    def lights(self) -> List[Tuple[Vec, Float32]]:
        """Where the eye is in the model; and where the window that a hand carries in the model is in this room."""
        var lights: List[Tuple[Vec, Float32]] = [(vec(0, 0, 0), Float32(0)), (vec(0, 0, 0), Float32(0))]
        if self.doll.part < 0.5 or self.doll.into >= 0:
            return lights^
        var h = Float32(self.height)
        lights[0] = (self.doll.of_house(self.cell(self.room) + vec(0, self.floor_there() * 0.8, self.far())), h * 0.007 * self.doll.part)
        for hand in self.hands:
            var i = self.find(hand.id)
            if hand.does == MODEL and i >= 0 and self.hung[i].held and self.windows[i].room == self.room:
                lights[1] = (self.hung[i].pull, h * 0.03)
        return lights^

    def dive(mut self, room: Int):
        """Into a room of the model, which is that room of the house."""
        self.past.open = 0
        self.before = 0
        self.stood = 0
        self.doll.dive(room, self.cell(room) + vec(0, 0, self.far()), self.eye.at, self.eye.turn, self.to_yaw if room == self.room else self.looks[room])
        self.moving = True

    def hold_model(mut self, held: Bool):
        """The model of the house before the eye, or back on the floor."""
        self.doll.held = held
        self.late = None
        self.doll.turn = 0
        self.before = 0
        self.past.open = 0
        self.moving = True

    def press_late(mut self, stage: Stage):
        """What was pressed while the model rose, now that it stands and STAGE has it so."""
        if not self.late or self.doll.part < 1:
            return
        var at = self.late.value()
        self.late = None
        var there = stage.modelled(self.eye, at[0], at[1])
        if there.to.kind == TO_ROOM:
            var i = stage.in_model(there, self.sheets)
            if i >= 0 and i < len(self.windows) and self.windows[i].id != 0:
                self.first(i)
            self.dive(there.to.room)
        elif there.to.kind == TO_SKY:
            self.hold_model(False)

    def carry_in_model(mut self, stage: Stage, n: Int):
        """A window carried in the model goes with the hand from room to room; beside the model it comes out into this one, full size."""
        var i = self.find(self.hands[n].id)
        var there = stage.modelled(self.eye, self.hands[n].x, self.hands[n].y)
        if there.to.kind == TO_SKY:
            self.settle(i, self.room)
            self.focus(self.hands[n].id, see=False)
            self.hands[n].does = CARRY
            self.hands[n].far = self.far() * 0.9
            self.hung[i].by = vec(0, 0, 0)
            self.hung[i].held = True
            self.carry(n)
            return
        if there.to.kind != TO_ROOM or abs(there.ray[2]) < 1e-3:
            return
        if there.to.room != self.windows[i].room:
            self.settle(i, there.to.room)
        var to = there.to.at + there.ray * ((self.hands[n].far - there.to.at[2]) / there.ray[2]) - Turn.of(-self.windows[i].angle, 0).of_vec(self.hung[i].by)
        to[1] = max(to[1], self.floor_there() + Float32(self.sheets[i].height) * self.sheets[i].scale / 2)
        self.windows[i].free()
        self.windows[i].shelved = False
        self.windows[i].large = False
        self.windows[i].has_place = True
        var from_seat = to - vec(0, 0, self.far())
        var out = max(sqrt(from_seat[0] * from_seat[0] + from_seat[2] * from_seat[2]), Float32(1))
        self.windows[i].angle = atan2(from_seat[0], -from_seat[2])
        self.windows[i].rise = from_seat[1] * self.far() / out
        self.hung[i].held = True
        self.hung[i].pull = to + Turn.of(-self.windows[i].angle, 0).of_vec(self.hung[i].by)
        self.hung[i].home_turn = Turn.of(-self.windows[i].angle, 0) * self.windows[i].twist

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
                all[i] = instead(self.past.moments[n].sheet, all[i])
        else:
            for n in range(len(self.covers)):
                var i = self.find(self.covers[n][0])
                if i >= 0:
                    all[i] = instead(self.covers[n][1], all[i])
        for n in range(len(self.past.moments)):
            if self.past.moments[n].sheet.seen > 0:
                all.append(self.past.moments[n].sheet.copy())
        for n in range(len(self.broken)):
            all.append(self.broken[n].sheet.copy())
        var named = max(self.part_out, self.doll.part)
        for room in range(ROOMS if named > 0.02 and len(self.signs) > ROOMS else 0):
            var sign = self.signs[room].copy()
            var h = Float32(self.height)
            var walls = walls_of(self.width, self.height)
            sign.scale = h * (Float32(0.12) if self.tall() else Float32(0.16)) / Float32(sign.height)
            sign.at = vec(-walls.sides + h * 0.07 + Float32(sign.width) * sign.scale / 2, walls.roof - h * (Float32(0.09) if self.tall() else Float32(0.10)), CUT * h - h * 0.02)
            sign.room = room
            sign.seen = named
            all.append(sign^)
            if self.begins(room) and self.started(room) == 0 and self.wishes[0].room == room and self.wishes[0].still == 0:
                var starting = self.signs[ROOMS].copy()
                starting.scale = min(walls.sides * 1.2 / Float32(starting.width), h * 0.16 / Float32(starting.height))
                starting.at = vec(0, (walls.roof + self.floor_there()) / 2, h * 1.5)
                starting.room = room
                starting.seen = named
                all.append(starting^)
        return all^

    def remember(mut self):
        """The past of the window that has the keys, or away again."""
        if self.out:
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
        """A hand comes down: on a window's picture it is the window's, on its title it takes the
        window, on its edge its size, elsewhere the room."""
        self.pointer_x = x
        self.pointer_y = y
        self.wheel_at = (Float32(-1000), Float32(-1000))
        var second = contact == 0 and (record.flags >> 8) == 2  # The mouse's right button.
        if contact > 0 and len(self.hands) == 1 and self.takes_back():
            self.hands.append(Hand(contact, ROOM, 0, x, y, 0, self.now))
            self.moving = True
            return
        if self.gone_out > 0 or self.trip > 0:
            if self.out and self.past.whole:
                self.hands.append(Hand(contact, SCRUB, 0, x, y, Float32(self.past.ago), self.now))
            elif self.out:
                var under = stage.under(self.eye, x, y, self.sheets)
                self.pointed = stage.room_at(self.eye, x, y)
                self.hands.append(Hand(contact, VISIT, self.windows[under[0]].id if under[0] >= 0 else UInt64(0), x, y, under[1].far, self.moment(contact)))
                self.moving = True
            return
        if self.doll.into >= 0:
            return
        if self.doll.held and self.doll.part < 1:
            self.hands.append(Hand(contact, RISES, 0, x, y, 0, self.now))
            return
        var there = stage.modelled(self.eye, x, y)
        var model = there.to.kind != TO_SKY and there.to.far < stage.under(self.eye, x, y, self.sheets)[1].far
        if self.doll.held and not model:
            self.hold_model(False)  # Beside it: it is put back, and the press is spent.
            self.hands.append(Hand(contact, NONE, 0, x, y, 0, self.now))
            return
        if model and not self.doll.held:
            self.hold_model(True)
            self.hands.append(Hand(contact, NONE, 0, x, y, 0, self.now))
            return
        if model:
            var i = stage.in_model(there, self.sheets) if there.to.kind == TO_ROOM else -1
            var hand = Hand(contact, MODEL if there.to.kind == TO_ROOM else SPIN, UInt64(0), x, y, 0, self.now)
            if i >= 0 and i < len(self.windows) and self.windows[i].id != 0:
                hand.id = self.windows[i].id
                hand.far = self.sheets[i].at[2]
                var at = there.to.at + there.ray * ((hand.far - there.to.at[2]) / min(there.ray[2], Float32(-1e-3)))
                hand.hold_x = at[0] - self.sheets[i].at[0]
                hand.hold_y = at[1] - self.sheets[i].at[1]
            self.hands.append(hand^)
            self.moving = True
            return
        if self.past.open != 0:  # Also on the window itself: its program is out of reach until its past is closed.
            self.hands.append(Hand(contact, LEAF, 0, x, y, Float32(self.past.pulled), self.now))
            self.moving = True
            return
        if not turns and not second:
            var plug = self.plug_at(stage, x, y)
            if plug[0] != 0:
                self.pull_cable(plug[0], plug[1], contact, x, y)
                return
        if contact == 0 and not self.fingers and not turns and not second:
            var grip = self.grip(stage, x, y)
            if grip.id != 0:
                self.focus(grip.id, see=False)
                var i = self.find(grip.id)
                if self.windows[i].walled or self.windows[i].placed:
                    return
                var hand = Hand(contact, RESIZES, grip.id, x, y, 0, self.now)
                hand.edge_x = grip.x
                hand.edge_y = grip.y
                hand.sheet = self.sheets[i].copy()
                hand.wide = Float32(self.sheets[i].width) * self.windows[i].size
                hand.high = Float32(self.sheets[i].height) * self.windows[i].size
                self.windows[i].pull_x = grip.x
                self.windows[i].pull_y = grip.y
                self.hands.append(hand^)
                return
        var under = stage.under(self.eye, x, y, self.sheets)
        var i = under[0]
        var hand = Hand(contact, ROOM, 0, x, y, 0, self.now)
        if i >= 0 and self.windows[i].id != 0 and not (contact > 0 and len(self.hands) > 0 and self.hands[0].does == ROOM):
            hand.id = self.windows[i].id
            hand.far = under[1].far
            var part = self.part_at(i, self.onto(self.sheets[i], x, y))
            var small = self.windows[i].shelved
            var past = self.looked_past(i) and not self.windows[i].walled
            if second and (part != IN_CONTENT or small or self.windows[i].framed):
                self.menu_of = hand.id
                hand.does = NONE
            elif part == IN_CLOSE and not small and not self.windows[i].framed:
                self.send(hand.id, Record.of(CLOSE))
                hand.does = NONE
            elif part == IN_SMALL and not small and not self.windows[i].framed:
                self.shelve(hand.id)
                hand.does = NONE
            else:
                self.focus(hand.id, see=small or past)
                if small:
                    hand.does = NONE  # It comes; the next press is its own.
                elif turns:
                    hand.does = TURNS
                    self.hung[i].spin = vec(0, 0, 0)
                elif self.windows[i].framed and self.windows[i].walled and self.before != hand.id:
                    hand.does = NONE
                    self.before = hand.id
                elif part == IN_LARGE and not self.windows[i].framed:
                    self.enlarge(i)
                    hand.does = NONE
                elif part != IN_CONTENT or self.windows[i].framed:
                    if self.struck == hand.id and self.now - self.struck_at < 420 and not self.windows[i].framed:
                        self.enlarge(i)
                        self.struck = 0
                        hand.does = NONE
                    else:
                        self.struck = hand.id
                        self.struck_at = self.now
                        hand.does = TITLE
                        hand.hold_x = under[1].x
                        hand.hold_y = under[1].y
                elif self.windows[i].walled and self.before != hand.id:
                    hand.does = NONE  # The eye goes there; the next press is its own.
                    self.before = hand.id
                else:
                    hand.does = CONTENT
                    if self.fingers or self.glass:
                        self.hung[i].poke(self.sheets[i], under[1].x, under[1].y, Float32(200))
                    self.forward(stage, i, record^, x, y)
        elif second:
            self.menu_of = NOTHING
            hand.does = NONE
        self.hands.append(hand^)
        self.moving = True

    def takes_back(mut self) -> Bool:
        """A second finger comes down: both have the room, whatever the first had taken; but in a window as large as the
        screen both are its program's."""
        var i = self.find(self.hands[0].id)
        var does = self.hands[0].does
        if does == CONTENT and i >= 0:
            if self.windows[i].large:
                return False
            # Let go beside it, so that it is no click.
            var id = self.windows[i].id
            self.send(id, Record.of(POINTER, UInt32(2), -1000, -1000))
            self.send(id, Record.of(POINTER, RELEASE, -1000, -1000))
        elif does == LIFT and i >= 0:
            self.hung[i].held = False
            self.settle(i, self.windows[i].room)
        elif does == CARRY or does == TITLE:
            self.let_go(0)
        elif does != VISIT and does != ROOM:
            return False
        self.hands[0].does = ROOM
        self.hands[0].id = 0
        self.spread = 0
        return True

    def let_go(mut self, n: Int):
        """The hand's window stays where it is let go; at the screen's upper edge it becomes as large as the screen."""
        var i = self.find(self.hands[n].id)
        if i < 0 or not self.hung[i].held:
            return
        self.hung[i].held = False
        if self.windows[i].walled:
            # A picture taken from its wall is put back on the one it is let go at.
            var side: Float32 = 1 if self.sheets[i].at[0] > 0 else -1
            if self.windows[i].framed:
                self.pin(i, side, self.sheets[i].at[1])
                return
        if self.hands[n].y < Float32(self.css(4)) and not self.tall():
            self.windows[i].rise = self.levels(i)[0]
            self.enlarge(i)
        self.arrange()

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
            if n != i and self.windows[n].walled and self.windows[n].room == self.windows[i].room and self.hung[n].home[0] * side > 0:
                at[2] = max(at[2], self.hung[n].home[2] + Float32(self.sheets[n].width) * self.windows[n].to_scale / 2 + half + h * 0.09)
        self.place(i, at, Turn.of(-side * pi / 2, 0))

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
            if w.room == self.room and w.walled and not w.outside and not w.framed:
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
        var i = self.find(self.focused())
        if i < 0:
            return
        self.pin(i, self.side_for(i), 0)
        self.home()
        self.before = self.windows[i].id
        self.arrange()

    def go_out(mut self):
        """Onto the terrace with the front window, which hangs before the rail there; or back in with it."""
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
        if self.windows[i].large:
            self.enlarge(i)
        self.windows[i].free()
        self.windows[i].placed = True
        self.windows[i].walled = True
        self.windows[i].outside = True
        self.windows[i].to_scale = self.windows[i].scale
        # Beside the middle, so that the sea is seen; the next one on the other side, more behind those. The sun stands over its upper edge.
        var tall = Float32(self.sheets[i].height) * self.windows[i].scale
        var side: Float32 = -1 if there % 2 == 0 else 1
        var half = Float32(self.sheets[i].width) * self.windows[i].scale / 2
        var at = vec(side * min(half + h * 0.05, Float32(self.width) / 2 - half - h * 0.03), min(h * 0.03, h * 0.21 - tall / 2) + h * 0.3 * Float32(there // 2), walls_of(self.width, self.height).front - h * 0.42 - self.far() - h * 0.1 * Float32(there // 2))
        self.place(i, at, Turn.none())
        self.home()
        self.before = self.windows[i].id
        self.arrange()

    def moment(self, contact: Int) -> Int:
        """When what CONTACT does now was done, ms; compared only with another of the same contact."""
        return self.touched_at if contact > 0 and self.touched_at > 0 else self.now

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
        if n < 0 and self.doll.held:
            var there = stage.modelled(self.eye, x, y)
            var room = there.to.room if there.to.kind == TO_ROOM else self.room
            self.changed = self.changed or room != self.pointed
            self.pointed = room
            return
        if n < 0:
            # What is under the mouse knows it, whether it has the keys or not; but one that wants the pointer for itself only with them.
            var under = stage.under(self.eye, x, y, self.sheets)
            var i = under[0]
            var on: UInt64 = 0
            if i >= 0 and self.windows[i].id != 0 and not self.windows[i].shelved and self.part_at(i, self.onto(self.sheets[i], x, y)) == IN_CONTENT:
                if self.windows[i].id == self.focused() or self.windows[i].cursor != CAPTURED:
                    on = self.windows[i].id
                    self.forward(stage, i, record.copy(), x, y)
            if self.hovered != on and self.hovered != 0:
                record.x = -1000
                record.y = -1000
                self.send(self.hovered, record^)
            self.hovered = on
            return
        var dx = x - self.hands[n].x
        var dy = y - self.hands[n].y
        self.hands[n].last_x = self.hands[n].x
        self.hands[n].last_y = self.hands[n].y
        self.hands[n].x = x
        self.hands[n].y = y
        var i = self.find(self.hands[n].id)
        var off = abs(x - self.hands[n].began_x) + abs(y - self.hands[n].began_y)
        if self.hands[n].does == TITLE and i >= 0 and off > Float32(self.css(5)):
            self.lift(n)
        var does = self.hands[n].does
        if does == VISIT:
            if off > Float32(self.css(9)):
                var lifts = i >= 0 and (self.above == 0 or self.moment(contact) - self.hands[n].began >= HOLD)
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
        elif does == LEAF:
            self.past.pulled = 0
            self.past.pull(Int(self.hands[n].far - (x - self.hands[n].began_x) / Float32(self.css(26))))
        elif does == CONTENT and i >= 0:
            self.forward(stage, i, record^, x, y)
            self.did_scroll = self.did_scroll or (self.fingers and off > Float32(self.css(40)))
        elif does == PLUG:
            self.lead_cable(stage, n)
        elif does == RESIZES and i >= 0:
            var from_ = self.onto(self.hands[n].sheet, self.hands[n].began_x, self.hands[n].began_y)
            var to = self.onto(self.hands[n].sheet, x, y)
            var one = self.windows[i].size
            var part = self.hands[n].wide / Float32(self.hands[n].sheet.width)  # A picture's pixel then, on the screen.
            var wide = self.hands[n].wide + Float32(self.hands[n].edge_x) * (to[0] - from_[0]) * part
            var high = self.hands[n].high + Float32(self.hands[n].edge_y) * (to[1] - from_[1]) * part
            if self.windows[i].fixed:  # Its shape is its program's: the larger side counts.
                one = 1
                var by = max(wide / self.hands[n].wide if self.hands[n].edge_x != 0 else Float32(0), high / self.hands[n].high if self.hands[n].edge_y != 0 else Float32(0))
                wide = self.hands[n].wide * by
                high = self.hands[n].high * by
            self.ask(i, Int(max(wide, Float32(self.css(240))) / one), Int(max(high, Float32(self.css(120))) / one))
            self.arrange()
        elif does == LIFT and i >= 0:
            var ray = stage.ray(self.eye, x, y)
            self.hung[i].pull = self.eye.at + ray * (((CUT + 0.5) * Float32(self.height) - self.eye.at[2]) / ray[2])
            var room = stage.room_at(self.eye, x, y)
            self.pointed = room if room >= 0 else self.pointed
        elif does == CARRY and i >= 0:
            self.carry(n)
            if self.doll.held and self.doll.part == 1 and stage.modelled(self.eye, x, y).to.kind == TO_ROOM:
                self.hands[n].does = MODEL
                self.hands[n].far = 0
                self.hands[n].wide = 0
                self.hung[i].by = vec(0, 0, 0)
                self.carry_in_model(stage, n)
        elif does == MODEL and off > Float32(self.css(6)):
            if i >= 0:
                if not self.hung[i].held:
                    self.hung[i].by = vec(self.hands[n].hold_x, self.hands[n].hold_y, 0)
                self.carry_in_model(stage, n)
            else:
                self.hands[n].does = SPIN
        elif does == SPIN:
            self.doll.turn = (self.doll.turn + dx * 0.006).clamp(-0.75, 0.45)  # The open front stays in sight.
        elif does == TURNS and i >= 0:
            var by = Turn.about(self.eye.turn.of_vec(vec(0, 1, 0)), dx * 0.006) * Turn.about(
                self.eye.turn.of_vec(vec(1, 0, 0)), dy * 0.006
            )
            var home = by * self.hung[i].home_turn
            self.windows[i].twist = (Turn.of(self.windows[i].angle, 0) * home).whole()
            self.hung[i].home_turn = home.whole()
        elif does == ROOM:
            var rooms = 0
            for hand in self.hands:
                rooms += 1 if hand.does == ROOM else 0
            var part = 1 / Float32(rooms)
            var there = self.find(self.before)
            if there < 0 or not self.windows[there].outside:
                self.before = 0
            # What the hand took stays under it.
            self.to_yaw += dx * part / self.far() * (Float32(1) if self.out else self.near)
            if self.out and self.above > 0:
                self.to_climb = (self.to_climb + dy * self.out_scale / self.above).clamp(0, 1)
            else:
                self.to_pitch = (self.to_pitch + dy * part / self.far()).clamp(-0.45, 0.5)
            self.did_look = self.did_look or off > Float32(self.css(60))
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
        self.did_wheel = True
        if self.doll.into >= 0:
            return
        if self.doll.held:  # Out of the room altogether, or into the room the pointer is on.
            self.left_at = self.now
            self.to_near = 1
            if by > 1:
                self.leave()
            else:
                self.dive(self.pointed)
            return
        self.to_near = (self.to_near * by).clamp(0.4, 2.6)
        if self.to_near > 1.45:
            self.leave()
            return
        self.moving = True

    def up(mut self, stage: Stage, contact: Int, x: Float32, y: Float32, var record: Record):
        var n = self.hand(contact)
        if n < 0:
            return
        var i = self.find(self.hands[n].id)
        var off = abs(x - self.hands[n].began_x) + abs(y - self.hands[n].began_y)
        if self.hands[n].does == CONTENT and i >= 0:
            self.forward(stage, i, record^, x, y)
        if self.hands[n].does == SCRUB:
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
                    self.pressed = self.windows[i].id if self.windows[i].id >= STILLS else self.pressed
        elif self.hands[n].does == LIFT and i >= 0:
            self.hung[i].held = False
            self.settle(i, self.pointed if self.pointed >= 0 else self.windows[i].room)
        elif self.hands[n].does == RISES:
            self.late = (x, y)
            self.changed = True
        elif self.hands[n].does == MODEL:
            if i >= 0 and self.hung[i].held:
                self.let_go(n)
            else:
                var there = stage.modelled(self.eye, x, y)
                if there.to.kind == TO_ROOM:
                    if i >= 0:
                        self.first(i)
                    self.dive(there.to.room)
        elif self.hands[n].does == LEAF:
            if off < Float32(self.css(7)):
                # A picture pressed comes before the others; beside them, it is now again.
                var ago = self.moment(stage, x, y)
                if ago > 0:
                    self.past.pulled = 0 if ago == self.past.pulled else ago
                else:
                    self.past.open = 0
                    self.arrange()
        elif self.hands[n].does == PLUG:
            self.drop_cable(n, off < Float32(self.css(9)))
        elif self.hands[n].does == ROOM and self.out:
            self.to_climb = (self.to_climb + (y - self.hands[n].last_y) * 5 * self.out_scale / max(self.above, Float32(1))).clamp(0, 1)
        else:
            self.let_go(n)
        _ = self.hands.pop(n)
        self.spread = 0
        self.moving = True

    def first(mut self, i: Int):
        """The window is the front one of its room; the keys stay where they are."""
        var id = self.windows[i].id
        if self.windows[i].room == self.room:
            self.focus(id, see=False)
            return
        for n in range(len(self.order)):
            if self.order[n] == id:
                _ = self.order.pop(n)
                break
        var at = len(self.order)
        for n in range(len(self.order)):
            if self.windows[self.find(self.order[n])].room == self.windows[i].room:
                at = n
                break
        self.order.insert(at, id)
        self.arrange()

    def nearest(self, stage: Stage, room: Int, x: Float32, y: Float32) -> Int:
        """The window of the room there that the ray of X, Y passes closest to; -1 none."""
        var found = -1
        var least: Float32 = 1e30
        var ray = stage.ray(self.eye, x, y)
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.room != room or not w.opened or w.walled or w.shelved:
                continue
            ref s = self.sheets[i]
            var at = s.at + self.cell(room) - self.cell(self.room) - self.eye.at
            var there = ray * (at[2] / ray[2]) - at
            var off = max(abs(there[0]) - Float32(s.width) * s.scale / 2, Float32(0)) + max(abs(there[1]) - Float32(s.height) * s.scale / 2, Float32(0))
            if off < least:
                least = off
                found = i
        return found

    def wheel_goes(self) -> Bool:
        """Whether the eye went nearer or farther here and the pointer has rested since: a window that came under it so does not take
        the wheel, or one could not go back the way one came."""
        return abs(self.pointer_x - self.wheel_at[0]) + abs(self.pointer_y - self.wheel_at[1]) < Float32(self.css(6))

    def scroll(mut self, stage: Stage, var record: Record, room: Bool):
        """Over a window the wheel is that window's, everywhere else it goes nearer and farther. ROOM: also over a window. One that turns on
        stays with what it began over, though something else comes under the pointer."""
        var goes_on = self.now - self.wheeled < WHEELS or self.wheel_goes()
        self.wheeled = self.now
        if self.out or self.gone_out > 0:
            if self.past.whole:
                self.past.back_to(self.past.ago + (self.past.reach() // 24 + 500) * (-1 if record.y < 0 else 1))
                self.moving = True
            elif self.out and self.gone_out == 1 and record.y < 0:
                var room = stage.room_at(self.eye, self.pointer_x, self.pointer_y)
                self.enter(room if room >= 0 else self.room)
            return
        if self.past.open != 0 and not room and not self.doll.held:
            self.past.pull(1 if record.y < 0 else -1)
            self.moving = True
            return
        if not goes_on:
            var i = stage.under(self.eye, self.pointer_x, self.pointer_y, self.sheets)[0]
            self.wheel_of = self.windows[i].id if i >= 0 and not self.windows[i].framed and not self.windows[i].shelved else UInt64(0)
        if self.wheel_of != 0 and self.find(self.wheel_of) >= 0 and not room and not self.doll.held:
            if self.wheel_of < STILLS:
                self.send(self.wheel_of, record^)
                self.did_scroll = True
            return
        if self.now - self.left_at < 900:
            return  # The wheel still turns that went in.
        if self.doll.held:
            var there = stage.modelled(self.eye, self.pointer_x, self.pointer_y)
            self.pointed = there.to.room if there.to.kind == TO_ROOM else self.room
        elif not room:
            self.wheel_at = (self.pointer_x, self.pointer_y)
        self.dolly(exp(Float32(record.y) / 1000 * (Float32(0.0012) if record.action == 0 else Float32(0.03))))

    def home(mut self):
        """The eye as it last looked in this room."""
        self.to_yaw = self.yaw + wrapped(self.looks[self.room] - self.yaw) if not self.out else Float32(0)
        self.to_pitch = 0
        self.to_near = 1
        self.before = 0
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

    def front_here(mut self, see: Bool = True):
        for id in self.order.copy():
            ref w = self.windows[self.find(id)]
            if w.room == self.room and not (w.shelved or w.walled) and id < STILLS:
                self.focus(id, see)
                self.arrange()
                return
        self.arrange()

    def shelve(mut self, id: UInt64):
        """The window small on the shelf, or from there to the front."""
        var i = self.find(id)
        if i < 0:
            return
        if self.windows[i].shelved:
            self.focus(id)
            return
        self.windows[i].shelved = True
        self.windows[i].walled = False
        self.windows[i].outside = False
        self.last(id)

    def straight(mut self):
        """The front window back among the others, unturned, and the eye before it. A picture on its wall stays: the window before it comes."""
        var i = self.find(self.focused())
        if i >= 0 and self.windows[i].framed and self.windows[i].walled and not self.windows[i].outside:
            self.last(self.windows[i].id)
            i = self.find(self.focused())
        if i >= 0:
            self.windows[i].free()
            self.windows[i].twist = Turn.none()
            self.arrange()
            self.look_at(i, straight=True)

    def front(mut self, n: Int):
        """The Nth window that opened."""
        if 0 < n <= len(self.windows):
            self.focus(self.windows[n - 1].id)

    def next(mut self):
        # One put away stays there.
        for n in reversed(range(1, len(self.order))):
            ref w = self.windows[self.find(self.order[n])]
            if w.room == self.room and not w.shelved:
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
        var by = Float32(height) / Float32(self.height)
        var other = (height > width) != self.tall() or self.scale == 0
        var small = min(width, height) * 1000 < SMALL * Int(scale)
        self.held = self.held or (self.scale == 0 and small and scale >= 2000)
        self.width = width
        self.height = height
        self.scale = scale
        self.columns = 2 if self.tall() else 3
        self.floors = ROOMS // self.columns
        self.fingers = self.held or small
        for i in range(len(self.windows)):
            var size = self.asked(self.windows[i].alone)
            if self.sheets[i].strip != self.strip():
                self.sheets[i].strip = self.strip()
                self.sheets[i].stale = True
                self.windows[i].relabel = True
                self.windows[i].top = 0
                self.windows[i].bottom = self.sheets[i].height
            self.fit(i)
            ref w = self.windows[i]
            w.pull_x = 0
            w.pull_y = 0
            w.rise *= by
            w.kept_rise *= by
            if w.large:
                self.fill_screen(i)
            elif w.fill and w.id != 0:
                w.answered = True
                if other:
                    self.ask(i, size[0], size[1])
                else:
                    self.ask(i, Int(Float32(self.sheets[i].width) * by), Int(Float32(self.sheets[i].height) * by))
            else:
                w.size *= by
        if other:
            for room in range(ROOMS):
                self.tidy(room)
        self.arrange()

    def ask(mut self, i: Int, width: Int, height: Int):
        """The program is asked for a picture of that size; one that never answers is drawn larger or smaller instead."""
        ref w = self.windows[i]
        w.want_w = width.clamp(160, 8192)
        w.want_h = height.clamp(100, 8192)
        w.fixed = w.fixed or not w.fill
        if w.fixed:
            self.zoom(i)
        elif self.now - w.asked_at > 40 or w.answered:
            self.ask_now(i)
        self.moving = True

    def ask_now(mut self, i: Int):
        ref w = self.windows[i]
        w.sent_w = w.want_w
        w.sent_h = w.want_h
        w.asked_at = self.now
        w.answered = False
        self.send(w.id, Record.of_resize(w.want_w, w.want_h, self.letters()))

    def letters(self) -> UInt32:
        """The screen's scale as programs are told it, by which they draw their text."""
        return UInt32(max(Int(self.scale), 1000) * self.text // 100)

    def zoom(mut self, i: Int):
        ref w = self.windows[i]
        var before = w.size
        w.size = max(min(Float32(w.want_w) / Float32(self.sheets[i].width), Float32(w.want_h) / Float32(self.sheets[i].height)), Float32(0.1))
        self.grow(i, Float32(self.sheets[i].width) * (w.size - before), Float32(self.sheets[i].height) * (w.size - before))

    def grow(mut self, i: Int, wide: Float32, high: Float32):
        """The window is so much larger, on the side it is pulled at."""
        ref w = self.windows[i]
        w.angle += Float32(w.pull_x) * wide / 2 / self.far()
        w.rise += Float32(w.pull_y) * high / 2

    def answers(mut self) -> Bool:
        """The sizes asked for but not sent yet; whether any is waited for."""
        var waits = False
        for i in range(len(self.windows)):
            ref w = self.windows[i]
            if w.want_w == 0 or w.fixed:
                continue
            if w.answered or self.now - w.asked_at > 700:
                if not w.answered:
                    w.fixed = True  # It takes no size but its own.
                    self.zoom(i)
                    self.arrange()
                elif w.want_w != w.sent_w or w.want_h != w.sent_h:
                    self.ask_now(i)
                else:
                    w.want_w = 0
                    continue
            waits = True
        return waits

    def seen_of(self, i: Int) -> Tuple[Float32, Float32]:
        """Where the window is told from the middle of what the eye will see, and half its width: angles."""
        ref w = self.windows[i]
        return (wrapped(w.angle + self.to_yaw), atan2(Float32(self.sheets[i].width) * w.size / 2, self.far()))

    def look_at(mut self, i: Int, straight: Bool = False):
        """The eye turns no farther than it has to for all of the window to be seen; STRAIGHT: until it is before the eye."""
        ref w = self.windows[i]
        if self.out:
            return
        if w.walled:
            self.before = w.id
            self.moving = True
            return
        self.before = 0
        if w.placed:
            return
        var there = self.seen_of(i)
        var most = atan2(Float32(self.width) / 2, self.far()) * 0.985
        if straight or w.large or there[1] >= most or self.tall():
            self.to_yaw = self.yaw + wrapped(-w.angle - self.yaw)
            self.to_pitch = 0
            self.to_near = 1
        elif abs(there[0]) + there[1] > most:
            self.to_yaw -= (abs(there[0]) + there[1] - most) * (Float32(1) if there[0] > 0 else Float32(-1))
        self.moving = True

    def look_at_both(mut self, i: Int, j: Int) -> Bool:
        """The eye between two windows, where both can be seen at once."""
        if i < 0 or self.tall() or self.windows[i].room != self.room or self.windows[i].walled or self.windows[i].placed:
            return False
        var a = self.seen_of(i)
        var b = self.seen_of(j)
        var left = min(a[0] - a[1], b[0] - b[1])
        var right = max(a[0] + a[1], b[0] + b[1])
        if right - left > 2.1 * atan2(Float32(self.width) / 2, self.far()):
            return False
        self.to_yaw -= (left + right) / 2
        self.to_pitch = 0
        self.to_near = 1
        self.moving = True
        return True

    def looked_past(self, i: Int) -> Bool:
        """Whether so much of the window is out of sight that a press on it is a wish to see it."""
        var there = self.seen_of(i)
        return abs(there[0]) + there[1] * 0.5 > atan2(Float32(self.width) / 2, self.far()) or self.tall()

    def dome(mut self, room: Int):
        """The room's windows about the seat, each in the direction it was put in. The one last used is the nearest, moved along the
        eye's own ray, so that it comes before the others and does not seem to move; and one that would reach into the floor
        is so near that it doesn't."""
        var h = Float32(self.height)
        var far = self.far()
        var ids = List[Int]()  # The front one last.
        for id in reversed(self.order):
            var i = self.find(id)
            ref w = self.windows[i]
            if w.room == room and w.opened and not (w.walled or w.shelved or w.placed) and w.tall == 0:
                ids.append(i)
        for n in reversed(range(len(ids))):  # The front one has the first choice.
            if not self.windows[ids[n]].has_place:
                self.give_place(ids[n])
            self.fit_strip(ids[n])
        for n in range(len(ids)):
            var i = ids[n]
            ref s = self.sheets[i]
            ref w = self.windows[i]
            var tall = Float32(s.height) * w.size / 2
            # A finger reaches all of the title: no part of it is over an upright screen's edge.
            var top = h * 0.495 - Float32(s.strip) * w.size if self.tall() else h * 0.62
            w.rise = w.rise.clamp(-h * 0.5 - tall + Float32(self.bar()), top - tall)
            var near: Float32 = 0.97
            if w.rise - tall < 0:
                near = min(near, (self.floor_there() + h * 0.004) / (w.rise - tall))
            var half = atan2(Float32(s.width) * w.size / 2, far)
            for m in range(n):  # Before those it covers, also where its edge is farther than its middle and theirs is nearer.
                ref other = self.windows[ids[m]]
                var apart = abs(wrapped(w.angle - other.angle))
                var other_half = atan2(Float32(self.sheets[ids[m]].width) * other.size / 2, far)
                var reach = min(half, apart + other_half)
                if apart < half + other_half:
                    near = min(near, other.near * min(cos(reach) / cos(apart - reach), Float32(1)) - 0.02)
            near = max(near, Float32(0.3))
            w.near = near
            w.to_scale = w.size * near
            var turn = Turn.of(-w.angle, 0)
            var at = vec(sin(w.angle) * far * near, w.rise * near, far - cos(w.angle) * far * near)
            if w.size == 1:  # Its pixels on the screen's, when the eye is straight before it.
                var x = Float32((self.width + s.width) % 2) / 2
                var y = floor(w.rise) + Float32((self.height + s.height) % 2) / 2
                at[1] = y * near
                at += turn.of_vec(vec(x * near, 0, 0))
            self.place(i, at, turn * w.twist)
        if self.tall() and self.past.open != 0:  # One whose past is open has the room to itself.
            for i in ids:
                if self.windows[i].id != self.past.open:
                    self.hung[i].home += vec(0, 0, far * 1.6)

    def fit_strip(mut self, i: Int):
        """The title as high on the screen as every other, however much smaller the picture under it is shown."""
        var strip = Int(Float32(self.strip()) / self.windows[i].size)
        if abs(strip - self.sheets[i].strip) * 12 < strip:
            return
        self.sheets[i].strip = strip
        self.sheets[i].stale = True
        self.windows[i].relabel = True
        self.windows[i].top = 0
        self.windows[i].bottom = self.sheets[i].height

    def size_of(self, i: Int) -> Tuple[Int, Int]:
        """The window's size, the one it has been asked to take where it has not answered yet."""
        ref w = self.windows[i]
        if w.sent_w > 0 and not w.answered and not w.fixed:
            return (w.sent_w, w.sent_h)
        return (self.sheets[i].width, self.sheets[i].height)

    def levels(self, i: Int) -> List[Float32]:
        """How high a window may be hung by the room itself: in the middle, or on an upright screen one over the other."""
        var h = Float32(self.height)
        ref s = self.sheets[i]
        var low = -h / 2 + Float32(self.bar())
        if not self.tall():
            return [Float32(low + h / 2 - Float32(s.strip) * self.windows[i].size) / 2]
        var middle = low + (h / 2 - low) * 0.5
        var own = Float32(s.height) * self.windows[i].size / 2
        return [middle + h * 0.008 + own, middle - h * 0.008 - own - Float32(s.strip) * self.windows[i].size]

    def give_place(mut self, i: Int):
        """In the eye's room before the eye, and those that hang there move aside; else the first free place from where it looked last."""
        self.windows[i].size = self.windows[i].scale
        if self.tall():
            var part = (Float32(self.height - self.bar()) * 0.484) / Float32(self.size_of(i)[1] + self.strip())
            self.windows[i].size = min(self.windows[i].size, part)
        var room = self.windows[i].room
        var middle = -(self.to_yaw if room == self.room and not self.out else self.looks[room])
        var levels = self.levels(i)
        if self.windows[i].wish.hung:
            self.windows[i].wish.hung = False
            self.windows[i].angle = self.windows[i].wish.angle
            self.windows[i].rise = levels[0]
            for level in levels:
                if abs(level - self.windows[i].wish.rise) < abs(self.windows[i].rise - self.windows[i].wish.rise):
                    self.windows[i].rise = level
            self.windows[i].has_place = True
            if not self.windows[i].wish.waits and not self.tall():  # It may be larger than what hung there.
                self.make_way(i, 1)
                self.make_way(i, -1)
            return
        var asked = not self.windows[i].wish.waits  # Now, by somebody: before the eye, whatever hangs there.
        if room == self.room and not self.out and not self.tall() and (self.due[room] == 0 or asked) and not (asked and self.windows[i].wish.typed):
            self.windows[i].angle = middle
            self.windows[i].rise = levels[0]
            self.windows[i].has_place = True
            self.make_way(i, 1)
            self.make_way(i, -1)
            return
        for step in range(158):
            for side in range(2 if step > 0 else 1):
                for level in levels:
                    var angle = wrapped(middle + Float32(step) * 0.02 * (Float32(1) if side == 0 else Float32(-1)))
                    if self.is_free(i, angle, level):
                        self.windows[i].angle = angle
                        self.windows[i].rise = level
                        self.windows[i].has_place = True
                        return
        self.windows[i].angle = middle
        self.windows[i].rise = levels[0]
        self.windows[i].has_place = True

    def half_of(self, i: Int) -> Float32:
        return Float32(self.size_of(i)[0]) * self.windows[i].size / 2 / self.far() + 0.0125

    def beyond(self, room: Int, middle: Float32, side: Float32, but: Int = -1) -> List[Int]:
        """What the room has hung at one side of an angle, the nearest first."""
        var ids = List[Int]()
        for n in range(len(self.windows)):
            ref w = self.windows[n]
            if n == but or w.room != room or not w.has_place or w.walled or w.shelved or w.placed or w.large or not w.opened:
                continue
            var off = wrapped(w.angle - middle) * side
            if off < 0 or (off == 0 and side < 0):
                continue
            var at = 0
            while at < len(ids) and wrapped(self.windows[ids[at]].angle - middle) * side < off:
                at += 1
            ids.insert(at, n)
        return ids^

    def close_up(mut self, i: Int, middle: Float32, half: Float32):
        """Where a window hung, HALF as wide to each side of MIDDLE, no hole stays: the next one, I, and what hangs beside it come back, as
        they had made way."""
        var side = Float32(1) if wrapped(self.windows[i].angle - middle) > 0 else Float32(-1)
        var edge = half
        for n in self.beyond(self.windows[i].room, middle, side):
            var off = wrapped(self.windows[n].angle - middle) * side
            var own = self.half_of(n)
            if off - own > edge + 0.05:  # It hung by itself.
                break
            edge = off + own
            self.windows[n].angle = wrapped(self.windows[n].angle - side * 2 * half)

    def make_way(mut self, i: Int, side: Float32):
        """What hangs before the window at one side of its middle moves aside, and what is in the way of that."""
        var middle = self.windows[i].angle
        var taken = self.half_of(i)  # So far from the middle.
        for n in self.beyond(self.windows[i].room, middle, side, i):
            var half = self.half_of(n)
            if wrapped(self.windows[n].angle - middle) * side >= taken + half:
                continue
            self.windows[n].angle = wrapped(middle + side * min(taken + half, Float32(pi) - 0.01))
            taken += 2 * half

    def is_free(self, i: Int, angle: Float32, rise: Float32) -> Bool:
        var own = self.size_of(i)
        for n in range(len(self.windows)):
            ref w = self.windows[n]
            if n == i or w.room != self.windows[i].room or not w.has_place or w.walled or w.shelved or w.placed or not w.opened:
                continue
            var other = self.size_of(n)
            var wide = (Float32(own[0]) * self.windows[i].size + Float32(other[0]) * w.size) / 2 / self.far() + 0.025
            var high = (Float32(own[1]) * self.windows[i].size + Float32(other[1]) * w.size) / 2 + Float32(self.strip())
            if abs(wrapped(angle - w.angle)) < wide and abs(rise - w.rise) < high:
                return False
        return True

    def tidy(mut self, room: Int):
        """All of the room side by side again: the one last used before the seat, one at each side so far in that it is seen, the
        rest farther round."""
        var ids = List[Int]()
        for id in self.order:
            ref w = self.windows[self.find(id)]
            if w.room == room and w.opened and not (w.walled or w.shelved) and w.tall == 0:
                ids.append(self.find(id))
        for i in ids:
            if self.windows[i].large:
                self.enlarge(i)
            self.windows[i].placed = False
            self.windows[i].has_place = False
            self.windows[i].twist = Turn.none()
        self.looks[room] = 0
        if room == self.room and not self.out:
            self.home()
            self.to_yaw = self.yaw + wrapped(-self.yaw)
        if not self.tall() and len(ids) > 0:
            var far = self.far()
            var half: Float32 = 0
            for n in range(min(len(ids), 3)):
                ref w = self.windows[ids[n]]
                w.size = w.scale
                w.rise = self.levels(ids[n])[0]
                w.has_place = True
                var own = Float32(self.size_of(ids[n])[0]) * w.size / 2 / far
                if n == 0:
                    half = own
                    w.angle = 0
                    continue
                var most = atan2(Float32(self.width) / 2, far) * 1.06
                var fits = ((most - half - 0.02) / 2 / own).clamp(0.7, 1)
                w.size *= fits
                w.rise = self.levels(ids[n])[0]
                w.angle = (half + 0.02 + own * fits) * (Float32(1) if n == 1 else Float32(-1))
        self.arrange()

    def enlarge(mut self, i: Int):
        """The window as large as the screen, or as it was."""
        if not self.windows[i].has_place:
            self.give_place(i)
        ref w = self.windows[i]
        w.pull_x = 0
        w.pull_y = 0
        w.twist = Turn.none()
        w.placed = False
        w.walled = False
        w.outside = False
        w.shelved = False
        if w.large:
            w.large = False
            w.angle = w.kept_angle
            w.rise = w.kept_rise
            w.size = w.kept_size
            if not w.fixed:
                self.ask(i, w.kept_w, w.kept_h)
            self.arrange()
            return
        w.large = True
        w.kept_angle = w.angle
        w.kept_rise = w.rise
        w.kept_size = w.size
        w.kept_w = self.sheets[i].width
        w.kept_h = self.sheets[i].height
        self.fill_screen(i)
        self.look_at(i, straight=True)
        self.arrange()

    def fill_screen(mut self, i: Int):
        var gap = self.height // 160
        ref s = self.sheets[i]
        var wide = self.width - 2 * gap
        var high = self.height - self.bar() - s.strip - 2 * gap
        self.windows[i].rise = (Float32(self.bar()) - Float32(s.strip)) / 2
        if self.windows[i].fixed:
            self.windows[i].want_w = wide
            self.windows[i].want_h = high
            self.zoom(i)
        else:
            self.windows[i].size = 1
            self.ask(i, wide, high)

    def grabbed(self) -> Bool:
        """Whether a hand has the room itself."""
        for hand in self.hands:
            if hand.does == ROOM:
                return True
        return False

    def ray(self, x: Float32, y: Float32) -> Vec:
        """The direction the eye sees the screen's X, Y in (as `Stage.ray`)."""
        return unit(self.eye.turn.of_vec(vec(x - Float32(self.width) / 2 - self.eye.across, Float32(self.height) / 2 - y - self.eye.rise, -self.far())))

    def onto(self, sheet: Sheet, x: Float32, y: Float32) -> Tuple[Float32, Float32]:
        """The screen's X, Y on the SHEET's plane, in its picture's pixels from its middle, y up; past its edges, too."""
        var out = self.ray(x, y)
        var face = sheet.turn.of_vec(vec(0, 0, 1))
        var toward = dot(out, face)
        if abs(toward) < 1e-3:
            return (Float32(0), Float32(0))
        var at = sheet.turn.back().of_vec(self.eye.at + out * (dot(sheet.at - self.eye.at, face) / toward) - sheet.at) * (1 / sheet.scale)
        return (at[0], at[1])

    def grip(self, stage: Stage, x: Float32, y: Float32) -> Grip:
        """The edge of a window that the pointer is on, a few pixels to both sides of it."""
        var near = Float32(self.css(6))
        var under = stage.under(self.eye, x, y, self.sheets)
        for turn in range(2):
            for id in self.order:
                var i = self.find(id)
                ref w = self.windows[i]
                if w.room != self.room or w.shelved or w.framed or w.large or w.tall > 0 or not w.opened or (turn == 0) != (under[0] == i):
                    continue
                if under[0] >= 0 and under[0] != i:
                    break
                ref s = self.sheets[i]
                var at = self.onto(s, x, y)
                var slack = near / max(w.size, Float32(0.2))
                var inner = slack * 0.5
                var right = at[0] - Float32(s.width) / 2
                var left = -at[0] - Float32(s.width) / 2
                var top = at[1] - Float32(s.height) / 2 - Float32(s.strip)
                var low = -at[1] - Float32(s.height) / 2
                if max(max(right, left), max(top, low)) > slack:
                    continue
                var corner = slack * 2.5
                var ex = 1 if right > -inner else (-1 if left > -inner else 0)
                var ey = 1 if top > -inner else (-1 if low > -inner else 0)
                if ey != 0 and ex == 0:
                    ex = 1 if right > -corner else (-1 if left > -corner else 0)
                if ex != 0 and ey == 0:
                    ey = 1 if top > -corner else (-1 if low > -corner else 0)
                if ex != 0 or ey != 0:
                    return Grip(id, ex, ey)
        return Grip(0, 0, 0)

    def part_at(self, i: Int, at: Tuple[Float32, Float32]) -> Int:
        """What of a window is at the point of it: its content, its title, or one of the title's marks."""
        ref s = self.sheets[i]
        if at[1] <= Float32(s.height) / 2:
            return IN_CONTENT
        var from_right = Int((Float32(s.width) / 2 - at[0]) / (Float32(s.strip) * MARK))
        return IN_CLOSE if from_right == 0 else (IN_LARGE if from_right == 1 else (IN_SMALL if from_right == 2 else IN_TITLE))

    def plug_at(self, stage: Stage, x: Float32, y: Float32) -> Tuple[UInt64, Bool]:
        """The window whose socket is there, and whether it is the one its output comes out of; 0 none."""
        var found = UInt64(0)
        var out = False
        var near = Float32(self.css(Float32(26) if self.held else Float32(14)))
        var hit = stage.under(self.eye, x, y, self.sheets)
        for end in self.cables.ends:
            var i = self.find(end.id)
            if i < 0 or not self.plugged(i):
                continue
            for side in range(2):
                if not (end.pours if side == 0 else end.takes):
                    continue
                var there = stage.on_screen(socket(self.sheets[i], side == 0))
                var away = sqrt((there[0] - x) * (there[0] - x) + (there[1] - y) * (there[1] - y))
                if there[2] > 0 and away < near and (hit[0] < 0 or hit[0] == i or hit[1].far > there[2] * 0.99):
                    near = away
                    found = end.id
                    out = side == 0
        for rope in self.cables.ropes:  # And a loose one's plug.
            var i = self.find(rope.from_)
            if self.cables.loose(rope) and i >= 0 and self.plugged(i):
                var there = stage.on_screen(rope.at[len(rope.at) - 1])
                var away = sqrt((there[0] - x) * (there[0] - x) + (there[1] - y) * (there[1] - y))
                if there[2] > 0 and away < near * 1.4:
                    near = away
                    found = rope.from_
                    out = True
        return (found, out)

    def plugged(self, i: Int) -> Bool:
        """Whether the window hangs so that its sockets are seen."""
        ref w = self.windows[i]
        return w.room == self.room and w.opened and not w.shelved and not w.framed and not self.out and self.gone_out == 0 and self.sheets[i].seen > 0.4

    def pull_cable(mut self, id: UInt64, pours: Bool, contact: Int, x: Float32, y: Float32):
        """A hand takes the cable that comes out of the window, or the one that is in it: that is pulled out."""
        var from_ = id
        var moved: UInt64 = 0
        if not pours:
            var n = self.cables.of(self.cables.ends[self.cables.end(id)].source)
            if n < 0:
                return
            from_ = self.cables.ends[n].id
            moved = id
            try:
                self.cables.plug(0, id)
            except:
                pass
            for n in reversed(range(len(self.cables.ropes))):
                if self.cables.ropes[n].to == id:
                    self.cables.ropes[n].to = 0
        self.cables.pulled = from_
        var hand = Hand(contact, PLUG, from_, x, y, 0, self.now)
        hand.wide = 0 if moved == 0 else 1  # It was plugged somewhere: let go in the air it is only pulled out.
        var i = self.find(from_)
        hand.far = length(socket(self.sheets[i], True) - self.eye.at)
        self.cables.hand = self.eye.at + self.ray(x, y) * hand.far
        self.hands.append(hand^)
        self.moving = True

    def lead_cable(mut self, stage: Stage, n: Int):
        """The cable's end follows the hand; near a window that reads it jumps to where it goes in."""
        var x = self.hands[n].x
        var y = self.hands[n].y
        self.cables.hand = self.eye.at + self.ray(x, y) * self.hands[n].far
        var under = stage.under(self.eye, x, y, self.sheets)
        self.cables.over = 0
        var i = under[0]
        if i >= 0 and self.windows[i].id != 0:
            var end = self.cables.end(self.windows[i].id)
            if end >= 0 and self.cables.ends[end].takes and not self.cables.feeds(self.windows[i].id, self.cables.pulled):
                self.cables.over = self.windows[i].id
                self.cables.hand = socket(self.sheets[i], False)
            elif self.windows[i].id != self.cables.pulled:
                self.cables.hand = self.eye.at + self.ray(x, y) * (under[1].far * 0.94)

    def drop_cable(mut self, n: Int, pressed: Bool):
        """The end is let go: in a window that reads, or in the air, where a box opens for it."""
        var from_ = self.cables.pulled
        var into = self.cables.over
        self.cables.pulled = 0
        self.cables.over = 0
        self.cables.did_plug = True
        if self.find(from_) < 0:
            return
        if into != 0 and not pressed:
            try:
                self.cables.plug(from_, into)
                var r = self.cables.rope(from_, 0)
                if r >= 0:
                    self.cables.ropes[r].to = into
                    self.cables.ropes[r].flow = 1
            except:
                pass
        elif self.hands[n].wide == 0:
            self.box_for(from_, not pressed, self.hands[n].x, self.hands[n].y)

    def box_for(mut self, from_: UInt64, there: Bool, x: Float32, y: Float32):
        """A box for what comes out of the window, THERE where the hand let go, else beside the others."""
        var end = self.cables.end(from_)
        if end < 0 or not self.cables.ends[end].pours:
            return
        var wish = Wish(self.room, String("box --from ", self.cables.ends[end].number))
        wish.source = from_
        ref source = self.windows[self.find(from_)]
        if there or not (self.tall() or source.walled or source.placed or source.large):
            var h = Float32(self.height)
            wish.given = True
            wish.wide = min(Float32(0.62), Float32(self.width) / h * 0.92)
            wish.high = 0.52
            # On its source's right, so that the cable does not cross a window; where it was let go farther off, there.
            var half = atan2(wish.wide * h / 2, self.far())
            var beside = self.seen_of(self.find(from_))[1] + half + 0.07
            wish.angle = source.angle + beside
            wish.rise = source.rise / h
            if there:
                var ray = self.ray(x, y)
                var let_go = wrapped(atan2(ray[0], -ray[2]) - source.angle)
                if let_go < 0 or let_go + half > beside + 0.25 or self.tall():
                    wish.angle = source.angle + let_go + (half if not self.tall() else Float32(0))
                wish.rise = (ray[1] / max(sqrt(ray[0] * ray[0] + ray[2] * ray[2]), Float32(0.01)) * self.far() / h).clamp(-0.13, 0.3)  # All of it above the bar.
        self.ask(wish^)

    def step_cables(mut self, dt: Float32) -> Bool:
        """The ropes there are to be, and a step of each."""
        var moves = False
        ref all = self.cables
        for n in reversed(range(len(all.ropes))):
            var to = all.end(all.ropes[n].to)
            var from_ = self.find(all.ropes[n].from_)
            var hangs = all.ropes[n].to == 0 and (all.pulled == all.ropes[n].from_ or (from_ >= 0 and self.plugged(from_) and not all.read(all.ropes[n].from_)))
            if not hangs and (to < 0 or all.of(all.ends[to].source) != all.end(all.ropes[n].from_)):
                if to < 0 or self.now - all.looked > 0 and all.ropes[n].flow < 0.1:
                    _ = all.ropes.pop(n)
        for n in range(len(all.ends)):
            var source = all.of(all.ends[n].source)
            if source >= 0 and all.pulled != all.ends[source].id and all.rope(all.ends[source].id, all.ends[n].id) < 0:
                var a = self.find(all.ends[source].id)
                var b = self.find(all.ends[n].id)
                var loose = all.rope(all.ends[source].id, 0)
                if loose >= 0 and b >= 0:
                    all.ropes[loose].to = all.ends[n].id
                elif a >= 0 and b >= 0 and self.sheets[b].seen > 0.4:
                    all.ropes.append(Rope(all.ends[source].id, all.ends[n].id, socket(self.sheets[a], True), socket(self.sheets[b], False)))
        if all.pulled != 0 and all.rope(all.pulled, 0) < 0:
            var a = self.find(all.pulled)
            all.ropes.append(Rope(all.pulled, 0, socket(self.sheets[a], True), all.hand))
        var h = Float32(self.height)
        # What goes nowhere yet hangs out of its window, to be taken.
        for end in all.ends:
            var i = self.find(end.id)
            if end.pours and i >= 0 and self.plugged(i) and not all.read(end.id) and all.rope(end.id, 0) < 0:
                var at = socket(self.sheets[i], True)
                all.ropes.append(Rope(end.id, 0, at, at + leaves(self.sheets[i], True) * (h * 0.2)))
        for n in range(len(all.ropes)):
            var a = self.find(all.ropes[n].from_)
            var b = self.find(all.ropes[n].to) if all.ropes[n].to != 0 else (self.find(all.over) if all.over != 0 else -1)
            if a < 0 or self.windows[a].room != self.room or (all.ropes[n].to != 0 and b < 0):
                continue
            var to = socket(self.sheets[b], False) if b >= 0 else all.hand
            var way = leaves(self.sheets[b], False) if b >= 0 else vec(0, 0, 0)
            moves = all.ropes[n].step(socket(self.sheets[a], True), leaves(self.sheets[a], True), to, way, h, self.floor(), dt, all.loose(all.ropes[n])) or moves
        return moves

    def strands(self) -> List[Strand]:
        """The cables and the sockets as they are drawn."""
        var into = List[Strand]()
        if self.out or self.gone_out > 0 or self.trip > 0:
            return into^
        var h = Float32(self.height)
        for rope in self.cables.ropes:
            var a = self.find(rope.from_)
            if a >= 0 and self.windows[a].room == self.room and self.plugged(a) and (rope.to == 0 or (self.find(rope.to) >= 0 and self.plugged(self.find(rope.to)))):
                rope.strands(into, h, self.cables.hovered[0] == rope.from_ or (rope.to == 0 and not self.cables.loose(rope)))
                if self.cables.loose(rope):  # Its plug.
                    var last = len(rope.at) - 1
                    var plug = Strand(h * 0.0095, False)
                    plug.points.append(rope.at[last - 1] + (rope.at[last] - rope.at[last - 1]) * 0.4)
                    plug.points.append(rope.at[last])
                    plug.lit = 1 if self.cables.hovered[0] == rope.from_ else Float32(0.6)
                    into.append(plug^)
        for end in self.cables.ends:
            var i = self.find(end.id)
            if i < 0 or not self.plugged(i):
                continue
            for side in range(2):
                if not (end.pours if side == 0 else end.takes):
                    continue
                var one = Strand(h * (Float32(0.017) if self.held else Float32(0.0115)), True)
                var at = socket(self.sheets[i], side == 0)
                one.points.append(at)
                one.points.append(at + self.sheets[i].turn.of_vec(vec(0, 0, 1)))
                var wanted = side == 1 and self.cables.pulled != 0 and not self.cables.feeds(end.id, self.cables.pulled)
                one.lit = 1 if (self.cables.hovered[0] == end.id and self.cables.hovered[1] == (side == 0)) or self.cables.over == end.id else (Float32(0.45) if wanted else Float32(0))
                into.append(one^)
        return into^

    def carry(mut self, n: Int):
        """The window a hand carries, under it: always turned to the eye, at the distance it was taken at."""
        var i = self.find(self.hands[n].id)
        if i < 0 or not self.hung[i].held:
            return
        self.hung[i].pull = self.eye.at + self.ray(self.hands[n].x, self.hands[n].y) * self.hands[n].far
        if self.windows[i].framed:
            return
        var to = self.hung[i].pull - Turn.of(-self.windows[i].angle, 0).of_vec(self.hung[i].by) - vec(0, 0, self.far())
        var out = max(sqrt(to[0] * to[0] + to[2] * to[2]), Float32(1))
        self.windows[i].angle = atan2(to[0], -to[2])
        self.windows[i].rise = to[1] * self.far() / out
        self.windows[i].placed = False
        self.windows[i].walled = False
        self.windows[i].outside = False
        self.windows[i].has_place = True
        self.hung[i].home_turn = Turn.of(-self.windows[i].angle, 0) * self.windows[i].twist

    def lift(mut self, n: Int):
        """The window whose title was pressed leaves its place with the hand; one as large as the screen is first as it was."""
        var i = self.find(self.hands[n].id)
        var x = self.hands[n].hold_x
        var y = self.hands[n].hold_y
        self.struck = 0
        if self.windows[i].large:
            var wide = Float32(self.sheets[i].width) * self.sheets[i].scale
            self.enlarge(i)
            var after = Float32(self.windows[i].kept_w) * self.windows[i].size * self.windows[i].near
            x *= after / wide
            y = Float32(self.windows[i].kept_h) * self.windows[i].size * self.windows[i].near / 2 + Float32(self.sheets[i].strip) / 2
        self.hands[n].does = CARRY
        self.before = 0
        ref h = self.hung[i]
        h.held = True
        h.by = vec(x, y, 0)
        self.carry(n)

    def beside_of(self, x: Int, y: Int) -> UInt64:
        """The window next to the front one on that side (x 1 right, y 1 up); 0 none. To the sides it goes all round."""
        var i = self.find(self.focused())
        var found: UInt64 = 0
        var least: Float32 = 1e30
        for id in self.mine():
            var n = self.find(id)
            ref w = self.windows[n]
            if n == i or w.walled or w.shelved or w.tall > 0 or not w.has_place or i < 0:
                continue
            var across = wrapped(w.angle - self.windows[i].angle)
            var up = (w.rise - self.windows[i].rise) / self.far()
            var along = across * Float32(x) + up * Float32(y)
            if x != 0 and along <= 0.01 and abs(up) < 0.1:
                along += 2 * pi
            var off = abs(up) if x != 0 else abs(across)
            if along > 0.01 and along + off * 2 < least:
                least = along + off * 2
                found = id
        return found

    def lettered(mut self, percent: Int):
        """The programs' text at so many hundredths of its size."""
        self.text = percent.clamp(60, 250)
        for i in range(len(self.windows)):
            if self.windows[i].id != 0:
                self.send(self.windows[i].id, Record.of_resize(self.sheets[i].width, self.sheets[i].height, self.letters()))
