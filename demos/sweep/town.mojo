"""The program over its city: what is typed and the search it begins, who is at work, the time, the eye, the hands. Where it is shown is
sweep.mojo's."""

from std.ffi import external_call
from std.math import exp, log2
from std.memory import bitcast
from std.os import getenv
from std.time import perf_counter_ns

from acts import LANES, TRAIL, Acts, Meeting, clock_text, named
from space import Vec, vec
from stage import Stage
from tina import CONTROL, KEY, POINTER, PRESS, RELEASE, SCROLL, Record
from tina import TEXT as TEXT_RECORD
from tina.device import ReadWords

comptime SHOWN_FOR: Float32 = 2.6  # Seconds a sweep is shown for, at least.
comptime SHIFT: UInt32 = 1
comptime YELLOW: UInt32 = 0xFF5CD4F2
comptime PALE: UInt32 = 0xFFC8D2D6
comptime RED: UInt32 = 0xFF5C78F2
comptime SLOW_FRAME: Float32 = 0.026


@fieldwise_init
struct Progress(Copyable, Movable, TrivialRegisterPassable):
    """tree.h's tree_progress."""

    var files: UInt32
    var read: UInt32
    var matches: UInt32
    var matched: UInt32
    var threads: UInt32
    var running: UInt32
    var bytes: UInt64
    var seconds: Float32
    var busy: UInt32  # ms of them spent searching, where that is between frames.


def progress() -> Progress:
    var p = Progress(0, 0, 0, 0, 0, 0, 0, 0, 0)
    external_call["tree_look", NoneType](Pointer(to=p))
    return p


def grouped(n: Int) -> String:
    var digits = String(n)
    var out = String()
    var at = 0
    for c in digits.codepoint_slices():
        if at > 0 and (digits.byte_length() - at) % 3 == 0:
            out += ","
        out += String(c)
        at += 1
    return out^


