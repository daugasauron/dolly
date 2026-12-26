"""every-byte: the computer this runs in, seen from inside. The ground is every file, byte by byte; a program that runs is its own file,
stood up; beams are what its calls of the kernel carry. A letter of the running banner is a byte one can pull."""

from std.collections import Dict
from std.ffi import external_call
from std.math import cos, exp, floor, log2, sin, sqrt
from std.os import getenv, makedirs
from std.os.path import exists, getsize
from std.time import perf_counter_ns

from aretha import Draw, Rect
from aretha.draws import FILL
from tina import CLOSE, DROPPED, FRAME, KEY, MOVE, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SCROLL, SHOWN, TEXT, Ending, PollFd, Record, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Fingers, Touch
from whitney.text import Atlas, Font, default_atlas, regular_font
from whitney.window import Window

import plate as p
import story as s
from banner import LETTERS, Banner
from lots import Lots
from near import Near, Told
from scene import GOLD, ICE, P, Scene
from slate import Slate

comptime STATE = "/tmp/every-byte"
comptime YELLOW: UInt32 = 0xFF5AD0F2
comptime PALE: UInt32 = 0xFFDCE6EE
comptime DIM: UInt32 = 0xFFB0A494
comptime DARK: UInt32 = 0xF01A1614
comptime GROUND: UInt32 = 0xFF0F0C0B

comptime AGAIN = 100  # What a button does; below it a command.
comptime HOLD = 101
comptime WIDE = 104.0  # A standing program's side, and how far from the next.
comptime APART = 190.0
comptime FARTHEST = 1.0  # The first view.
comptime TURNS = 0.3  # Farther than this a drag goes round the plate, nearer along it.
comptime LARGE = 7.0  # At its nearest so many bytes fit the picture's shorter side.
comptime READABLE = 14.0  # Pixels a byte is large, from which on it is named.
comptime BANNER = 1 << 30  # The banner's place among the programs'.
comptime BANNER_TALL = 190.0
comptime RISES = 0.5  # Shown seconds in which a program stands up, or lies down.
comptime LONGEST = 9.0  # A command goes by in no more seconds.
comptime FLIES = 1.1  # How long a beam is on its way, and how long its light stays.
comptime FADES = 1.1
comptime SOLID = 512  # Pixels, the side of a mask that covers everything.
comptime TAU = 6.283185307179586


def milliseconds() -> Int:
    return Int(perf_counter_ns()) // 1_000_000


def font(pixels: Int) raises -> Font:
    var path = getenv("EVERY_BYTE_FONT")
    return Font(path, pixels) if path else regular_font(pixels)


def offered() -> List[String]:
    return ["ls /bin | grep s | wc -l", "cc hello.c && ./a.out", "curl -w '\\n' https://api.github.com/zen"]


