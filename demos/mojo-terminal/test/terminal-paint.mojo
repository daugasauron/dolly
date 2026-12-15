"""The terminal's painting on both of aretha's paths: a screen of cells with background runs, an
underline, a wide cell and a block cursor, its pixels where they should be and both paths equal;
then a 200 by 60 screen repainted whole and one dirty row. Usage: terminal-paint [FONT]."""

from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from aretha import Compositor, Rect
from whitney import Atlas, DrawList, Font

from paint import BLOCK, UNDERLINE, WIDE, TAIL, Cell, Cursor, Painter

comptime COLUMNS = 200
comptime ROWS = 60
comptime BACKGROUND: UInt32 = 0xFF1C1C1C
comptime FOREGROUND: UInt32 = 0xFFF2D45C
comptime BLUE: UInt32 = 0xFF8A4A26


def cells(row: Int, shift: Int) -> List[Cell]:
    """Printable text; columns 10 to 19 on blue; row 2 underlined; a wide cell at 30."""
    var out = List[Cell]()
    for column in range(COLUMNS):
        var flags = UNDERLINE if row == 2 else UInt8(0)
        if column == 30:
            flags |= WIDE
        if column == 31:
            flags |= TAIL
        var bg = BLUE if column >= 10 and column < 20 else BACKGROUND
        out.append(Cell(UInt32(33 + (row * 31 + column * 7 + shift) % 94), FOREGROUND, bg, flags))
    return out^


def paint(mut painter: Painter, mut c: Compositor, rows: List[Int], shift: Int, cursor: Cursor) raises:
    var list = DrawList()
    var damage = List[Rect]()
    for row in rows:
        painter.row(c, row, cells(row, shift), list)
        damage.append(painter.row_rect(row, COLUMNS))
    painter.cursor(c, cursor, cells(cursor.row, shift)[cursor.column], list)
    c.draw(list.draws, damage)


def drawn(c: Compositor) raises:
    """Until the frame is drawn (the GPU's): a pixel read back."""
    var corner = UInt32(0)
    c.read(Rect(0, 0, 1, 1), Pointer(to=corner), 1)


def main() raises:
    var path = String(argv()[1]) if len(argv()) > 1 else String("/usr/share/fonts/IosevkaTerm-SemiBold.ttf")
    var all_rows = List[Int]()
    for row in range(ROWS):
        all_rows.append(row)
    var shown = List[List[UInt32]]()
    var times = List[String]()
    for use_gpu in [False, True]:
        var probe = Compositor(16, 16, gpu=use_gpu)
        var on = probe.on_gpu()
        var font = Font(path, 20)
        var c = Compositor(1, 1, gpu=use_gpu)
        var painter = Painter(Atlas(font^, c), c, BACKGROUND)
        var width = COLUMNS * painter.cell_width
        var height = ROWS * painter.cell_height
        c.resize(width, height)
        var cursor = Cursor(5, 3, BLOCK, 0xFFE0E0E0)
        paint(painter, c, all_rows, 0, cursor)
        var frame = List[UInt32](length=width * height, fill=0)
        c.read(Rect(0, 0, width, height), frame.unsafe_ptr(), width)
        # A blue run, the underline, the block cursor and background where nothing is drawn.
        assert_equal(frame[15 * painter.cell_width], BLUE)
        assert_equal(frame[(3 * painter.cell_height - 2) * width], FOREGROUND)
        assert_equal(frame[(3 * painter.cell_height + 1) * width + 5 * painter.cell_width], 0xFFE0E0E0)
        assert_equal(frame[height * width - 1], BACKGROUND)
        shown.append(frame^)
        var whole = List[Int]()
        var one = List[Int]()
        for n in range(30):
            var start = perf_counter_ns()
            paint(painter, c, all_rows, n, cursor)
            drawn(c)
            whole.append(perf_counter_ns() - start)
            start = perf_counter_ns()
            paint(painter, c, [30], n, cursor)
            drawn(c)
            one.append(perf_counter_ns() - start)
        sort(whole)
        sort(one)
        times.append(String("GPU" if on else "CPU", ": whole ", whole[15] // 1000, " us, a row ", one[15] // 1000, " us"))
    for i in range(len(shown[0])):
        if shown[0][i] != shown[1][i]:
            raise Error("pixel ", i, ": ", shown[1][i], " against the CPU's ", shown[0][i])
    print("terminal paint: both paths' frames equal")
    for line in times:
        print("terminal paint:", line, "(median, 200 by 60 cells)")
