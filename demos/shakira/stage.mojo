"""The room on the device: the windows' pictures with their halves, the scene's words, the screen.
The program keeps the same words, so that a finger is looked for in the room that was drawn."""

from board import Board
from std.math import cos, sin, tan
from std.memory import bitcast

from std.time import perf_counter_ns

from room import STRAND, STRAND_AT, behind, cabled, draw, halve, noted, plainly
from sheet import (
    LIGHTS, MODEL, NESTED, SMALL, TURNED, Entry, entered,
    APERTURE, CENTRE, COUNT, DEPTH, COARSE, HERE, COLUMNS, FLOORS, HOUSED, POINTED, ROOM, OUTSIDE, TO_ROOM, CUT, EYE, FLOOR, FOCAL, FOCUS, GLOW, REACH, ACROSS, RISE, SHARDED, GRID_X, GRID_Y, HALF_H, HALF_W, HEAD, HEIGHT, HEIGHTS, HIGH,
    HIGHEST, Hit, LABEL, LABEL_H, LABEL_LEVELS, LABEL_W, LAMP, LEVELS, LIT, LOWEST, MATERIAL, NOWHERE, PAPER, PIXELS, SCALE, SEEN, SHEET, SHEETS, STRIP, TIME,
    WIDE, WIDTH, LENS, SIDES, FRONT, REAR, ROOF, DAY, arrive, hit, moved, walls_of,
)
from doll import Pose
from space import Turn, Vec, unit, vec
from tina.device import Buffer, Device, ReadWords, Words, read_words, words

comptime SLACK = 1 << 20  # Words of pixels to begin with.


struct Sheet(Copyable, Movable):
    """A window as it hangs in the room: its picture's size, its place, its turn and its bend."""

    var width: Int
    var height: Int
    var at: Vec
    var turn: Turn
    var scale: Float32  # A pixel of its picture's in the room.
    var strip: Int  # The title's strip over it, in pixels.
    var heights: List[Float32]  # GRID_X by GRID_Y from the top left; none: flat.
    var shape: List[Float32]  # What a program gave it, under its own bending; none: flat.
    var shards: List[Float32]  # A broken one's pieces (shards.mojo).
    var reach: Float32
    var seen: Float32
    var lit: Bool
    var material: Int  # PAPER, GLASS or OBJECT.
    var room: Int  # Where it hangs: AT is told from that room's middle, or, OUTSIDE, from the eye's.
    var place: Int  # Its picture's in the stage's pixels, -1 none.
    var stale: Bool  # Its size or kind changed: it needs another place.
    var taken: Int
    var levels: Int
    var mark: Int  # Its strip's picture's.

    def __init__(out self, width: Int, height: Int, strip: Int):
        self.width = width
        self.height = height
        self.at = vec(0, 0, 0)
        self.turn = Turn.none()
        self.scale = 1
        self.strip = strip
        self.heights = List[Float32]()
        self.shape = List[Float32]()
        self.shards = List[Float32]()
        self.reach = 0
        self.seen = 1
        self.lit = False
        self.material = PAPER
        self.room = 0
        self.place = -1
        self.stale = False
        self.taken = 0
        self.levels = 1
        self.mark = 0

    def world(self, x: Float32, y: Float32, z: Float32 = 0) -> Vec:
        """A point of the sheet's own (from its middle, y up) in the room."""
        return self.at + self.turn.of_vec(vec(x, y, z))


@fieldwise_init
struct Eye(Copyable, Movable):
    var at: Vec
    var turn: Turn
    var across: Float32  # Before the screen, from its middle, in its pixels: the screen is a hole the eye looks through.
    var rise: Float32
    var focus: Float32
    var aperture: Float32
    var depth: Float32  # 0 a flat desktop, 1 the room.


struct Strand(Copyable, Movable):
    """A piece of a cable, or (SOCKET) what it is plugged into."""

    var points: List[Vec]  # STRAND_POINTS at most.
    var thick: Float32  # Half of it.
    var socket: Bool
    var flow: Float32
    var phase: Float32
    var run: Float32  # The cable's length before it.
    var lit: Float32

    def __init__(out self, thick: Float32, socket: Bool):
        self.points = List[Vec]()
        self.thick = thick
        self.socket = socket
        self.flow = 0
        self.phase = 0
        self.run = 0
        self.lit = 0