def smooth(x: Float64) -> Float64:
    var t = min(max(x, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def size_told(bytes: Int) -> String:
    if bytes == 1:
        return "1 byte"
    if bytes < 4096:
        return String(bytes, " bytes")
    if bytes < 4 << 20:
        return String(bytes >> 10, " KB")
    return String(bytes >> 20, " MB")


def files() raises -> String:
    """Every file, a line each: its size, its kind and its path."""
    if getenv("EVERY_BYTE_FILES"):
        with open(getenv("EVERY_BYTE_FILES"), "r") as file:
            return file.read()
    var length = 0
    var text = external_call["computer_files", Pointer[UInt8, ImmUntrackedOrigin]](Pointer(to=length))
    return String(from_utf8_lossy=Span(unsafe_ptr=text, length=length))


@fieldwise_init
struct Button(Copyable, Movable):
    var does: Int
    var place: Rect


struct App(Movable):
    var window: Window
    var scene: Scene
    var lots: Lots
    var story: s.Story
    var slate: Slate
    var banner: Banner
    var small: Atlas
    var large: Atlas
    var letter: Atlas
    var pixels: Int
    var scale: Int  # The screen's, in thousandths.
    var tapes: String
    var piece: List[UInt8]
    var shown: Float64  # How far the command is shown, in shown seconds.
    var playing: Bool
    var commands: Int
    var began: Int
    var turn: Float64
    var turn_to: Float64
    var near: Float64
    var near_to: Float64
    var off: Tuple[Float64, Float64]  # The place looked at, from the first view's,
    var held_at: Optional[Tuple[Float64, Float64]]  # and the pixel whose place stays there on the way.
    var aside: Tuple[Float64, Float64]  # What is left of the way from beside a file to its nearest byte.
    var panels: Float64  # How far the letters' plate, the title and the commands are there: the bytes have the picture from near.
    var solid: Int
    var bytes: Near
    var buttons: List[Button]
    var strip: Rect
    var signs: List[Rect]  # Where words stand over the plate.
    var screen: Rect  # The terminal's place, and the banner's letters'.
    var cells: Rect
    var hold: Int  # What a press holds: 0 nothing, 1 the plate, 2 the strip, 3 a letter, 4 the terminal.
    var held: Int  # Which letter, and what it was as it was taken.
    var held_as: Int
    var taken: Int  # When a letter was last pulled, 0: never.
    var x: Float64
    var y: Float64
    var from_y: Float64
    var moved: Float64
    var chosen: Int  # The lot one has touched, -1 none.
    var stands: List[Tuple[Int, Float64, Float64]]  # Where each program stands.
    var flying: List[Tuple[String, P, Bool]]  # Words on their way, and whether to the screen.
    var new: Int  # The lot a file has just got, -1 none, and since when.
    var new_at: Int
    var pulses: List[Tuple[Int, Bool]]  # When the banner wrote, and whether with a hand's letter.
    var drawn: Int
    var frames: Int
    var slow: Float64
    var samples: Int
    var most: Int
    var fingers: Optional[Fingers]
    var finger: Int
    var other: Int
    var other_x: Float64
    var other_y: Float64
    var by_finger: Bool
    var memories: List[Tuple[Int, Int]]
    var started: Int

    def __init__(out self, var window: Window) raises:
        self.window = window^
        self.scene = Scene(self.window.compositor.device)
        self.lots = Lots(self.window.compositor.device, files())
        self.story = s.Story()
        var letters = Atlas(font(17), self.window.compositor) if getenv("EVERY_BYTE_FONT") else default_atlas(self.window.compositor, 17)
        self.slate = Slate(letters^, self.window.compositor, 60, 12)
        self.story.shell = Int(self.slate.shell) if not getenv("EVERY_BYTE_TAPES") else 0
        self.banner = Banner()
        self.pixels = 17
        self.scale = 1000
        self.small = Atlas(font(17), self.window.compositor)
        self.large = Atlas(font(27), self.window.compositor)
        self.letter = Atlas(font(60), self.window.compositor)
        self.tapes = getenv("EVERY_BYTE_TAPES") if getenv("EVERY_BYTE_TAPES") else "/tape"
        self.piece = List[UInt8](length=1 << 18, fill=0)
        self.shown = 0
        self.playing = False
        self.commands = 0
        self.began = 0
        self.turn = -0.42
        self.turn_to = -0.42
        self.near = 1
        self.near_to = 1
        self.off = (0.0, 0.0)
        self.held_at = None
        self.aside = (0.0, 0.0)
        self.panels = 1
        self.solid = self.window.compositor.mask(SOLID, SOLID)
        var solid = List[UInt8](length=SOLID * SOLID, fill=255)
        self.window.compositor.write_mask(self.solid, solid.unsafe_ptr().as_imm())
        self.bytes = Near()
        self.bytes.shapes(self.window.compositor.device, self.lots, font(p.SHAPE_TALL))
        self.buttons = List[Button]()
        self.strip = Rect(0, 0, 0, 0)
        self.signs = List[Rect]()
        self.screen = Rect(0, 0, 0, 0)
        self.cells = Rect(0, 0, 0, 0)
        self.hold = 0
        self.held = -1
        self.held_as = 0
        self.taken = 0
        self.x = 0
        self.y = 0
        self.from_y = 0
        self.moved = 0
        self.chosen = -1
        self.stands = List[Tuple[Int, Float64, Float64]]()
        self.flying = List[Tuple[String, P, Bool]]()
        self.new = -1
        self.new_at = 0
        self.pulses = List[Tuple[Int, Bool]]()
        self.drawn = milliseconds()
        self.frames = 0
        self.slow = 8
        self.samples = 1
        self.most = 4
        self.fingers = None
        self.finger = -1
        self.other = -1
        self.other_x = 0
        self.other_y = 0
        self.by_finger = False
        self.memories = List[Tuple[Int, Int]](length=p.MOST_BLOCKS, fill=(-1, -1))
        self.started = milliseconds()
        try:
            self.fingers = Fingers()
        except:
            pass  # No fingers here.

    # What the programs have taped

    def replays(self) -> Bool:
        return self.tapes != "/tape"

    def listen(mut self) raises:
        if self.commands == 0 and self.replays():
            return
        var which = Int32(0)
        for _ in range(64):
            var got = external_call["computer_tapes", Int](self.tapes.as_c_string_span().unsafe_ptr(), Pointer(to=which), self.piece.unsafe_ptr(), len(self.piece))
            if got <= 0:
                break
            var pid = Int(String(self.tape_name(Int(which))[byte=0:7]))
            self.story.add(Int(which), pid, Span(self.piece)[:got])
        while self.story.asked:
            var one = self.story.asked.pop(0)
            var count = String(10000 + one[1])
            var done = String(self.tapes, "/", self.tape_name(one[0]), ".", String(count[byte=1:5]))
            _ = external_call["computer_tape", Int32](one[2].as_c_string_span().unsafe_ptr(), done.as_c_string_span().unsafe_ptr())
        if self.story.changed:
            self.story.tell()

    def tape_name(self, which: Int) -> String:
        var name = List[UInt8](length=64, fill=0)
        var length = external_call["computer_tape_name", Int](Int32(which), name.unsafe_ptr())
        return String(from_utf8_lossy=Span(name)[:length])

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
        if not self.replays():
            self.listen()
            for tape in self.story.done():
                external_call["computer_forget", NoneType](self.tapes.as_c_string_span().unsafe_ptr(), Int32(tape))
        self.commands += 1
        self.story.command(0 if self.replays() else Int(perf_counter_ns()))
        self.began = Int(perf_counter_ns())
        self.shown = 0
        self.playing = True
        self.chosen = -1
        self.new = -1
        var stay = List[Tuple[Int, Float64, Float64]]()
        for one in self.stands:
            var lives = one[0] == BANNER
            for ref body in self.story.bodies:
                lives = lives or body.pid == one[0]
            if lives:
                stay.append(one)
        self.stands = stay^

    # What stands where

    def tall(self) -> Bool:
        return self.window.height() > self.window.width()

    def pace(self) -> Float64:
        """Shown seconds in one of the visitor's."""
        return max((self.story.lasts() - self.start()) / LONGEST, 1.0)

    def start(self) -> Float64:
        """Where the time shown begins: with the first program of the command, after its letters were typed."""
        for ref body in self.story.bodies:
            if body.parent != 0 and body.slot >= 0:
                return max(self.story.shown_at(body.from_) - 0.3, 0.0)
        return 0

    def there(self, body: Int) -> Float64:
        """How far a program stands up at the moment shown."""
        ref one = self.story.bodies[body]
        var from_ = self.story.shown_at(one.from_)
        var rises = RISES * self.pace()
        var out = 1.0 if one.parent == 0 else smooth((self.shown - from_) / rises)
        if one.to:
            # However short its run, it stands up first.
            out *= 1 - smooth((self.shown - max(self.story.shown_at(one.to), from_ + 1.5 * rises)) / rises - 0.6)
        return out

    def lot_of(self, path: String) -> Int:
        return self.lots.find(path)

    def foot(mut self, pid: Int, front: Bool) -> Tuple[Float64, Float64, Float64, Float64]:
        """The ground a program stands on: those of a command in a row, as they began, the shell and the banner behind. It keeps it."""
        for one in self.stands:
            if one[0] == pid:
                return (one[1] - WIDE / 2, one[2] - WIDE / 2, WIDE, WIDE)
        var best: Tuple[Float64, Float64, Float64] = (1e9, 0.0, 0.0)
        for row in range(4):
            for column in range(4 if row == 0 else 3):
                var x = 210 + Float64(column) * 218 + (0.0 if row % 2 == 0 else 114.0)
                var z = 790 - Float64(row) * 200
                var free = True
                for other in self.stands:
                    free = free and (other[1] != x or other[2] != z)
                var far = Float64(row * 4 + column) if front else abs(Float64(row) - 1.0) * 4 + (Float64(column) if pid == BANNER else Float64(3 - column))
                if free and far < best[0]:
                    best = (far, x, z)
        self.stands.append((pid, best[1], best[2]))
        return (best[1] - WIDE / 2, best[2] - WIDE / 2, WIDE, WIDE)

    def height_of(self, body: Int) -> Float64:
        """As high as its memory is large, each doubling as much higher."""
        ref one = self.story.bodies[body]
        var used = 0
        for ref picture in one.pictures:
            used = max(used, picture.used)
        if not used:
            used = one.last_picture.used
        return min(165 + 26 * log2(Float64(used) / 4096 + 1), 370)

    def top(mut self, body: Int) -> P:
        var foot = self.foot(self.story.bodies[body].pid, self.story.bodies[body].parent != 0)
        return (foot[0] + foot[2] / 2, self.height_of(body) * self.scene.stands * max(self.there(body), 0.02), foot[1] + foot[3] / 2)

    def remember(mut self, memory: Int, body: Int) raises:
        """The program's memory as it was at the moment shown, what changed last brighter."""
        ref one = self.story.bodies[body]
        var now = self.story.real_at(self.shown)
        var which = -1
        for i in range(len(one.pictures)):
            if one.pictures[i].time <= now:
                which = i
        if which < 0 and not one.last and one.pictures:
            which = 0
        if self.memories[memory] == (one.pid, which):
            return
        self.memories[memory] = (one.pid, which)
        var out = List[UInt32](length=p.CELLS, fill=0)
        if which >= 0 or one.last:
            var picture = one.pictures[which].copy() if which >= 0 else one.last_picture.copy()
            var bytes = Span(self.story.bytes)[picture.at : picture.at + 2 * p.CELLS] if which >= 0 else Span(one.last)
            # Its used parts spread over all lights: the rest of its memory holds nothing.
            var used = max(min(picture.data + picture.stack, p.CELLS), 1)
            for i in range(p.CELLS):
                var k = i * used // p.CELLS
                var hot = which > 0 and one.pictures[which - 1].piece == picture.piece and self.story.bytes[one.pictures[which - 1].at + 2 * k + 1] != bytes[2 * k + 1]
                out[i] = UInt32(Int(bytes[2 * k])) | (UInt32(150) << 16 if hot else UInt32(0))
        self.scene.device.write(self.scene.memory, memory * p.CELLS, out.unsafe_ptr().as_imm(), p.CELLS)

    # The picture

    def arrange(mut self) raises:
        """Where the words, the terminal and the letters are; the plate has the rest."""
        var wide = self.window.width()
        var high = self.window.height()
        var line = self.line()
        var edge = line * 2 // 3
        if self.tall():
            self.screen = Rect(edge, edge + self.large.font.line_height() + line, wide - 2 * edge, line * (self.slate.rows + 1))
            var cell = self.cell()
            self.cells = Rect(edge, high - self.strip_high() - line * 9 // 2 - cell * 5 // 4, cell * LETTERS, cell * 5 // 4)
        else:
            self.screen = Rect(edge, edge + self.large.font.line_height() + line, max(self.slate.width(self.slate.columns), wide // 3), line * (self.slate.rows + 1))
            var cell = self.cell()
            var left = self.screen.x + self.screen.width
            self.cells = Rect(left + (wide - left - cell * LETTERS) // 2, edge + self.large.font.line_height() + line, cell * LETTERS, cell * 5 // 4)
        self.slate.place = Rect(self.screen.x, self.screen.y + line, self.screen.width, self.screen.height - line)

    def cell(self) -> Int:
        """How wide a letter to pull is."""
        var wide = self.window.width()
        return (wide - 2 * (self.line() * 2 // 3)) // LETTERS if self.tall() else min(max(wide // 12, 56), 170)

    def in_time(self) -> List[Int]:
        """The programs of this command, each a row of the strip."""
        var out = List[Int]()
        for i in range(len(self.story.bodies)):
            if (self.story.bodies[i].slot >= 0 or i == 0) and len(out) < 6:
                out.append(i)
        return out^

    def strip_high(self) -> Int:
        return max(len(self.in_time()), 1) * (self.line() * 3 // 4) + self.line() if self.commands else 0

    def depth(self) -> Float64:
        """0 where the plate is seen from the side, 1 where its bytes are read."""
        return smooth(log2(0.5 / self.near) / log2(0.5 / 0.01))

    def eye(mut self):
        var wide = self.window.width()
        var high = self.window.height()
        var deep = self.depth()
        var middle: P = (Float64(p.SIDE) * (0.5 if not self.tall() else 0.62) + self.off[0], 60.0 * self.near, Float64(p.SIDE) * 0.60 + self.off[1])
        var away = (1060.0 if not self.tall() else 1400.0) * self.near
        var lean = 0.68 if not self.tall() else 0.82
        lean += (1.3 - lean) * deep  # From near it looks down on them, and they stand upright.
        var turn = self.turn - (self.turn - floor(self.turn / TAU + 0.5) * TAU) * deep
        var tall = 0.52 if not self.tall() else 0.80
        var eye: P = (middle[0] + sin(turn) * cos(lean) * away, middle[1] + sin(lean) * away, middle[2] + cos(turn) * cos(lean) * away)
        var lift = (150.0 if not self.commands else 100.0) if not self.tall() else (70.0 if not self.commands else 30.0)
        self.scene.stands = smooth((self.near - 0.12) / 0.28)
        self.panels = smooth((self.near - 0.2) / 0.35)
        self.scene.closest = min(self.near, 1.0)
        self.scene.look(eye, (middle[0], middle[1] + lift * self.near, middle[2]), tall, wide, high)
        self.scene.put(p.OPEN, smooth((0.8 - self.near) / 0.3))
        self.scene.put(p.LEAST, self.bytes.least)

    def shift(mut self, x: Float64, z: Float64):
        """The place looked at moves, never off the plate; the farther the eye, the less it may, and not at all in the first view."""
        var most = 1100 * (FARTHEST - self.near)
        var home = (Float64(p.SIDE) * (0.5 if not self.tall() else 0.62), Float64(p.SIDE) * 0.60)
        self.off = (
            min(max(self.off[0] + x, -min(most, home[0])), min(most, Float64(p.SIDE) - home[0])),
            min(max(self.off[1] + z, -min(most, home[1])), min(most, Float64(p.SIDE) - home[1])),
        )

    def travel(mut self, k: Float64):
        """A picture's part of the way to where the wheel has sent the eye: what was under the pointer stays there."""
        self.turn += (self.turn_to - self.turn) * k
        self.shift(self.aside[0] * k, self.aside[1] * k)
        self.aside = (self.aside[0] * (1 - k), self.aside[1] * (1 - k))
        if self.near == self.near_to:
            return
        self.eye()
        var before = self.scene.ground(self.held_at.value()[0], self.held_at.value()[1]) if self.held_at else None
        self.near *= (self.near_to / self.near) ** k
        if abs(self.near / self.near_to - 1) < 0.001:
            self.near = self.near_to
        self.shift(0, 0)
        if before:
            self.eye()
            var after = self.scene.ground(self.held_at.value()[0], self.held_at.value()[1])
            if after:
                self.shift(before.value()[0] - after.value()[0], before.value()[1] - after.value()[1])

    def zoom(mut self, by: Float64, x: Float64, y: Float64):
        """Nearer or farther, about what lies under the pixel; beside the plate, about its nearest place."""
        self.eye()
        self.held_at = None
        self.aside = (0.0, 0.0)
        var place = self.scene.ground(x, y)
        var least = 0.01
        if place:
            var at = place.value()
            var on = (min(max(at[0], 0.0), Float64(p.SIDE)), min(max(at[1], 0.0), Float64(p.SIDE)))
            var pixel = self.scene.seen((on[0], 0.0, on[1]))
            if pixel[2] > 0:
                self.held_at = Optional((pixel[0], pixel[1]))
            if by < 1:
                var byte = self.bytes.nearest(self.lots, on[0], on[1])
                if not self.bytes.under(self.scene, self.lots, pixel[0], pixel[1]):
                    self.aside = (byte[0] - on[0], byte[1] - on[1])
                # That byte as large as it gets.
                least = self.near * byte[2] / at[2] * LARGE / Float64(min(self.window.width(), self.window.height()))
        self.near_to = min(self.near_to * by, FARTHEST) if by > 1 else min(self.near_to, max(self.near_to * by, least))

    def looked_at(self) -> Tuple[Float64, Float64]:
        """The pixel whose byte is told: the pointer's, or where the plate is free."""
        def on(place: Rect) {imm self} -> Bool:
            return self.x >= Float64(place.x) and self.x < Float64(place.x + place.width) and self.y >= Float64(place.y) and self.y < Float64(place.y + place.height)
        if self.x <= 0 or self.by_finger or on(self.screen) or (self.panels > 0.5 and on(self.cells)) or self.y >= Float64(self.strip.y):
            return (Float64(self.window.width()) / 2, Float64(self.window.height()) * 0.62)
        return (self.x, self.y)

    def named(self) -> Optional[Told]:
        """The byte that is told, once it can be read."""
        if self.near > 0.5:
            return None
        var at = self.looked_at()
        var told = self.bytes.under(self.scene, self.lots, at[0], at[1])
        return told^ if told and told.value().pixels >= READABLE else None

    def port(self, x: Int, y: Int) -> P:
        """A place beside the plate that is seen where the terminal's edge is."""
        return self.scene.under(Float64(x), Float64(y), 900 * self.near)

    def build(mut self) raises:
        """Everything as it was at the moment that is shown."""
        var now = milliseconds()
        self.eye()
        for i in range(len(self.story.bodies)):
            var there = self.there(i)
            if there <= 0 or self.scene.blocks >= p.MOST_BLOCKS - 1:
                continue
            var lot = self.lot_of(self.story.bodies[i].path)
            var foot = self.foot(self.story.bodies[i].pid, self.story.bodies[i].parent != 0)
            var memory = self.scene.blocks
            self.remember(memory, i)
            self.scene.block(foot[0], foot[1], foot[2], foot[3], self.height_of(i) * there, 0.45 + 0.55 * self.works(i), memory, 0)
            if lot >= 0:
                ref one = self.lots.lots[lot]
                self.scene.lot(one.x, one.z, one.wide, one.deep, there * 0.15)
        var stands = self.lot_of("/usr/bin/banner")
        if stands >= 0:
            var foot = self.foot(BANNER, False)
            var pulled = max(1 - Float64(now - self.taken) / 500, 0.0) if self.taken else 0.0
            self.scene.block(foot[0], foot[1], foot[2], foot[3], BANNER_TALL, 0.8 + pulled, p.MOST_BLOCKS - 1, pulled)
            var top: P = (foot[0] + foot[2] / 2, BANNER_TALL * self.scene.stands, foot[1] + foot[3] / 2)
            var edge = self.port(self.screen.x + self.screen.width // 2, self.screen.y + self.screen.height) if self.tall() else self.port(self.screen.x + self.screen.width, self.screen.y + self.line() // 2)
            while self.pulses and now - self.pulses[0][0] > 1500:
                _ = self.pulses.pop(0)
            for pulse in self.pulses:
                self.scene.beam(top, edge, 60, GOLD, 1.8 if pulse[1] else 0.55, Float64(now - pulse[0]) / (260.0 if pulse[1] else 700.0), 1)
        if self.chosen >= 0:
            ref one = self.lots.lots[self.chosen]
            self.scene.lot(one.x, one.z, one.wide, one.deep, 2.0)
        if self.new >= 0 and now - self.new_at < 6000:
            ref one = self.lots.lots[self.new]
            self.scene.lot(one.x, one.z, one.wide, one.deep, 5 * exp(-Float64(now - self.new_at) / 1800))
        self.flying.clear()
        for i in range(len(self.story.carries) if self.scene.stands > 0 else 0):
            self.bring(i)
        var told = self.named()
        self.scene.frame[p.PICKED] = UInt32(told.value().lot + 1) if told else 0
        self.scene.frame[p.PICKED + 1] = UInt32(told.value().at) if told else 0

    def written(mut self) raises:
        """The files it has written by the moment shown get their lots."""
        var sizes = Dict[String, Int]()
        var now = self.story.real_at(self.shown)
        for ref made in self.story.made:
            if made[0] <= now and made[2] > 0:
                sizes[made[1]] = max(made[2], sizes.get(made[1], 0))
        for item in sizes.items():
            # As large as it is, where it still is: a call says only what it wrote.
            if self.lots.write(item.key, getsize(item.key) if exists(item.key) else item.value):
                self.bytes.forget()
                self.new = self.lots.find(item.key)
                self.new_at = milliseconds()

    def works(self, body: Int) -> Float64:
        """0 while it waits, 1 while it works."""
        var now = self.story.real_at(self.shown)
        for ref rest in self.story.rests:
            if rest.body == body and rest.from_ <= now and (rest.to == 0 or rest.to > now):
                return 0
        return 1

    def bring(mut self, number: Int) raises:
        """What a call carries, on its way: from a file, to a pipe's other end, to the screen, over the plate's edge."""
        var one = self.story.carries[number].copy()
        var from_ = self.story.shown_at(one.from_)
        var lasts = FLIES * self.pace()
        if one.kind == s.WRITES or one.kind == s.SCREEN:
            lasts *= 2
        if one.kind == s.WRITES and self.story.pipes[self.story.things[one.thing].number].reader >= 0:  # It arrives while its reader lives.
            var ended = self.story.bodies[self.story.pipes[self.story.things[one.thing].number].reader].to
            lasts = min(lasts, max(self.story.shown_at(ended) - from_, 0.8 * self.pace())) if ended else lasts
        var part = (self.shown - from_) / lasts
        if part <= 0 or part > 1 + FADES or one.kind == s.READS or one.kind == s.ELSE or one.kind == s.SIGNAL or one.body < 0:
            return
        var body = self.top(one.body)
        var other: P
        var ink = ICE
        var strands = 1
        var much = 1.6
        var arch = 150.0
        if one.kind == s.LOAD:
            var lot = self.lot_of(self.story.things[one.thing].name)
            if lot >= 0:
                ref it = self.lots.lots[lot]
                self.scene.lot(it.x, it.z, it.wide, it.deep, 1.6 * (1 - part / (1 + FADES)))
            return
        if one.kind == s.FILE:
            var name = self.story.things[one.thing].name
            var lot = self.lot_of(name)
            var bright = 1.4 * (1 - part / (1 + FADES))
            if lot >= 0:
                ref it = self.lots.lots[lot]
                self.scene.lot(it.x, it.z, it.wide, it.deep, 2 * bright)
                other = (Float64(it.x) + Float64(it.wide) / 2, 0.0, Float64(it.z) + Float64(it.deep) / 2)
            else:
                var street = self.lots.street(name)  # A folder is read: its names, from its corner.
                if street < 0:
                    return
                ref it = self.lots.streets[street]
                self.scene.lot(it.x, it.z, it.wide, it.deep, 0.05 * bright)
                other = (Float64(it.x + it.wide) - 30, 0.0, Float64(it.z + it.deep) - 30)
        elif one.kind == s.WRITES:
            var pipe = self.story.things[one.thing].number
            if self.story.pipes[pipe].reader < 0:
                return
            other = self.top(self.story.pipes[pipe].reader)
            strands = 3 if one.size > 256 else 1
            much = 2.0
            arch = 170
        elif one.kind == s.SCREEN:
            other = self.port(self.screen.x + self.screen.width // 2, self.screen.y + self.screen.height) if self.tall() else self.port(self.screen.x + self.screen.width, self.screen.y + self.screen.height * 2 // 3)
            ink = GOLD
            much = 2.2
            arch = 60
        else:
            other = (Float64(p.SIDE) + 330, 60.0, 260.0)
            arch = 160
        var from_here = other if one.inward else body
        var to = body if one.inward else other
        var text = List[UInt8]()
        if one.kind == s.FILE:  # Its name says more than its first words.
            ref name = self.story.things[one.thing].name
            text = List(name[byte = name.rfind("/") + 1 :].as_bytes())
        elif one.kind == s.NET and not one.inward:
            text = List(self.story.things[one.thing].name.as_bytes())
        else:
            for k in range(one.at, one.at + min(one.kept, 90)):
                text.append(self.story.bytes[k])
        if one.kind == s.SCREEN and self.story.bodies[one.body].parent == 0 and 27 in text:
            return  # The shell's prompt.
        self.scene.beam(from_here, to, arch, ink, much, part, strands)
        # Its words, where an eye can read them.
        var word = String()
        var next = 0
        var coded = False
        for k in range(len(text) + 1):
            var byte = text[k] if k < len(text) else UInt8(10)
            if coded or byte == 27:  # A terminal's colour: "ESC [ 33 m".
                coded = byte == 27 or byte < 64 or byte == 91
                continue
            if byte > 32 and byte < 127:
                word += chr(Int(byte))
                continue
            if byte >= 127 or byte < 9:  # Not text.
                break
            if word:
                var t = part * 1.35 - Float64(next) * 0.2
                next += 1
                if t > 0.04 and t < 0.96 and self.scene.stands > 0.5:
                    self.flying.append((word^, self.scene.along(from_here, to, arch, t), one.kind == s.SCREEN))
                word = String()

    # Words

    def line(self) -> Int:
        return self.small.font.line_height()

    def long(mut self, text: String) raises -> Int:
        var unused = List[Draw]()
        return self.small.line(self.window.compositor, text, 0, 0, PALE, unused)

    def write(mut self, text: String, x: Int, y: Int, colour: UInt32, mut draws: List[Draw]) raises:
        _ = self.small.line(self.window.compositor, text, x, y + self.small.font.ascent, colour, draws)

    def sign(mut self, text: String, x: Int, foot: Int, colour: UInt32, mut draws: List[Draw]) raises:
        """Words over a place, and a line down to it."""
        var y = foot - self.line() * 2
        var wide = self.long(text)
        var place = Rect(min(max(x - wide // 2, 8), self.window.width() - wide - 8) - 7, y - 3, wide + 14, self.line() + 6)
        for _ in range(6):  # Above another's words.
            for ref other in self.signs:
                if place.x < other.x + other.width and other.x < place.x + place.width and place.y < other.y + other.height and other.y < place.y + place.height:
                    place.y = other.y - place.height - 2
        if foot > place.y + place.height:
            draws.append(Draw.fill(Rect(x, place.y + place.height, max(self.line() // 14, 1), foot - place.y - place.height), colour))
        draws.append(Draw.fill(place, DARK))
        self.write(text, place.x + 7, place.y + 3, colour, draws)
        self.signs.append(place^)

    def words(mut self, mut draws: List[Draw]) raises:
        var line = self.line()
        var now = milliseconds()
        var wide = self.window.width()
        var high = self.window.height()
        self.buttons.clear()
        self.signs.clear()
        var edge = self.screen.x
        var stands_there = self.scene.stands > 0.5
        if stands_there and self.new >= 0 and now - self.new_at < 5000:
            ref lot = self.lots.lots[self.new]
            var at = self.scene.seen((Float64(lot.x) + Float64(lot.wide) / 2, 0.0, Float64(lot.z) + Float64(lot.deep) / 2))
            var text = String("a new file: ", lot.path, "  ", size_told(lot.size))
            self.sign(text, Int(at[0]), Int(at[1]), YELLOW, draws)
        if self.panels > 0:
            var first = len(draws)
            self.letters(draws, now)
            self.fade(draws, first)
        # The programs that run, by name, and the lot one has touched.
        for i in range(len(self.story.bodies)):
            if stands_there and self.there(i) > 0.5:
                var top = self.scene.seen(self.top(i))
                if top[2] > 0:
                    self.sign(self.story.bodies[i].name.copy(), Int(top[0]), Int(top[1]), PALE, draws)
        var stands = self.lot_of("/usr/bin/banner")
        if stands_there and stands >= 0:
            var foot = self.foot(BANNER, False)
            var top = self.scene.seen((foot[0] + foot[2] / 2, BANNER_TALL * self.scene.stands, foot[1] + foot[3] / 2))
            self.sign("banner", Int(top[0]), Int(top[1]), YELLOW, draws)
        if stands_there and self.chosen >= 0:
            ref lot = self.lots.lots[self.chosen]
            var at = self.scene.seen((Float64(lot.x) + Float64(lot.wide) / 2, 0.0, Float64(lot.z) + Float64(lot.deep) / 2))
            var text = String(lot.path, "  ", size_told(lot.size))
            self.sign(text, Int(at[0]), Int(at[1]), YELLOW, draws)
        var flying = self.flying.copy()
        var words = List[Rect]()
        for ref one in flying:
            var at = self.scene.seen(one[1])
            if at[2] > 0:
                var large = not self.tall()
                var tall = self.large.font.line_height() if large else line
                var unused = List[Draw]()
                var wide = self.large.line(self.window.compositor, one[0], 0, 0, PALE, unused) if large else self.long(one[0])
                var place = Rect(min(max(Int(at[0]) - wide // 2, 8), max(self.window.width() - wide - 8, 8)) - 4, Int(at[1]) - tall // 2, wide + 8, tall)
                var free = True  # No word over another.
                for ref other in words:
                    free = free and not (place.x < other.x + other.width and other.x < place.x + place.width and place.y < other.y + other.height and other.y < place.y + place.height)
                if not free:
                    continue
                draws.append(Draw.fill(place, DARK))
                var ink = YELLOW if one[2] else UInt32(0xFFFFF4D8)
                if large:
                    _ = self.large.line(self.window.compositor, one[0], place.x + 4, place.y + self.large.font.ascent, ink, draws)
                else:
                    self.write(one[0], place.x + 4, place.y, ink, draws)
                words.append(place^)
        self.terminal(draws)  # Over every word that passes.
        self.strip = Rect(0, high, 0, 0)
        if self.panels <= 0:
            self.label(draws)
            return
        var first = len(draws)
        var begun = self.taken or self.commands
        var title = "Pull a letter." if not begun else "What runs, stands up."
        var told = "It is a byte of a program that runs." if not begun else "The ground is every byte of this computer. Type a command, or touch one."
        if self.tall() and begun:
            told = "The ground is this computer's bytes."
        if self.near < 0.5:  # A ground to read it on, over what lies near.
            var unused = List[Draw]()
            var title_wide = self.large.line(self.window.compositor, title, 0, 0, YELLOW, unused)
            var high_ = self.large.font.line_height() + (line if self.tall() else 0)
            draws.append(Draw.fill(Rect(edge - line // 2, edge - line // 4, (max(title_wide, self.long(told)) if self.tall() else title_wide + line + self.long(told)) + line, high_ + line // 4), DARK))
        var after = self.large.line(self.window.compositor, title, edge, edge + self.large.font.ascent, YELLOW, draws)
        self.write(told, edge if self.tall() else after + line, edge + (self.large.font.line_height() if self.tall() else self.large.font.line_height() - line - 2), PALE, draws)
        # Commands, and the time once one has run.
        var y = high - line * 5 // 2
        if self.commands:
            y = self.time(draws) - line * 2
        var x = edge
        var texts = offered()
        for i in range(len(texts)):
            var text = String(texts[i].split(" ")[0]) if self.tall() else texts[i]
            if self.tall() and i == 0:
                text = "ls|grep|wc"
            x = self.button(text, i, x, y, draws)
        if self.commands and self.story.lasts() > 0:
            _ = self.button("Again" if self.shown >= self.story.lasts() else ("Hold" if self.playing else "Go on"), AGAIN if self.shown >= self.story.lasts() else HOLD, x, y, draws)
        self.fade(draws, first)
        if self.panels <= 0.5:  # Too faint to be meant.
            self.buttons.clear()
            self.strip = Rect(0, high, 0, 0)

    def fade(self, mut draws: List[Draw], first: Int):
        """What is drawn from there on is as faint as the panels are. A fill hides what is under it however faint, so it goes through a mask."""
        if self.panels >= 1:
            return
        var drawn = List[Draw]()
        while len(draws) > first:
            var draw = draws.pop()
            var alpha = UInt32(Int(Float64(Int(draw.colour >> 24)) * self.panels))
            var colour = (draw.colour & 0xFFFFFF) | alpha << 24
            if draw.kind != FILL:
                draw.colour = colour
                drawn.append(draw)
                continue
            var r = draw.rect()
            for y in range(0, r.height, SOLID):
                for x in range(0, r.width, SOLID):
                    drawn.append(Draw.mask(Rect(r.x + x, r.y + y, min(SOLID, r.width - x), min(SOLID, r.height - y)), self.solid, colour))
        while drawn:
            draws.append(drawn.pop())

    def label(mut self, mut draws: List[Draw]) raises:
        """Whose byte it is that is marked."""
        var byte = self.named()
        if not byte:
            return
        var line = self.line()
        ref lot = self.lots.lots[byte.value().lot]
        var text = String(lot.path[byte = lot.path.rfind("/") + 1 if self.tall() else 0 :], "  byte ", byte.value().at, " of ", lot.size)
        var place = Rect(self.screen.x, self.window.height() - line * 2, self.long(text) + line, line * 5 // 4)
        draws.append(Draw.fill(place, DARK))
        self.write(text, place.x + line // 2, place.y + line // 8, PALE, draws)

    def button(mut self, text: String, does: Int, x: Int, y: Int, mut draws: List[Draw]) raises -> Int:
        var line = self.line()
        var more = line // 2 if self.tall() else line // 4  # A finger's.
        var place = Rect(x, y - more, self.long(text) + line, line + 2 * more)
        self.buttons.append(Button(does, place))
        draws.append(Draw.fill(place, 0xFF2A3034))
        self.write(text, x + line // 2, y, YELLOW, draws)
        return x + place.width + line // 3

    def framed(self, place: Rect, colour: UInt32, mut draws: List[Draw]):
        draws.append(Draw.fill(Rect(place.x - 2, place.y - 2, place.width + 4, 2), colour))
        draws.append(Draw.fill(Rect(place.x - 2, place.y + place.height, place.width + 4, 2), colour))
        draws.append(Draw.fill(Rect(place.x - 2, place.y, 2, place.height), colour))
        draws.append(Draw.fill(Rect(place.x + place.width, place.y, 2, place.height), colour))

    def terminal(mut self, mut draws: List[Draw]) raises:
        """What the banner says, and under it the shell."""
        var line = self.line()
        var r = self.screen.copy()
        draws.append(Draw.fill(r, 0xF00C0A09))
        self.framed(r, 0xFF3A7F94, draws)
        draws.append(Draw.fill(Rect(r.x, r.y, r.width, line), 0xFF1A2426))
        var advance = self.long("M")
        var said = String(self.banner.line[byte = 0 : min(self.banner.line.byte_length(), max(r.width - line, 0) // advance)])
        self.write(said, r.x + line // 2, r.y, YELLOW, draws)
        self.slate.paint(self.window.compositor, draws)

    def letters(mut self, mut draws: List[Draw], now: Int) raises:
        """The banner's letters, each a byte in its memory, to be pulled up or down."""
        var line = self.line()
        var cell = self.cells.width // LETTERS
        var r = self.cells.copy()
        draws.append(Draw.fill(r, DARK))
        for i in range(LETTERS):
            var x = r.x + i * cell
            var held = self.hold == 3 and self.held == i
            # Until one is pulled, one after the other lifts a little: they can be moved.
            var beat = (now - self.started) % 2600 - i * 140
            var lift = 0
            if not self.taken and beat > 0 and beat < 420:
                lift = Int(sin(Float64(beat) / 420 * 3.1416) * Float64(cell) * 0.13)
            var place = Rect(x + 2, r.y - lift, cell - 4, r.height)
            draws.append(Draw.fill(place, YELLOW if held else 0xFF262C30))
            var value = Int(self.banner.letters[i])
            var text = chr(value) if value > 32 and value < 127 else " "
            var unused = List[Draw]()
            var advance = self.letter.line(self.window.compositor, text, 0, 0, PALE, unused)
            var tall = self.letter.font.line_height()
            _ = self.letter.line(self.window.compositor, text, place.x + (place.width - advance) // 2, place.y + (place.height - line - tall) // 2 + self.letter.font.ascent, GROUND if held else YELLOW, draws)
            var digits = String(value, "  ", String("0123456789ABCDEF"[byte = value >> 4]), String("0123456789ABCDEF"[byte = value & 15])) if cell > 80 else String(value)
            self.write(digits, place.x + (place.width - self.long(digits)) // 2, place.y + place.height - line - 2, GROUND if held else DIM, draws)
        var below = String("in banner's memory, from byte ", self.banner.at) if self.held < 0 else String("byte ", self.banner.at + self.held, " of banner's memory")
        if self.banner.at:
            draws.append(Draw.fill(Rect(r.x - 4, r.y + r.height + 2, self.long(below) + 12, line * 5 // 4), DARK))
            self.write(below, r.x + 2, r.y + r.height + line // 4, DIM, draws)

    def time(mut self, mut draws: List[Draw]) raises -> Int:
        """What the command did, along its time; pulled, it goes by again. Its top."""
        var line = self.line()
        var row = line * 3 // 4
        var shown = self.in_time()
        var high = self.strip_high()
        self.strip = Rect(0, self.window.height() - high, self.window.width(), high)
        draws.append(Draw.fill(self.strip, 0xF0161311))
        var names = line * 4
        var wide = Float64(self.window.width() - names - line)
        var start = self.start()
        var lasts = max(self.story.lasts() - start, 0.01)
        for k in range(len(shown)):
            ref body = self.story.bodies[shown[k]]
            var y = self.strip.y + line // 2 + k * row
            var from_ = max(self.story.shown_at(body.from_) - start, 0.0) / lasts
            var to = ((self.story.shown_at(body.to) - start) if body.to else lasts) / lasts
            draws.append(Draw.fill(Rect(names + Int(from_ * wide), y + row // 4, max(Int((to - from_) * wide), 2), max(row // 2, 3)), UInt32(0xFF3C8CC8) if body.parent == 0 else UInt32(0xFFB48A4A)))
            var name = body.name
            self.write(name, line // 2, y - (line - row) // 2, DIM, draws)
        draws.append(Draw.fill(Rect(names + Int(min((self.shown - start) / lasts, 1.0) * wide), self.strip.y + line // 4, 2, high - line // 2), 0xFFFFFFFF))
        return self.strip.y

    def step(mut self) raises:
        var now = milliseconds()
        var before = self.drawn
        var seconds = Float64(min(now - before, 100)) / 1000
        self.drawn = now
        self.listen()
        if self.banner.look(now):
            var by_hand = self.taken > 0 and now - self.taken < 400
            self.pulses.append((now, by_hand))
        self.shown = max(self.shown, self.start())
        if not self.waits_for_a_line() and Int(perf_counter_ns()) - self.began < 2_500_000_000:
            self.shown = self.start()  # Its time is laid out while it runs; it goes by once the command is done, or has run a while.
        elif self.playing:
            if self.new >= 0 and now - self.new_at < 1800:
                seconds *= 0.12  # A new file: time to see it.
            self.shown = min(self.shown + seconds * self.pace(), self.story.lasts() + 5 * self.pace())
        var k = 1 - exp(-Float64(min(now - before, 100)) / 1000 * 9)
        self.travel(k)
        # The nearest files first; all are there after a second or two.
        var from_ = perf_counter_ns()
        var some = self.lots.pending()
        while self.lots.pending() and perf_counter_ns() - from_ < 7_000_000:
            self.lots.read()
        if some and self.lots.pending() and self.frames % 12 == 0:
            self.lots.send()
        if self.story.made and self.commands and not self.lots.pending():
            self.written()
        self.slate.look()
        self.arrange()
        self.build()
        if self.near < 0.8:
            self.bytes.step(self.scene, self.lots, now)
        self.scene.draw(self.lots.map, self.lots.deep, self.window.compositor.screen, Float64(self.window.height()) / (70.0 if not self.tall() else 110.0), self.samples)
        var draws = List[Draw]()
        self.words(draws)
        var damage: List[Rect] = [Rect(0, 0, self.window.width(), self.window.height())]
        self.window.compositor.draw(draws, damage)
        self.window.given.show(self.window.window, self.window.compositor.device, self.window.compositor.screen, damage)
        self.frames += 1

    def paced(mut self, took: Float64):
        """More rays where the card has time for them."""
        self.slow += (took - self.slow) * 0.1
        if self.frames % 40 == 0:
            if self.slow > 20 and self.samples > 1:
                self.samples -= 1
                self.most = self.samples  # Not again: the pictures' pace would swing.
                self.slow = 17
            elif self.slow < 17.5 and self.samples < self.most:
                self.samples += 1

    # Hands and keys

    def act(mut self, does: Int) raises:
        if does == AGAIN:
            self.shown = 0
            self.playing = True
        elif does == HOLD:
            self.playing = not self.playing
        elif self.waits_for_a_line():
            self.slate.send(String("\x05\x15", offered()[does]).as_bytes())
            self.given()
            self.slate.send("\r".as_bytes())

    def key(mut self, record: Record) raises:
        var code = String(record.code())
        var control = record.modifiers & 2 != 0
        var shift = record.modifiers & 1 != 0
        if record.action != RELEASE:
            if code == "KeyV" and (control and shift or record.modifiers & 8 != 0) or code == "Insert" and shift or code == "Paste":
                self.slate.paste()
                return
            if String(record.key()) == "Enter":
                self.given()
        self.slate.key(record)

    def scrub(mut self, x: Float64):
        var names = Float64(self.line() * 4)
        self.shown = self.start() + min(max((x - names) / (Float64(self.window.width() - self.line()) - names), 0.0), 1.0) * (self.story.lasts() - self.start())
        self.playing = False

    def pull(mut self, y: Float64) raises:
        """The held letter: a third of its height further is the next one."""
        var by = Int((self.from_y - y) / (Float64(self.cells.height) / 3.5))
        var value = 32 + (self.held_as - 32 + by) % 95
        if value != Int(self.banner.letters[self.held]):
            self.banner.put(self.held, value, milliseconds())
            self.taken = milliseconds()

    def pointed(mut self, record: Record) raises:
        var x = Float64(record.x)
        var y = Float64(record.y)
        if record.action == PRESS and self.hold == 0 and self.slate.over(x, y):
            self.hold = 4
        if self.hold != 4:
            self.pointer(record.action, x, y)
            return
        self.x = x
        self.y = y
        self.slate.pointer(record)
        if record.action == RELEASE:
            self.hold = 0

    def pointer(mut self, action: UInt32, x: Float64, y: Float64) raises:
        def on(place: Rect) {imm x, imm y} -> Bool:
            return x >= Float64(place.x) and x < Float64(place.x + place.width) and y >= Float64(place.y) and y < Float64(place.y + place.height)
        if action == PRESS:
            self.x = x
            self.y = y
            self.from_y = y
            self.moved = 0
            self.hold = 0
            for button in self.buttons.copy():
                if on(button.place):
                    self.act(button.does)
                    return
            if self.panels > 0.5 and on(self.cells):
                self.hold = 3
                self.held = min(max((Int(x) - self.cells.x) * LETTERS // self.cells.width, 0), LETTERS - 1)
                self.held_as = Int(self.banner.letters[self.held])
            elif on(self.strip):
                self.hold = 2
                self.scrub(x)
            elif not on(self.screen):
                self.hold = 1
        elif action == MOVE:
            if self.hold == 3:
                self.pull(y)
            elif self.hold == 2:
                self.scrub(x)
            elif self.hold == 1:
                self.moved += abs(x - self.x) + abs(y - self.y)
                if self.near < TURNS:
                    self.aside = (0.0, 0.0)
                    self.along(self.x, self.y, x, y)
                elif self.moved > 6:
                    self.turn_to -= (x - self.x) / Float64(self.window.width()) * 2.6
                    self.held_at = None
                    self.near_to = min(max(self.near_to * exp(-(y - self.y) / Float64(self.window.height()) * 1.6), TURNS), FARTHEST)
            self.x = x
            self.y = y
        elif action == RELEASE:
            if self.hold == 1 and self.moved <= 6 and self.near >= TURNS:
                self.touched(x, y)
            self.hold = 0

    def along(mut self, from_x: Float64, from_y: Float64, x: Float64, y: Float64):
        """The ground goes with the hand."""
        self.eye()
        var before = self.scene.ground(from_x, from_y)
        var after = self.scene.ground(x, y)
        if before and after:
            self.shift(before.value()[0] - after.value()[0], before.value()[1] - after.value()[1])

    def touched(mut self, x: Float64, y: Float64):
        """The lot under it, or none."""
        self.chosen = -1
        var far = self.scene.under(x, y, 1)
        var down = far[1] - self.scene.eye[1]
        if down >= 0:
            return
        var t = -self.scene.eye[1] / down
        var gx = Int(self.scene.eye[0] + (far[0] - self.scene.eye[0]) * t)
        var gz = Int(self.scene.eye[2] + (far[2] - self.scene.eye[2]) * t)
        for i in range(len(self.lots.lots)):
            ref lot = self.lots.lots[i]
            if gx >= lot.x and gx < lot.x + lot.wide and gz >= lot.z and gz < lot.z + lot.deep:
                self.chosen = i

    def with_fingers(mut self) raises:
        """From now on the page shows its Keyboard, and Ctrl+C beside it."""
        if not self.by_finger and self.fingers:
            self.by_finger = True
            self.fingers.value().buttons(["Ctrl+C"])

    def touch(mut self, touch: Touch) raises:
        """The first finger is the pointer; two bring what is between them nearer; the page's own button is Ctrl+C."""
        if touch.phase == BUTTON:
            self.slate.send("\x03".as_bytes())
            return
        var x = Float64(touch.x)
        var y = Float64(touch.y)
        var ended = touch.phase == UP or touch.phase == CANCEL
        if self.other >= 0 or (self.finger >= 0 and touch.phase == DOWN):
            if self.other < 0:
                self.other = Int(touch.id)
                self.other_x = x
                self.other_y = y
                self.hold = 0
                return
            var before = sqrt((self.x - self.other_x) ** 2 + (self.y - self.other_y) ** 2)
            var from_ = ((self.x + self.other_x) / 2, (self.y + self.other_y) / 2)
            if Int(touch.id) == self.finger:
                self.x = x
                self.y = y
            elif Int(touch.id) == self.other:
                self.other_x = x
                self.other_y = y
            var after = sqrt((self.x - self.other_x) ** 2 + (self.y - self.other_y) ** 2)
            var to = ((self.x + self.other_x) / 2, (self.y + self.other_y) / 2)
            if self.near < TURNS:
                self.along(from_[0], from_[1], to[0], to[1])
            self.zoom(max(before, 20) / max(after, 20), to[0], to[1])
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
        if touch.phase == DOWN and self.slate.over(x, y):
            self.hold = 4
            self.slate.mouse.view.press(Int(y), Int(perf_counter_ns()))
        if self.hold == 4:  # A finger on the terminal scrolls it.
            self.slate.mouse.view.drag(Int(y), Int(perf_counter_ns()))
            if ended:
                self.slate.mouse.view.lift(self.scale, Int(perf_counter_ns()))
                self.hold = 0
            return
        self.pointer(PRESS if touch.phase == DOWN else (RELEASE if ended else MOVE), x, y)

    def sized(mut self, width: Int, height: Int, pixels: Int) raises:
        self.window.resize(width, height)
        if pixels != self.pixels:
            self.small.size(pixels)
            self.large.size(pixels * 8 // 5)
            self.slate.size(self.window.compositor, pixels)
            self.pixels = pixels
        self.letter.size(self.cell() * 7 // 10)
        if height > width:
            self.slate.fit(min(max((width - self.line() * 7 // 3) // self.long("M"), 30), 60), 5)
        else:
            self.slate.fit(min(max((width - self.cell() * LETTERS - self.line() * 4) // self.long("M"), 46), 64), 7)

    def tell(self) raises:
        """What is going on, for whoever asks at a shell."""
        var out = String("frames ", self.frames, "\nframe_ms ", self.slow, "\nshown ", self.shown, "\nlasts ", self.story.lasts(), "\ncalls ", len(self.story.calls), "\ncommands ", self.commands, "\nprompt ", 1 if self.waits_for_a_line() else 0, "\nfiles ", len(self.lots.lots), "\nbytes ", self.lots.held, "\nread ", self.lots.next, "\nbanner ", self.banner.at, " ", self.banner.line, "\nanswered ", self.banner.answered, "\n")
        out += String("letters ", self.cells.x, " ", self.cells.y, " ", self.cells.width // LETTERS, " ", self.cells.height, "\n")
        for ref button in self.buttons:
            out += String("button ", button.does, " ", button.place.x + button.place.width // 2, " ", button.place.y + button.place.height // 2, "\n")
        for ref carry in self.story.carries:
            out += String("carry ", carry.kind, " ", self.story.bodies[carry.body].name, " ", "in " if carry.inward else "out ", carry.size, " ", self.story.things[carry.thing].name if carry.thing >= 0 else "signal", " ", self.story.shown_at(carry.from_), "\n")
        out += String("eye ", self.turn_to, " ", self.near_to, "\nnear ", self.near, " ", self.off[0], " ", self.off[1], "\n")
        var told = self.named()
        if told:
            out += String("byte ", told.value().at, " ", told.value().value, " ", told.value().pixels, " ", self.lots.lots[told.value().lot].path, "\n")
        out += self.slate.told()
        with open(String(STATE, "/state"), "w") as file:
            file.write(out)


def main() raises:
    makedirs(STATE, exist_ok=True)
    if not getenv("EVERY_BYTE_TAPES"):
        makedirs("/tape", exist_ok=True)
    var ending = Ending()
    var app = App(Window("Every byte", 1280, 800))
    var records = List[Record]()
    var touches = List[Touch]()
    var waiting = False
    var shown = True
    var told_at = 0
    var began = perf_counter_ns()
    while True:
        if app.slate.ended:
            app.slate.again()
            app.story.shell = Int(app.slate.shell)
            app.given()
        var fds: List[PollFd] = [PollFd(app.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0), app.slate.watched()]
        if app.fingers:
            fds.append(PollFd(app.fingers.value().records.fd, POLL_IN, 0))
        _ = poll(Span(fds), 100 if waiting or not shown else 0)
        if fds[2].revents:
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
                    app.scale = max(Int(record.scale()), 1000)
                    app.sized(Int(record.x), Int(record.y), max(Int(16 * record.scale() // 1000), min(Int(record.y) // 44, 42), 13))
                    waiting = False
                    if record.scale() >= 2000 and app.tall():  # A phone's screen.
                        app.with_fingers()
                elif record.type == POINTER:
                    app.pointed(record)
                elif record.type == SCROLL and app.slate.over(app.x, app.y):
                    app.slate.wheel(record)
                elif record.type == SCROLL:
                    var lines = Float64(Int(record.y)) / 1000 / (40.0 if record.action == 0 else 1.0)
                    app.zoom(2.0 ** (lines * 0.3), app.x, app.y)
                elif record.type == DROPPED:  # Releases may be among what was lost.
                    app.hold = 0
                    app.finger = -1
                    app.other = -1
                elif record.type == KEY:
                    app.key(record)
                elif record.type == TEXT:
                    var text = String(record.text())
                    if text.endswith("\r"):  # The page gives a command that was pressed before the plate was there.
                        app.given()
                    app.slate.send(text.as_bytes())
                elif record.type == SHOWN:
                    shown = record.action == 1
                elif record.type == CLOSE:
                    running = False
            if not running:
                break
        if not waiting and shown:
            app.step()
            waiting = True
            if milliseconds() - told_at > 300:
                told_at = milliseconds()
                app.tell()
