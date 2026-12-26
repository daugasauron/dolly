"""The bytes one is near enough to see: read from their files, a few milliseconds a picture, a window of each lot in view."""

from std.ffi import external_call
from std.math import sqrt
from std.time import perf_counter_ns

from tina import CLOSE_ON_EXEC, READ, File
from tina.device import Device
from whitney.text import Font

import plate as p
from lots import BYTES_ROOM, Lots
from scene import Scene

comptime LOOKS = 32  # Places of the picture that are asked what they show, across; two thirds as many down.
comptime AT_ONCE = 65536
comptime READS = 3_000_000  # Nanoseconds a picture.
comptime KEEPS = 1000  # Milliseconds, after which what is in view is read again: a file may have changed.


@fieldwise_init
struct Part(Copyable, Movable):
    """Some rows and columns of a lot's bytes, and where they are among all read."""

    var lot: Int
    var row: Int
    var column: Int
    var rows: Int
    var columns: Int
    var at: Int

    def holds(self, other: Part) -> Bool:
        return (
            self.lot == other.lot and self.row <= other.row and self.column <= other.column
            and self.row + self.rows >= other.row + other.rows and self.column + self.columns >= other.column + other.columns
        )


@fieldwise_init
struct Told(Copyable, Movable):
    """A byte of a file, and how many pixels large it is."""

    var lot: Int
    var at: Int
    var pixels: Float64
    var value: Int  # -1: not read yet.