def places(value: Float32, count: Int) -> String:
    var scale = 1
    for _ in range(count):
        scale *= 10
    var n = Int(value * Float32(scale) + 0.5)
    var part = String(n % scale)
    while part.byte_length() < count:
        part = "0" + part
    return String(n // scale, ".", part)


def narrow(width: Int, height: Int) -> Bool:
    """A phone held upright, and no half of a wide screen."""
    return height * 10 > width * 14


struct View(Movable):
    """The eye: about a point of the city, on its way to where it was asked to be."""

    var at: Vec
    var yaw: Float32
    var pitch: Float32
    var away: Float32
    var to: Vec
    var to_yaw: Float32
    var to_pitch: Float32
    var to_away: Float32
    var side: Float32

    def __init__(out self, side: Int, tall: Bool, works: Bool):
        self.side = Float32(side)
        self.at = vec(self.side * 0.49, 0, self.side * 0.52)
        self.yaw = 0.35
        self.pitch = 0.9
        self.away = self.side * 2.4
        self.to = self.at
        self.to_yaw = 0.62
        self.to_pitch = 0.62 if tall else 0.50
        self.to_away = self.side * Float32((0.55 if works else 1.75) if tall else (1.42 if works else 1.15))

    def step(mut self, dt: Float32) -> Bool:
        """A moment on; False once it stands."""
        var part = 1 - exp(-dt * 5)
        var gone = abs(self.to_yaw - self.yaw) * 600 + abs(self.to_pitch - self.pitch) * 600 + abs(self.to_away / self.away - 1) * 600
        gone += (abs(self.to.x - self.at.x) + abs(self.to.z - self.at.z) + abs(self.to.y - self.at.y)) / self.away * 600
        self.at += (self.to - self.at) * part
        self.yaw += (self.to_yaw - self.yaw) * part
        self.pitch += (self.to_pitch - self.pitch) * part
        self.away *= exp(log2(self.to_away / self.away) * 0.6931 * part)
        return gone > 0.4

    def turn(mut self, dx: Float32, dy: Float32):
        self.to_yaw -= dx * 0.005
        self.to_pitch = (self.to_pitch + dy * 0.004).clamp(0.10, 1.5)

    def slide(mut self, stage: Stage, dx: Float32, dy: Float32):
        var each = self.away / stage.focal()
        var forward = vec(stage.forward.x, 0, stage.forward.z) * (1 / max(abs(stage.forward.y), Float32(0.25)))
        self.to += stage.right * (-dx * each) + forward * (dy * each)
        self.to.y = 0
        self.to.x = self.to.x.clamp(0, self.side)
        self.to.z = self.to.z.clamp(0, self.side)

    def near(mut self, by: Float32):
        self.to_away = (self.to_away * by).clamp(60, self.side * 3)


struct City(Movable):
    """The program: what is typed, the search it began, what is under the pointer."""

    var stage: Stage
    var acts: Optional[Acts]  # Others at work here; what is typed is searched for all the same.
    var view: View
    var text: String
    var threads: Int
    var began: Int  # When what is searched for was typed, ns.
    var took: Float32  # What the last whole search took.
    var over: Bool
    var frames: List[Float32]  # The seconds from each frame to the next.
    var chosen: Int
    var open: Bool  # The chosen file, at its line.
    var anew: Bool  # A search began or ended: what is lit is another's.
    var next: Int
    var still: Int  # Frames drawn since anything moved.
    var told: String  # The line at the top, as drawn.
    var under: String
    var files: Int
    var part: Float32  # How much of the screen is drawn, a side.
    var width: Int
    var height: Int
    var scale: Float32  # The screen's pixels to a CSS pixel.
    var eye: Vec  # The room's, where the city stands in one (look_in), else 0.
    var slow: Float32  # A frame's seconds, over the last ones.
    var slower: Float32  # And before there were fewer pixels; -1: it is left as it is.
    var paced: Int
    var times: String  # The file its own clocks are written to every five seconds, none: they are not.
    var timed: Int
    var follows: Int  # One at work the eye goes with, -1 none.
    var asks: String  # The file questions are written to, for an agent; none: nobody is asked.
    var asked: Bool  # And none took the question up yet.
    var met: List[Meeting]
    var met_done: Int
    var pointed: Int  # One whose sign the pointer or a finger is on.
    var fits: Int  # The time's rows the whole city was last fitted above, -1: it is to be.
    var free: Bool  # Nobody has moved the eye: on a narrow screen it goes where something is written.
    var turned_at: Float32
    var bar_left: Int  # The time's columns in the bar at the foot, and how many acts and seconds it shows.
    var bar_wide: Int
    var bar_acts: Int
    var bar_head: Float32

    def __init__(out self, files: Int, side: Int, width: Int, height: Int, text: String, threads: Int, var acts: Optional[Acts]) raises:
        self.stage = Stage(files, side, width, height)
        self.acts = acts^
        self.view = View(side, narrow(width, height), Bool(self.acts))
        self.text = text
        self.threads = threads
        self.began = 0
        self.took = 0.5
        self.over = False
        self.frames = List[Float32]()
        self.chosen = -1
        self.open = False
        self.anew = False
        self.next = 0
        self.still = 0
        self.told = String()
        self.under = String()
        self.files = files
        self.part = 1
        self.width = width
        self.height = height
        self.scale = 1
        self.eye = vec(0, 0, 0)
        self.slow = 0.016
        self.slower = 0
        self.paced = 0
        self.times = getenv("SWEEP_TIMES")
        self.timed = Int(perf_counter_ns())
        self.follows = -1
        self.pointed = -1
        self.asks = String()
        self.asked = False
        self.met = List[Meeting]()
        self.met_done = -1
        self.free = True
        self.fits = -1
        self.turned_at = 0
        self.bar_left = 0
        self.bar_wide = 1
        self.bar_acts = -1
        self.bar_head = 0
        self.search()

    def search(mut self):
        var c = self.text + "\0"
        external_call["tree_search", NoneType](c.unsafe_ptr(), Int32(self.threads))
        self.began = Int(perf_counter_ns())
        self.next = 0
        self.still = 0
        self.anew = True
        if self.text.byte_length() > 0 and not self.acts:
            # What is typed is searched for in the whole city, so all of it is seen.
            self.chosen = -1
            self.open = False
            self.fit()

    def works(self) -> Bool:
        """Whether what is shown is others at work, and no search."""
        return Bool(self.acts) and self.text.byte_length() == 0

    def in_bar(self, y: Float32) -> Bool:
        return self.works() and y * self.part >= Float32(self.stage.height - len(self.stage.bar) // self.stage.width)

    def to_time(mut self, x: Float32) raises:
        """The city at the moment under a column of the bar."""
        ref acts = self.acts.value()
        acts.go((x * self.part - Float32(self.bar_left)) / Float32(self.bar_wide) * acts.head, self.stage)
        self.still = 0

    def ask(mut self, why: Bool) raises:
        """A question about the chosen file, for the agent beside: a line with what is known here."""
        var path = named(external_call["tree_path", Pointer[UInt8, ImmUntrackedOrigin]](Int32(self.chosen)))
        var question = String("Explain the file ", path, ": what it is for, and how it fits with the files around it. Read what you need.")
        if why:
            question = String("Who changed the file ", path, " last, and why? Look at it and at what goes with it. Known here: ")
            var by = self.acts.value().about(self.chosen, 5) if self.acts else String()
            question += by.replace("\n", "; ") if by else String("nothing of who was at it")
            question += "."
        with open(self.asks, "a") as file:
            file.write(question + "\n")
        self.asked = True
        if self.acts:
            self.end_walk()
        self.open = False
        self.told = "?"
        self.still = 0

    def end_walk(mut self):
        self.acts.value().walker = -1
        self.stage.marks.clear()

    def tap_words(mut self, x: Float32, y: Float32) raises -> Bool:
        """A tap on a meeting of the list, or on a question under the chosen file."""
        var unit = self.scale * self.part
        var small = 17 * unit
        var row = Int(small * 1.55)
        var at = Int(y * self.part) - self.stage.titled
        if self.works() and at >= 0 and at // row < len(self.met) and self.stage.list and x * self.part < Float32(self.stage.list_wide):
            var file = self.acts.value().files[self.met[at // row].path]
            if file >= 0:
                self.go(file)
                self.under = "?"
            return True
        if self.chosen < 0 or not self.asks or self.open:
            return False
        for i in range(len(self.stage.asks_at) // 4):
            var box = self.stage.asks_at[i * 4 : i * 4 + 4]
            if x * self.part >= Float32(box[0]) and x * self.part < Float32(box[2]) and y * self.part >= Float32(box[1]) and y * self.part < Float32(box[3]):
                self.ask(i == 1)
                return True
        return False

    def who_at(self, x: Float32, y: Float32) -> Int:
        """The one at work whose sign, or whose name at its lane, is at a point; -1 none."""
        if self.in_bar(y) and x * self.part < Float32(self.bar_left):
            var lane = Int(y * self.part) - (self.stage.height - len(self.stage.bar) // self.stage.width) - Int(5 * self.scale * self.part)
            var who = lane // self.lane()
            return who if lane >= 0 and who < min(len(self.acts.value().workers), LANES) else -1
        for sign in self.stage.shown:
            if sign.who >= 0 and x * self.part >= Float32(sign.left) and x * self.part <= Float32(sign.left + sign.wide) and y * self.part >= Float32(sign.top) and y * self.part <= Float32(sign.top + sign.high):
                return sign.who
        return -1

    def lane(self) -> Int:
        return max(Int(Float32(14 if narrow(self.width, self.height) else 10) * self.scale * self.part), 3)

    def tap(mut self, x: Float32, y: Float32) -> Bool:
        """A sign under a finger, or near it: the eye goes with who is at work, or to the folder."""
        var near = 10 * self.scale * self.part
        for i in range(len(self.stage.shown) - 1, -1, -1):
            var sign = self.stage.shown[i]
            var dx = x * self.part - Float32(sign.left)
            var dy = y * self.part - Float32(sign.top)
            if dx < -near or dy < -near or dx > Float32(sign.wide) + near or dy > Float32(sign.high) + near:
                continue
            if sign.folder >= 0:
                self.follows = -1
                ref folder = self.stage.signs[sign.folder]
                self.view.to = vec(folder.middle.x, 0, folder.middle.z)
                self.view.to_away = max(max(folder.across, folder.along) * 1.5, Float32(150))
            else:
                self.follows = sign.who
                if self.acts:
                    self.end_walk()
                self.view.to_away = min(self.view.to_away, Float32(380))
            return True
        var at = self.stage.map_x
        if self.stage.map > 0 and x * self.part >= Float32(at) and y * self.part >= Float32(self.stage.map_y) and y * self.part < Float32(self.stage.map_y + self.stage.map):
            var each = Float32(self.stage.side) / Float32(self.stage.map)
            self.view.to = vec((x * self.part - Float32(at)) * each, 0, (y * self.part - Float32(self.stage.map_y)) * each)
            self.follows = -1
            return True
        return False

    def paint_bar(mut self) raises:
        """The whole time at the foot: a lane for each at work, what it read low and what it wrote full."""
        ref acts = self.acts.value()
        if len(acts.acts) == self.bar_acts and acts.head < self.bar_head * 1.01 + 0.5 and self.stage.bar:
            return
        self.bar_acts = len(acts.acts)
        self.bar_head = acts.head
        var width = self.stage.width
        var unit = self.scale * self.part
        var lanes = max(min(len(acts.workers), LANES), 1)
        var lane = self.lane()
        self.stage.bar_words = Int(20 * unit)
        var size = 11 * unit
        var high = lanes * lane + Int(26 * unit)
        var top = Int(5 * unit)
        var left = Int(14 * unit)
        for i in range(lanes if len(acts.workers) else 0):
            var c = acts.workers[i].name + "\0"
            left = max(left, Int(external_call["text_width", Int32](size, c.unsafe_ptr())) + Int(20 * unit))
        left = min(left, width // 4)
        self.bar_left = left
        self.bar_wide = width - left - Int(14 * unit)
        var pixels = List[UInt32](length=width * high, fill=0xFF000000)

        def write_text(x: Int, y: Int, words: String, colour: UInt32) {mut pixels, imm}:
            var c = words + "\0"
            _ = external_call["text_draw", NoneType](pixels.unsafe_ptr(), UInt32(width), UInt32(high), Int32(x), Int32(y), size, c.unsafe_ptr(), colour)

        def ink(who: Int, much: Float32) {imm} -> UInt32:
            var colour = acts.colour(who)
            var bright = max(max(colour.x, colour.y), colour.z)
            var out: UInt32 = 0xFF000000
            comptime for c in range(3):
                out |= UInt32(Int(255 * much * (0.3 + 0.7 * colour[c] / bright))) << UInt32(8 * c)
            return out

        for i in range(lanes if len(acts.workers) else 0):
            write_text(Int(8 * unit), top + i * lane - Int(2 * unit), acts.workers[i].name, ink(i, 0.9))
        var last_label = -1000
        var bucket = String()
        var length = acts.acts[len(acts.acts) - 1].clock if acts.acts else Float64(1)
        var step: Float64 = 60
        for one in [Float64(60), Float64(300), Float64(600), Float64(1800), Float64(3600), Float64(14400)]:
            if length / step > 9:
                step = one
        var days = acts.since > 0 and length > 100_000
        var wide = max(Int(1.6 * unit), 1)
        for act in acts.acts:
            if act.who < 0:
                continue
            var x = left + Int(act.at / acts.head * Float32(self.bar_wide))
            var of = clock_text(acts.since + act.clock, "%a %d") if days else String(Int((acts.since + act.clock) / step))
            if of != bucket:
                bucket = of
                if x > last_label:
                    var words = of if days else acts.when(act.clock)
                    write_text(x, top + lanes * lane + Int(3 * unit), words, 0xFFC8D2D6)
                    last_label = x + Int(76 * unit)
            if act.who >= lanes:
                continue
            var foot = top + (act.who + 1) * lane - 1
            var tall = lane - 1 if act.wrote else max(lane * 2 // 5, 1)
            var colour = ink(act.who, Float32(1.0 if act.wrote else 0.5))
            for y in range(foot - tall, foot):
                for k in range(wide):
                    if x + k < width and pixels[y * width + x + k] < colour:
                        pixels[y * width + x + k] = colour
        var same = len(pixels) == len(self.stage.bar)
        self.stage.bar = pixels^
        if same:
            self.stage.show_bar()
        else:
            self.told = "?"

    def resize(mut self, width: Int, height: Int, part: Float32) raises:
        self.width = width
        self.height = height
        self.part = part
        self.stage.resize(Int(Float32(width) * part), Int(Float32(height) * part))
        self.told = String()
        self.under = "?"
        self.still = 0
        self.bar_acts = -1
        self.fits = -1

    def fit(mut self):
        """The eye so far away that no corner of the city is off the picture or under the time, however it is turned."""
        var low = Float32(len(self.stage.bar) // self.stage.width)
        self.fits = Int(low)
        var away = Float32(self.stage.side) * 1.1
        var whole = View(self.stage.side, False, True)
        # A tall window is filled better from higher up.
        whole.to_pitch += ((Float32(self.height) / Float32(self.width) - 0.6) * 0.5).clamp(0, 0.4)
        var turn = 0
        while turn < 12 and away < Float32(self.stage.side) * 3:
            self.stage.look(whole.to, Float32(turn) * 0.1309, whole.to_pitch, away)
            self.stage.above = low * 0.95
            if self.stage.holds(low):
                turn += 1
            else:
                away *= 1.03
        self.view.to = whole.to
        self.view.to_pitch = whole.to_pitch
        self.view.to_away = away

    def point(mut self, x: Float32, y: Float32):
        self.pointed = self.who_at(x, y)
        var file = self.stage.under(x * self.part, y * self.part)
        if self.in_bar(y):
            file = -1
        if file != self.chosen and not self.open:
            self.chosen = file
            self.still = 0

    def go(mut self, file: Int):
        """The eye to a file."""
        self.chosen = file
        self.view.to = self.stage.place_of(file)
        self.free = False
        self.view.to_away = min(self.view.to_away, Float32(330))
        self.view.to_pitch = max(self.view.to_pitch, Float32(0.5))
        self.still = 0

    def go_next(mut self):
        """The next file with a match, in the order they were read in."""
        var states = external_call["tree_states", ReadWords]()
        for i in range(self.files):
            var file = (self.next + i) % self.files
            if states.unsafe_offset(file * 2 + 1)[] != 0:
                self.next = file + 1
                self.go(file)
                return

    def key(mut self, record: Record) raises:
        var name = String(record.key())
        var before = self.text
        if name == "c" and record.modifiers & CONTROL:
            self.over = True
        elif name == "Backspace":
            var length = self.text.count_codepoints()
            var kept = String()
            var n = 0
            for c in before.codepoint_slices():
                n += 1
                if n < length and record.modifiers & CONTROL == 0:
                    kept += String(c)
            self.text = kept^
        elif name == "Escape":
            if self.open:
                self.open = False
                self.under = "?"
            elif self.acts and self.acts.value().walker >= 0:
                self.end_walk()
            elif self.follows >= 0:
                self.follows = -1
            else:
                self.text = String()
        elif name == "Tab" or (name == "Enter" and self.chosen < 0):
            self.go_next()
        elif name == "Enter":
            self.open = not self.open
            self.under = "?"
        elif name == "ArrowLeft" and self.works() and record.modifiers & SHIFT:
            self.acts.value().go(self.acts.value().now - 1, self.stage)
        elif name == "ArrowRight" and self.works() and record.modifiers & SHIFT:
            self.acts.value().go(self.acts.value().now + 1, self.stage)
        elif name == "ArrowLeft":
            self.view.turn(-60, 0)
        elif name == "ArrowRight":
            self.view.turn(60, 0)
        elif name == "ArrowUp":
            self.view.turn(0, 45)
        elif name == "ArrowDown":
            self.view.turn(0, -45)
        elif name == "PageUp":
            self.view.near(0.75)
        elif name == "PageDown":
            self.view.near(1.33)
        elif name == "Home":
            self.follows = -1
            self.free = True
            self.view = View(self.stage.side, narrow(self.width, self.height), self.works())
        self.still = 0
        if self.text != before:
            self.search()

    def type(mut self, text: String) raises:
        if text.byte_length() == 0 or ord(text) < 32:
            return
        if text == " " and self.works():
            self.acts.value().paused = not self.acts.value().paused
            self.told = "?"
            self.still = 0
            return
        if self.chosen >= 0 and self.asks and self.text.byte_length() == 0 and (text == "1" or text == "2"):
            self.ask(text == "2")
            return
        self.text += text
        self.search()

    def draw(mut self, dt: Float32) raises -> Bool:
        """The next frame, if there is one to draw."""
        self.stage.lap(6)
        var p = progress()
        if not p.running and p.seconds > 0:
            self.took = p.seconds
        elif p.running:
            self.took = max(self.took, p.seconds)
        var stretch = max(SHOWN_FOR / max(self.took, Float32(0.001)), Float32(1))
        var since = Float32(Float64(Int(perf_counter_ns()) - self.began) / 1e9)
        var now = since / stretch
        var moving = self.view.step(dt)
        var burning = self.text.byte_length() > 0 and (p.running or since < SHOWN_FOR + 5)
        if moving or burning:
            self.still = 0
        var works = False
        if self.acts:
            ref acts = self.acts.value()
            if self.text.byte_length() > 0:
                acts.wait(dt)
                self.stage.trails.clear()
                self.stage.bar.clear()
            else:
                if self.anew:
                    acts.again(self.stage)
                    self.told = "?"
                acts.only = acts.walker if acts.walker >= 0 else (self.follows if self.follows >= 0 else self.pointed)
                works = acts.step(dt, self.stage)
                if self.asked and acts.walker >= 0:
                    # Its walk is seen from where the whole city is.
                    self.asked = False
                    self.chosen = -1
                    self.follows = -1
                    self.fit()
                    self.free = False
                if acts.done != self.met_done:
                    self.met_done = acts.done
                    self.met = acts.meetings(3 if narrow(self.width, self.height) else 6)
                if self.follows >= 0 and self.follows < len(acts.workers):
                    self.view.to = vec(acts.workers[self.follows].at.x, 0, acts.workers[self.follows].at.z)
                elif self.free and narrow(self.width, self.height) and acts.done > 0 and abs(acts.now - self.turned_at) > 6 and self.chosen < 0:
                    # A narrow screen shows a district: the one where something was written last.
                    var i = acts.done - 1
                    while i > 0 and not (acts.acts[i].wrote and acts.files[acts.acts[i].path] >= 0):
                        i -= 1
                    self.turned_at = acts.now
                    if acts.files[acts.acts[i].path] >= 0:
                        self.view.to = acts.place(acts.acts[i].path)
                        self.view.to.y = 0
            self.anew = False
            if self.files != self.stage.files:
                self.files = self.stage.files
                self.chosen = -1
                self.told = "?"
            if self.text.byte_length() > 0:
                self.stage.beams.clear()  # The light is the search's.
            else:
                now = acts.now
                stretch = TRAIL / acts.trail  # Live work goes slower than a record shown faster: so does its light.
            if works:
                self.view.to_yaw += dt * Float32(0.0 if acts.paused else 0.035)
                self.still = 0
        self.stage.lap(0)
        if self.still > 40:
            return False
        self.still += 1
        if self.eye.z != 0:
            self.stage.look_in(self.eye, self.view.yaw)
        else:
            self.stage.look(self.view.at, self.view.yaw, self.view.pitch, self.view.away)
            if self.works():
                self.stage.above = Float32(len(self.stage.bar) // self.stage.width) * 0.95  # The time is under it.
        if self.works():
            self.paint_bar()
            if self.fits != len(self.stage.bar) // self.stage.width and self.free and self.chosen < 0 and self.follows < 0 and not narrow(self.width, self.height):
                self.fit()
            ref acts = self.acts.value()
            self.stage.bar_at = Float32(self.bar_left) + acts.now / acts.head * Float32(self.bar_wide)
        var unit = self.scale * self.part
        var tall = narrow(self.width, self.height)
        self.stage.map = Int(112 * unit) if tall or self.view.away < Float32(self.stage.side) * 0.6 else 0
        self.stage.map_x = self.stage.width - self.stage.map - Int(14 * unit)
        self.stage.map_y = self.stage.over + Int(4 * unit)
        self.stage.map_at = vec(self.view.at.x, self.view.away * 0.33, self.view.at.z)
        var line: String
        var title = self.text
        if self.acts and self.text.byte_length() == 0:
            ref acts = self.acts.value()
            title = acts.title
            line = String(acts.when(acts.clock(acts.now)), ", ", String(grouped(acts.writes), " of ", grouped(self.files), " files") if acts.by_files else String(grouped(acts.reads), " reads, ", grouped(acts.writes), " write" if acts.writes == 1 else " writes"))
            if acts.speed > 1 and not narrow(self.width, self.height):
                line += String(", shown ", Int(acts.speed), " times faster")
            if acts.paused:
                line += ", held"
        elif self.text.byte_length() == 0:
            line = String(grouped(self.files), " files. Type to search them all.")
        else:
            line = String(grouped(Int(p.matches)), " in ", grouped(Int(p.matched)), " of ", grouped(self.files), " files, ")
            line += String(places(Float32(Float64(p.bytes) / 1e6), 0) if p.bytes < 1000 else grouped(Int(p.bytes // 1000000)), " MB in ")
            line += String(grouped(Int(p.seconds * 1000)), " ms on ", p.threads, " thread" if p.threads == 1 else " threads")
            if stretch > 1.5:
                line += String(", shown ", Int(stretch + 0.5), " times slower")
        if narrow(self.width, self.height) and not (self.acts and self.text.byte_length() == 0):
            line = String(grouped(Int(p.matches)), " in ", grouped(Int(p.matched)), " files, ", grouped(Int(p.seconds * 1000)), " ms") if self.text.byte_length() else String(grouped(self.files), " files")
        self.stage.list.clear()
        self.stage.inks.clear()
        if self.works():
            ref acts = self.acts.value()
            for m in self.met:
                self.stage.list.append(acts.told(m, narrow(self.width, self.height)))
                self.stage.inks.append(RED if m.wrote == 2 else (YELLOW if m.wrote == 1 else PALE))
            if acts.watches and not narrow(self.width, self.height):
                var count: UInt32 = 0
                var round: Float32 = 0
                var rest: Float32 = 0
                external_call["tree_watch_costs", NoneType](Pointer(to=count), Pointer(to=round), Pointer(to=rest))
                line += String(", asked again every ", places((round + rest) / 1000, 1), " s, which takes ", Int(round + 0.5), " ms")
            if self.asked:
                line = String("Asked.")
        var told = title + "\n" + line
        for one in self.stage.list:
            told += one
        var under = String()
        if self.chosen >= 0:
            under = named(external_call["tree_path", Pointer[UInt8, ImmUntrackedOrigin]](Int32(self.chosen)))
            var states = external_call["tree_states", ReadWords]()
            var count = Int(states.unsafe_offset(self.chosen * 2 + 1)[])
            under += String("   ", grouped(Int(external_call["tree_size", UInt32](Int32(self.chosen)))), " bytes")
            if count > 0 and not self.works():
                under += String("   ", count, " here")
        var by = self.acts.value().about(self.chosen, 5) if self.works() and self.chosen >= 0 else String()
        if told != self.told or under + by != self.under:
            self.told = told
            self.under = under + by
            var found = String()
            var line_found = -1
            if self.chosen >= 0 and self.open:
                var about = self.acts.value().line_of(self.chosen) if self.works() else 0
                var count = max(Int(Float32(self.stage.height) * 0.45 / (self.scale * self.part * 24)), 3)
                var room = List[UInt8](length=16384, fill=0)
                line_found = Int(external_call["tree_lines", Int32](Int32(self.chosen), Int32(about), Int32(count // 3), Int32(count), room.unsafe_ptr(), Int32(16384)))
                var length = 0
                while room[length] != 0:
                    length += 1
                found = String(from_utf8_lossy=Span(room)[:length]) if length > 0 else String("Its text is not in this copy.")
            elif by:
                found = by
            elif self.chosen >= 0:
                var room = List[UInt8](length=200, fill=0)
                var number = external_call["tree_line", Int32](Int32(self.chosen), room.unsafe_ptr(), Int32(200))
                if number > 0:
                    var length = 0
                    while length < 200 and room[length] != 0:
                        length += 1
                    found = String(number, ": ", String(from_utf8_lossy=Span(room)[:length]))
            self.stage.asks.clear()
            if self.chosen >= 0 and self.asks and not self.open:
                self.stage.asks.append("Explain it")
                self.stage.asks.append("Who changed it, and why?")
            self.stage.words_over(self.scale * self.part, title + ("_" if not self.works() else ""), line, under, found, line_found, YELLOW, PALE)
        var keep = Float32(0.5) if moving else (Float32(0.72) if burning else 1 - 1 / Float32(self.still + 2))
        self.stage.lap(1)
        self.stage.draw(now, stretch, keep, self.chosen)
        if self.times and (self.stage.frame == 1 or Int(perf_counter_ns()) - self.timed > 1_000_000_000):
            self.tell_times()
        return True

    def tell_times(mut self) raises:
        var line = String(external_call["time", Int](Int(0)), " ", self.stage.width, "x", self.stage.height, " ", self.stage.laps, " frames, ms each:")
        var names = ["acts", "words", "signs", "handing over", "asking the card", "showing", "waiting"]
        for i in range(len(names)):
            line += String(" ", names[i], " ", places(Float32(self.stage.spent[i] / Float64(max(self.stage.laps, 1))), 2))
            self.stage.spent[i] = 0
        with open(self.times, "a") as file:
            file.write(line + "\n")
        self.stage.laps = 0
        self.timed = Int(perf_counter_ns())

    def tell(mut self):
        """What was measured, once it is over."""
        var p = progress()
        sort(self.frames)
        var count = len(self.frames)
        if count:
            print("sweep:", count, "frames, a middle one", places(self.frames[count // 2] * 1000, 1), "ms after the one before, one of twenty over",
                places(self.frames[count * 19 // 20] * 1000, 1), "ms;", self.stage.width, "by", self.stage.height, "pixels drawn for", self.width, "by", self.height)
        print("sweep: the last search,", self.text, "read", p.read, "files,", p.bytes // 1000000, "MB, on", p.threads, "threads in", Int(p.seconds * 1000), "ms,", p.busy, "of them its own:", p.matches,
            "in", p.matched)

    def pace(mut self, seconds: Float32) raises:
        """A device that cannot keep up draws fewer pixels, then no shadows. Where fewer did not help, it is not the device that is
        waited for: they come back, and stay."""
        self.slow += (min(seconds, Float32(0.5)) - self.slow) * 0.06
        self.paced += 1
        if self.paced < 50 or self.slow <= SLOW_FRAME:
            return
        self.paced = 0
        if self.slower > 0 and self.slow > self.slower * 0.88:
            self.slower = -1
            self.resize(self.width, self.height, self.part / 0.82)
        elif self.slower >= 0 and self.part > 0.65:
            self.slower = self.slow
            self.resize(self.width, self.height, self.part * 0.82)
        elif self.slower >= 0:
            self.stage.shadows = False


struct Hands(Movable):
    """The pointer and the fingers: one turns, two or one with Shift slide, two apart go near."""

    var ids: List[Int]
    var xs: List[Float32]
    var ys: List[Float32]
    var went: Float32
    var times: Int  # The finger on the bar, -1 none.
    var was_paused: Bool

    def __init__(out self):
        self.times = -1
        self.was_paused = False
        self.ids = List[Int]()
        self.xs = List[Float32]()
        self.ys = List[Float32]()
        self.went = 0

    def find(self, id: Int) -> Int:
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                return i
        return -1

    def down(mut self, id: Int, x: Float32, y: Float32):
        self.up(id)
        if not self.ids:
            self.went = 0
        self.ids.append(id)
        self.xs.append(x)
        self.ys.append(y)

    def up(mut self, id: Int):
        var i = self.find(id)
        if i >= 0:
            _ = self.ids.pop(i)
            _ = self.xs.pop(i)
            _ = self.ys.pop(i)

    def move(mut self, mut city: City, id: Int, x: Float32, y: Float32, slides: Bool) raises:
        if self.ids:
            city.free = False
        if id == self.times:
            city.to_time(x)
            return
        var i = self.find(id)
        if i < 0:
            city.point(x, y)
            return
        var dx = x - self.xs[i]
        var dy = y - self.ys[i]
        self.went += abs(dx) + abs(dy)
        if self.went > 6 * city.scale:
            city.free = False
        if len(self.ids) == 2:
            var o = 1 - i
            var before = max(abs(self.xs[i] - self.xs[o]) + abs(self.ys[i] - self.ys[o]), Float32(20))
            var after = max(abs(x - self.xs[o]) + abs(y - self.ys[o]), Float32(20))
            city.view.near(before / after)
            city.view.slide(city.stage, dx * city.part / 2, dy * city.part / 2)
        elif slides or (city.height > city.width and city.view.to_away < Float32(city.stage.side) * 0.8):
            city.follows = -1
            city.view.slide(city.stage, dx * city.part, dy * city.part)
        else:
            city.view.turn(dx / city.scale, dy / city.scale)
        self.xs[i] = x
        self.ys[i] = y
        city.still = 0


def act(mut city: City, mut hands: Hands, record: Record) raises:
    if record.type == KEY and record.action != RELEASE:
        city.key(record)
    elif record.type == TEXT_RECORD and record.modifiers & CONTROL == 0:
        city.type(String(record.text()))
    elif record.type == SCROLL:
        var lines = Float32(Int(record.y)) / Float32(100_000 if record.action == 0 else 3_000)
        city.view.near(exp(lines.clamp(-4, 4) * 0.22))
        city.still = 0
    elif record.type == POINTER:
        var x = Float32(Int(record.x))
        var y = Float32(Int(record.y))
        var id = Int(record.a)
        if record.action == PRESS and city.in_bar(y) and x * city.part < Float32(city.bar_left):
            city.follows = city.who_at(x, y)
            city.view.to_away = min(city.view.to_away, Float32(380))
            city.still = 0
        elif record.action == PRESS and city.in_bar(y):
            hands.times = id
            hands.was_paused = city.acts.value().paused
            city.acts.value().paused = True  # It stands while a finger holds it.
            city.to_time(x)
        elif record.action == RELEASE and id == hands.times:
            hands.times = -1
            city.acts.value().paused = hands.was_paused
        elif record.action == PRESS:
            hands.down(id, x, y)
            city.pointed = city.who_at(x, y)
            city.still = 0
        elif record.action == RELEASE:
            if hands.went < 6 * city.scale and len(hands.ids) == 1:
                # The first tap flies to a file, a second on it opens it at its line; one more closes it.
                var before = city.chosen if city.view.away < 400 else -1
                if city.open:
                    city.open = False
                    city.under = "?"
                elif not city.tap_words(x, y) and not city.tap(x, y):
                    city.point(x, y)
                    if city.chosen >= 0:
                        city.open = city.chosen == before
                        city.go(city.chosen)
                        city.under = "?"
            hands.up(id)
            city.pointed = -1
        else:
            hands.move(city, id, x, y, record.modifiers & SHIFT != 0)


