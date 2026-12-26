"""The cables between the windows. Which there are is not the room's: a program that puts something out, and one that reads it, say so in
/tmp/cable (apps/cable.h). Here is where they are plugged in, how they hang, and the hand that pulls one."""

from std.math import sqrt
from std.os.path import exists

from space import Vec, dot, length, unit, vec
from stage import Sheet, Strand

comptime HOME = "/tmp/cable/"
comptime KNOTS = 15  # Points a rope is moved by, and
comptime FINE = 3  # so many pieces between two of them are drawn.


struct End(Copyable, Movable):
    """A window whose program knows cables."""

    var number: Int  # Its box's,
    var id: UInt64  # and the window's.
    var pours: Bool  # It puts something out,
    var takes: Bool  # and reads something:
    var source: Int  # what this box puts out, 0 nothing.
    var bytes: Int  # What has come in, or gone out where nothing comes in.
    var run: Int

    def __init__(out self, number: Int, id: UInt64):
        self.number = number
        self.id = id
        self.pours = False
        self.takes = False
        self.source = 0
        self.bytes = 0
        self.run = 0

    def look(mut self) -> Bool:
        """What it says of itself; whether anything of it is new."""
        var source = 0
        var takes = False
        try:
            with open(String(HOME, self.number, "/line"), "r") as f:
                source = Int(f.read().splitlines()[0])
                takes = True
        except:
            pass
        var run = 0
        var bytes = 0
        try:
            with open(String(HOME, self.number, "/run"), "r") as f:
                var words = f.read().split(" ", 5)
                run = Int(words[0])
                bytes = Int(words[3]) + Int(words[4])
        except:
            pass
        var new = source != self.source or takes != self.takes or run != self.run or bytes != self.bytes
        self.source = source
        self.takes = takes
        self.pours = run > 0
        self.run = run
        self.bytes = bytes
        return new


struct Rope(Copyable, Movable):
    var from_: UInt64  # The window it comes out of,
    var to: UInt64  # and the one it goes into; 0: a hand holds it, or it hangs loose.
    var at: List[Vec]
    var before: List[Vec]
    var bytes: Int
    var flow: Float32  # How brightly what runs through it shines, and how far it has come.
    var phase: Float32

    def __init__(out self, from_: UInt64, to: UInt64, a: Vec, b: Vec):
        self.from_ = from_
        self.to = to
        self.at = List[Vec]()
        for n in range(KNOTS):
            self.at.append(a + (b - a) * (Float32(n) / Float32(KNOTS - 1)))
        self.before = self.at.copy()
        self.bytes = 0
        self.flow = 0
        self.phase = 0

    def step(mut self, a: Vec, way_a: Vec, b: Vec, way_b: Vec, h: Float32, floor: Float32, dt: Float32, loose: Bool) -> Bool:
        """A step on, its ends at A and B, where it leaves the windows along WAY_A and WAY_B, or LOOSE at B; whether it still moves."""
        comptime STEPS = 4
        comptime TURNS = 14
        var last = KNOTS - 1
        var piece = (h * 0.26 if loose else length(b - a) * 1.10 + h * 0.10) / Float32(last)
        var free = last + 1 if loose else last  # The knots before it are nobody's.
        var time = min(dt, Float32(0.033)) / Float32(STEPS)
        var most: Float32 = 0
        var were = self.at.copy()
        for _ in range(STEPS):
            for n in range(1, free):
                var speed = (self.at[n] - self.before[n]) * 0.982
                self.before[n] = self.at[n]
                self.at[n] = self.at[n] + speed + vec(0, -h * 3.4, 0) * (time * time)
            for _ in range(TURNS):
                self.at[0] = a
                self.at[1] = a + way_a * piece
                if not loose:
                    self.at[last] = b
                    self.at[last - 1] = b + way_b * piece
                for n in range(1, free - 1):
                    var way = self.at[n + 1] - self.at[n]
                    var size = max(length(way), Float32(0.001))
                    var pull = way * (0.5 * (size - piece) / size)
                    if n > 1:
                        self.at[n] = self.at[n] + pull
                    if n + 1 < free - 1 or loose:
                        self.at[n + 1] = self.at[n + 1] - pull
            for n in range(2, free if loose else last - 1):
                if self.at[n][1] < floor + h * 0.012:
                    self.at[n][1] = floor + h * 0.012
                    self.before[n] = self.at[n]
        for n in range(KNOTS):
            most = max(most, length(self.at[n] - were[n]))
        self.flow = max(self.flow - dt * 0.9, Float32(0))
        self.phase += dt * (0.5 + 1.2 * self.flow)
        return most > h * 0.00025 or self.flow > 0.01

    def strands(self, mut into: List[Strand], h: Float32, lit: Bool):
        """As pieces of a smooth line."""
        var fine = List[Vec]()
        for n in range(KNOTS - 1):
            var a = self.at[max(n - 1, 0)]
            var b = self.at[n]
            var c = self.at[n + 1]
            var d = self.at[min(n + 2, KNOTS - 1)]
            for i in range(FINE):
                var t = Float32(i) / Float32(FINE)
                fine.append((b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * (t * t) + (b * 3 - a - c * 3 + d) * (t * t * t)) * 0.5)
        fine.append(self.at[KNOTS - 1])
        var run: Float32 = 0
        var first = 0
        while first < len(fine) - 1:
            var after = min(first + 8, len(fine) - 1)
            var strand = Strand(h * 0.0042, False)
            strand.flow = self.flow
            strand.phase = self.phase
            strand.lit = 0.5 if lit else 0
            strand.run = run
            for n in range(first, after + 1):
                strand.points.append(fine[n])
                if n > first:
                    run += length(fine[n] - fine[n - 1])
            into.append(strand^)
            first = after


