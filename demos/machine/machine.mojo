"""machine: Dolly seen from inside. One types a command into a real terminal; what the kernel and the programs did for it is
shown after it, stretched so that an eye can follow: the files as a library, the kernel as a pillar, each program as a body with its memory."""

from std.collections import Dict
from std.ffi import external_call
from std.math import cos, exp, sin, sqrt
from std.memory import bitcast
from std.os import getenv, makedirs
from std.os.path import exists, getsize
from std.time import perf_counter_ns

from aretha import Draw, Rect
from tina import CLOSE, DROPPED, FRAME, KEY, MOVE, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SCROLL, SHOWN, TEXT, Ending, PollFd, Record, poll
from tina.device import Buffer, Device, read_words, words
from tina.leases import BUTTON, CANCEL, DOWN, UP, Fingers, Touch
from whitney.text import Atlas, Font, regular_font
from whitney.window import Window

import room as g
import story as s
from shelves import Shelves
from slate import Slate
from stage import P, Stage, less, lerp, long

comptime STATE = "/tmp/machine"
comptime YELLOW: UInt32 = 0xFF4FC3F2
comptime PALE: UInt32 = 0xFFD2DEE6
comptime DIM: UInt32 = 0xFF9AA6AC
comptime DARK: UInt32 = 0xFF2A3034
comptime GROUND: UInt32 = 0xFF120F0D
comptime BLUE: UInt32 = 0xFFF0A050
comptime TEAL: UInt32 = 0xFFA0C038
comptime AMBER: UInt32 = 0xFF3C96F0
comptime RED: UInt32 = 0xFF6A6AF0

comptime AGAIN = 100  # What a button does; below it a command.
comptime HOLD = 101
comptime FASTER = 102


def milliseconds() -> Int:
    return Int(perf_counter_ns()) // 1_000_000


def font(pixels: Int) raises -> Font:
    var path = getenv("THOUGHT_FONT")
    return Font(path, pixels) if path else regular_font(pixels)


def offered() -> List[String]:
    return ["ls /bin | grep s | wc -l", "cc hello.c && ./a.out", "echo hello > new.txt", "curl https://example.com/"]