comptime STRANDS = 160  # Drawn at once at most.


struct Layer(Movable):
    """A board on the screen itself, over the room; none where its height is 0."""

    var pixels: Buffer
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    def __init__(out self, var pixels: Buffer):
        self.pixels = pixels^
        self.x = 0
        self.y = 0
        self.width = 0
        self.height = 0


comptime COARSEST = 8  # The sketch has a point for so many pixels a side at least: with fewer the rooms are blocks.


def _softened(mut points: List[UInt32], w: Int, h: Int, times: Int):
    """Each point of the sketch's two pictures between its neighbours': where there are few, soft and not in blocks."""
    for turn in range(times * 2):
        var before = points.copy()
        for y in range(h * 2):
            var rows = y % h
            for x in range(w):
                var at = y * w + x
                var back = (1 if x > 0 else 0) if turn % 2 == 0 else (w if rows > 0 else 0)
                var on = (1 if x < w - 1 else 0) if turn % 2 == 0 else (w if rows < h - 1 else 0)
                var sum = UInt32(0)
                comptime for part in range(3):
                    comptime shift = UInt32(part * 11)
                    var three = ((before[at - back] >> shift) & 2047) + 2 * ((before[at] >> shift) & 2047) + ((before[at + on] >> shift) & 2047)
                    sum |= ((three + 2) // 4) << shift
                points[at] = sum


struct Stage(Movable):
    var device: Device
    var width: Int  # The screen's.
    var height: Int
    var thrift: Int  # What a slow device leaves out, never of a window's own pixels: see `spare`.
    var screen: Buffer
    var back: Buffer  # The room without its windows, and the air alone, drawn coarser where the device is slow.
    var pixels: Buffer
    var capacity: Int
    var scene: Buffer
    var written: List[UInt32]  # The scene's words, as the device has them.
    var spans: List[Tuple[Int, Int]]  # The pixels taken: where, how many.
    var floor: Float32
    var here: Int  # The room the eye's place is told from.
    var columns: Int  # The house's rooms side by side, and over each other.
    var floors: Int
    var housed: Bool  # The eye is before the house.
    var pointed: Int  # The room marked there.
    var day: Float32  # 0 the night, 1 the evening.
    var built: Bool  # The room's kernels are compiled; until then the windows are drawn before the sketch.
    var sketched: Int  # The step of the sketch the device has, 0 none.
    var sketch_of: List[UInt32]  # The scene's head that the sketch is of,
    var sketch_step: Int  # its step under way, 0 where there is no finer one to do,
    var sketch_row: Int  # the next row of it,
    var sketch_words: List[UInt32]  # and what is done of it.
    var layers: List[Layer]
    var strands: List[Strand]  # The cables, all in the eye's room.
    var strung: Buffer
    var view: Eye  # As last set.
    var model: Pose  # The house as a model of itself, and that one in the model's own rooms,
    var nested: Pose
    var lights: List[Tuple[Vec, Float32]]  # and the two lights that go with it (sheet.mojo).

    def __init__(out self, width: Int, height: Int, cpu: Bool = False) raises:
        self.device = Device(cpu)
        self.width = width
        self.height = height
        self.thrift = 1
        self.screen = self.device.buffer(width * height)
        self.back = self.device.buffer(1)
        self.layers = List[Layer]()
        self.strands = List[Strand]()
        self.strung = self.device.buffer(STRANDS * STRAND)
        self.view = Eye(vec(0, 0, 0), Turn.none(), 0, 0, 1, 0, 1)
        for _ in range(4):
            self.layers.append(Layer(self.device.buffer(1)))
        self.capacity = SLACK
        self.pixels = self.device.buffer(SLACK)
        self.scene = self.device.buffer(HEAD + SHEETS * (SHEET + GRID_X * GRID_Y))
        self.written = List[UInt32](length=HEAD, fill=0)
        self.spans = List[Tuple[Int, Int]]()
        self.floor = 0
        self.here = 0
        self.columns = 1
        self.floors = 1
        self.housed = False
        self.pointed = 0
        self.day = 0
        self.built = True
        self.sketched = 0
        self.sketch_of = List[UInt32]()
        self.sketch_step = 0
        self.sketch_row = 0
        self.sketch_words = List[UInt32]()
        self.model = Pose.none()
        self.nested = Pose.none()
        self.lights = [(vec(0, 0, 0), Float32(0)), (vec(0, 0, 0), Float32(0))]

    def resize(mut self, width: Int, height: Int) raises:
        self.width = width
        self.height = height
        self.screen = self.device.buffer(width * height)
        self.back = self.device.buffer(1)
        self.sketched = 0
        self.sketch_of.clear()
        self.spare(self.thrift)

    def spare(mut self, thrift: Int) raises:
        """0: all of it. 1: the room behind the windows is drawn for every fourth pixel. 2: for every sixteenth."""
        self.thrift = thrift
        self.back_for(1 << min(thrift, 1))

    def back_for(mut self, step: Int) raises:
        var need = (self.width // step + 2) * (self.height // step + 2) * 2
        if len(self.back) < need:
            self.back = self.device.buffer(need)

    def coarse(self) -> Int:
        return 1 << self.thrift if self.built else self.sketched

    def sketch(mut self) raises -> Bool:
        """The room without its windows drawn by the processor, with the same words as the card's, while the card's compiler
        is at it: at once for every eighth pixel a side, then, some milliseconds a call, finer. Whether the device has a
        better one now."""
        var head = List[UInt32](length=HEAD, fill=0)
        for n in range(HEAD):
            head[n] = self.written[n]
        head[COUNT] = 0
        head[TIME] = 0
        head[COARSE] = 0
        var same = len(self.sketch_of) == HEAD
        for n in range(HEAD if same else 0):
            # The eye's focus and the lamp go slowly by themselves; they hardly show here.
            same = same and (head[n] == self.sketch_of[n] or n == FOCUS or n == APERTURE or n == LAMP)
        if not same:
            self.sketch_of = head.copy()
            self.sketch_step = COARSEST
            self.sketch_row = 0
        if self.sketch_step == 0:
            return False
        var step = self.sketch_step
        var w = self.width // step + 2
        var h = self.height // step + 2
        if self.sketch_row == 0:
            self.sketch_words.resize(w * h * 2, 0)
        head[COARSE] = UInt32(step)
        var scene = ReadWords(unsafe_from_address=Int(head.unsafe_ptr()))
        var into = Words(unsafe_from_address=Int(self.sketch_words.unsafe_ptr()))
        var until = perf_counter_ns() + 10_000_000
        while self.sketch_row < h and (step == COARSEST or perf_counter_ns() < until):
            for x in range(w):
                behind[1](x, self.sketch_row, into, scene, scene)
            self.sketch_row += 1
        _ = head^
        if self.sketch_row < h:
            return False
        _softened(self.sketch_words, w, h, step // 4)
        self.back_for(2)
        self.device.write(self.back, 0, self.sketch_words.unsafe_ptr(), w * h * 2)
        self.sketched = step
        self.sketch_step = step // 2 if step > 2 else 0
        self.sketch_row = 0
        return True

    def focal(self) -> Float32:
        """The eye's distance to what is shown pixel for pixel."""
        return Float32(self.height) / 2 / tan(LENS / 2)

    def room_for(mut self, mut sheet: Sheet) raises:
        """Pixels for the sheet's picture, its halves and its strip."""
        self.release(sheet)
        var need = 0
        var w = sheet.width
        var h = sheet.height
        sheet.levels = 0
        while True:
            need += w * h
            sheet.levels += 1
            if w == 1 and h == 1:
                break
            w = (w + 1) // 2
            h = (h + 1) // 2
        sheet.mark = need
        w = sheet.width
        h = sheet.strip
        for _ in range(LABEL_LEVELS):
            need += w * h
            w = (w + 1) // 2
            h = (h + 1) // 2
        sheet.taken = need
        var at = 0
        var found = False
        while not found:
            found = True
            for span in self.spans:
                if at < span[0] + span[1] and span[0] < at + need:
                    at = span[0] + span[1]
                    found = False
        sheet.place = at
        sheet.stale = False
        self.spans.append((at, need))
        if at + need <= self.capacity:
            return
        var before = self.capacity
        while self.capacity < at + need:
            self.capacity *= 2
        var larger = self.device.buffer(self.capacity)
        self.device.copy(larger, 0, self.pixels, 0, before)
        self.pixels = larger^

    def release(mut self, mut sheet: Sheet):
        for i in range(len(self.spans)):
            if self.spans[i][0] == sheet.place:
                _ = self.spans.pop(i)
                break
        sheet.place = -1

    def halves(self, sheet: Sheet) raises:
        """The picture's smaller ones made again, on the device."""
        self._halves(sheet.place, sheet.width, sheet.height, sheet.levels)

    def strip_halves(self, sheet: Sheet) raises:
        """Its strip's."""
        self._halves(sheet.place + sheet.mark, sheet.width, sheet.strip, LABEL_LEVELS)

    def _halves(self, place: Int, wide: Int, high: Int, levels: Int) raises:
        if high == 0:
            return
        var at = place
        var w = wide
        var h = high
        for _ in range(levels - 1):
            var next = at + w * h
            self.device.submit[halve]((w + 1) // 2, (h + 1) // 2, words(self.pixels), Int32(at), Int32(next), Int32(w), Int32(h))
            at = next
            w = (w + 1) // 2
            h = (h + 1) // 2

    def _put(mut self, at: Int, value: Float32):
        self.written[at] = bitcast[DType.uint32](value)

    def _put(mut self, at: Int, v: Vec):
        self._put(at, v[0])
        self._put(at + 1, v[1])
        self._put(at + 2, v[2])

    def set(mut self, sheets: List[Sheet], eye: Eye, time: Float32, lamp: Float32) raises:
        """The room as it is now: what `draw` draws and `under` looks in."""
        self.view = eye.copy()
        var count = min(len(sheets), SHEETS)
        self.written.resize(HEAD + count * SHEET, 0)
        self._put(EYE, eye.at)
        self._put(EYE + 4, eye.turn.of_vec(vec(1, 0, 0)))
        self._put(EYE + 8, eye.turn.of_vec(vec(0, 1, 0)))
        self._put(EYE + 12, eye.turn.of_vec(vec(0, 0, -1)))
        self._put(ACROSS, eye.across)
        self._put(RISE, eye.rise)
        self._put(WIDTH, Float32(self.width))
        self._put(HEIGHT, Float32(self.height))
        self.written[COARSE] = UInt32(self.coarse())
        self.written[COUNT] = UInt32(count)
        self._put(FOCAL, self.focal())
        self._put(FOCUS, eye.focus)
        self._put(APERTURE, eye.aperture)
        self._put(FLOOR, self.floor)
        self._put(DEPTH, eye.depth)
        self.written[HERE] = UInt32(self.here)
        self.written[COLUMNS] = UInt32(self.columns)
        self.written[FLOORS] = UInt32(self.floors)
        self.written[HOUSED] = 1 if self.housed else 0
        self.written[POINTED] = UInt32(self.pointed)
        self._put(TIME, time)
        self._put(LAMP, lamp)
        self._put(DAY, self.day)
        var walls = walls_of(self.width, self.height)
        self._put(SIDES, walls.sides)
        self._put(FRONT, walls.front)
        self._put(REAR, walls.rear)
        self._put(ROOF, walls.roof)
        for n in range(2):
            var pose = self.model.copy() if n == 0 else self.nested.copy()
            var at = MODEL if n == 0 else NESTED
            self._put(at, pose.at)
            self._put(at + SMALL - MODEL, pose.small)
            self._put(at + TURNED - MODEL, cos(pose.turned))
            self._put(at + TURNED - MODEL + 1, sin(pose.turned))
        for n in range(2):
            self._put(LIGHTS + n * 4, self.lights[n][0])
            self._put(LIGHTS + n * 4 + 3, self.lights[n][1])
        for i in range(count):
            ref s = sheets[i]
            var at = HEAD + i * SHEET
            self._put(at + CENTRE, s.at)
            self._put(at + CENTRE + 4, s.turn.of_vec(vec(1, 0, 0)))
            self._put(at + CENTRE + 8, s.turn.of_vec(vec(0, 1, 0)))
            self._put(at + CENTRE + 12, s.turn.of_vec(vec(0, 0, 1)))
            self._put(at + HALF_W, Float32(s.width) * s.scale / 2)
            self._put(at + HALF_H, Float32(s.height) * s.scale / 2)
            self._put(at + STRIP, Float32(s.strip) * s.scale)
            self._put(at + SCALE, s.scale)
            self.written[at + ROOM] = UInt32(s.room)
            self.written[at + LIT] = 1 if s.lit else 0
            self.written[at + PIXELS] = UInt32(max(s.place, 0))
            self.written[at + WIDE] = UInt32(s.width)
            self.written[at + HIGH] = UInt32(s.height)
            self.written[at + LEVELS] = UInt32(s.levels)
            self.written[at + LABEL] = UInt32(max(s.place, 0) + s.mark)
            self.written[at + LABEL_W] = UInt32(s.width)
            self.written[at + LABEL_H] = UInt32(s.strip)
            self.written[at + GLOW] = UInt32(max(s.place, 0) + s.mark - 1)
            self._put(at + SEEN, s.seen if s.place >= 0 else 0)
            self.written[at + MATERIAL] = UInt32(s.material)
            self.written[at + HEIGHTS] = 0
            self._put(at + REACH, s.reach)
            if s.shards:
                self.written[at + HEIGHTS] = UInt32(len(self.written))
                for number in s.shards:
                    self.written.append(bitcast[DType.uint32](number))
            if len(s.heights) + len(s.shape) > 0:
                self.written[at + HEIGHTS] = UInt32(len(self.written))
                var low: Float32 = 1e9
                var high: Float32 = -1e9
                for n in range(GRID_X * GRID_Y):
                    var h = (s.heights[n] if s.heights else Float32(0)) + (s.shape[n] if s.shape else Float32(0))
                    low = min(low, h)
                    high = max(high, h)
                    self.written.append(bitcast[DType.uint32](h))
                self._put(at + LOWEST, low - 0.5)
                self._put(at + HIGHEST, high + 0.5)
        self.device.write(self.scene, 0, self.written.unsafe_ptr(), len(self.written))

    def draw(self) raises:
        if self.built:
            var step = self.coarse()
            self.device.submit[behind](self.width // step + 2, self.height // step + 2, words(self.back), read_words(self.scene), read_words(self.pixels))
            self.device.submit[draw](
                self.width, self.height, words(self.screen), read_words(self.scene), read_words(self.pixels), read_words(self.back)
            )
        else:
            self.device.submit[plainly](
                self.width, self.height, words(self.screen), read_words(self.scene), read_words(self.pixels), read_words(self.back)
            )
        self.cables()
        for n in range(len(self.layers)):
            ref layer = self.layers[n]
            if layer.height > 0 and layer.x >= 0 and layer.y >= 0 and layer.x + layer.width <= self.width and layer.y + layer.height <= self.height:
                self.device.submit[noted](
                    layer.width, layer.height, words(self.screen), read_words(layer.pixels), Int32(self.width), Int32(layer.x), Int32(layer.y),
                    Int32(layer.width)
                )

    def on_screen(self, at: Vec) -> Tuple[Float32, Float32, Float32]:
        """Where a point of the eye's room is seen, and how far before the eye; that is not over 0 behind it."""
        var there = self.view.turn.back().of_vec(at - self.view.at)
        var by = self.focal() / max(-there[2], Float32(0.001))
        return (Float32(self.width) / 2 + self.view.across + there[0] * by, Float32(self.height) / 2 - self.view.rise - there[1] * by, -there[2])

    def cables(self) raises:
        """The strands over the picture, each where it is seen."""
        var count = min(len(self.strands), STRANDS)
        if count == 0 or self.housed:
            return
        var words_ = List[UInt32](length=count * STRAND, fill=0)
        for n in range(count):
            ref s = self.strands[n]
            var at = n * STRAND
            var numbers: List[Float32] = [s.thick, s.flow, s.phase, s.run, s.lit]
            words_[at] = UInt32(len(s.points))
            for i in range(len(numbers)):
                words_[at + 1 + i] = bitcast[DType.uint32](numbers[i])
            words_[at + 6] = 1 if s.socket else 0
            for i in range(len(s.points)):
                for part in range(3):
                    words_[at + STRAND_AT + i * 3 + part] = bitcast[DType.uint32](s.points[i][part])
        self.device.write(self.strung, 0, words_.unsafe_ptr(), len(words_))
        for n in range(count):
            ref s = self.strands[n]
            var left = Float32(self.width)
            var top = Float32(self.height)
            var right: Float32 = 0
            var low: Float32 = 0
            for point in s.points:
                var there = self.on_screen(point)
                if there[2] < s.thick * 4:
                    left = 0  # Beside the eye or behind it: anywhere.
                    top = 0
                    right = Float32(self.width)
                    low = Float32(self.height)
                    break
                var margin = s.thick * self.focal() / there[2] + 2
                left = min(left, there[0] - margin)
                right = max(right, there[0] + margin)
                top = min(top, there[1] - margin)
                low = max(low, there[1] + margin)
            var x = Int(max(left, Float32(0)))
            var y = Int(max(top, Float32(0)))
            self.device.submit[cabled](
                min(Int(right) + 1, self.width) - x, min(Int(low) + 1, self.height) - y, words(self.screen), read_words(self.scene),
                read_words(self.strung), Int32(n * STRAND), Int32(x), Int32(y)
            )

    def lay(mut self, n: Int, board: Board, x: Int, y: Int) raises:
        """The board of the Nth layer from now on, its upper left corner at X, Y of the screen."""
        ref layer = self.layers[n]
        if layer.width * layer.height != len(board.pixels):
            layer.pixels = self.device.buffer(len(board.pixels))
        layer.width = board.width
        layer.height = board.height
        layer.x = x
        layer.y = y
        self.device.write(layer.pixels, 0, board.pixels.unsafe_ptr(), len(board.pixels))

    def ray(self, eye: Eye, x: Float32, y: Float32) -> Vec:
        """The direction the eye sees the screen's X, Y in."""
        return unit(eye.turn.of_vec(vec(x - Float32(self.width) / 2 - eye.across, Float32(self.height) / 2 - y - eye.rise, -self.focal())))

    def _scene(self) -> ReadWords:
        # SAFETY: read while `self` is held; the words are the scene's own.
        return ReadWords(unsafe_from_address=Int(self.written.unsafe_ptr()))

    def meet(self, number: Int, sheet: Sheet, eye: Vec, ray: Vec, margin: Float32 = 0) -> Hit:
        """Where a ray, told from the eye's room, meets the SHEET of the NUMBER, as it was last set."""
        if number >= Int(self.written[COUNT]):
            return Hit(NOWHERE, 0, 0, 0)  # Opened since the last picture: the scene has no words of it yet.
        return hit(self._scene(), HEAD + number * SHEET, moved(self._scene(), sheet.room, eye), ray, margin)

    def room_at(self, eye: Eye, x: Float32, y: Float32) -> Int:
        """The room the screen's X, Y shows from before the house; -1 none."""
        var to = arrive(self._scene(), eye.at, self.ray(eye, x, y))
        return to.room if to.kind == TO_ROOM else -1

    def modelled(self, eye: Eye, x: Float32, y: Float32) -> Entry:
        """Where in the model the screen's X, Y is; its `to.kind` is TO_SKY beside it."""
        return entered(self._scene(), MODEL, eye.at, self.ray(eye, x, y))

    def in_model(self, there: Entry, sheets: List[Sheet]) -> Int:
        """The window of the model's room that the ray comes to; -1 none."""
        var which = -1
        var nearest = NOWHERE
        for i in range(min(len(sheets), Int(self.written[COUNT]))):
            if sheets[i].material == SHARDED or sheets[i].room != there.to.room or sheets[i].seen < 0.5:
                continue
            var h = hit(self._scene(), HEAD + i * SHEET, there.to.at, there.ray, Float32(self.height) * 0.02)
            if h.far < nearest:
                nearest = h.far
                which = i
        return which

    def under(self, eye: Eye, x: Float32, y: Float32, sheets: List[Sheet]) -> Tuple[Int, Hit]:
        """The nearest sheet the screen's X, Y shows, and where on it; -1 none."""
        var which = -1
        var nearest = Hit(NOWHERE, 0, 0, 0)
        var ray = self.ray(eye, x, y)
        var room = self.room_at(eye, x, y) if self.housed else self.here
        for i in range(min(len(sheets), SHEETS)):
            if sheets[i].material == SHARDED or (sheets[i].room != room and (sheets[i].room != OUTSIDE or not self.housed)):
                continue  # In another room it is out of reach.
            var h = self.meet(i, sheets[i], eye.at, ray)
            if sheets[i].room != OUTSIDE and self.housed and eye.at[2] + ray[2] * h.far > CUT * Float32(self.height):
                continue  # It hangs where the house is cut away.
            if sheets[i].seen > 0.5 and h.far < nearest.far:
                which = i
                nearest = h
        return (which, nearest)