def socket(sheet: Sheet, pours: Bool) -> Vec:
    """Where a window's cable comes out, at the middle of its right edge, or goes in, at that of its left one."""
    var half = Float32(sheet.width) * sheet.scale / 2
    return sheet.at + sheet.turn.of_vec(vec(half if pours else -half, 0, 0))


def leaves(sheet: Sheet, pours: Bool) -> Vec:
    """The way a cable goes from there."""
    return unit(sheet.turn.of_vec(vec(Float32(1) if pours else Float32(-1), 0, 0.35)))


struct Cables(Movable):
    var ends: List[End]
    var ropes: List[Rope]
    var looked: Int  # ms
    var pulled: UInt64  # The window whose cable a hand has, 0 none; where the hand is,
    var hand: Vec
    var over: UInt64  # and the window it would go into there.
    var hovered: Tuple[UInt64, Bool]  # The socket the pointer is on.
    var next: Int  # The next box's number.
    var did_plug: Bool  # Somebody has pulled one: nothing need be said of it any more.

    def __init__(out self):
        self.ends = List[End]()
        self.ropes = List[Rope]()
        self.looked = 0
        self.pulled = 0
        self.hand = vec(0, 0, 0)
        self.over = 0
        self.hovered = (UInt64(0), False)
        self.next = 1
        self.did_plug = False

    def number(mut self) -> Int:
        while exists(String(HOME, self.next)):
            self.next += 1
        self.next += 1
        return self.next - 1

    def kept(self, number: Int, command: String) -> String:
        """The command that opens the window again as it is now: with its number, which others may read from, and a box with its line."""
        if number == 0:
            return command
        var text = String("CABLE=", number, " ", command)
        if not command.startswith("box"):
            return text
        try:
            with open(String(HOME, number, "/line"), "r") as f:
                var lines = f.read().split("\n", 1)
                text = String("CABLE=", number, " box --from ", Int(lines[0]))
                var line = String(lines[1].strip()) if len(lines) > 1 else String()
                if line:
                    text += " '" + line.replace("'", "'\\''") + "'"
        except:
            pass
        return text

    def given(mut self, mut command: String) -> Int:
        """The number that `kept` wrote before a command, taken off it; 0 none."""
        if not command.startswith("CABLE="):
            return 0
        var parts = command.split(" ", 1)
        var number = 0
        try:
            number = Int(parts[0][byte=6:])
        except:
            return 0
        var rest = String(parts[1]) if len(parts) > 1 else String()
        command = rest^
        self.next = max(self.next, number + 1)
        return number

    def end(self, id: UInt64) -> Int:
        for n in range(len(self.ends)):
            if self.ends[n].id == id:
                return n
        return -1

    def of(self, number: Int) -> Int:
        for n in range(len(self.ends)):
            if self.ends[n].number == number and number != 0:
                return n
        return -1

    def open(mut self, number: Int, id: UInt64):
        if number != 0:
            self.ends.append(End(number, id))

    def gone(mut self, id: UInt64):
        for n in reversed(range(len(self.ends))):
            if self.ends[n].id == id:
                _ = self.ends.pop(n)
        for n in reversed(range(len(self.ropes))):
            if self.ropes[n].from_ == id or self.ropes[n].to == id:
                _ = self.ropes.pop(n)
        if self.pulled == id:
            self.pulled = 0

    def look(mut self, now: Int) -> Bool:
        """What the programs say, some ten times a second; whether a cable is new, gone, or has something running through it."""
        if now - self.looked < 90 or len(self.ends) == 0:
            return False
        self.looked = now
        var new = False
        for n in range(len(self.ends)):
            new = self.ends[n].look() or new
        for n in range(len(self.ropes)):
            var i = self.end(self.ropes[n].to)
            if i >= 0 and self.ends[i].bytes + self.ends[i].run != self.ropes[n].bytes:
                self.ropes[n].bytes = self.ends[i].bytes + self.ends[i].run
                self.ropes[n].flow = 1
                new = True
        return new

    def feeds(self, a: UInt64, b: UInt64) -> Bool:
        """Whether what A puts out comes to B in the end."""
        var at = self.end(b)
        for _ in range(len(self.ends) + 1):
            if at < 0:
                return False
            if self.ends[at].id == a:
                return True
            at = self.of(self.ends[at].source)
        return False

    def plug(self, from_: UInt64, to: UInt64) raises:
        """The cable from one window into another, or (0) out of it."""
        var a = self.end(from_)
        var b = self.end(to)
        if b < 0:
            return
        with open(String(HOME, self.ends[b].number, "/want"), "w") as f:
            f.write("from ", self.ends[a].number if a >= 0 else 0, "\n")

    def read(self, id: UInt64) -> Bool:
        """Whether what the window puts out goes anywhere."""
        var at = self.end(id)
        for end in self.ends:
            if at >= 0 and end.source == self.ends[at].number:
                return True
        return False

    def loose(self, rope: Rope) -> Bool:
        return rope.to == 0 and self.pulled != rope.from_

    def tied(self, id: UInt64) -> Bool:
        """Whether a cable goes from the window to another or comes from one."""
        for rope in self.ropes:
            if rope.to == id or (rope.from_ == id and rope.to != 0):
                return True
        return False

    def rope(self, from_: UInt64, to: UInt64) -> Int:
        for n in range(len(self.ropes)):
            if self.ropes[n].from_ == from_ and self.ropes[n].to == to:
                return n
        return -1
