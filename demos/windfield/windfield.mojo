"""Windfield: a field of cut paper that a line drawn over it fills with wind (field.mojo draws it).

One finger, or the mouse held down, is the wind. Two fingers, or the right button, look and walk; so
do W A S D and the arrows. Ctrl+C ends it.

windfield FILE: notes in FILE where the wind of each stroke came to be, read from the field on the card.
"""

from std.ffi import external_call
from std.math import cos, round, sin, sqrt, tan
from std.sys import argv
from std.time import perf_counter_ns

from field import *
from held import Leases
from pace import Pace
from tina.device import Buffer, Device, read_words, words
from tina.files import POLL_IN, PollFd, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.passes import Drawing, Format, Pass, Picture, run
from tina.windows import CONTROL, DROPPED, FOCUS, KEY, POINTER, PRESS, RELEASE, RESIZE, SCROLL, Record

comptime SHADOW = 2048  # The sun's pictures, pixels a side.
comptime NEAR_HALF = 13.0  # Half of what each shows, in metres.
comptime WIDE_HALF = 85.0
comptime CRANES = 1500
comptime MOST_PIXELS = 1_700_000  # Of the field's picture: a phone's three a CSS pixel are more than an eye sees.
comptime LETTERS = 1024  # The words' picture, pixels a side.


def sides(kind: Int) -> Int:
    """The cells `sow` looks at, a side: its strips' reach both ways, in whole launches."""
    return Int(2 * reach(kind) / spacing(kind) / 16 + 1) * 16


