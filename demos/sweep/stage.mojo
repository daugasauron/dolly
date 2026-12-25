"""The city on the device: its grid, the search's states, the light over it, the letters, the screen."""

from std.ffi import external_call
from std.math import sqrt, tan
from std.memory import bitcast

from city import (
    CHOSEN, EYE, FOCAL, FRAME, GLOW_SIDE, HEAD, HEIGHT, KEEP, LABEL, LABELS, LEVELS, BAR_AT, BAR_HIGH, BAR_WORDS, CALM, LIST, MARKS, MARKS_AT, MARK_INK, MOST_MARKS, MAP, MAP_AT, MAP_X, MAP_Y, MOST_SIGNS, PIECE, TILE, TRAILS, TRAILS_AT, BEAM, BEAMS, BEAMS_AT, MOST_BEAMS, NOW, OPEN, OVER, SHADOWS, SIDE, ABOVE, ALONE, ASIDE, STRETCH, UNDER, WIDTH, draw, gather, glow_at, halve, trace, Hit, NOWHERE,
)
from space import Turn, Vec, dot, unit, vec
from std.time import perf_counter_ns
from tina.device import Buffer, Device, ReadWords, read_words, words

comptime LENS: Float32 = 0.62  # The view's height as an angle.
comptime MOST_LABELS = 12
comptime MOST_FOLDERS = 160
comptime SIGN_ROWS = 3
comptime SIGN_WIDE = 900  # The most pixels across a sign of one at work.


@fieldwise_init
struct Beam(Copyable, Movable):
    """One at work: where it is, how high its column stands, its colour and strength, and the sign on it."""

    var at: Vec
    var tall: Float32
    var colour: Vec
    var strength: Float32
    var says: String
    var who: Int  # Its number, -1 nobody's.


@fieldwise_init
struct Trail(Copyable, ImplicitlyCopyable, Movable):
    """One's way from a file to the next."""

    var a: Vec
    var b: Vec
    var colour: Vec
    var strength: Float32


@fieldwise_init
struct Shown(Copyable, ImplicitlyCopyable, Movable):
    """A sign as it stands on the screen: one at work's (WHO), or a folder's (its place in SIGNS)."""

    var left: Int
    var top: Int
    var wide: Int
    var high: Int
    var who: Int
    var folder: Int


comptime MOST_PIECES = 1400
comptime MOST_LISTED = 40_000
comptime PARTS = 12  # A way's straight pieces.


@fieldwise_init
struct Sign(Copyable, ImplicitlyCopyable, Movable):
    """A folder's name, drawn: where the folder is, how large, and its letters among the names."""

    var middle: Vec
    var across: Float32
    var along: Float32
    var place: Int
    var wide: Int
    var high: Int


@fieldwise_init
struct Folder(TrivialRegisterPassable):
    """tree.h's tree_folder."""

    var x: Int32
    var y: Int32
    var width: Int32
    var height: Int32
    var top: Int32
    var name: Pointer[Int8, ImmUntrackedOrigin]