struct Near(Movable):
    var held: List[Part]
    var bytes: List[UInt8]
    var next: List[Part]  # Being read,
    var coming: List[UInt8]
    var part: Int  # which of them, and how many of its rows are there.
    var rows: Int
    var file: Optional[File]
    var since: Int
    var least: Float64

    def __init__(out self):
        self.held = List[Part]()
        self.bytes = List[UInt8]()
        self.next = List[Part]()
        self.coming = List[UInt8]()
        self.part = 0
        self.rows = 0
        self.file = None
        self.since = 0
        self.least = 2

    def shapes(self, device: Device, lots: Lots, path: Font) raises:
        """The letters' shapes, to the device; the font at lines as high as they are."""
        var out = List[UInt8](length=96 * p.SHAPE_WIDE * p.SHAPE_TALL, fill=0)
        for letter in range(33, 127):
            var glyph = List[Int32](length=5, fill=0)
            external_call["whitney_glyph", NoneType](path.info, Int32(letter), path.scale, glyph.unsafe_ptr())
            var x = max((p.SHAPE_WIDE - Int(glyph[4]) // 64) // 2 + Int(glyph[0]), 0)
            var y = max(path.ascent + Int(glyph[1]), 0)
            external_call["whitney_glyph_coverage", NoneType](
                path.info, Int32(letter), path.scale, out.unsafe_ptr().unsafe_offset(((letter - 32) * p.SHAPE_TALL + y) * p.SHAPE_WIDE + x),
                Int32(min(Int(glyph[2]), p.SHAPE_WIDE - x)), Int32(min(Int(glyph[3]), p.SHAPE_TALL - y)), Int32(p.SHAPE_WIDE),
            )
        device.write(lots.deep, p.SHAPES, out.unsafe_ptr().unsafe_bitcast[UInt32]().as_imm(), len(out) // 4)

    def under(self, scene: Scene, lots: Lots, x: Float64, y: Float64) -> Optional[Told]:
        """The byte at a pixel."""
        var place = scene.ground(x, y)
        if not place:
            return None
        var g = place.value()
        if g[0] < 0 or g[1] < 0 or g[0] >= p.SIDE or g[1] >= p.SIDE:
            return None
        var which = Int(lots.owner[Int(g[1]) * p.SIDE + Int(g[0])]) - 1
        if which < 0 or lots.lots[which].size == 0:
            return None
        ref lot = lots.lots[which]
        var wide = Float64(lot.across) / Float64(lot.columns)
        var tall = Float64(lot.down) / Float64(lot.rows)
        var column = min(Int((g[0] - Float64(lot.x + lot.rim)) / wide), lot.columns - 1)
        var row = min(Int((g[1] - Float64(lot.z + lot.rim)) / tall), lot.rows - 1)
        var at = row * lot.columns + column
        if at >= lot.size:
            return None
        var value = -1
        for ref part in self.held:
            if part.lot == which and row >= part.row and row < part.row + part.rows and column >= part.column and column < part.column + part.columns:
                value = Int(self.bytes[part.at + (row - part.row) * part.columns + column - part.column])
        return Told(which, at, min(wide, tall) / g[2], value)

    def nearest(self, lots: Lots, x: Float64, z: Float64) -> Tuple[Float64, Float64, Float64]:
        """The middle of the byte that lies nearest to a place of the ground, and how large that byte is, in lights."""
        var best = (x, z, 1.0)
        var far = 1e18
        for ref lot in lots.lots:
            if lot.size == 0 or lot.columns == 0 or lot.wide < 1 or lot.deep < 1:
                continue
            var left = Float64(lot.x + lot.rim)
            var top = Float64(lot.z + lot.rim)
            var off = (min(max(x, left), left + Float64(lot.across)) - x, min(max(z, top), top + Float64(lot.down)) - z)
            if off[0] * off[0] + off[1] * off[1] >= far:
                continue
            far = off[0] * off[0] + off[1] * off[1]
            var wide = Float64(lot.across) / Float64(lot.columns)
            var tall = Float64(lot.down) / Float64(lot.rows)
            var row = min(max(Int((z - top) / tall), 0), lot.rows - 1)
            var column = min(max(Int((x - left) / wide), 0), lot.columns - 1)
            if row * lot.columns + column >= lot.size:  # After its last.
                column = lot.size - 1 - row * lot.columns
                if column < 0:
                    row -= 1
                    column += lot.columns
            best = (left + (Float64(column) + 0.5) * wide, top + (Float64(row) + 0.5) * tall, min(wide, tall))
        return best

    def forget(mut self):
        """The lots lie elsewhere now."""
        self.held.clear()
        self.next.clear()

    def _wanted(self, scene: Scene, lots: Lots) -> List[Part]:
        """What of each lot is in view and large enough, by looks spread over the picture; the nearest to its middle first."""
        var out = List[Part]()
        var step = Float64(scene.width) / LOOKS
        var step_down = Float64(scene.height) / Float64(LOOKS * 2 // 3)
        var ends = List[Tuple[Int, Int]]()
        for i in range(LOOKS * (LOOKS * 2 // 3)):
            var down = i // LOOKS
            down = LOOKS // 3 + (down + 1) // 2 * (1 if down % 2 == 1 else -1)  # From the middle row on.
            var told = self.under(scene, lots, (Float64(i % LOOKS) + 0.5) * step, (Float64(down) + 0.5) * step_down)
            if not told or told.value().pixels < self.least * 0.8:
                continue
            ref one = told.value()
            ref lot = lots.lots[one.lot]
            var more = Int(step * 1.3 / one.pixels) + 1  # As far as the next look.
            var more_down = Int(step_down * 1.6 / one.pixels) + 1
            var row = one.at // lot.columns
            var column = one.at - row * lot.columns
            var low = (max(row - more_down, 0), max(column - more, 0))
            var high = (min(row + more_down + 1, lot.rows), min(column + more + 1, lot.columns))
            var known = -1
            for k in range(len(out)):
                if out[k].lot == one.lot:
                    known = k
            if known < 0:
                out.append(Part(one.lot, low[0], low[1], 0, 0, 0))
                ends.append(high)
            else:
                out[known].row = min(out[known].row, low[0])
                out[known].column = min(out[known].column, low[1])
                ends[known] = (max(ends[known][0], high[0]), max(ends[known][1], high[1]))
        for k in range(len(out)):
            out[k].rows = ends[k][0] - out[k].row
            out[k].columns = ends[k][1] - out[k].column
        return out^

    def step(mut self, scene: Scene, mut lots: Lots, now: Int) raises:
        """A picture's share of the work: what is in view asked for, and some of it read."""
        self.least = max(sqrt(Float64(scene.width * scene.height) / 300_000), 1.6)
        if not self.next:
            var wanted = self._wanted(scene, lots)
            var there = now - self.since < KEEPS
            for ref one in wanted:
                var holds = False
                for ref part in self.held:
                    holds = holds or part.holds(one)
                there = there and holds
            if there or not wanted:
                return
            var room = 0
            for ref one in wanted:  # A quarter more on every side: the eye moves on.
                ref lot = lots.lots[one.lot]
                var more = one.rows // 4 + 2
                var more_wide = one.columns // 4 + 2
                var last = min(one.row + one.rows + more, lot.rows)
                var last_wide = min(one.column + one.columns + more_wide, lot.columns)
                var part = Part(one.lot, max(one.row - more, 0), max(one.column - more_wide, 0), 0, 0, room)
                part.rows = last - part.row
                part.columns = last_wide - part.column
                if part.columns * 2 > lot.columns:  # Then its rows follow each other in the file.
                    part.column = 0
                    part.columns = lot.columns
                var size = part.rows * part.columns + 3 & ~3
                if room + size > BYTES_ROOM:
                    continue
                room += size
                self.next.append(part^)
            self.coming = List[UInt8](length=room, fill=0)
            self.part = 0
            self.rows = 0
            self.file = None
        var from_ = perf_counter_ns()
        while self.part < len(self.next):
            if perf_counter_ns() - from_ > READS:
                return
            self._read(lots)
        self._show(lots)
        self.since = now

    def _read(mut self, lots: Lots):
        """Some more rows."""
        ref part = self.next[self.part]
        ref lot = lots.lots[part.lot]
        if self.rows == 0:
            try:
                self.file = File.open(lot.path, READ | CLOSE_ON_EXEC)
            except:
                self.file = None  # Gone since: its bytes are zeros.
        var whole = part.columns == lot.columns
        for _ in range(1 if whole else 16):
            var rows = min(max(AT_ONCE // part.columns, 1), part.rows - self.rows) if whole else 1
            var to = part.at + self.rows * part.columns
            if self.file:
                try:
                    _ = self.file.value().read_at(Span(self.coming)[to : to + rows * part.columns], (part.row + self.rows) * lot.columns + part.column)
                except:
                    pass
            self.rows += rows
            if self.rows >= part.rows:
                self.rows = 0
                self.part += 1
                return

    def _show(mut self, mut lots: Lots) raises:
        """What was read takes the place of what was there."""
        for ref part in self.held:
            lots.table[part.lot * p.LOT_WORDS + p.LOT_HELD_ROWS] = 0
        swap(self.held, self.next)
        swap(self.bytes, self.coming)
        self.next.clear()
        for ref part in self.held:
            var at = part.lot * p.LOT_WORDS
            lots.table[at + p.LOT_FIRST_ROW] = UInt32(part.row)
            lots.table[at + p.LOT_FIRST_COLUMN] = UInt32(part.column)
            lots.table[at + p.LOT_HELD_ROWS] = UInt32(part.rows)
            lots.table[at + p.LOT_HELD_COLUMNS] = UInt32(part.columns)
            lots.table[at + p.LOT_BYTES] = UInt32(lots.bytes_at() + part.at // 4)
        lots.device.write(lots.deep, lots.bytes_at(), self.bytes.unsafe_ptr().unsafe_bitcast[UInt32]().as_imm(), len(self.bytes) // 4)
        lots.send_table()