def light_view(eye: Vec3, forward: Vec3, sun: Vec3, half: Float32, back: Float32, ahead: Float32) -> Mat4:
    """The sun's view of what is before the eye, moved by whole pixels so that shadows stand still."""
    var middle = eye + Vec3(forward.x, 0, forward.z) * ahead
    var m = Mat4.orthographic(half, half, 1, back * 2) * Mat4.look(middle + sun * back, middle)
    comptime grid = Float32(SHADOW // 2)
    m.a[3] = round(m.a[3] * grid) / grid
    m.b[3] = round(m.b[3] * grid) / grid
    return m


def fibres(device: Device) raises -> Picture:
    """A sheet's grain: threads pressed into it; its brightness, and its slope across and down."""
    comptime N = 512
    var height = List[Float32](length=N * N, fill=0.5)
    var seed: UInt32 = 7
    for _ in range(5200):
        var parts = SIMD[DType.float32, 8](0)
        for i in range(8):
            seed = mixed(seed + UInt32(i))
            parts[i] = Float32(seed) / 4294967296
        var x = parts[0] * N
        var y = parts[1] * N
        var angle = parts[2] * 6.28
        for _ in range(Int(12 + parts[4] * 50)):
            height[(Int(y) & (N - 1)) * N + (Int(x) & (N - 1))] += (parts[3] - 0.45) * 0.16
            x += cos(angle)
            y += sin(angle)
            angle += (parts[5] - 0.5) * 0.09
    var soft = List[Float32](length=N * N, fill=0)
    for y in range(N):
        for x in range(N):
            var sum: Float32 = 0
            for j in range(-1, 2):
                for i in range(-1, 2):
                    sum += height[((y + j) & (N - 1)) * N + ((x + i) & (N - 1))]
            soft[y * N + x] = sum / 9
    var level = List[Vec3](length=N * N, fill=Vec3(0))
    for y in range(N):
        for x in range(N):
            var here = soft[y * N + x]
            level[y * N + x] = Vec3(
                here, 0.5 + (here - soft[y * N + ((x + 1) & (N - 1))]) * 1.6, 0.5 + (here - soft[((y + 1) & (N - 1)) * N + x]) * 1.6
            )
    var copies = List[List[UInt32]]()
    var side = N
    while side > 0:
        var pixels = List[UInt32](length=side * side, fill=0)
        for i in range(side * side):
            pixels[i] = packed(level[i]) | 0xFF000000
        copies.append(pixels^)
        var half = side // 2
        var next = List[Vec3](length=half * half, fill=Vec3(0))
        for y in range(half):
            for x in range(half):
                var at = 2 * y * side + 2 * x
                next[y * half + x] = (level[at] + level[at + 1] + level[at + side] + level[at + side + 1]) * 0.25
        level = next^
        side = half
    return Picture(device, N, copies)


struct Notice(Movable):
    """What the program says, drawn once: rows of words in one picture."""

    var picture: Picture
    var wide: Int
    var high: Int

    def __init__(out self, device: Device, rows: List[String], size: Float32) raises:
        self.wide = 0
        var line = Int(size * 1.45)
        self.high = min(line * len(rows), LETTERS)
        var pixels = List[UInt32](length=LETTERS * LETTERS, fill=0)
        for i in range(len(rows)):
            var c = rows[i] + "\0"
            self.wide = max(self.wide, min(Int(external_call["text_width", Int32](size, c.unsafe_ptr())), LETTERS))
            external_call["text_draw", NoneType](
                pixels.unsafe_ptr(), UInt32(LETTERS), UInt32(LETTERS), Int32(0), Int32(i * line), size, c.unsafe_ptr(), UInt32(0xFFFFFFFF)
            )
        # White on nothing: what is there is how far a letter covers its pixel.
        for i in range(len(pixels)):
            pixels[i] = (pixels[i] & 0xFF) * 0x01010101
        var one = List[List[UInt32]]()
        one.append(pixels^)
        self.picture = Picture(device, LETTERS, one)


struct Paper(Movable):
    var device: Device
    var width: Int  # Of the field's picture, which the page scales to its canvas.
    var height: Int
    var scale: Float32  # Its pixels for one of the canvas's.
    var light: Picture
    var many: Picture
    var depth: Picture
    var near_shadow: Picture
    var wide_shadow: Picture
    var fibres: Picture
    var words: Notice
    var rows: List[String]  # What they say.
    var density: Float32  # The canvas's pixels for one of CSS.
    var field: List[Buffer]  # The hand's wind, now and a moment later in turns.
    var turn: Int
    var strips: Buffer
    var draws: Buffer
    var corners: Buffer  # The numbers of a strip's corners, three a triangle.
    var wheels: Buffer
    var scraps: Buffer
    var time: Float32
    var eye: Vec3
    var around: Float32  # Which way the eye looks: 0 is down the path.
    var above: Float32
    var step: Float32  # Of this frame, in seconds.
    var from_: Vec3  # The stroke since the last frame.
    var to: Vec3
    var push: Vec3
    var said: Float32  # When the hand last drew: the words fade then.
    var told: Float32  # And when the words last changed.
    var awake: UInt32  # The mills along the path that turn, a bit each.
    var landed: Float32  # How far the cranes have come down.
    var budget: Float32  # The pixels of the field's picture: `Detail` takes some away.

    def __init__(out self, width: Int, height: Int) raises:
        self.device = Device()
        if self.device.host:
            raise Error("windfield: it draws with the graphics card, and this page has none (WebGPU)")
        _ = external_call["text_open", Int32]()
        self.width = 1
        self.height = 1
        self.scale = 1
        self.light = Picture(self.device, 1, 1, Format.LIGHT)
        self.many = Picture(self.device, 1, 1, Format.LIGHT, samples=4)
        self.depth = Picture(self.device, 1, 1, Format.DEPTH, samples=4)
        self.near_shadow = Picture(self.device, SHADOW, SHADOW, Format.DEPTH)
        self.wide_shadow = Picture(self.device, SHADOW, SHADOW, Format.DEPTH)
        self.fibres = fibres(self.device)
        self.words = Notice(self.device, [" "], 16)
        self.rows = ["Draw over the field: the wind", "Wake the mills under ribbons", "Walk: two fingers, or W A S D"]
        self.density = 1
        self.field = [self.device.buffer(FIELD * FIELD * 2), self.device.buffer(FIELD * FIELD * 2)]
        self.turn = 0
        self.strips = self.device.buffer(KINDS * Int(ROOM) * STRIP_WORDS)
        self.draws = self.device.buffer(KINDS * DRAW_WORDS)
        self.wheels = self.device.buffer(WHEELS * WHEEL_WORDS)
        self.scraps = self.device.buffer(SCRAPS * SCRAP_WORDS)
        var numbers = List[UInt32]()
        for i in range(2 * rows(0) - 1):
            numbers.extend([UInt32(i + (i & 1)), UInt32(i + 1 - (i & 1)), UInt32(i + 2)])
        self.corners = self.device.buffer(len(numbers))
        self.device.write(self.corners, 0, numbers.unsafe_ptr(), len(numbers))
        var lying = List[UInt32](length=SCRAPS * SCRAP_WORDS, fill=0)
        for i in range(SCRAPS):
            var h = mixed(UInt32(i))
            lying[i * SCRAP_WORDS] = bitcast[DType.uint32](Float32(h & 0xFFFF) / 65536 * 72)
            lying[i * SCRAP_WORDS + 2] = bitcast[DType.uint32](Float32(h >> 16) / 65536 * 72)
        self.device.write(self.scraps, 0, lying.unsafe_ptr(), len(lying))
        self.time = 3
        self.eye = Vec3(-4, 0, -20)
        self.eye.y = land(self.eye.x, self.eye.z) + 1.35
        # Over the path, the large pinwheel to its right; an upright screen turned to it.
        self.around = -0.24 if height > width else Float32(-0.46)
        self.above = 0
        self.step = 0
        self.from_ = Vec3(0)
        self.to = Vec3(0)
        self.push = Vec3(0)
        self.said = 1e9
        self.told = 1e9
        self.awake = 0
        self.landed = 0
        self.budget = MOST_PIXELS
        self.resize(width, height)

    def resize(mut self, width: Int, height: Int) raises:
        self.scale = min(Float32(1), sqrt(self.budget / Float32(width * height)))
        self.width = max(Int(Float32(width) * self.scale), 1)
        self.height = max(Int(Float32(height) * self.scale), 1)
        self.light = Picture(self.device, self.width, self.height, Format.LIGHT)
        self.many = Picture(self.device, self.width, self.height, Format.LIGHT, samples=4)
        self.depth = Picture(self.device, self.width, self.height, Format.DEPTH, samples=4)
        self.say(self.rows.copy())

    def say(mut self, rows: List[String]) raises:
        var size = 16 * self.density * self.scale
        self.words = Notice(self.device, rows, size)
        self.rows = rows.copy()

    def wake(mut self, mill: Int) raises:
        """The hand's wind has reached a mill of the path; once all turn, the cranes come down."""
        if (self.awake >> UInt32(mill)) & 1 == 1:
            return
        self.awake |= UInt32(1) << UInt32(mill)
        var count = 0
        for i in range(ASLEEP):
            count += Int((self.awake >> UInt32(i)) & 1)
        if count == ASLEEP:
            self.say(["All the mills are awake", "Be still: the cranes land"])
        else:
            self.say([String(count, " of ", ASLEEP, " mills awake")])
        self.told = 0

    def opening(self) -> Float32:
        """The tangent of half the view's height: an upright screen sees higher, not only narrower."""
        return tan(Float32(0.5 * 3.14159 / 180) * (74 if self.height > self.width else Float32(58)))

    def forward(self) -> Vec3:
        return Vec3(sin(self.around) * cos(self.above), sin(self.above), -cos(self.around) * cos(self.above))

    def turned(mut self, across: Float32, down: Float32):
        self.around += across
        self.above = (self.above - down).clamp(-0.9, 0.7)

    def walk(mut self, ahead: Float32, aside: Float32):
        """Metres, ahead and to the right."""
        self.eye.x += sin(self.around) * ahead + cos(self.around) * aside
        self.eye.z += -cos(self.around) * ahead + sin(self.around) * aside

    def reached(mut self, x: Float32, y: Float32) raises -> Vec3:
        """Where the wind goes for a place on the canvas: to the mill that is seen there, which wakes, else to the ground."""
        var there = self.ground_at(x, y)
        var ray = self.ray(x, y)
        for i in range(ASLEEP):
            var h = mixed(UInt32(i) * 97 + 5)
            var at = wheel_place(i, h)
            var foot = Vec3(at[0], land(at[0], at[1]), at[1])
            var hub = foot + Vec3(0, wheel_height(i, h), 0) - self.eye
            var along = dot(hub, ray)
            var seen = along > 0.5 and along < 24 and length(hub - ray * along) < 0.55 + along * 0.02
            if seen or length(foot - there) < 1.6:
                self.wake(i)
                if seen:
                    return foot
        return there

    def ray(self, x: Float32, y: Float32) -> Vec3:
        """From the eye through a place on the canvas, in pixels of the frame drawn."""
        var tall = self.opening()
        var v = self.forward()
        var right = normalize(cross(v, Vec3(0, 1, 0)))
        var up = cross(right, v)
        var u = (x / Float32(self.width) * 2 - 1) * tall * Float32(self.width) / Float32(self.height)
        var w = (1 - y / Float32(self.height) * 2) * tall
        return normalize(v + right * u + up * w)

    def ground_at(self, x: Float32, y: Float32) -> Vec3:
        """Where in the field a place on the canvas is; for one in the sky, far out below it."""
        var ray = self.ray(x, y)
        var far: Float32 = 0.5
        while far < 45:
            var p = self.eye + ray * far
            if p.y < land(p.x, p.z) + 0.3:
                return p
            far *= 1.06
        return self.eye + ray * far

    def view(self, light: UInt32) -> View:
        var v = self.forward()
        var sun = normalize(Vec3(-0.62, 0.30, -0.72))
        var right = normalize(cross(v, Vec3(0, 1, 0)))
        var aspect = Float32(self.width) / Float32(self.height)
        var tall = self.opening()
        var f = 1 / tall
        var lens = Mat4(Vec4(f / aspect, 0, 0, 0), Vec4(0, f, 0, 0), Vec4(0, 0, 0, 0.06), Vec4(0, 0, -1, 0))
        return View(
            read_words(self.field[self.turn]), lens * Mat4.look(self.eye, self.eye + v),
            light_view(self.eye, v, sun, NEAR_HALF, 60, 8), light_view(self.eye, v, sun, WIDE_HALF, 260, 60),
            self.eye, self.time, sun, self.step, right, aspect, cross(right, v), tall, v, light,
            2 * tall / Float32(self.height), self.awake, self.landed,
        )

    def scene(self, light: UInt32) -> Scene:
        return Scene(
            self.view(light), read_words(self.strips), read_words(self.wheels), read_words(self.scraps),
            self.near_shadow.depths(), self.wide_shadow.depths(), self.fibres.texture(),
        )

    def move(mut self) raises:
        """The air a moment later, and what it carries."""
        var next = 1 - self.turn
        var b = Blowing(
            self.view(0), words(self.field[next]), words(self.wheels), words(self.scraps),
            self.from_.x, self.from_.z, self.to.x, self.to.z, self.push.x, self.push.z,
        )
        run[blow](self.device, b, FIELD, FIELD)
        self.turn = next
        b.view = self.view(0)
        b.next = words(self.field[1 - next])
        run[spin](self.device, b, WHEELS)
        run[carry](self.device, b, SCRAPS)

    def strongest(self) raises -> String:
        """Where the hand's wind is, on the screen from 0 to 1 across and down: the middle of the cells more than half
        as strong as the strongest, and how far the farthest of them is from that one, in metres."""
        var cells = List[UInt32](length=FIELD * FIELD * 2, fill=0)
        self.device.read(self.field[self.turn], 0, cells.unsafe_ptr(), len(cells))
        var strong = List[Float32](length=FIELD * FIELD, fill=0)
        var best = 0
        for i in range(len(strong)):
            var x = bitcast[DType.float32](cells[2 * i])
            var z = bitcast[DType.float32](cells[2 * i + 1])
            strong[i] = sqrt(x * x + z * z)
            if strong[i] > strong[best]:
                best = i
        var half = FIELD // 2
        # The copy of the cell that is nearest the eye, as `blow` takes it.
        var ex = Int(floor(self.eye.x))
        var ez = Int(floor(self.eye.z))
        var x = Float32(ex + ((best % FIELD - ex + half) & (FIELD - 1)) - half)
        var z = Float32(ez + ((best // FIELD - ez + half) & (FIELD - 1)) - half)
        var wide = 0
        var sum = Vec3(0)
        var weight: Float32 = 0
        for i in range(len(strong)):
            if strong[i] > strong[best] / 2:
                var dx = ((i % FIELD - best % FIELD + half) & (FIELD - 1)) - half
                var dz = ((i // FIELD - best // FIELD + half) & (FIELD - 1)) - half
                wide = max(wide, dx * dx + dz * dz)
                sum = sum + Vec3(Float32(dx), 0, Float32(dz)) * strong[i]
                weight += strong[i]
        x += sum.x / weight
        z += sum.z / weight
        var at = self.view(0).camera.point(Vec3(x, land(x, z) + 0.3, z))
        return String("wind ", at[0] / at[3] / 2 + 0.5, " ", 0.5 - at[1] / at[3] / 2, " ", sqrt(Float32(wide)))

    def sow_strips(self) raises:
        for kind in range(KINDS):
            var s = Sowing(self.view(0), words(self.strips), words(self.draws), UInt32(kind), UInt32(sides(kind)))
            if kind == 0:
                run[ready](self.device, s, KINDS)
            run[sow](self.device, s, sides(kind), sides(kind))
            if kind == KINDS - 1:
                run[trim](self.device, s, KINDS)

    def cast(self, onto: Picture, light: UInt32) raises:
        """The field as the sun sees it: its depths."""
        var scene = self.scene(light)
        var how = Drawing(bias=-2, slope=-1.5)
        var p = Pass.light(self.device, onto)
        comptime for kind in range(KINDS):
            if light == 2 or kind < 2:  # The far strips stand outside the near picture.
                p.draw[strip[kind]](scene, how=how.indexed(self.corners).counted_by(self.draws, kind * DRAW_WORDS))
        p.draw[pinwheel](scene, WHEEL_CORNERS, WHEELS, how)
        p.draw[poppy](scene, POPPY_CORNERS, POPPIES, how)
        p.draw[streamer](scene, STREAMER_CORNERS, ASLEEP, how)
        p.draw[crane](scene, CRANE_CORNERS, CRANES, how)
        p.draw[scrap](scene, 6, SCRAPS, how)
        p.draw[ground](scene, GROUND * GROUND * 6, 1, how)
        p.end()

    def draw(mut self, step: Float32) raises:
        """One frame, shown on the page."""
        self.step = step
        self.time += step
        self.said += step
        self.told += step
        if self.awake == (1 << ASLEEP) - 1:
            self.landed = min(self.landed + step / 16, Float32(1))
        var stand = land(self.eye.x, self.eye.z) + 1.35
        self.eye.y += (stand - self.eye.y) * min(step * 6, Float32(1))
        self.move()
        self.sow_strips()
        self.cast(self.near_shadow, 1)
        self.cast(self.wide_shadow, 2)
        var scene = self.scene(0)
        var p = Pass.on(self.device, self.many, self.depth, shown=self.light.view)
        comptime for kind in range(KINDS):
            p.draw[strip[kind], sheet](scene, how=Drawing().indexed(self.corners).counted_by(self.draws, kind * DRAW_WORDS))
        p.draw[pinwheel, sheet](scene, WHEEL_CORNERS, WHEELS)
        p.draw[poppy, sheet](scene, POPPY_CORNERS, POPPIES)
        p.draw[streamer, sheet](scene, STREAMER_CORNERS, ASLEEP)
        p.draw[crane, sheet](scene, CRANE_CORNERS, CRANES)
        p.draw[scrap, sheet](scene, 6, SCRAPS)
        p.draw[ground, ground_sheet](scene, GROUND * GROUND * 6)
        p.draw[backdrop, clouds](scene, 3, how=Drawing(where_depth=Drawing.SAME, keeps_depth=False))
        p.end()
        var page = Pass.page(self.device, self.width, self.height)
        page.draw[whole, finished](Finish(self.light.texture(), UInt32(self.width), UInt32(self.height)), 3)
        var strength = 1 - smoothstep(0.5, 3.0, self.said) if self.said < 1e6 else Float32(1)
        if self.told < 1e6:
            strength = 1 - smoothstep(3.0, 4.5, self.told)
        if strength > 0:
            var margin = Float32(self.height) * 0.03
            page.draw[label, letters](
                Label(
                    self.words.picture.texture(), Float32(self.width), Float32(self.height), margin, margin, Float32(self.words.wide), Float32(self.words.high), strength,
                ), 6, how=Drawing(blend=1),
            )
        page.end()
        self.push = Vec3(0)
        self.from_ = self.to


struct Hand(Movable):
    """The mouse or the fingers on the canvas, and the keys held."""

    var ids: List[UInt32]  # Who is down, in the order they came; 0 the mouse.
    var xs: List[Float32]
    var ys: List[Float32]
    var looks: Bool  # The mouse's right button.
    var drew: Bool  # The last place on the ground is this stroke's.
    var ended: Bool  # A stroke has, since the last frame.
    var keys: List[String]

    def __init__(out self):
        self.ids = List[UInt32]()
        self.xs = List[Float32]()
        self.ys = List[Float32]()
        self.looks = False
        self.drew = False
        self.ended = False
        self.keys = List[String]()

    def let_go(mut self):
        self.ids.clear()
        self.xs.clear()
        self.ys.clear()
        self.keys.clear()
        self.drew = False

    def scaled(mut self, by: Float32):
        """The frame has another size now, and those who are down are where they were."""
        for i in range(len(self.xs)):
            self.xs[i] *= by
            self.ys[i] *= by

    def moved(mut self, mut paper: Paper, id: UInt32, phase: UInt32, x: Float32, y: Float32) raises:
        var at = -1
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                at = i
        if phase == UP or phase == CANCEL:
            if at >= 0:
                _ = self.ids.pop(at)
                _ = self.xs.pop(at)
                _ = self.ys.pop(at)
            self.ended = self.ended or self.drew
            self.drew = False
            return
        if phase == DOWN and at < 0:
            self.ids.append(id)
            self.xs.append(x)
            self.ys.append(y)
            at = len(self.ids) - 1
        if at < 0:
            return
        var dx = x - self.xs[at]
        var dy = y - self.ys[at]
        self.xs[at] = x
        self.ys[at] = y
        if self.looks or len(self.ids) > 1:
            var share = Float32(1.6) / Float32(max(paper.width, paper.height)) / Float32(len(self.ids))
            if self.looks:
                paper.turned(-dx * share, -dy * share)
            else:
                paper.turned(-dx * share, 0)
                paper.walk(dy * share * 6, 0)
            self.drew = False
            return
        if paper.awake == 0:
            paper.wake(0)  # It turns from the start: the count begins with the first stroke.
        var there = paper.reached(x, y)
        if not self.drew:
            paper.from_ = there
            self.drew = True
        var way = there - paper.to if paper.said < 1e6 and phase != DOWN else Vec3(0)
        paper.to = there
        paper.push += Vec3(way.x, 0, way.z) * 1.6
        var strong = length(paper.push)
        if strong > 1.3:
            paper.push = paper.push * (1.3 / strong)
        paper.said = 0

    def held(self, name: String) -> Float32:
        for key in self.keys:
            if key == name:
                return 1
        return 0

    def key(mut self, record: Record):
        var code = String(record.code())
        for i in range(len(self.keys)):
            if self.keys[i] == code:
                if record.action == RELEASE:
                    _ = self.keys.pop(i)
                return
        if record.action == PRESS:
            self.keys.append(code)

    def go(self, mut paper: Paper, step: Float32):
        """What the held keys do in a frame."""
        var pace = step * (6 if self.held("ShiftLeft") > 0 else Float32(2.4))
        paper.walk((self.held("KeyW") - self.held("KeyS")) * pace, (self.held("KeyD") - self.held("KeyA")) * pace)
        paper.turned((self.held("ArrowRight") - self.held("ArrowLeft")) * step * 1.1, (self.held("ArrowDown") - self.held("ArrowUp")) * step * 0.8)

    def busy(self) -> Bool:
        return len(self.keys) > 0 or len(self.ids) > 0


struct Detail(Movable):
    """How many pixels the field is drawn with: fewer where that makes it faster, tried and taken back where not.
    The strips follow, as none is narrower than a pixel."""

    var level: Int
    var frames: Int  # Of this look at the pace, below 0 before it.
    var seconds: Float32
    var before: Float32  # A frame's seconds before the level that is on trial; 0: none is.
    var wait: Int  # Frames until the next trial.

    def __init__(out self):
        self.level = 0
        self.frames = -30
        self.seconds = 0
        self.before = 0
        self.wait = 600

    def changed(mut self, step: Float32) -> Bool:
        """After a frame: whether the level is another now."""
        self.frames += 1
        if self.frames <= 0:
            return False
        self.seconds += step
        if self.frames < 45:
            return False
        var frame = self.seconds / Float32(self.frames)
        self.seconds = 0
        self.frames = 0
        if self.before > 0:
            var helped = frame < self.before * 0.85
            self.before = 0
            if helped:
                return False
            self.level -= 1
            self.frames = -self.wait
            self.wait *= 2
            return True
        if frame < 0.021 or self.level == 3:
            return False
        self.before = frame
        self.level += 1
        self.frames = -10
        return True

    def pixels(self) -> Float32:
        """Each level has two thirds of the last one's."""
        var share = Float32(1)
        for _ in range(self.level):
            share *= 0.66
        return share


def act(mut paper: Paper, mut hand: Hand, record: Record) raises:
    if record.type == RESIZE and record.x > 0 and record.y > 0:
        if record.a > 0:
            paper.density = Float32(record.a) / 1000
        paper.resize(Int(record.x), Int(record.y))
    elif record.type == KEY:
        hand.key(record)
    elif record.type == POINTER:
        if record.action == PRESS:
            hand.looks = (record.flags >> 8) == 2
        hand.moved(paper, 0, DOWN if record.action == PRESS else (UP if record.action == RELEASE else UInt32(2)), Float32(record.x), Float32(record.y))
    elif record.type == SCROLL:
        paper.walk(-Float32(record.y) / 1000 * (0.01 if record.action == 0 else Float32(0.4)), 0)
    elif record.type == DROPPED or (record.type == FOCUS and record.action == 0):
        hand.let_go()


def main() raises:
    var display = Display()
    var leases = Leases()
    var fingers: Optional[Fingers] = None
    try:
        fingers = Fingers()
    except:
        pass  # No fingers here.
    var paper = Paper(Int(display.surface.width), Int(display.surface.height))
    var hand = Hand()
    var pace = Pace()
    var detail = Detail()
    var records = List[Record]()
    var touches = List[Touch]()
    var last = perf_counter_ns()
    while True:
        var ready: List[PollFd] = [PollFd(leases.input.records.fd, POLL_IN, 0), PollFd(leases.ending.descriptor(), POLL_IN, 0)]
        if fingers:
            ready.append(PollFd(fingers.value().records.fd, POLL_IN, 0))
        _ = poll(Span(ready), 1 if pace.flying else 0)
        if ready[1].revents & POLL_IN:
            return
        if ready[0].revents & POLL_IN:
            records.clear()
            _ = leases.input.read(records)
            for record in records:
                # The leases keep the terminal's interrupt key from ending the program: it is a key here.
                if record.type == KEY and record.modifiers & CONTROL and record.code() == "KeyC":
                    return
                act(paper, hand, record)
        if len(ready) > 2 and ready[2].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            for touch in touches:
                if touch.phase != BUTTON:
                    hand.moved(paper, touch.id + 1, touch.phase, Float32(touch.x), Float32(touch.y))
        # One frame for each of the page's, drawn of the newest input.
        _ = pace.ready(display)
        if pace.flying:
            continue
        var now = perf_counter_ns()
        var gone = now - last
        var step = min(Float32(Float64(gone) / 1e9), Float32(0.05))
        last = now
        hand.go(paper, step)
        if detail.changed(Float32(Float64(gone) / 1e9)):
            paper.budget = detail.pixels() * min(Float32(MOST_PIXELS), Float32(display.surface.width) * Float32(display.surface.height))
            var before = Float32(paper.width)
            paper.resize(Int(display.surface.width), Int(display.surface.height))
            hand.scaled(Float32(paper.width) / before)
        paper.draw(step)
        _ = pace.presented(display)
        if hand.ended and len(argv()) > 1:
            with open(String(argv()[1]), "a") as notes:
                notes.write(paper.strongest(), "\n")
        hand.ended = False