def smooth(x: Float64) -> Float64:
    var t = min(max(x, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def rounded(value: Float64, digits: Int) -> String:
    var ten = 1
    for _ in range(digits):
        ten *= 10
    var whole = Int(value * Float64(ten) + 0.5)
    if digits == 0:
        return String(whole)
    var rest = String(whole % ten)
    while rest.byte_length() < digits:
        rest = String("0", rest)
    return String(whole // ten, ".", rest)


def time_told(nanoseconds: Int) -> String:
    var ms = Float64(nanoseconds) / 1e6
    if ms < 1:
        return String(rounded(ms * 1000, 0), " us")
    if ms < 100:
        return String(rounded(ms, 1), " ms")
    if ms < 10_000:
        return String(rounded(ms, 0), " ms")
    return String(rounded(ms / 1000, 1), " s")


def size_told(bytes: Int) -> String:
    if bytes == 1:
        return "1 byte"
    if bytes < 4096:
        return String(bytes, " bytes")
    if bytes < 4 << 20:
        return String(bytes >> 10, " KB")
    return String(bytes >> 20, " MB")


def ring_of(operation: Int) -> Int:
    """The pillar's ring for a call, from the foot: programs, files, bytes, waiting, the terminal, the net."""
    if operation == s.SPAWN or operation == 72:
        return 0
    if operation == s.EXEC:
        return 1
    if operation == s.EXIT:
        return 2
    if operation == s.WAIT:
        return 3
    if operation >= 66 and operation <= 71:
        return 4
    if operation == s.OPEN:
        return 6
    if operation == s.CLOSE:
        return 7
    if operation == s.STAT or operation == 20 or operation == 42 or operation == 27:
        return 8
    if operation == s.READ_DIRECTORY:
        return 9
    if operation >= 34 and operation <= 43:
        return 10
    if operation == s.SEEK or operation == s.DUP or operation == 30 or operation == 31 or operation == 55 or operation == 56:
        return 11
    if operation == s.READ or operation == s.PREAD:
        return 12
    if operation == s.WRITE or operation == s.PWRITE:
        return 13
    if operation == s.PIPE:
        return 14
    if operation == s.POLL:
        return 16
    if operation == s.SLEEP or operation == 48:
        return 17
    if operation == s.TERMINAL:
        return 20
    if operation >= s.HTTP and operation < s.HTTP + 4:
        return 22
    return 5


def ring_name(ring: Int) -> String:
    var names: List[String] = [
        "start a program", "become another program", "end", "wait for a program", "signals", "itself", "open a file", "close", "what is this file", "list a folder", "change folders",
        "descriptors", "read", "write", "make a pipe", "", "wait for any of these", "sleep", "", "", "terminal", "", "the net", "",
    ]
    return names[ring]


def call_name(operation: Int) -> String:
    if operation == s.WRITE:
        return "write"
    if operation == s.READ:
        return "read"
    if operation == s.SPAWN:
        return "start a program"
    return ring_name(ring_of(operation))


def doing(operation: Int) -> String:
    """What a program does with a call, for whoever never saw one."""
    if operation == s.SLEEP:
        return "sleeps"
    if operation == s.TERMINAL:
        return "asks about the terminal"
    if operation == s.STARTED:
        return "asks which signals it was started with"
    var ring = ring_of(operation)
    var all: List[String] = [
        "starts a program", "becomes another program", "ends", "waits for a program", "says what signals may do", "asks about itself",
        "opens a file", "is done with a file", "looks whether a file is there", "reads the names in a folder", "finds its way through the folders", "puts its open files in order",
        "reads", "writes", "makes a pipe", "asks the kernel", "looks what there is to read", "asks what time it is",
    ]
    return all[ring] if ring < len(all) else String("asks the kernel")


comptime FADES = 0.9
comptime ACCESS = 2  # EACCES, what the page's policy answers.


@fieldwise_init
struct Button(Copyable, Movable):
    var does: Int
    var place: Rect


@fieldwise_init
struct Flight(Copyable, Movable):
    """Words that travel with their bytes."""
    var text: String
    var at: P
    var side: Int  # Left of the line, on it, right of it.


def bent(a: P, b: P, c: P, d: P, t: Float64) -> P:
    """A place on the line that a cord takes."""
    var bc = lerp(b, c, t)
    return lerp(lerp(lerp(a, b, t), bc, t), lerp(bc, lerp(c, d, t), t), t)


struct App(Movable):
    var window: Window
    var device: Device
    var stage: Stage
    var shelves: Shelves
    var story: s.Story
    var slate: Slate
    var folder_read: String  # The folder whose names were last read, and its books.
    var folder_books: List[Int]
    var atlas: Atlas
    var title: Atlas
    var pixels: Int
    var frame: Buffer
    var held: Buffer
    var books: Buffer
    var book_room: Int
    var memory: Buffer
    var tapes: Buffer
    var cells: Buffer
    var signs: Buffer
    var memories: List[Tuple[Int, Int]]  # Which body's picture, and which of them, lies in each memory.
    var shown: Float64  # How far the command is shown, in shown seconds.
    var playing: Bool
    var rate: Float64
    var rise: Float64  # 0 at the desk, 1 up in the room.
    var up: Bool
    var turn: Float64
    var turn_to: Float64
    var near: Float64
    var near_to: Float64
    var hold: Int  # What a press holds: 0 nothing, 1 the room, 2 the loom.
    var from_x: Float64
    var from_y: Float64
    var x: Float64
    var y: Float64
    var moved: Float64
    var chosen: Int  # A call one looks at, -1 none.
    var buttons: List[Button]
    var loom: Rect
    var running: Bool  # A command was given and its shell isn't back.
    var began: Int
    var line: String  # What was typed.
    var commands: Int
    var folder: String
    var piece: List[UInt8]
    var spans: List[Tuple[Float64, Float64]]  # When each call is shown.
    var still: Int
    var drawn: Int
    var frames: Int
    var slow: Float64  # How long a picture takes lately, in ms.
    var samples: Int
    var fingers: Optional[Fingers]
    var told: Int
    var by_loom: Bool  # The keys are the loom's.
    var finger: Int  # The one that is down, -1 for none.
    var other: Int  # The second finger, -1 for none.
    var other_x: Float64
    var other_y: Float64
    var by_finger: Bool
    var flights: List[Flight]
    var written: Dict[String, Bool]  # What this command has written by the moment shown.
    var stood: List[Bool]  # Which of them stood.
    var had: Int  # The books there were before this command.
    var risen: Int  # When the room was first drawn.
    var taken: List[Rect]  # Where words stand in this picture.
    var telling: String  # What happens now, in words, and since when it says so.
    var telling_rank: Int
    var telling_from: Int
    var leaving: List[Buffer]  # The window's last picture: whoever shows the window may still take it up.

    def __init__(out self, var window: Window) raises:
        self.window = window^
        self.device = self.window.compositor.device.copy()
        self.stage = Stage()
        self.shelves = Shelves()
        self.story = s.Story()
        self.folder_read = String()
        self.folder_books = List[Int]()
        self.slate = Slate(72, 18)
        self.atlas = Atlas(font(17), self.window.compositor)
        self.title = Atlas(font(27), self.window.compositor)
        self.pixels = 17
        self.frame = self.device.buffer(g.FRAME_WORDS)
        self.held = self.device.buffer(self.window.width() * self.window.height() * 3)
        self.book_room = len(self.shelves.packed) + 30_000
        self.books = self.device.buffer(self.book_room)
        self.memory = self.device.buffer(g.MOST_BODIES * g.CELLS)
        self.tapes = self.device.buffer(1 << 16)
        self.cells = self.device.buffer(72 * 18 * 3)
        self.signs = self.device.buffer(128 * g.GLYPH_W * g.GLYPH_H // 4)
        self.memories = List[Tuple[Int, Int]](length=g.MOST_BODIES, fill=(-1, -1))
        self.taken = List[Rect]()
        self.telling = String()
        self.telling_rank = 0
        self.telling_from = 0
        self.leaving = List[Buffer]()
        self.shown = 0
        self.playing = False
        self.rate = 1
        self.rise = 0
        self.up = False
        self.turn = 0
        self.turn_to = 0
        self.near = 1
        self.near_to = 1
        self.hold = 0
        self.from_x = 0
        self.from_y = 0
        self.x = -1
        self.y = -1
        self.moved = 0
        self.chosen = -1
        self.buttons = List[Button]()
        self.loom = Rect(0, 0, 0, 0)
        self.running = False
        self.began = 0
        self.line = String()
        self.commands = 0
        self.folder = getenv("MACHINE_TAPES") if getenv("MACHINE_TAPES") else "/tape"
        self.piece = List[UInt8](length=1 << 18, fill=0)
        self.spans = List[Tuple[Float64, Float64]]()
        self.still = 0
        self.drawn = milliseconds()
        self.frames = 0
        self.slow = 8
        self.samples = 2
        self.fingers = None
        self.told = 0
        self.by_loom = False
        self.finger = -1
        self.other = -1
        self.other_x = 0
        self.other_y = 0
        self.by_finger = False
        self.flights = List[Flight]()
        self.written = Dict[String, Bool]()
        self.had = len(self.shelves.books)
        self.stood = List[Bool](length=self.had, fill=True)
        self.risen = 0
        try:
            self.fingers = Fingers()
        except:
            pass  # No fingers here.
        self.carve()

    def carve(mut self) raises:
        """The letters the kernel draws."""
        var all = List[UInt32](length=128 * g.GLYPH_W * g.GLYPH_H // 4, fill=0)
        var bytes = all.unsafe_ptr().unsafe_bitcast[UInt8]()
        var face = font(g.GLYPH_H * 9 // 10)
        for sign in range(33, 127):
            var box = List[Int32](length=5, fill=0)
            external_call["whitney_glyph", NoneType](face.info, Int32(sign), face.scale, box.unsafe_ptr())
            var width = Int(box[2])
            var height = Int(box[3])
            if width <= 0 or height <= 0:
                continue
            var coverage = List[UInt8](length=width * height, fill=0)
            external_call["whitney_glyph_coverage", NoneType](face.info, Int32(sign), face.scale, coverage.unsafe_ptr(), Int32(width), Int32(height), Int32(width))
            var left = Int(box[0]) + (g.GLYPH_W - Int(box[4]) // 64) // 2
            var top = face.ascent + Int(box[1])
            for y in range(height):
                for x in range(width):
                    if left + x >= 0 and left + x < g.GLYPH_W and top + y >= 0 and top + y < g.GLYPH_H:
                        bytes.unsafe_offset((sign * g.GLYPH_H + top + y) * g.GLYPH_W + left + x)[] = coverage[y * width + x]
        self.device.write(self.signs, 0, all.unsafe_ptr(), len(all))

    # The tapes

    def tape_name(self, which: Int) -> String:
        var name = List[UInt8](length=64, fill=0)
        var length = external_call["machine_tape_name", Int](Int32(which), name.unsafe_ptr())
        return String(from_utf8_lossy=Span(name)[:length])

    def listen(mut self) raises:
        """What the programs have taped since."""
        if self.commands == 0 and getenv("MACHINE_TAPES"):
            return
        var which = Int32(0)
        for _ in range(64):
            var folder = self.folder
            var got = external_call["machine_tapes", Int](folder.as_c_string_span().unsafe_ptr(), Pointer(to=which), self.piece.unsafe_ptr(), len(self.piece))
            if got <= 0:
                break
            var name = self.tape_name(Int(which))
            self.story.add(Int(which), Int(String(name[byte=0:7])), Span(self.piece)[:got])
        while self.story.asked:
            var one = self.story.asked.pop(0)
            var name = self.tape_name(one[0])
            var count = String(10000 + one[1])
            var done = String(self.folder, "/", name, ".", String(count[byte=1:5]))
            var path = one[2]
            _ = external_call["machine_tape", Int32](path.as_c_string_span().unsafe_ptr(), done.as_c_string_span().unsafe_ptr())
        if self.story.changed:
            self.refit()
            var written = Dict[String, Int]()
            for ref made in self.story.made:
                if made[2] > 0:
                    written[made[1]] = made[2]
            for item in written.items():  # As large as it is now, where it still is.
                _ = self.shelves.write(item.key, getsize(item.key) if exists(item.key) else item.value)
            self.still = 0

    def refit(mut self) raises:
        """The story anew, and when each call is shown."""
        self.story.tell()
        self.spans.clear()
        for ref call in self.story.calls:
            var from_ = self.story.shown_at(call.from_)
            self.spans.append((from_, max(self.story.shown_at(call.to) if call.to else self.story.lasts(), from_ + 0.12)))

    def waits_for_a_line(self) -> Bool:
        """Whether the shell stands at its prompt."""
        if self.commands == 0 or self.story.prompt:
            return True
        for ref body in self.story.bodies:
            if body.slot >= 0 and body.to == 0:
                return False
        return Int(perf_counter_ns()) - self.began > 1_000_000_000

    def given(mut self) raises:
        """Enter: from here on it is a new command."""
        if not self.waits_for_a_line():
            return
        if not getenv("MACHINE_TAPES"):
            self.listen()
            var folder = self.folder
            for tape in self.story.done():
                external_call["machine_forget", NoneType](folder.as_c_string_span().unsafe_ptr(), Int32(tape))
        self.commands += 1
        self.had = len(self.shelves.books)
        var final = Dict[String, Bool]()
        for ref made in self.story.made:
            final[made[1]] = made[2] >= 0
        for item in final.items():
            var i = self.shelves.find(item.key)
            if i >= 0:
                self.shelves.books[i].seen = item.value
        self.stood.clear()
        for ref book in self.shelves.books:
            self.stood.append(book.seen)
        self.story.command(0 if getenv("MACHINE_TAPES") else Int(perf_counter_ns()))
        self.refit()
        self.began = Int(perf_counter_ns())
        self.running = True
        self.shown = 0
        self.playing = True
        self.up = True
        self.chosen = -1
        self.by_loom = False

    # Where one is

    def narrow(self) -> Bool:
        return self.window.height() > self.window.width()

    def tight(self) -> Bool:
        """An upright window too narrow for two commands beside each other."""
        return self.narrow() and self.window.width() < self.line_high() * 21

    def button_high(self) -> Int:
        """A finger needs more than a pointer."""
        return self.line_high() * (6 if self.narrow() and not self.tight() else (5 if self.by_finger else 3)) // 2

    def offer(mut self, top: Int, side: Int, first: Bool, mut draws: List[Draw]) raises:
        """An upright phone's commands, two and two."""
        if self.tight():
            for i in range(len(offered())):
                _ = self.button(offered()[i], i, side, top + i * (self.button_high() + 4), first and i == 0, draws)
            return
        for i in range(len(offered())):  # A long one beside a short one.
            var x = side if i < 2 else self.window.width() - side - self.long_text(offered()[i]) - self.line_high()
            _ = self.button(offered()[i], i, x, top + (i % 2) * (self.button_high() + self.line_high() // 3), first and i == 0, draws)

    def cramped(mut self) raises -> Bool:
        """Whether the commands do not fit beside the rest in the first line."""
        var all = self.long_text("AgainHoldSpeed 1xAt 9999 ms, shown 99999 times slower") + self.line_high() * 7
        for text in offered():
            all += self.long_text(text) + self.line_high() * 3 // 2
        return self.narrow() or all > self.window.width()

    def line_high(self) -> Int:
        return self.atlas.font.line_height()

    def place_of(self, body: Int) -> P:
        """Where a program stands: the shell beside the desk, the others in a round before the pillar."""
        var slot = self.story.bodies[body].slot
        if slot < 0:
            return (4.1, -5.2, 0.25)
        var count = max(self.story.slots, 1)
        var a = (Float64(slot) - Float64(count - 1) / 2) * min(0.62, 3.0 / Float64(count)) - 0.12
        if count < 4:  # None before the pillar.
            a = 0.34 if slot == count - 1 and count > 1 else -0.35 - 0.42 * Float64(max(count - 2, 0) - slot)
        return (sin(a) * 6.2, 2.6 - cos(a) * 6.4, 0.25)

    def last_picture(self, body: Int) -> s.Picture:
        ref one = self.story.bodies[body]
        return one.pictures[len(one.pictures) - 1].copy() if one.pictures else one.last_picture.copy()

    def cell_of(self, body: Int) -> Float64:
        """A cell's size: a body grows with the memory it uses, by a seventh for twice as much."""
        var used = Float64(max(self.last_picture(body).used, 1))
        var scale = 0.088
        while used > 40e3:
            used /= 2
            scale *= 1.09
        return min(scale * (0.8 if self.story.slots > 5 else 1.0), 0.15)

    def size_of(self, body: Int) -> Int:
        return self.last_picture(body).size

    def top_of(self, body: Int) -> P:
        var p = self.place_of(body)
        return (p[0], p[1], p[2] + self.cell_of(body) * Float64(g.TALL) + 0.05)

    def slate_place(self) -> P:
        var k = smooth(self.rise)
        # In a low window the strip of the calls is a larger part of the height.
        var higher = 3.2 * max(Float64(self.line_high()) * 4.7 / Float64(self.window.height()) - 0.09, 0.0)
        return lerp((0.0, -11.35, 1.62), (0.0, -11.7, 4.2) if self.narrow() else (-1.42 + 1.05 * max(1.778 - Float64(self.window.width()) / Float64(self.window.height()), 0.0) + higher / 2, -11.7, 4.72 + higher), k)

    # Drawing the room

    def light(self) -> Float64:
        """The room comes out of the dark."""
        return min(Float64(milliseconds() - self.risen) / 900, 1.0) if self.risen else 0.0

    def sheet(mut self, mut draws: List[Draw]) raises:
        """The terminal alone, where it will stand in the room."""
        var p = self.slate_place()
        var a = self.at_place((p[0] - 1.25, p[1] + 0.26, p[2] + 1.29))
        var b = self.at_place((p[0] + 1.25, p[1], p[2]))
        draws.append(Draw.fill(Rect(0, 0, self.window.width(), self.window.height()), 0xFF0A0908))
        draws.append(Draw.fill(Rect(a[0] - 3, a[1] - 3, b[0] - a[0] + 6, b[1] - a[1] + 6), YELLOW))
        draws.append(Draw.fill(Rect(a[0], a[1], b[0] - a[0], b[1] - a[1]), 0xFF0A0908))
        for row in range(min(self.slate.rows, 3)):
            var text = String()
            for column in range(self.slate.columns):
                var letter = self.slate.cells[(row * self.slate.columns + column) * 3]
                text += chr(Int(letter)) if letter > 32 and letter < 127 else " "
            self.write(text, a[0] + 8, a[1] + 8 + row * self.line_high(), PALE, draws)

    def set_up(mut self) raises:
        """The eye, the terminal, and everything as it was at the moment that is shown."""
        var width = self.window.width()
        var height = self.window.height()
        var k = smooth(self.rise)
        self.stage.begin()
        var out = 13.6 * self.near
        var a = self.turn * k
        var eye = lerp((0.0, -13.6, 3.35), (-sin(a) * out, -cos(a) * out, 3.35 + 3.4 * self.near), k)
        var to = lerp((0.0, 0.0, 3.55), (0.0, 0.0, 1.95), k)
        self.stage.look(eye, to, 0.52 if width > height else 1.28, width, height)
        var slate = self.slate_place()
        var smaller = 0.0 if self.narrow() else k
        self.stage.slate(slate, 2.5 - 1.12 * smaller, 1.32 - 0.60 * smaller, 0.20 + 0.10 * k, 0.12 * k if not self.narrow() else 0.0)
        self.stage.put(g.DIMMED, 1.25 * smooth(self.light()))
        self.stage.glow((slate[0], slate[1] + 0.3, slate[2] + 0.6), 0.10, 0.075, 0.03)
        self.happenings()
        self.stage.frame[g.W] = UInt32(width)
        self.stage.frame[g.H] = UInt32(height)
        self.stage.frame[g.TERM_COLUMNS] = UInt32(self.slate.columns)
        self.stage.frame[g.TERM_ROWS] = UInt32(self.slate.rows)
        self.stage.frame[g.CURSOR] = UInt32(self.slate.cursor) if self.slate.cursor >= 0 and not self.by_loom else 0xFFFFFFFF
        self.stage.end()

    def there(self, body: Int) -> Float64:
        """How much of a program's body stands at the moment shown."""
        ref one = self.story.bodies[body]
        var out = 1.0
        if one.from_ > self.story.from_:
            var from_ = self.story.shown_at(one.from_)
            out = smooth((self.shown - from_ - 0.25) / 0.6)
        if one.to:
            var to = self.story.shown_at(one.to)
            out = min(out, 1 - smooth((self.shown - to - 0.25) / 0.55))
        return out

    def rests(self, body: Int, now: Int) -> Int:
        """What a program waits for at a moment, -1 for nothing."""
        for i in range(len(self.story.rests)):
            ref rest = self.story.rests[i]
            if rest.body == body and rest.from_ <= now and (rest.to == 0 or now < rest.to):
                return i
        return -1

    def new_books(mut self) raises:
        """A new book stands in its place from the moment it was written, and is marked from then on."""
        var other = False
        var known = Dict[String, Bool]()  # Whether it stands at the moment shown.
        for ref made in self.story.made:
            if self.shown >= self.story.shown_at(made[0]):
                known[made[1]] = made[2] >= 0
            elif made[1] not in known:
                var i = self.shelves.find(made[1])
                known[made[1]] = i >= 0 and i < self.had and self.stood[i]
        self.written.clear()
        for item in known.items():
            if item.value and self.shown > 0:
                self.written[item.key] = True
            var i = self.shelves.find(item.key)
            if i >= 0 and self.shelves.books[i].seen != item.value:
                self.shelves.books[i].seen = item.value
                other = True
        if other:
            self.shelves.pack()
        for i in self.marked():
            ref it = self.shelves.books[i]
            var a = self.shelves.angle(it.from_)
            self.stage.book(a, a + it.to - it.from_, it.shelf, it.tall, it.kind, 0.10, 0.55 if self.shelves.books[i].path in self.written else 0.2)

    def marked(self) -> List[Int]:
        """The last books that were written, but for what programs put aside for themselves."""
        var out = List[Int]()
        for i in range(len(self.shelves.books) - 1, -1, -1):
            ref it = self.shelves.books[i]
            if len(out) > 5:
                break
            if it.seen and (it.kind == 7 or it.path in self.written) and not it.path.startswith("/tmp/"):
                out.append(i)
        return out^

    def happenings(mut self) raises:
        var now = self.story.real_at(self.shown)
        self.flights.clear()
        self.new_books()
        # The programs.
        for i in range(len(self.story.bodies)):
            var there = self.there(i)
            if there <= 0.001 or self.stage.bodies >= g.MOST_BODIES:
                continue
            var p = self.place_of(i)
            var cell = self.cell_of(i)
            var waits = self.rests(i, now) >= 0
            var state = 1.0 if waits else 0.0
            ref one = self.story.bodies[i]
            if one.to and now >= one.to:
                state = 2.0 if one.signal else 3.0
            var memory = self.stage.bodies
            self.remember(memory, i, now)
            self.stage.body(p, cell, state, there, memory, 0)
            var light = 0.55 * there * (0.5 if state != 0 else 1.0)
            if state == 1:
                self.stage.glow((p[0], p[1] - 0.8, 1.2), 0.03 * light, 0.12 * light, 0.42 * light)
            else:
                self.stage.glow((p[0], p[1] - 0.8, 1.2), 0.6 * light, 0.33 * light, 0.07 * light)
        # The pipes.
        for i in range(len(self.story.pipes)):
            self.pipe(i)
        # Bytes that a call brings.
        for i in range(len(self.story.carries)):
            self.bring(i)
        # The door: brighter while something is asked of it, dark once it refused.
        var asked = self.story.net >= 0
        self.stage.put(g.DOOR, 0.12 if self.story.refused and now >= self.story.refused else (1.5 if asked else 0.8))
        # What the kernel is asked.
        var rings = List[Float64](length=g.RING_COUNT, fill=0)
        for i in range(len(self.spans)):
            var span = self.spans[i]
            var operation = self.story.calls[i].operation & ~s.BEGUN
            if span[0] <= self.shown and self.shown < span[1] + 0.25 and operation < 0x20000000:
                var ring = ring_of(operation)
                rings[ring] = max(rings[ring], 1.0 if self.shown < span[1] else 1 - (self.shown - span[1]) / 0.25)
        for ring in range(g.RING_COUNT):
            self.stage.put(g.RINGS + ring, rings[ring])
            if rings[ring] > 0.3:
                var z = Float64(g.RING_LOW) + Float64(g.RING_PITCH) * (Float64(ring) + 0.5)
                self.stage.glow((0.0, -1.3, z), 0.16 * rings[ring], 0.13 * rings[ring], 0.10 * rings[ring])

    def remember(mut self, memory: Int, body: Int, now: Int) raises:
        """The body's memory as it was at that moment, for the kernel: what changed since the picture before it glows."""
        ref one = self.story.bodies[body]
        var which = -1
        for i in range(len(one.pictures)):
            if one.pictures[i].time <= now:
                which = i
        if which < 0 and not one.last and one.pictures:
            which = 0
        if self.memories[memory][0] == one.pid and self.memories[memory][1] == which:
            return
        self.memories[memory] = (one.pid, which)
        var out = List[UInt32](length=g.CELLS, fill=0)
        if which < 0 and not one.last:
            self.device.write(self.memory, memory * g.CELLS, out.unsafe_ptr(), g.CELLS)
            return
        var picture = one.pictures[which].copy() if which >= 0 else one.last_picture.copy()
        var bytes = Span(self.story.bytes)[picture.at : picture.at + 2 * g.CELLS] if which >= 0 else Span(one.last)
        var before = which > 0 and one.pictures[which - 1].piece == picture.piece and one.pictures[which - 1].stack == picture.stack
        for i in range(g.CELLS):
            var value = Int(bytes[2 * i])
            var region = 0 if i < picture.data else (1 if i < picture.data + picture.stack else 2)
            var hot = 0
            if before and self.story.bytes[one.pictures[which - 1].at + 2 * i + 1] != bytes[2 * i + 1]:
                hot = 80
            out[i] = UInt32(max(value, 1 if hot else 0)) | UInt32(region) << 8 | UInt32(hot) << 16
        self.device.write(self.memory, memory * g.CELLS, out.unsafe_ptr(), g.CELLS)

    def pipe(mut self, number: Int) raises:
        ref one = self.story.pipes[number]
        if one.writer < 0 or one.reader < 0:
            return
        var there = min(self.there(one.writer) + self.there(one.reader), 1.0)
        if there <= 0.01:
            return
        def reached(steps: List[Tuple[Int, Int]], shown: Float64) {imm self} -> Float64:
            var before = 0.0
            for step in steps:
                var at = self.story.shown_at(step[0])
                if shown >= at:
                    before = Float64(step[1])
                    continue
                return before + (Float64(step[1]) - before) * smooth(1 - (at - shown) / 0.5)
            return before
        var wrote = reached(one.wrote, self.shown)
        var took = min(reached(one.took, self.shown), wrote)
        var a = self.top_of(one.writer)
        var b = self.top_of(one.reader)
        var middle = (a[2] + b[2]) / 2 + 2.3
        var thick = 0.13
        var letters = long(less(b, a)) * 1.35 / (thick * 1.25)
        var full = min((wrote - took) / letters, 1.0)
        # They come in from the writer, and stand before the reader until it takes them.
        var came = 0.0
        if one.wrote:
            came = smooth((self.shown - self.story.shown_at(one.wrote[0][0]) + 0.35) / 0.7)
        var front = came if wrote > took else 0.0
        # What flows, to be read: its first lines one behind the other.
        var from_ = self.story.shown_at(one.from_ if not one.wrote else one.wrote[0][0])
        var to = max(self.story.shown_at(one.took[0][0]) if one.took else self.story.lasts(), from_ + 1.2) + 0.5
        if one.text and self.shown > from_ and self.shown < to:
            var lines = List[String]()
            var part = String()
            var all = 0
            for byte in one.text:
                if byte == 10:
                    all += 1
                    if len(lines) < 7:
                        lines.append(part)
                    part = String()
                elif part.byte_length() < 20:
                    part += chr(Int(byte)) if byte >= 32 and byte < 127 else "."
            if all == 0:
                lines.append(part)
            elif all > 7:
                lines.append(String("and ", all - 7, " more"))
            var run = (self.shown - from_) / (to - from_) * (1 + 0.18 * Float64(len(lines)))
            for k in range(len(lines)):
                var at = run - 0.18 * Float64(k)
                if at > 0.02 and at < 0.98 and lines[k]:
                    self.flights.append(Flight(lines[k], bent((a[0] + 0.25, a[1], a[2]), (a[0] + (b[0] - a[0]) * 0.2, a[1] + 0.3, middle), (a[0] + (b[0] - a[0]) * 0.8, b[1] + 0.3, middle), (b[0] - 0.25, b[1], b[2]), at), 1 if k & 1 else -1))
        _ = self.stage.cord(
            (a[0] + 0.25, a[1], a[2]), (a[0] + (b[0] - a[0]) * 0.2, a[1] + 0.3, middle), (a[0] + (b[0] - a[0]) * 0.8, b[1] + 0.3, middle), (b[0] - 0.25, b[1], b[2]),
            thick, there, (1.0, 0.56, 0.12), max(front - full, 0.0), front, took + letters * front, Span(one.text)[: min(len(one.text), 16384)] if one.text else Span(one.text),
        )

    def bring(mut self, number: Int) raises:
        ref one = self.story.carries[number]
        if one.kind == s.READS or one.kind == s.WRITES or one.kind == s.ELSE:
            return
        var from_ = self.story.shown_at(one.from_)
        var to = max(self.story.shown_at(one.to) if one.to else self.story.lasts(), from_ + 0.35)
        if self.shown < from_ or self.shown > to + 0.4:
            return
        var part = (self.shown - from_) / (to + 0.3 - from_)
        var body = self.top_of(one.body)
        var at = self.place_of(one.body)
        var other = body
        var colour: P = (1.0, 0.62, 0.16)
        var thick = 0.055
        var z = 6.0
        if one.kind == s.FILE or one.kind == s.LOAD:
            var book = self.shelves.find(self.story.things[one.thing].name)
            if book < 0:  # A folder is read: a light runs along its books.
                if one.kind != s.FILE:
                    return
                if self.folder_read != self.story.things[one.thing].name:
                    self.folder_read = self.story.things[one.thing].name
                    self.folder_books = self.shelves.within(self.folder_read)
                if not self.folder_books:
                    return
                var run = min(part, 1.0) * Float64(len(self.folder_books) - 1)
                for k in range(max(Int(run) - 7, 0), min(Int(run) + 8, len(self.folder_books))):
                    ref it = self.shelves.books[self.folder_books[k]]
                    var a = self.shelves.angle(it.from_)
                    var pulled = max(1 - abs(Float64(k) - run) / 8, 0.0)
                    self.stage.book(a, a + max(it.to - it.from_, 0.006), it.shelf, it.tall, it.kind, 0.10 + 0.3 * pulled, 0.9 * pulled)
                book = self.folder_books[Int(run)]
            var stands = self.shelves.standing(book)
            var pulled = smooth(part * 6) * smooth((1 - part) * 6)
            ref it = self.shelves.books[book]
            var a = self.shelves.angle(it.from_)
            self.stage.book(a, a + max(it.to - it.from_, 0.010), it.shelf, it.tall, it.kind, 0.15 + 0.6 * pulled, 0.9 * pulled)
            var near = lerp(stands, (0.0, 0.0, stands[2]), 0.06)
            self.stage.glow(near, 0.8 * pulled, 0.5 * pulled, 0.12 * pulled)
            other = near
            z = max(stands[2], body[2]) * 0.5 + 3.4
            if one.kind == s.LOAD:
                thick = 0.085
        elif one.kind == s.SCREEN:
            var slate = self.slate_place()
            other = (slate[0] + 0.3, slate[1] + 0.35, slate[2] + 0.95 - 0.2 * smooth(self.rise))
            colour = (0.85, 0.82, 0.72)
            thick = 0.035
            z = 5.6
        elif one.kind == s.SIGNAL:
            var slate = self.slate_place()
            other = (slate[0] + 0.3, slate[1] + 0.35, slate[2] + 0.75) if one.size == 2 else (0.0, -1.1, 5.0)
            colour = (1.0, 0.10, 0.04)
            thick = 0.075
            z = 5.6
        else:
            other = (sin(Float64(g.DOOR_AT)) * 14.6, cos(Float64(g.DOOR_AT)) * 14.6, 2.4)
            colour = (0.15, 0.45, 1.0)
        # Past the pillar: the kernel brings them.
        var past: P = (other[0] * 0.35, other[1] * 0.35 - 1.6, z)
        var over: P = (body[0] * 0.9, body[1] + 0.8, max(body[2] + 1.6, z * 0.6))
        var head = min(part * 1.6, 1.0)
        var tail = max(part * 1.6 - 0.6, 0.0)
        var beads: List[UInt8] = [1]
        if one.kind == s.SIGNAL:
            self.flights.append(Flight("Ctrl+C" if one.size == 2 else String("signal ", one.size), bent(other, past, over, body, head), 0))
        elif (one.kind == s.SCREEN or one.kind == s.FILE) and one.kept > 0 and head < 1:
            var text = String()
            for k in range(one.at, one.at + min(one.kept, 25)):
                var byte = self.story.bytes[k]
                if byte == 10 and text:
                    break
                if byte < 32 or byte > 126:
                    text = String()
                    break
                text += chr(Int(byte))
            if text and one.inward:
                self.flights.append(Flight(text, bent(other, past, over, body, head), 0))
            elif text:
                self.flights.append(Flight(text, bent(body, over, past, other, head), 0))
        var text = Span(self.story.bytes)[one.at : one.at + one.kept] if one.kept > 0 else Span(beads)
        if one.inward:
            _ = self.stage.cord(other, past, over, body, thick, 0, colour, tail, head, 400 * head, text)
        else:
            _ = self.stage.cord(body, over, past, other, thick, 0, colour, tail, head, 400 * head, text)
        _ = at

    # Words and the loom

    def long_text(mut self, text: String, large: Bool = False) raises -> Int:
        var unused = List[Draw]()
        return self.title.line(self.window.compositor, text, 0, 0, PALE, unused) if large else self.atlas.line(self.window.compositor, text, 0, 0, PALE, unused)

    def write(mut self, text: String, x: Int, y: Int, colour: UInt32, mut draws: List[Draw], large: Bool = False) raises:
        if large:
            _ = self.title.line(self.window.compositor, text, x, y + self.title.font.ascent, colour, draws)
        else:
            _ = self.atlas.line(self.window.compositor, text, x, y + self.atlas.font.ascent, colour, draws)

    def button(mut self, text: String, does: Int, x: Int, y: Int, first: Bool, mut draws: List[Draw]) raises -> Int:
        var line = self.line_high()
        var high = self.button_high()
        var place = Rect(x, y, self.long_text(text) + line, high)
        self.buttons.append(Button(does, place))
        self.taken.append(place.copy())
        draws.append(Draw.fill(place, YELLOW if first else DARK))
        self.write(text, x + line // 2, y + (high - line) // 2, GROUND if first else YELLOW, draws)
        return x + place.width + line // 2

    def at_place(self, p: P) -> Tuple[Int, Int, Bool]:
        var seen = self.stage.seen(p)
        return (Int((seen[0] + 1) / 2 * Float64(self.window.width())), Int((1 - seen[1]) / 2 * Float64(self.window.height())), seen[2] > 0)

    def settle(mut self, var place: Rect, up: Bool) -> Optional[Rect]:
        """The nearest place for words, lower down or also higher up, where none stand yet; none within a few lines."""
        var found = Optional[Rect]()
        for way in range(2 if up else 1):
            var one = place.copy()
            for _ in range(len(self.taken) + 1):
                var clear = True
                for ref other in self.taken:
                    if one.y < other.y + other.height and other.y < one.y + one.height and one.x < other.x + other.width and other.x < one.x + one.width:
                        one.y = other.y - one.height - 1 if way else other.y + other.height + 1
                        clear = False
                        break
                if clear:
                    if abs(one.y - place.y) < 5 * self.line_high() and (not found or abs(one.y - place.y) < abs(found.value().y - place.y)):
                        found = one.copy()
                    break
        if found:
            self.taken.append(found.value().copy())
        return found^

    def happens(self) -> Tuple[String, Int]:
        """What happens at the moment shown, in a few words, and how much it matters."""
        ref all = self.story
        var out = String()
        var rank = 0
        var latest = -1
        var who = -1
        for ref one in all.carries:
            var from_ = all.shown_at(one.from_)
            if self.shown < from_ or self.shown > max(all.shown_at(one.to) if one.to else all.lasts(), from_ + 0.35) + 0.3:
                continue
            var kind = 6 if one.kind == s.SIGNAL else (5 if one.kind == s.LOAD else (4 if one.kind == s.READS or one.kind == s.WRITES or one.kind == s.NET else (3 if one.kind != s.ELSE else 0)))
            if one.kind == s.LOAD and self.shown > from_ + 1.2:  # Said; what the others do meanwhile is news.
                kind = 2
            if kind == 0 or kind < rank or (kind == rank and one.from_ < latest):
                continue
            var name = String("the shell") if all.bodies[one.body].slot < 0 else all.bodies[one.body].name
            var thing = all.things[one.thing].name if one.thing >= 0 else String()
            rank = kind
            latest = one.from_
            who = one.body
            if one.kind == s.SIGNAL:
                out = String("Ctrl+C reaches " if one.size == 2 else "a signal reaches ", name)
            elif one.kind == s.LOAD:
                out = String(s.base(thing), " starts: its file goes into a memory of its own")
            elif one.kind == s.WRITES or one.kind == s.READS:
                out = String(name, " writes into the pipe" if one.kind == s.WRITES else " reads from the pipe")
            elif one.kind == s.NET:
                out = String(name, " asks the browser" if not one.inward else " gets the browser's answer")
            elif one.kind == s.SCREEN:
                out = String(name, " reads what you typed" if one.inward else " writes to the terminal")
            elif self.shelves.find(thing) < 0:
                out = String(name, " reads the names in ", thing)
            else:
                out = String(name, " reads " if one.inward else " writes ", s.base(thing))
        var now = all.real_at(self.shown)
        var rests = List[Int]()
        var busy = 0
        for i in range(len(all.bodies)):
            if self.there(i) > 0.5 and all.bodies[i].slot >= 0 and i != who and not (all.bodies[i].to and now >= all.bodies[i].to):
                if self.rests(i, now) >= 0:
                    rests.append(i)
                else:
                    busy += 1
        if rank == 0:
            for k in range(len(self.spans) - 1, -1, -1):
                ref call = all.calls[k]
                if self.spans[k][0] <= self.shown and self.shown < self.spans[k][1] + 0.25 and call.operation < 0x20000000 and call.operation != s.WAIT:
                    var i = all.of(all.pids[call.body])
                    if i < 0 or self.rests(i, now) >= 0:
                        continue
                    rank = 1
                    out = String(String("the shell") if all.bodies[i].slot < 0 else all.bodies[i].name, " ", doing(call.operation))
                    break
        if rank == 0 and rests and not busy:
            ref one = all.bodies[rests[0]]
            return (String(one.name, " ", self.waiting(self.rests(rests[0], now)), "; nothing else happens"), 2)
        if rank > 1 and rests:
            out += String("; ", all.bodies[rests[0]].name, " waits")
        return (out^, rank)

    def tell_now(mut self):
        """The line above the scene: it stands long enough to be read, unless something more important comes."""
        var next = self.happens()
        var time = milliseconds()
        if next[0] and next[0] != self.telling and (not self.playing or time - self.telling_from > 1000 or next[1] > max(self.telling_rank, 3) or time < self.telling_from):
            self.telling = next[0]
            self.telling_rank = next[1]
            self.telling_from = time

    def words(mut self, mut draws: List[Draw]) raises:
        var width = self.window.width()
        var height = self.window.height()
        var line = self.line_high()
        var side = line * 2 // 3
        self.buttons.clear()
        var now = self.story.real_at(self.shown)
        self.taken.clear()
        var plates = List[Rect]()
        self.weave(draws, now)
        var foot = self.loom.y - self.button_high() - line // 2
        if self.commands == 0:
            var slate = self.slate_place()
            var at = self.at_place((slate[0] - 1.25, slate[1] + 0.26, slate[2] + 1.29))
            var y = at[1]
            if self.narrow():
                y -= line * 9 + side
            else:
                y = min(y, height - line * 2 - len(offered()) * (self.button_high() + line // 2))
            var first = y
            self.write("Type a command, or press one:", side, y, PALE, draws)
            y += line * 3 // 2
            if self.narrow():
                self.offer(y, side, True, draws)
            for i in range(0 if self.narrow() else len(offered())):
                _ = self.button(offered()[i], i, side, y, i == 0, draws)
                y += self.button_high() + line // 2
            var intro = String("This is Dolly from inside. What you type below runs, and is then shown slowly. The ", len(self.shelves.books), " books are its files, as wide as they are large; the pillar is the kernel; the blue door leads to the browser.")
            var wide = min(line * 40, width - 2 * side)
            if (self.long_text(intro) // max(wide - line * 2, 1) + 2) * line * 5 // 4 > first:
                intro = "Dolly from inside. Its files are the books, the pillar is the kernel."
            if not self.tight():
                _ = self.paragraph(intro, side, side // 2, wide, PALE, draws)
        else:
            var real = self.story.to - self.story.from_
            var there = self.shown > self.story.lasts() - 0.01
            var told = String("It took ", time_told(real), ", recorded")
            self.write(told, side, side // 2, PALE, draws)
            self.taken.append(Rect(0, 0, min(line * 17, width), side // 2 + line * 5 // 2))
            var a = self.story.real_at(self.shown - 0.25)
            var b = self.story.real_at(self.shown + 0.25)
            var stretch = 0.5e9 / Float64(max(b - a, 1))
            var second = String("At ", time_told(now - self.story.from_), ", shown ", rounded(stretch, 0 if stretch >= 10 else 1), " times slower")
            if stretch < 1:
                second = String("At ", time_told(now - self.story.from_), ", ", rounded(1 / stretch, 1), " times faster: nothing but waiting")
            if there:
                second = "All of it shown" if self.waits_for_a_line() else "It still runs"
            self.write(second, side, side // 2 + line * 5 // 4, YELLOW, draws)
            var below = side // 2 + line * 3
            if there and self.chosen < 0:
                below = self.paragraph(self.what_happened(), side, below, min(line * 24, width - 2 * side - (0 if self.narrow() or not self.cramped() else line * 13)), PALE, draws) + line // 2
                if self.cramped() and self.waits_for_a_line():
                    if self.narrow():  # On the desk, under the terminal.
                        self.offer(foot - 7 * line, side, False, draws)
                    else:
                        var column = width - side
                        for i in range(len(offered())):
                            column = min(column, width - side - self.long_text(offered()[i]) - line)
                        for i in range(len(offered())):
                            _ = self.button(offered()[i], i, column, side + (self.button_high() + line // 3) * (i + 1), False, draws)
            if not there and self.chosen < 0:
                self.tell_now()
                var large = not self.narrow() and not self.cramped()
                var high = line * 2 if large else line * 3 // 2
                var says = self.telling.copy()
                var wide = self.long_text(says, large) + line
                var top = below if self.narrow() else (side + self.button_high() + line if large else below)
                if says and self.shown > 0.2 and wide > width - side:  # A phone's: in two lines, its end is not cut.
                    _ = self.paragraph(says, side // 2 + line // 2, top + line // 4, width - side - line // 2, YELLOW, draws)
                elif says and self.shown > 0.2:
                    var at = max((width - wide) // 2, 0) if not self.narrow() else side // 2
                    draws.append(Draw.fill(Rect(at, top, wide, high), 0xE0120F0D))
                    self.write(says, at + line // 2, top + (line // 6 if large else line // 4), YELLOW, draws, large)
                    self.taken.append(Rect(at, top, wide, high))
            var x = side
            if not self.narrow():
                foot = side
                x = width - side
                for text in (offered() if not self.cramped() else List[String]()):
                    x -= self.long_text(text) + line * 3 // 2
                x -= self.long_text("AgainHoldSpeed 1x") + line * 9 // 2
            x = self.button("Again", AGAIN, x, foot, there, draws)
            x = self.button("Go on" if not self.playing else "Hold", HOLD, x, foot, False, draws)
            x = self.button(String("Speed ", rounded(self.rate, 0), "x"), FASTER, x, foot, False, draws)
            if not self.cramped():
                for i in range(len(offered())):
                    x = self.button(offered()[i], i, x, foot, False, draws)
        plates.clear()
        if self.commands:
            for i in self.marked():
                var at = self.at_place(lerp(self.shelves.standing(i), (0.0, 0.0, 4.0), 0.01))
                var name = self.shelves.books[i].path
                if name.startswith("/workspace/"):
                    var short = String(name[byte=11:])
                    name = short^
                var text = String(name, "  ", size_told(self.shelves.books[i].size)) if self.shelves.books[i].path in self.written else name
                var wide = self.long_text(text) + line // 2
                var top = at[1] + line
                for _ in range(len(plates)):
                    for ref other in plates:
                        if abs(other.y - top) < line * 5 // 4 and at[0] - wide // 2 < other.x + other.width and other.x < at[0] + wide // 2:
                            top = other.y + line * 5 // 4
                plates.append(Rect(at[0] - wide // 2, top, wide, line * 5 // 4))
                self.taken.append(plates[len(plates) - 1].copy())
                draws.append(Draw.fill(Rect(at[0] - wide // 2, top, wide, line * 5 // 4), 0xE0120F0D))
                self.write(text, at[0] - wide // 2 + line // 4, top + line // 8, YELLOW if self.shelves.books[i].path in self.written else PALE, draws)
        var sheet_at = self.slate_place()
        var half = 1.4 if self.rise > 0.5 and not self.narrow() else 2.5
        var sheet = self.at_place((sheet_at[0] + half * 0.5, sheet_at[1] + 0.26, sheet_at[2] + (0.72 if half < 2 else 1.3)))
        # Names under the programs, none upon another.
        plates.clear()
        var close = self.cramped()
        var many = 0
        for i in range(len(self.story.bodies)):
            many += 1 if self.there(i) >= 0.5 else 0
        for i in range(len(self.story.bodies)):
            if self.there(i) < 0.5:
                continue
            var p = self.place_of(i)
            var at = self.at_place((p[0], p[1] - 0.6, p[2] - 0.15))
            if not at[2]:
                continue
            ref one = self.story.bodies[i]
            var name = one.name
            var under = String()
            var rest = self.rests(i, now)
            if one.to and now >= one.to:
                under = String("ended by signal ", one.signal) if one.signal else String("ended, ", one.status)
            elif self.story.bodies[i].slot < 0 and (self.commands == 0 or self.shown >= self.story.lasts()) and self.waits_for_a_line():
                under = "waits for a command"
                rest = max(rest, 0)
            elif rest >= 0:
                under = self.waiting(rest)
            elif not one.told and self.shown > self.story.shown_at(one.from_) + 1.5:
                under = "does not tape its calls"
            else:
                under = String(size_told(self.last_picture(i).used), " in use of ", size_told(self.size_of(i)), " of its own") if self.size_of(i) else "it starts"
            if many > 2 or close:
                under = "waits" if rest >= 0 else (under if (one.to and now >= one.to) or not self.size_of(i) else size_told(self.last_picture(i).used))
            var mid = at[0]
            var top = at[1]
            var wide = max(self.long_text(name), self.long_text(under)) + line
            top = min(top, (self.loom.y if self.commands else height) - line * 5 // 2)
            for _ in range(len(plates)):
                for ref other in plates:
                    if abs(other.y - top) < line * 9 // 4 and mid - wide // 2 < other.x + other.width and other.x < mid + wide // 2:
                        top = other.y - line * 19 // 8
            if self.commands and mid - wide // 2 < sheet[0] and top + line * 9 // 4 > sheet[1]:  # Not upon the terminal.
                if sheet[0] - mid < wide and not self.narrow():
                    mid = sheet[0] + wide // 2 + line // 4
                else:
                    top = self.at_place(self.top_of(i))[1] - line * 5 // 2
            mid = min(max(mid, wide // 2), width - wide // 2)
            plates.append(Rect(mid - wide // 2, top, wide, line * 9 // 4))
            self.taken.append(plates[len(plates) - 1].copy())
            draws.append(Draw.fill(Rect(mid - wide // 2, top, wide, line * 9 // 4), 0xC0120F0D))
            self.write(name, mid - self.long_text(name) // 2, top + line // 8, YELLOW, draws)
            self.write(under, mid - self.long_text(under) // 2, top + line * 9 // 8, BLUE if rest >= 0 else DIM, draws)
        # The lit rings' names, and the files on their way.
        for ring in range(g.RING_COUNT - 1, -1, -1):
            if bitcast[DType.float32](self.stage.frame[g.RINGS + ring]) > 0.5 and self.rise > 0.5 and not (self.narrow() and ring < 6):
                var at = self.at_place((1.0, -0.6, Float64(g.RING_LOW) + Float64(g.RING_PITCH) * (Float64(ring) + 0.72)))
                at = (at[0], max(at[1], line * 2 if not self.narrow() else 0), at[2])
                var found = self.settle(Rect(at[0], at[1] - line // 8, self.long_text(ring_name(ring)) + line * 2 // 3, line * 5 // 4), False)
                if not found:
                    continue
                draws.append(Draw.fill(found.value(), 0xC0120F0D))
                self.write(ring_name(ring), at[0] + line // 3, found.value().y + line // 8, PALE, draws)
                if self.narrow():
                    break
        for i in range(len(self.story.carries)):
            ref one = self.story.carries[i]
            if one.kind != s.FILE and one.kind != s.LOAD:
                continue
            var from_ = self.story.shown_at(one.from_)
            var to = max(self.story.shown_at(one.to) if one.to else self.story.lasts(), from_ + 0.35)
            if self.shown < from_ or self.shown > to + 0.4:
                continue
            var book = self.shelves.find(self.story.things[one.thing].name)
            if book < 0:
                if self.folder_read != self.story.things[one.thing].name or not self.folder_books:
                    continue
                book = self.folder_books[len(self.folder_books) // 2]
            var at = self.at_place(lerp(self.shelves.standing(book), (0.0, 0.0, 4.0), 0.05))
            if at[2] and at[0] > 0 and at[0] < width:
                var name = self.story.things[one.thing].name
                if name.startswith("/tmp/"):
                    name = String("/tmp/", s.base(name))
                var text = String(name, "  ", size_told(self.shelves.books[book].size if one.kind == s.LOAD else one.size))
                var wide = self.long_text(text)
                var x = min(max(at[0] - wide // 2, side), width - side - wide)
                var found = self.settle(Rect(x - line // 4, at[1] - line * 7 // 4, wide + line // 2, line * 5 // 4), True)
                if found:
                    draws.append(Draw.fill(found.value(), 0xC0120F0D))
                    self.write(text, x, found.value().y + line // 8, PALE, draws)
        # Where one is among the shelves.
        var signs = self.shelves.signs.copy()
        if self.narrow():
            signs[0].text = "/workspace"
        for ref sign in signs:
            var at = self.at_place((sin(sign.angle) * 14.8, cos(sign.angle) * 14.8, sign.z))
            var wide = self.long_text(sign.text) + line // 2
            var place = Rect(at[0] - wide // 2, at[1] - line // 2, wide, line)
            if not at[2] or not (self.commands == 0 or sign.text == signs[0].text or self.shown >= self.story.lasts()):
                continue
            var found = self.settle(place, False)
            if found and abs(found.value().y - place.y) < line * 2:
                place = found.value().copy()
                draws.append(Draw.fill(place, 0xD0120F0D))
                self.write(sign.text, place.x + line // 4, place.y, DIM, draws)
        self.taken.clear()  # What flies goes over the rest, none upon another.
        for flight in self.flights.copy():
            var at = self.at_place(flight.at)
            var wide = self.long_text(flight.text) + line // 2
            at = (at[0] + flight.side * (wide // 2 + line // 2), at[1], at[2])
            if at[2]:
                var place = Rect(at[0] - wide // 2, at[1] - line * 5 // 8, wide, line * 5 // 4)
                place = self.settle(place.copy(), True).or_else(place.copy())
                draws.append(Draw.fill(place, 0xF0120F0D))
                self.write(flight.text, place.x + line // 4, place.y + line // 8, YELLOW, draws)
        if self.story.net >= 0:
            var first = -1
            for i in range(len(self.story.carries)):
                if self.story.carries[i].kind == s.NET and first < 0:
                    first = i
            if first >= 0 and now >= self.story.carries[first].from_:
                var at = self.at_place((sin(Float64(g.DOOR_AT)) * 14.6, cos(Float64(g.DOOR_AT)) * 14.6, 4.9))
                var refused = self.story.refused and now >= self.story.refused
                var over = ("Dolly's policy on this page refuses:" if self.story.refusal == ACCESS else "The browser brings nothing back:") if refused else "The browser is asked:"
                var under = self.story.things[self.story.net].name
                var wide = max(self.long_text(over), self.long_text(under)) + line
                var x = min(max(at[0] - wide // 2, 0), max(width - wide, 0))
                draws.append(Draw.fill(Rect(x, at[1] - line * 5 // 2, wide, line * 9 // 4), 0xC0120F0D))
                self.write(over, x + line // 2, at[1] - line * 19 // 8, YELLOW if refused else BLUE, draws)
                self.write(under, x + line // 2, at[1] - line * 11 // 8, PALE, draws)
        if self.chosen >= 0 and self.chosen < len(self.story.calls):
            self.detail(draws)

    def paragraph(mut self, text: String, x: Int, y: Int, wide: Int, colour: UInt32, mut draws: List[Draw]) raises -> Int:
        """A text in lines no longer than that; where it ends."""
        var line = self.line_high()
        var lines = List[String]()
        var part = String()
        for word in text.split(" "):
            var longer = String(part, " ", word) if part else String(word)
            if part and self.long_text(longer) > wide - line:
                lines.append(part)
                part = String(word)
            else:
                part = longer
        lines.append(part)
        var ground = Rect(x - line // 3, y - line // 4, wide + line // 3, len(lines) * line * 5 // 4 + line // 2)
        self.taken.append(ground.copy())
        draws.append(Draw.fill(ground, 0xC0120F0D))
        for i in range(len(lines)):
            self.write(lines[i], x, y + i * line * 5 // 4, colour, draws)
        return y + len(lines) * line * 5 // 4 + line // 2

    def what_happened(self) -> String:
        """The command in a few sentences, from its story."""
        ref all = self.story
        var out = String()
        var started = List[Int]()
        for i in range(len(all.bodies)):
            if all.bodies[i].from_ > all.from_ and all.bodies[i].slot >= 0:
                started.append(i)
        if not started:
            out += "The shell did this itself, without starting a program."
        elif len(started) == 1:
            out += String("The shell started ", all.bodies[started[0]].name, ": its file was copied from the shelves into a new memory that no other program can see.")
        else:
            out += "Started: "
            for k in range(len(started)):
                out += String("" if k == 0 else (" and " if k == len(started) - 1 else ", "), all.bodies[started[k]].name)
            out += ". Each got a memory of its own that no other can see."
        for ref pipe in all.pipes:
            if pipe.writer >= 0 and pipe.reader >= 0 and pipe.size:
                out += String(" ", size_told(pipe.size), " went from ", all.bodies[pipe.writer].name, " through a pipe to ", all.bodies[pipe.reader].name, ".")
        var named = List[String]()
        for k in range(len(all.made) - 1, -1, -1):
            if all.made[k][1] in named or all.made[k][1].startswith("/dev/") or len(named) > 1:
                continue
            named.append(all.made[k][1])
            if all.made[k][1].startswith("/tmp/"):
                continue
            if all.made[k][2] < 0:
                out += String(" ", all.made[k][1], " is gone from the shelves.")
                continue
            out += String(" ", all.made[k][1], " was written, ", size_told(self.shelves.books[self.shelves.find(all.made[k][1])].size if self.shelves.find(all.made[k][1]) >= 0 else all.made[k][2]), ": a book on the shelves that is lit now.")
        for ref carry in all.carries:
            if carry.kind == s.SIGNAL:
                out += String(" Ctrl+C sent " if carry.size == 2 else " A signal reached ", all.bodies[carry.body].name, " signal 2, and it ended." if carry.size == 2 else String(": ", carry.size, ", and it ended."))
        if all.net >= 0:
            if not all.refused:
                out += " The page let the request out and the browser brought the answer."
            elif all.refusal == ACCESS:
                out += " Dolly's policy on this page did not let the request out."
            else:
                out += " Dolly's page let the request out, but the browser gave nothing back: the site does not let other pages read it, or cannot be reached. A browser does not say which."
        for i in started:
            if all.bodies[i].to == 0:
                out += String(" ", all.bodies[i].name, " still runs.")
            elif all.bodies[i].status and not all.bodies[i].signal:
                out += String(" ", all.bodies[i].name, " ended with status ", all.bodies[i].status, ".")
        return out

    def waiting(self, rest: Int) -> String:
        ref one = self.story.rests[rest]
        if one.operation == s.WAIT:
            return "waits for a program to end"
        if one.operation == s.SLEEP:
            return "sleeps"
        if one.operation == s.READ and one.thing >= 0:
            var kind = self.story.things[one.thing].kind
            return "waits for bytes in its pipe" if kind == s.READS else "waits for a key"
        if one.operation == s.WRITE:
            return "waits: its pipe is full" if one.thing >= 0 and self.story.things[one.thing].kind == s.WRITES else "writes"
        if one.operation == s.TERMINAL or one.operation == s.POLL:
            return "waits for a key"
        return "waits"

    def weave(mut self, mut draws: List[Draw], now: Int) raises:
        """The loom: a thread for each program, a mark for each call, time from left to right as it is shown."""
        var width = self.window.width()
        var height = self.window.height()
        var line = self.line_high()
        var rows = 0
        for ref body in self.story.bodies:
            rows += 1 if body.told or body.from_ >= self.story.from_ else 0
        if self.commands == 0:
            self.loom = Rect(0, height, width, 0)
            return
        var tall = min(max(line * 2 // 3, 8), line * 7 // max(rows, 1))
        var high = tall * max(rows, 1) + line // 2
        self.loom = Rect(0, height - high, width, high)
        draws.append(Draw.fill(self.loom, 0xE0120F0D))
        var last = max(self.story.lasts(), 0.001)
        var names = line * 5
        var wide = Float64(width - names - line // 2)
        var row = 0
        var rows_of = List[Int](length=len(self.story.bodies), fill=-1)
        for i in range(len(self.story.bodies)):
            ref body = self.story.bodies[i]
            if not body.told and body.from_ < self.story.from_:
                continue
            rows_of[i] = row
            var y = self.loom.y + line // 4 + row * tall
            var from_ = names + Int(self.story.shown_at(body.from_) / last * wide)
            var to = names + Int((self.story.shown_at(body.to) if body.to else last) / last * wide)
            draws.append(Draw.fill(Rect(from_, y + tall // 2 - 1, max(to - from_, 1), 2), 0xFF3C4448))
            if tall >= line * 2 // 3:
                self.write(String(body.name), line // 2, y + tall // 2 - line // 2, DIM, draws)
            row += 1
        for ref rest in self.story.rests:
            if rows_of[rest.body] < 0:
                continue
            var y = self.loom.y + line // 4 + rows_of[rest.body] * tall
            var from_ = names + Int(self.story.shown_at(rest.from_) / last * wide)
            var to = names + Int((self.story.shown_at(rest.to) if rest.to else last) / last * wide)
            draws.append(Draw.fill(Rect(from_, y + tall // 2 - 1, max(to - from_, 1), 2), 0xFF9A5A20))
        var marks = 0
        for i in range(len(self.story.calls)):
            ref call = self.story.calls[i]
            if call.operation >= 0x20000000 or marks > 3000:
                continue
            var body = self.story.of(self.story.pids[call.body])
            if body < 0 or rows_of[body] < 0:
                continue
            marks += 1
            var y = self.loom.y + line // 4 + rows_of[body] * tall
            var x = names + Int(self.spans[i][0] / last * wide)
            var ring = ring_of(call.operation)
            var colour = AMBER if ring < 6 else (TEAL if ring < 12 else (YELLOW if ring < 16 else BLUE))
            draws.append(Draw.fill(Rect(x, y + tall // 6, max(Int(wide / 600), 2), tall * 2 // 3), colour if i != self.chosen else 0xFFFFFFFF))
        var x = names + Int(min(self.shown / last, 1.0) * wide)
        draws.append(Draw.fill(Rect(x - 1, self.loom.y, 3, high), 0xFFFFFFFF))

    def detail(mut self, mut draws: List[Draw]) raises:
        """The call one looks at: who asked what, and its bytes."""
        ref call = self.story.calls[self.chosen]
        var line = self.line_high()
        var width = self.window.width()
        var wide = min(line * 26, width - line)
        var body = self.story.of(self.story.pids[call.body])
        var lines = List[String]()
        lines.append(String(self.story.bodies[body].name if body >= 0 else "?", ": ", call_name(call.operation)))
        var about = String("took ", time_told(call.to - call.from_) if call.to else "has not ended")
        if call.result < 0:
            about += String(", refused (", -call.result, ")")
        lines.append(about)
        var at = call.at
        var count = call.request
        if call.answer > 0 and (call.operation == s.READ or call.operation == s.PREAD or call.operation == s.READ_DIRECTORY):
            at = call.at + call.request
            count = call.answer
            lines.append(String(size_told(call.result), ":"))
        elif call.operation == s.WRITE:
            at += 16
            count -= 16
            lines.append(String(size_told(call.asked - 16), ":"))
        elif call.operation == s.OPEN or call.operation == s.STAT:
            at += 16
            count -= 16
        elif call.operation == s.SPAWN:
            at += 72
            count -= 72
        var letters = max((wide - line) // max(self.long_text("0"), 1), 8)
        var part = String()
        for i in range(at, at + max(count, 0)):
            var byte = self.story.bytes[i]
            if byte == 10 or part.byte_length() >= letters:
                lines.append(part)
                part = String()
                if len(lines) > 14:
                    break
                if byte == 10:
                    continue
            part += chr(Int(byte)) if byte >= 32 and byte < 127 else "."
        if part and len(lines) <= 14:
            lines.append(part)
        var place = Rect(width - wide - line // 2, line * 4, wide, line * (len(lines) + 1))
        draws.append(Draw.fill(place, 0xF0120F0D))
        draws.append(Draw.fill(Rect(place.x, place.y, 3, place.height), YELLOW))
        for i in range(len(lines)):
            self.write(lines[i], place.x + line // 2, place.y + line // 2 + i * line, YELLOW if i == 0 else (DIM if i < 3 else PALE), draws)

    # Time goes on

    def step(mut self) raises:
        var now = milliseconds()
        var seconds = Float64(min(now - self.drawn, 100)) / 1000
        self.drawn = now
        self.listen()
        if self.playing:
            var before = self.shown
            # What has ended fades, once nothing more is to come.
            self.shown = max(min(self.shown + seconds * self.rate, self.story.lasts() + (FADES if self.waits_for_a_line() else 0.0)), min(self.shown, self.story.lasts() + FADES))
            if self.shown != before:
                self.still = 0
        if self.running and self.waits_for_a_line() and self.shown >= self.story.lasts() and len(self.story.calls) > 3 and now - self.began // 1_000_000 > 600:
            self.running = False
        if self.commands == 0:  # Until a command has run the terminal stays before one: it is all there is to do.
            self.up = False
            self.turn_to = 0
            self.near_to = 1
        var toward = 1.0 if self.up else 0.0
        if self.rise != toward:
            var change = seconds / 1.3
            self.rise = min(self.rise + change, 1.0) if self.up else max(self.rise - change, 0.0)
            self.still = 0
        if abs(self.turn_to - self.turn) + abs(self.near_to - self.near) > 0.0005:
            var k = 1 - exp(-seconds * 9)
            self.turn += (self.turn_to - self.turn) * k
            self.near += (self.near_to - self.near) * k
            self.still = 0
        if self.shelves.changed:
            self.shelves.changed = False
            if len(self.shelves.packed) > self.book_room:
                self.book_room = len(self.shelves.packed) + 30_000
                self.books = self.device.buffer(self.book_room)
            self.device.write(self.books, 0, self.shelves.packed.unsafe_ptr(), len(self.shelves.packed))
            self.still = 0
        if self.slate.changed:
            self.slate.changed = False
            self.device.write(self.cells, 0, self.slate.cells.unsafe_ptr(), len(self.slate.cells))
            self.still = 0
        if self.light() < 1:
            self.still = 0
        self.set_up()
        var bytes = len(self.stage.tapes)
        if bytes:
            var packed = List[UInt32](length=min(bytes // 4 + 1, 1 << 16), fill=0)
            for i in range(min(bytes, 1 << 18)):
                packed[i >> 2] |= UInt32(Int(self.stage.tapes[i])) << UInt32((i & 3) * 8)
            self.device.write(self.tapes, 0, packed.unsafe_ptr(), len(packed))
        self.still += 1
        self.stage.frame[g.SAMPLES] = UInt32(self.samples)
        self.stage.frame[g.SHAKE] = UInt32(self.frames * self.samples & 0xFFF)
        self.stage.put(g.KEEP, 0 if self.still < 2 else min(Float64(self.still - 1) / Float64(self.still), 0.95))
        self.device.write(self.frame, 0, self.stage.frame.unsafe_ptr(), len(self.stage.frame))
        var width = self.window.width()
        var height = self.window.height()
        var draws = List[Draw]()
        if self.frames < 2:  # The card needs a moment for the room: the terminal alone is there at once.
            self.sheet(draws)
        else:
            if self.risen == 0:
                self.risen = now
            self.device.submit[g.room, 1](
                width, height, words(self.window.compositor.screen), words(self.held), read_words(self.frame), read_words(self.books), read_words(self.memory), read_words(self.tapes),
                read_words(self.cells), read_words(self.signs),
            )
        self.words(draws)
        var damage: List[Rect] = [Rect(0, 0, width, height)]
        self.window.compositor.draw(draws, damage)
        self.window.given.show(self.window.window, self.window.compositor.device, self.window.compositor.screen, damage)
        self.frames += 1

    def paced(mut self, took: Float64):
        """More rays where the card has time for them."""
        self.slow += (took - self.slow) * 0.1
        if self.frames % 30 == 0:
            if self.slow > 19 and self.samples > 1:
                self.samples -= 1
            elif self.slow < 17.2 and self.samples < 4 and self.frames % 120 == 0:
                self.samples += 1

    # Hands and keys

    def act(mut self, does: Int) raises:
        if does == AGAIN:
            self.shown = 0
            self.playing = True
            self.up = True
            self.chosen = -1
        elif does == HOLD:
            self.playing = not self.playing
        elif does == FASTER:
            self.rate = 1 if self.rate > 3 else self.rate * 2
        elif does < len(offered()) and self.waits_for_a_line():
            self.slate.send(String("\x15", offered()[does]))
            self.given()
            self.slate.send("\r")

    def to_terminal(mut self):
        """Who types sees the terminal: on a phone, or where the room hides it, its turn is taken back."""
        var slate = self.slate_place()
        var at = self.at_place((slate[0], slate[1], slate[2] + 0.6))
        if self.by_finger or not at[2] or at[0] < 0 or at[0] > self.window.width() or at[1] < 0 or at[1] > self.window.height():
            self.turn_to = 0
            self.near_to = 1
            if self.narrow() and self.waits_for_a_line():
                self.up = False

    def key(mut self, record: Record) raises:
        var name = String(record.key())
        var code = String(record.code())
        if self.by_loom and record.action != RELEASE:
            if name == "ArrowRight" or name == "ArrowLeft":
                self.next(1 if name == "ArrowRight" else -1)
                return
            if name == " ":
                self.act(HOLD)
                return
            if name == "Escape":
                self.by_loom = False
                self.chosen = -1
                return
            self.by_loom = False
        var control = record.modifiers & 2 != 0
        var shift = record.modifiers & 1 != 0
        if record.action != RELEASE and (code == "KeyV" and (control and shift or record.modifiers & 8 != 0) or code == "Insert" and shift or code == "Paste"):
            self.slate.paste()
            return
        if record.action != RELEASE:
            self.to_terminal()
            if name == "Enter":
                self.given()
        self.slate.key(record)

    def next(mut self, by: Int):
        """The next call, or the one before."""
        self.playing = False
        var i = self.chosen
        if i < 0:
            i = 0
            while i + 1 < len(self.spans) and self.spans[i][0] < self.shown:
                i += 1
        while True:
            i += by
            if i < 0 or i >= len(self.story.calls):
                return
            if self.story.calls[i].operation < 0x20000000:
                break
        self.chosen = i
        self.shown = self.spans[i][0] + 0.05
        self.still = 0

    def scrub(mut self, x: Float64, choose: Bool):
        var names = self.line_high() * 5
        var wide = Float64(self.window.width() - names - self.line_high() // 2)
        self.shown = min(max((x - Float64(names)) / wide, 0.0), 1.0) * self.story.lasts()
        self.playing = False
        self.by_loom = True
        self.still = 0
        if choose:
            var best = -1
            var far = 1e9
            var row = 0
            for i in range(len(self.spans)):
                var d = abs(self.spans[i][0] - self.shown)
                if self.story.calls[i].operation < 0x20000000 and d < far:
                    far = d
                    best = i
            self.chosen = best
            _ = row

    def pointer(mut self, action: UInt32, x: Float64, y: Float64) raises:
        if action == PRESS:
            self.from_x = x
            self.from_y = y
            self.x = x
            self.y = y
            self.moved = 0
            for button in self.buttons.copy():
                ref p = button.place
                if x >= Float64(p.x) and x < Float64(p.x + p.width) and y >= Float64(p.y) and y < Float64(p.y + p.height):
                    self.act(button.does)
                    self.hold = 0
                    return
            self.hold = 2 if self.loom.height > 0 and y >= Float64(self.loom.y) else 1
            if self.hold == 2:
                self.scrub(x, True)
        elif action == MOVE:
            if self.hold == 2:
                self.scrub(x, True)
            elif self.hold == 1:
                self.moved += abs(x - self.x) + abs(y - self.y)
                if self.moved > 6:
                    self.up = True
                    self.turn_to = min(max(self.turn_to - (x - self.x) / Float64(self.window.width()) * 2.4, -1.5), 1.5)
                    self.near_to = min(max(self.near_to * exp(-(y - self.y) / Float64(self.window.height()) * 1.6), 0.45), 1.05)
            self.x = x
            self.y = y
        elif action == RELEASE:
            if self.hold == 1 and self.moved <= 6:
                self.touched(x, y)
            self.hold = 0

    def with_fingers(mut self) raises:
        """From now on the page shows its Keyboard, and Ctrl+C beside it."""
        if not self.by_finger and self.fingers:
            self.by_finger = True
            self.fingers.value().buttons(["Ctrl+C"])

    def touch(mut self, touch: Touch) raises:
        """The first finger is the pointer; the page's own button is Ctrl+C."""
        if touch.phase == BUTTON:
            self.slate.send("\x03")
            return
        var x = Float64(touch.x)
        var y = Float64(touch.y)
        var ended = touch.phase == UP or touch.phase == CANCEL
        if self.other >= 0 or (self.finger >= 0 and touch.phase == DOWN):  # Two fingers: nearer, farther, round.
            if self.other < 0:
                self.other = Int(touch.id)
                self.other_x = x
                self.other_y = y
                self.hold = 0
                self.up = True
                return
            if Int(touch.id) != self.finger and Int(touch.id) != self.other:
                return
            var before = sqrt((self.x - self.other_x) ** 2 + (self.y - self.other_y) ** 2)
            var middle = (self.x + self.other_x) / 2
            if Int(touch.id) == self.finger:
                self.x = x
                self.y = y
            else:
                self.other_x = x
                self.other_y = y
            var after = sqrt((self.x - self.other_x) ** 2 + (self.y - self.other_y) ** 2)
            self.near_to = min(max(self.near_to * max(before, 20) / max(after, 20), 0.45), 1.05)
            self.turn_to = min(max(self.turn_to - ((self.x + self.other_x) / 2 - middle) / Float64(self.window.width()) * 2.4, -1.5), 1.5)
            if ended:
                self.other = -1
                self.finger = -1  # The one that stays does nothing until it is lifted.
            return
        if self.finger < 0:
            if touch.phase != DOWN:
                return
            self.finger = Int(touch.id)
            self.with_fingers()
        if Int(touch.id) != self.finger:
            return
        if ended:
            self.finger = -1
        self.pointer(PRESS if touch.phase == DOWN else (RELEASE if ended else MOVE), x, y)

    def touched(mut self, x: Float64, y: Float64):
        """The terminal brings one to the desk and the keys to it; the room brings one up."""
        var slate = self.slate_place()
        var k = smooth(self.rise)
        var high = 1.32 - 0.60 * k
        var at = self.at_place((slate[0], slate[1], slate[2] + high / 2))
        var left = self.at_place((slate[0] - 1.25 + 0.56 * k, slate[1], slate[2] + high / 2))
        var top = self.at_place((slate[0], slate[1], slate[2] + high))
        var on = abs(x - Float64(at[0])) < Float64(at[0] - left[0]) and abs(y - Float64(at[1])) < Float64(at[1] - top[1])
        self.by_loom = False
        self.up = not on

    def sized(mut self, width: Int, height: Int, pixels: Int) raises:
        self.leaving.clear()
        self.leaving.append(self.window.compositor.screen.copy())
        self.window.resize(width, height)
        self.held = self.device.buffer(width * height * 3)
        if pixels != self.pixels:
            self.atlas.size(pixels)
            self.title.size(pixels * 8 // 5)
            self.pixels = pixels
        if self.narrow() or height < self.line_high() * 24:  # Fewer letters, twice as large.
            self.slate.fit(40, 10)
        else:
            self.slate.fit(72, 18)
        self.still = 0

    def tell(self) raises:
        """What is going on, for whoever asks at a shell."""
        var out = String("frames ", self.frames, "\nsamples ", self.samples, "\nframe_ms ", self.slow, "\nshown ", self.shown, "\nlasts ", self.story.lasts(), "\ncalls ", len(self.story.calls), "\nbooks ", len(self.shelves.books), "\ncommands ", self.commands, "\nprompt ", 1 if self.waits_for_a_line() else 0, "\nreal ", self.story.to - self.story.from_, "\n")
        for ref body in self.story.bodies:
            out += String("body ", body.pid, " ", body.parent, " ", body.name, " slot ", body.slot, " calls ", body.calls, " own ", body.own, " pictures ", len(body.pictures), " ", "lives" if body.to == 0 else "ended", " ", body.line, "\n")
        for ref carry in self.story.carries:
            out += String("carry ", carry.kind, " ", self.story.bodies[carry.body].name, " ", "in " if carry.inward else "out ", carry.size, " ", self.story.things[carry.thing].name if carry.thing >= 0 else "signal", "\n")
        for ref pipe in self.story.pipes:
            out += String("pipe ", pipe.writer, " ", pipe.reader, " ", pipe.size, " ", pipe.out, "\n")
        for button in self.buttons:
            out += String("button ", button.does, " ", button.place.x + button.place.width // 2, " ", button.place.y + button.place.height // 2, "\n")
        with open(String(STATE, "/state"), "w") as file:
            file.write(out)


def main() raises:
    makedirs(STATE, exist_ok=True)
    if not getenv("MACHINE_TAPES"):
        makedirs("/tape", exist_ok=True)
    var ending = Ending()
    var start = perf_counter_ns()
    var app = App(Window("Machine", 1280, 800))
    var starts = String("ready ", Int(perf_counter_ns() - start) // 1_000_000)
    var records = List[Record]()
    var touches = List[Touch]()
    var waiting = False
    var shown = True
    var told_at = 0
    var began = perf_counter_ns()
    while not app.slate.ended:
        var fds: List[PollFd] = [PollFd(app.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0), app.slate.watched()]
        if app.fingers:
            fds.append(PollFd(app.fingers.value().records.fd, POLL_IN, 0))
        _ = poll(Span(fds), 100 if waiting or not shown else 0)
        if fds[2].revents != 0:
            app.slate.happened(fds[2].revents)
        if app.fingers and fds[3].revents & POLL_IN:
            touches.clear()
            _ = app.fingers.value().read(touches)
            for touch in touches:
                app.touch(touch)
        if fds[1].revents != 0:
            break
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = app.window.read(records)
            var running = True
            for ref record in records:
                if record.type == FRAME:
                    waiting = False
                    app.paced(Float64(Int(perf_counter_ns() - began)) / 1e6)
                    began = perf_counter_ns()
                elif record.type == RESIZE:
                    app.sized(Int(record.x), Int(record.y), max(Int(16 * record.scale() // 1000), min(Int(record.y) // 52, 40), 13))
                    waiting = False
                    if record.scale() >= 2500 or app.narrow() and record.scale() >= 2000:  # A phone's screen.
                        app.with_fingers()
                elif record.type == POINTER:
                    app.pointer(record.action, Float64(record.x), Float64(record.y))
                elif record.type == SCROLL:
                    app.near_to = min(max(app.near_to * exp(Float64(Int(record.y)) / 30_000), 0.45), 1.05)
                elif record.type == DROPPED:  # Releases may be among what was lost.
                    app.hold = 0
                    app.finger = -1
                    app.other = -1
                elif record.type == KEY:
                    app.key(record)
                elif record.type == TEXT:
                    app.to_terminal()
                    var text = String(record.text())
                    if text.endswith("\r"):  # The page gives a command that was pressed before the hall was there.
                        app.given()
                    app.slate.send(text)
                elif record.type == SHOWN:
                    shown = record.action == 1
                elif record.type == CLOSE:
                    running = False
            if not running:
                break
        if not waiting and shown:
            app.step()
            waiting = True
            if app.frames < 4:  # How long the start takes: the program ready, then its first pictures.
                starts += String(" picture ", Int(perf_counter_ns() - start) // 1_000_000)
                with open(String(STATE, "/start"), "w") as file:
                    file.write(starts, "\n")
            if milliseconds() - told_at > 300:
                told_at = milliseconds()
                app.tell()