struct Stage(Movable):
    var device: Device
    var side: Int
    var levels: Int
    var files: Int
    var width: Int
    var height: Int
    var screen: Buffer
    var held: Buffer
    var grid: Buffer
    var states: Buffer
    var glow: Buffer
    var letters: Buffer
    var head: Buffer
    var written: List[UInt32]
    var ground: ReadWords  # The grid as the program has it.
    var beams: List[Beam]  # Those at work in the city, if any.
    var trails: List[Trail]
    var shown: List[Shown]
    var bar: List[UInt32]  # The time's rows, the letters' last.
    var bar_at: Float32
    var bar_words: Int
    var list: List[String]  # Under the title, each in its ink.
    var inks: List[UInt32]
    var list_wide: Int
    var asks: List[String]  # What can be pressed under a chosen file, and where each stands: left, top, right, bottom.
    var asks_at: List[Int]
    var marks: List[Int]  # Files that stay lit, and their colour.
    var mark_ink: Vec
    var spent: List[Float64]  # Milliseconds of the program's own, by what they went to (tell_times), over LAPS frames.
    var laps: Int
    var lapped: Int
    var calm: Float32
    var titled: Int  # The title's rows, of those over the picture.
    var map: Int  # The small map's side, 0 none.
    var map_x: Int
    var map_y: Int
    var map_at: Vec  # What the eye looks at, and how far it sees (y).
    var names: List[UInt32]  # The folders' names' pixels; in the letters they follow the words over the picture.
    var signs: List[Sign]
    var scale: Float32
    var over: Int  # The rows of words.
    var foot: Int
    var shadows: Bool
    var aside: Float32  # The point straight before the eye, from the screen's middle.
    var above: Float32
    var long: Float32  # The eye's distance from the screen, in its pixels; 0: the usual lens.
    var frame: Int
    var eye: Vec
    var forward: Vec
    var right: Vec
    var up: Vec

    def __init__(out self, files: Int, side: Int, width: Int, height: Int, cpu: Bool = False) raises:
        self.device = Device(cpu)
        self.side = side
        self.levels = 0
        while side >> self.levels > 1:
            self.levels += 1
        self.files = files
        self.width = width
        self.height = height
        self.screen = self.device.buffer(width * height)
        self.held = self.device.buffer(width * height * 3)
        var count = Int(external_call["tree_grid_words", Int32]())
        self.ground = external_call["tree_grid", ReadWords]()
        self.grid = self.device.buffer(count)
        self.device.write(self.grid, 0, self.ground, count)
        self.states = self.device.buffer(files * 2)
        self.glow = self.device.buffer((glow_at(8) + 1) * 3)
        self.letters = self.device.buffer(1)
        self.head = self.device.buffer(1)
        self.trails = List[Trail]()
        self.shown = List[Shown]()
        self.bar = List[UInt32]()
        self.bar_at = 0
        self.bar_words = 0
        self.list = List[String]()
        self.inks = List[UInt32]()
        self.list_wide = 0
        self.titled = 0
        self.calm = 1
        self.spent = List[Float64](length=7, fill=0)
        self.laps = 0
        self.lapped = Int(perf_counter_ns())
        self.asks = List[String]()
        self.asks_at = List[Int]()
        self.marks = List[Int]()
        self.mark_ink = vec(0, 0, 0)
        self.map = 0
        self.map_x = 0
        self.map_y = 0
        self.map_at = vec(0, 0, 0)
        self.written = List[UInt32](length=HEAD, fill=0)
        self.beams = List[Beam]()
        self.names = List[UInt32]()
        self.signs = List[Sign]()
        self.scale = 1
        self.over = 0
        self.foot = 0
        self.shadows = True
        self.aside = 0
        self.above = 0
        self.long = 0
        self.frame = 0
        self.eye = vec(0, 0, 0)
        self.forward = vec(0, 0, -1)
        self.right = vec(1, 0, 0)
        self.up = vec(0, 1, 0)
        self.name_folders(1)
        self.lay_letters(0, 0)
        self._lay_head()

    def _lay_head(mut self) raises:
        self.head = self.device.buffer(TRAILS_AT + self._tiles() + MOST_LISTED + MOST_PIECES * PIECE)

    def _tiles(self) -> Int:
        return ((self.width + TILE - 1) // TILE) * ((self.height + TILE - 1) // TILE)

    def renew(mut self) raises:
        """The city after its files were laid out again."""
        self.files = Int(external_call["tree_again", Int32]())
        self.ground = external_call["tree_grid", ReadWords]()
        self.device.write(self.grid, 0, self.ground, Int(external_call["tree_grid_words", Int32]()))
        self.states = self.device.buffer(self.files * 2)
        self.name_folders(self.scale)
        self.lay_letters(0, 0)

    def _put(mut self, at: Int, value: Float32):
        self.written[at] = bitcast[DType.uint32](value)

    def _put(mut self, at: Int, v: Vec):
        self._put(at, v.x)
        self._put(at + 1, v.y)
        self._put(at + 2, v.z)

    def name_folders(mut self, scale: Float32) raises:
        """The largest folders' names drawn once, their letters SCALE times the usual size."""
        var folders = List[Folder](length=MOST_FOLDERS, fill=Folder(0, 0, 0, 0, 0, Pointer[Int8, ImmUntrackedOrigin](unsafe_from_address=8)))
        var count = Int(external_call["tree_folders", Int32](folders.unsafe_ptr(), Int32(MOST_FOLDERS)))
        var size = 17 * scale
        var high = Int(size * 1.4)
        self.names.clear()
        self.signs.clear()
        self.scale = scale
        for i in range(count):
            var folder = folders[i]
            var wide = Int(external_call["text_width", Int32](size, folder.name)) + Int(size * 0.8)
            var place = len(self.names)
            self.names.resize(place + wide * high, 0xFF000000)
            _ = external_call["text_draw", NoneType](
                self.names.unsafe_ptr().unsafe_offset(place), UInt32(wide), UInt32(high), Int32(Int(size * 0.4)), Int32(Int(size * 0.12)), size, folder.name,
                UInt32(0xFFFFFFFF)
            )
            var middle = vec(Float32(folder.x) + Float32(folder.width) / 2, Float32(folder.top) / 16 + 20, Float32(folder.y) + Float32(folder.height) / 2)
            self.signs.append(Sign(middle, Float32(folder.width), Float32(folder.height), place, wide, high))

    def raise_signs(mut self) raises:
        """The signs that stand now: of the folders whose ground on the screen has room for a name, the
        largest there first, none over another."""
        self.written.resize(HEAD, 0)
        self.shown.clear()
        var count = self.raise_beams()
        var scores = List[Float32]()
        var xs = List[Float32]()
        var ys = List[Float32]()
        for sign in self.signs:
            var away = sign.middle - self.eye
            var deep = dot(away, self.forward)
            var x = Float32(self.width) / 2 + self.aside + dot(away, self.right) / max(deep, Float32(1)) * self.focal()
            var y = Float32(self.height) / 2 - self.above - dot(away, self.up) / max(deep, Float32(1)) * self.focal()
            xs.append(x)
            ys.append(y)
            var across = min(sign.across, sign.along) / max(deep, Float32(1)) * self.focal()
            var seen = deep > 30 and self.focal() > 0 and x > 0 and x < Float32(self.width) and y > 0 and y < Float32(self.height)
            # One so near that it fills the view needs no name; one too small has no room for it.
            scores.append(across if seen and across > Float32(sign.wide) * 0.75 and across < Float32(self.width) * 1.1 else 0)
        var most = count + MOST_LABELS
        while count < most:
            var best = 0
            for i in range(len(scores)):
                if scores[i] > scores[best]:
                    best = i
            if len(scores) == 0 or scores[best] <= 0:
                break
            var strength = ((scores[best] / Float32(self.signs[best].wide) - 0.75) * 3).clamp(0, 1)
            scores[best] = 0
            ref sign = self.signs[best]
            var left = Int(xs[best]) - sign.wide // 2
            var top = Int(ys[best]) - sign.high * 3
            if top < self.titled or top + sign.high > self.height - self.foot or left < 0 or left + sign.wide > self.width:
                continue
            var free = not self._covered(left, top, sign.wide, sign.high)
            for i in range(count):
                var at = HEAD + i * LABEL
                var gap = sign.high * 2 // 3
                if left < Int(self.written[at]) + Int(self.written[at + 2]) + gap and Int(self.written[at]) < left + sign.wide + gap:
                    if top < Int(self.written[at + 1]) + Int(self.written[at + 3]) + gap and Int(self.written[at + 1]) < top + sign.high + gap:
                        free = False
            if not free:
                continue
            self.written.extend([UInt32(left), UInt32(top), UInt32(sign.wide), UInt32(sign.high), UInt32((self.over + self.foot) * self.width + sign.place),
                UInt32(max(Int(ys[best]), 0)), UInt32(Int(strength * 255)), UInt32(0)])
            self.shown.append(Shown(left, top, sign.wide, sign.high, -1, best))
            count += 1
        self.written[LABELS] = UInt32(count)

    def _covered(self, left: Int, top: Int, wide: Int, high: Int) -> Bool:
        if left < self.list_wide and top < self.over:
            return True
        return self.map > 0 and left + wide > self.map_x and left < self.map_x + self.map and top + high > self.map_y and top < self.map_y + self.map

    def _rows(self, says: String, size: Float32, most: Float32) raises -> List[String]:
        """Words in at most SIGN_ROWS rows of a width."""
        var rows = List[String]()
        var row = String()
        for word in says.split(" "):
            var longer = String(row, " ", word) if row else String(word)
            var c = longer + "\0"
            if row and Float32(Int(external_call["text_width", Int32](size, c.unsafe_ptr()))) > most:
                if len(rows) == SIGN_ROWS - 1:
                    row += " ..."
                    break
                rows.append(row)
                row = String(word)
            else:
                row = longer^
        rows.append(row)
        return rows^

    def raise_beams(mut self) raises -> Int:
        """The columns' words, and a sign on each: its words go into the letters after the names. The signs there are."""
        self.written[BEAMS] = UInt32(min(len(self.beams), MOST_BEAMS))
        var count = 0
        var size = 17 * self.scale
        var line = Int(size * 1.4)
        var start = (self.over + self.foot) * self.width + len(self.names)
        for i in range(min(len(self.beams), MOST_BEAMS)):
            var beam = self.beams[i].copy()
            var at = BEAMS_AT + i * BEAM
            self._put(at, beam.at)
            self._put(at + 3, beam.tall)
            self._put(at + 4, beam.colour)
            self._put(at + 7, beam.strength)
            var top = beam.at + vec(0, beam.tall, 0) - self.eye
            var deep = dot(top, self.forward)
            if deep < 20 or self.focal() < 0 or not beam.says:
                continue
            var rows = self._rows(beam.says, size, Float32(min(SIGN_WIDE, self.width * (34 if self.height * 10 < self.width * 14 else 84) // 100)) - size * 0.8)
            var high = line * len(rows)
            var wide = 0
            for row in rows:
                var c = row + "\0"
                wide = max(wide, min(Int(external_call["text_width", Int32](size, c.unsafe_ptr())) + Int(size * 0.8), SIGN_WIDE))
            var left = Int(Float32(self.width) / 2 + self.aside + dot(top, self.right) / deep * self.focal()) - wide // 2
            var y = Int(Float32(self.height) / 2 - self.above - dot(top, self.up) / deep * self.focal()) - high
            if left < -wide or left > self.width:
                continue  # Its column is off the screen.
            var over_it = left
            left = left.clamp(2, max(self.width - wide - 2, 2))
            if left < self.list_wide and y < self.over and beam.who >= 0:  # Beside the list, or under it.
                if self.list_wide + wide + 8 < self.width:
                    left = self.list_wide + 6
                else:
                    y = self.over + 6
            # Over another's sign it goes up; where there is no more room above, to the right.
            var moved = True
            var aside = y < self.titled
            y = max(y, self.titled + 2)
            while moved:
                moved = False
                for k in range(count):
                    var other = HEAD + k * LABEL
                    if left < Int(self.written[other]) + Int(self.written[other + 2]) + 6 and Int(self.written[other]) < left + wide + 6 and y < Int(self.written[other + 1]) + Int(self.written[other + 3]) + 4 and Int(self.written[other + 1]) < y + high + 4:
                        if not aside and Int(self.written[other + 1]) - high - 5 < self.titled:
                            aside = True
                        if aside:
                            left = Int(self.written[other]) + Int(self.written[other + 2]) + 7
                        else:
                            y = Int(self.written[other + 1]) - high - 5
                        moved = True
            if self._covered(left, y, wide, high) or left + wide > self.width or y < self.titled or y + high > self.height - self.foot:
                continue
            var bright = max(max(beam.colour.x, beam.colour.y), beam.colour.z)
            var ink: UInt32 = 0
            comptime for c in range(3):
                ink |= UInt32(Int(255 * (0.35 + 0.65 * beam.colour[c] / bright))) << UInt32(8 * c)
            var pixels = List[UInt32](length=wide * high, fill=0xFF000000)
            for k in range(len(rows)):
                var c = rows[k] + "\0"
                _ = external_call["text_draw", NoneType](
                    pixels.unsafe_ptr(), UInt32(wide), UInt32(high), Int32(Int(size * 0.4)), Int32(k * line + Int(size * 0.12)), size, c.unsafe_ptr(), UInt32(0xFFFFFFFF)
                )
            self.device.write(self.letters, start + i * SIGN_WIDE * SIGN_ROWS * line, pixels.unsafe_ptr(), len(pixels))
            self.written.extend([UInt32(left), UInt32(y), UInt32(wide), UInt32(high), UInt32(start + i * SIGN_WIDE * SIGN_ROWS * line), UInt32(Int(Float32(self.height) / 2 - self.above - dot(top, self.up) / deep * self.focal()) if left == over_it else 0), UInt32(255), ink])
            self.shown.append(Shown(left, y, wide, high, beam.who, -1))
            count += 1
        return count

    def lay_trails(mut self):
        """The trails on the screen, in straight pieces, and for each tile of it which pieces are near."""
        self.written[TRAILS] = 0
        if not self.trails or self.focal() < 0:
            return
        var pieces = List[Float32]()
        for trail in self.trails:
            if len(pieces) >= (MOST_PIECES - PARTS) * PIECE:
                break
            var way = trail.b - trail.a
            var high = min(sqrt(way.x * way.x + way.z * way.z) * 0.20, Float32(110)) + 6
            var before = vec(0, 0, 0)
            for i in range(PARTS + 1):
                var part = Float32(i) / PARTS
                var p = trail.a + way * part + vec(0, 4 * part * (1 - part) * high + 2, 0) - self.eye
                var deep = dot(p, self.forward)
                var here = vec(0, 0, 0)
                if deep > 10:
                    here = vec(Float32(self.width) / 2 + self.aside + dot(p, self.right) / deep * self.focal(), Float32(self.height) / 2 - self.above - dot(p, self.up) / deep * self.focal(), 1 / deep)
                    if i > 0 and before.z > 0:
                        # Brighter toward where it went last.
                        var light = trail.colour * (trail.strength * (0.55 + 0.45 * part))
                        pieces.extend([before.x, before.y, before.z, here.x, here.y, here.z, light.x, light.y, light.z, 0.9 + 3.5 * (1 - trail.strength)])
                before = here
        var across = (self.width + TILE - 1) // TILE
        var down = (self.height + TILE - 1) // TILE
        var lists = List[List[UInt32]](length=across * down, fill=List[UInt32]())
        var listed = 0
        for i in range(len(pieces) // PIECE):
            var ax = pieces[i * PIECE]
            var ay = pieces[i * PIECE + 1]
            var bx = pieces[i * PIECE + 3]
            var by = pieces[i * PIECE + 4]
            var reach = Float32(TILE) * 0.71 + 15
            var length = max(sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay)), Float32(0.01))
            for v in range(Int((min(ay, by) - 15).clamp(0, Float32(self.height - 1))) // TILE, Int((max(ay, by) + 15).clamp(0, Float32(self.height - 1))) // TILE + 1):
                for u in range(Int((min(ax, bx) - 15).clamp(0, Float32(self.width - 1))) // TILE, Int((max(ax, bx) + 15).clamp(0, Float32(self.width - 1))) // TILE + 1):
                    var cx = (Float32(u) + 0.5) * TILE - ax
                    var cy = (Float32(v) + 0.5) * TILE - ay
                    if abs(cx * (by - ay) - cy * (bx - ax)) / length < reach and len(lists[v * across + u]) < 60 and listed < MOST_LISTED:
                        lists[v * across + u].append(UInt32(i))
                        listed += 1
        self.written.resize(TRAILS_AT, 0)
        var start = TRAILS_AT + across * down
        var first = start + listed
        for one in lists:
            self.written.append(UInt32(start << 8 | len(one)))
            start += len(one)
        for one in lists:
            for i in one:
                self.written.append(UInt32(first + Int(i) * PIECE))
        for number in pieces:
            self.written.append(bitcast[DType.uint32](number))
        self.written[TRAILS] = 1

    def lay_letters(mut self, over: Int, foot: Int) raises:
        """Room in the letters for rows of words over the picture, the names after them."""
        self.over = over
        self.foot = foot
        self.letters = self.device.buffer((over + foot) * self.width + len(self.names) + MOST_BEAMS * SIGN_WIDE * SIGN_ROWS * Int(24 * self.scale + 1))
        self.device.write(self.letters, (over + foot) * self.width, self.names.unsafe_ptr(), len(self.names))

    def resize(mut self, width: Int, height: Int) raises:
        self.lay_letters(0, 0)
        self.bar.clear()
        self.width = width
        self.height = height
        self.screen = self.device.buffer(width * height)
        self.held = self.device.buffer(width * height * 3)
        self._lay_head()

    def words_over(mut self, scale: Float32, text: String, line: String, under: String, found: String, line_found: Int, ink: UInt32, pale: UInt32) raises:
        """What is typed and what was found over the picture's top; a file and its line at its foot: one, or many with LINE_FOUND the one in question."""
        var large = 34 * scale
        var small = 17 * scale
        var margin = Int(22 * scale)
        self.titled = Int(large * 1.3 + small * 1.5) + margin
        var row = Int(small * 1.55)
        var over = self.titled + len(self.list) * row + (margin // 2 if self.list else 0)
        var lines = found.split("\n")
        var foot = Int(small * 1.4 * Float32((len(lines) if found else 0) + (1 if under else 0))) + margin // (1 if under else 4) + (Int(58 * scale) if self.asks else 0) + len(self.bar) // self.width
        self.written[OPEN] = 1 if len(lines) > 1 else 0
        if over + foot > self.height:
            return
        if scale != self.scale:
            self.name_folders(scale)
            self.over = 0
        if over != self.over or foot != self.foot:
            self.lay_letters(over, foot)
        var pixels = List[UInt32](length=(over + foot) * self.width, fill=0xFF000000)

        def write_text(row: Int, x: Int, y: Int, size: Float32, words: String, colour: UInt32) {mut pixels, imm self, imm over, imm foot}:
            var c = words + "\0"
            _ = external_call["text_draw", NoneType](
                pixels.unsafe_ptr().unsafe_offset(row * self.width), UInt32(self.width), UInt32(over if row == 0 else foot), Int32(x), Int32(y), size, c.unsafe_ptr(), colour
            )

        # A title wider than the screen is written smaller.
        var c = text + "\0"
        var across = Float32(Int(external_call["text_width", Int32](large, c.unsafe_ptr())))
        write_text(0, margin, margin // 2, large * min(Float32(self.width - 2 * margin) / max(across, Float32(1)), Float32(1)), text, ink)
        write_text(0, margin, margin // 2 + Int(large * 1.25), small, line, pale)
        self.list_wide = 0
        for i in range(len(self.list)):
            write_text(0, margin, self.titled + i * row + Int(small * 0.2), small, self.list[i], self.inks[i])
            var c = self.list[i] + "\0"
            self.list_wide = max(self.list_wide, Int(external_call["text_width", Int32](small, c.unsafe_ptr())) + margin * 3 // 2)
        var titles = List[String]()
        titles.append(text)
        titles.append(line)
        for i in range(2 if self.list else 0):
            var c = titles[i] + "\0"
            self.list_wide = max(self.list_wide, Int(external_call["text_width", Int32](large if i == 0 else small, c.unsafe_ptr())) + margin * 3 // 2)
        self.written[LIST] = 0
        self.written[LIST + 1] = 0
        self.written[LIST + 2] = UInt32(self.list_wide if self.list else 0)
        self.written[LIST + 3] = UInt32(self.titled + len(self.list) * row + margin // 4)
        write_text(over, margin, Int(small * 0.2), small, under, ink)
        for i in range(len(lines)):
            write_text(over, margin, Int(small * 1.4 * Float32(i + 1)), small, String(lines[i]), ink if i == line_found else pale)
        self.asks_at.clear()
        var left = margin
        var top = Int(small * 1.4 * Float32((len(lines) if found else 0) + 1)) + margin // 3
        for one in self.asks:
            var c = one + "\0"
            var right = min(left + Int(external_call["text_width", Int32](small, c.unsafe_ptr())) + Int(32 * scale), self.width - margin // 2)
            var bottom = top + Int(46 * scale)
            var thick = max(Int(1.5 * scale), 1)
            for y in range(top, min(bottom, foot)):
                for x in range(left, right):
                    if y < top + thick or y >= bottom - thick or x < left + thick or x >= right - thick:
                        pixels[(over + y) * self.width + x] = ink
            write_text(over, left + Int(16 * scale), top + Int(23 * scale - small * 0.62), small, one, ink)
            self.asks_at.extend([left, self.height - foot + top, right, self.height - foot + bottom])
            left = right + margin // 2
        self.device.write(self.letters, 0, pixels.unsafe_ptr(), len(pixels))
        self.show_bar()

    def show_bar(mut self) raises:
        if self.bar and self.over + self.foot > 0:
            self.device.write(self.letters, (self.over + self.foot) * self.width - len(self.bar), self.bar.unsafe_ptr(), len(self.bar))

    def place_of(self, file: Int) -> Vec:
        var words = List[Int32](length=3, fill=0)
        external_call["tree_place", NoneType](Int32(file), words.unsafe_ptr())
        return vec(Float32(Int(words[0])), Float32(Int(words[2])), Float32(Int(words[1])))

    def focal(self) -> Float32:
        return self.long if self.long != 0 else Float32(self.height) / 2 / tan(LENS / 2)

    def look(mut self, at: Vec, yaw: Float32, pitch: Float32, away: Float32):
        """The eye AWAY from a point of the city, turned about it."""
        var turn = Turn.of(yaw, -pitch)
        self.forward = turn.of_vec(vec(0, 0, -1))
        self.right = turn.of_vec(vec(1, 0, 0))
        self.up = turn.of_vec(vec(0, 1, 0))
        self.eye = at - self.forward * away
        self.aside = 0
        self.above = 0
        self.long = 0

    def holds(self, low: Float32) -> Bool:
        """Whether the whole city's ground is in the picture, above its LOW rows."""
        for corner in [vec(0, 0, 0), vec(Float32(self.side), 0, 0), vec(0, 0, Float32(self.side)), vec(Float32(self.side), 0, Float32(self.side))]:
            var away = corner - self.eye
            var each = self.focal() / max(dot(away, self.forward), Float32(1))
            if abs(dot(away, self.right) * each) > Float32(self.width) * 0.49 or Float32(self.height) / 2 - self.above - dot(away, self.up) * each > Float32(self.height) - low - 8:
                return False
        return True

    def look_in(mut self, eye: Vec, yaw: Float32):
        """The city as a thing that stands low in the screen and goes back from it, as an
        eye sees it from EYE: the screen's pixels from its middle, right, up and out of its face."""
        var turn = Turn.of(yaw, 0)
        var each = Float32(self.side) / (Float32(self.width) * 0.80)
        self.right = turn.of_vec(vec(1, 0, 0))
        self.up = vec(0, 1, 0)
        self.forward = turn.of_vec(vec(0, 0, -1))
        self.long = eye.z
        self.aside = eye.x
        self.above = eye.y
        var middle = vec(Float32(self.side) / 2, 0, Float32(self.side) / 2) - self.forward * (Float32(self.side) * 0.62)
        self.eye = middle + self.right * (eye.x * each) + self.up * ((eye.y + Float32(self.height) * 0.40) * each) - self.forward * (eye.z * each)

    def lap(mut self, of: Int):
        var now = Int(perf_counter_ns())
        self.spent[of] += Float64(now - self.lapped) / 1e6
        self.lapped = now

    def draw(mut self, now: Float32, stretch: Float32, keep: Float32, chosen: Int) raises:
        self.raise_signs()
        self.lay_trails()
        self.lap(2)
        self.written[BAR_HIGH] = UInt32(len(self.bar) // self.width) if self.foot > 0 else 0
        self._put(BAR_AT, self.bar_at)
        self.written[BAR_WORDS] = UInt32(self.bar_words)
        self.written[MAP] = UInt32(self.map)
        self.written[MAP_X] = UInt32(self.map_x)
        self.written[MAP_Y] = UInt32(self.map_y)
        self._put(MAP_AT, self.map_at.x / Float32(self.side))
        self._put(MAP_AT + 1, self.map_at.z / Float32(self.side))
        self._put(MAP_AT + 2, self.map_at.y / Float32(self.side))
        var top: Int32 = 0
        var rows: Int32 = 0
        if external_call["tree_changed", Int32](Pointer(to=top), Pointer(to=rows)) > 0:
            self.device.write(self.grid, Int(top) * self.side, self.ground.unsafe_offset(Int(top) * self.side), Int(rows) * self.side)
            # The halves are small beside it: all of them.
            self.device.write(self.grid, self.side * self.side, self.ground.unsafe_offset(self.side * self.side), (self.side * self.side - 1) // 3)
        self.device.write(self.states, 0, external_call["tree_states", ReadWords](), self.files * 2)
        self._put(EYE, self.eye)
        self._put(EYE + 4, self.right)
        self._put(EYE + 8, self.up)
        self._put(EYE + 12, self.forward)
        self._put(ASIDE, self.aside)
        self._put(ABOVE, self.above)
        self.written[ALONE] = 1 if self.long != 0 else 0
        self.written[WIDTH] = UInt32(self.width)
        self.written[HEIGHT] = UInt32(self.height)
        self._put(FOCAL, self.focal())
        self.written[SIDE] = UInt32(self.side)
        self.written[LEVELS] = UInt32(self.levels)
        self._put(NOW, now)
        self._put(STRETCH, stretch)
        self.written[OVER] = UInt32(self.over)
        self.written[UNDER] = UInt32(self.foot)
        self.written[SHADOWS] = 1 if self.shadows else 0
        self.written[FRAME] = UInt32(self.frame)
        self._put(KEEP, keep)
        self.written[CHOSEN] = UInt32(chosen + 1)
        self.written[MARKS] = UInt32(min(len(self.marks), MOST_MARKS))
        self._put(MARK_INK, self.mark_ink)
        self._put(CALM, self.calm)
        for i in range(min(len(self.marks), MOST_MARKS)):
            self.written[MARKS_AT + i] = UInt32(self.marks[i] + 1)
        self.device.write(self.head, 0, self.written.unsafe_ptr(), len(self.written))
        self.lap(3)
        self.device.submit[gather, lanes=1](GLOW_SIDE, GLOW_SIDE, words(self.glow), read_words(self.grid), read_words(self.states), read_words(self.head))
        for level in range(1, 7):
            self.device.submit[halve, lanes=1](GLOW_SIDE >> level, GLOW_SIDE >> level, words(self.glow), Int32(level))
        self.device.submit[draw, lanes=1](
            self.width, self.height, words(self.screen), words(self.held), read_words(self.grid), read_words(self.states), read_words(self.glow),
            read_words(self.letters), read_words(self.head),
        )
        self.lap(4)
        self.frame += 1
        self.laps += 1

    def under(self, x: Float32, y: Float32) -> Int:
        """The file seen at a point of the screen, -1 none."""
        var d = unit(self.forward * self.focal() + self.right * (x - Float32(self.width) / 2 - self.aside) + self.up * (Float32(self.height) / 2 - y - self.above))
        var met = trace(self.ground, self.side, self.levels, self.eye, d, NOWHERE, 320)
        return Int(met.word & 0xFFFFF) - 1 if met.t < NOWHERE else -1
