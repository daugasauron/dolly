"""The terminal over the plate: a shell on a pty, its screen, keys, pointer and painting demos/mojo-terminal's. A shell that ends
is followed by a new one."""

from std.ffi import external_call
from std.time import perf_counter_ns

from aretha import Compositor, Draw, Rect
from tina import POLL_HANG_UP, POLL_IN, POLL_OUT, File, PollFd, Record, read_clip
from whitney import DrawList
from whitney.text import Atlas

from ghostty import Terminal
from keys import Keys
from mouse import Geometry, Mouse
from paint import Cell, Cursor, Painter

comptime BACKGROUND: UInt32 = 0xFF0C0A09
comptime FOREGROUND: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime SETTLES = 2_000_000  # A line written in pieces is shown once none has come for so long, or
comptime SETTLES_AT_MOST = 8_000_000  # this long after the first.
comptime NO_HANG: Int32 = 1  # waitpid's WNOHANG.


def named() -> List[UInt32]:
    return [
        0xFF262626, 0xFF6A6AF0, 0xFF7FC88F, 0xFF5CD4F2, 0xFFFAB85C, 0xFFD08CC8, 0xFFC8C070, 0xFFD7E3E8,
        0xFF6C7377, 0xFF8A8AFF, 0xFF9FE8AF, 0xFF5CD4F2, 0xFFFFC87C, 0xFFF0ACE8, 0xFFE8E090, 0xFFFFFFFF,
    ]


def nanoseconds() -> Int:
    return Int(perf_counter_ns())


def without_notices(output: List[UInt8], count: Int) -> List[UInt8]:
    """The output without the page's two lines on compiling a large program, and the empty one it puts before them."""
    var kept = List[UInt8]()
    var at = 0
    while at < count:
        var first = at
        if first < count and output[first] == 13:
            first += 1
        if first < count and output[first] == 10:
            first += 1
        if starts(output, first, count, "dolly: preparing ") or starts(output, at, count, "dolly: executable ready in "):
            var end = first
            while end < count and output[end] != 10:
                end += 1
            if end < count:
                at = end + 1
                continue
        kept.append(output[at])
        at += 1
    return kept^


def starts(output: List[UInt8], at: Int, count: Int, words: String) -> Bool:
    var bytes = words.as_bytes()
    if at + len(bytes) > count:
        return False
    for i in range(len(bytes)):
        if output[at + i] != bytes[i]:
            return False
    return True


def moves_right(output: List[UInt8], at: Int) -> Tuple[Int, Int]:
    """How far the cursor is told to go right there, and where that ends in the output; (0, at) where it is not."""
    if not starts(output, at, len(output), "\x1b["):
        return (0, at)
    var end = at + 2
    var count = 0
    while end < len(output) and output[end] >= 48 and output[end] < 58 and count < 10_000:
        count = count * 10 + Int(output[end]) - 48
        end += 1
    if count == 0 or end == len(output) or output[end] != 67:
        return (0, at)
    return (count, end + 1)


def begun(columns: Int, rows: Int, mut shell: Int32) raises -> File:
    """A shell on a new pty: the pty's master, and the shell's pid."""
    var master = external_call["terminal_shell", Int32](Int32(rows), Int32(columns), Pointer(to=shell))
    if master < 0:
        raise Error("every-byte: no pty or no shell")
    return File(fd=master)


def blank(columns: Int, rows: Int, master: Int32) raises -> Terminal:
    var terminal = Terminal(columns, rows, master)
    terminal.colours(BACKGROUND, FOREGROUND, ACCENT, named())
    terminal.write("\x1b[?45h".as_bytes())  # To the left of a row's first cell is the row it goes on from.
    return terminal^


struct Slate(Movable):
    var painter: Painter
    var terminal: Terminal
    var keys: Keys
    var mouse: Mouse
    var master: File
    var shell: Int32  # Its pid.
    var columns: Int
    var rows: Int
    var cells: List[List[Cell]]  # The rows as they are shown, and the one below where the view is between two.
    var cursor: Cursor
    var place: Rect  # Of its rows, in the window.
    var whole: Bool  # Every row is to be read again.
    var ended: Bool
    var output: List[UInt8]
    var output_since: Int  # When output not shown yet began to come, 0 for none, and when its last came.
    var output_last: Int

    def __init__(out self, var atlas: Atlas, mut compositor: Compositor, columns: Int, rows: Int) raises:
        self.painter = Painter(atlas^, compositor, BACKGROUND)
        self.shell = 0
        self.master = begun(columns, rows, self.shell)
        self.terminal = blank(columns, rows, self.master.fd)
        self.mouse = Mouse(self.terminal)
        self.keys = Keys()
        self.columns = columns
        self.rows = rows
        self.cells = List[List[Cell]]()
        self.cursor = Cursor(0, -1, 0, ACCENT)
        self.place = Rect(0, 0, 0, 0)
        self.whole = True
        self.ended = False
        self.output = List[UInt8](length=65536, fill=0)
        self.output_since = 0
        self.output_last = 0
        self.empty()

    def __deinit__(deinit self):
        _ = self.mouse^  # Before the terminal, whose references its selection holds.

    def again(mut self) raises:
        """A new shell, on an empty screen, where the last one has ended."""
        self.master = begun(self.columns, self.rows, self.shell)
        var terminal = blank(self.columns, self.rows, self.master.fd)
        var mouse = Mouse(terminal)
        self.mouse = mouse^  # The last one's goes before its terminal does.
        self.terminal = terminal^
        self.ended = False
        self.output_since = 0
        self.empty()

    def empty(mut self):
        self.cells = List[List[Cell]](length=self.rows + 1, fill=List[Cell](length=self.columns, fill=Cell(0, FOREGROUND, BACKGROUND, 0)))
        self.whole = True

    def size(mut self, mut compositor: Compositor, pixels: Int) raises:
        self.painter.atlas.size(pixels)
        self.painter.measure(compositor)

    def width(self, columns: Int) -> Int:
        return 2 * self.painter.margin + columns * self.painter.cell_width

    def fit(mut self, columns: Int, rows: Int) raises:
        """As many cells as that, the shell told."""
        if columns == self.columns and rows == self.rows:
            return
        self.columns = columns
        self.rows = rows
        self.terminal.resize(columns, rows, self.painter.cell_width, self.painter.cell_height)
        external_call["terminal_resize", NoneType](
            self.master.fd, Int32(rows), Int32(columns), Int32(columns * self.painter.cell_width), Int32(rows * self.painter.cell_height)
        )
        self.empty()

    # The shell

    def watched(self) -> PollFd:
        return PollFd(self.master.fd, POLL_IN | (POLL_OUT if external_call["terminal_unsent", Int]() > 0 else 0), 0)

    def happened(mut self, events: Int16) raises:
        if events & POLL_OUT:
            external_call["terminal_flush", NoneType](self.master.fd)
        if events & (POLL_IN | POLL_HANG_UP):
            var count = 0
            try:
                count = self.master.read(Span(self.output))
            except:
                pass
            if count == 0:
                self.ended = True
                return
            self.write(without_notices(self.output, count))
            self.output_last = nanoseconds()
            if self.output_since == 0:
                self.output_since = self.output_last

    def write(mut self, output: List[UInt8]):
        """The shell's output, Slop's editing of a line longer than a row put right: it clears one row where the line has several,
        and goes right as if the row had no end. This goes when Slop itself does it (programs/slop.c, redraw_line)."""
        var from_ = 0
        var at = 0
        while at < len(output):
            var right = moves_right(output, at)
            if right[0] > 0:
                self.terminal.write(Span(output)[from_:at])
                self.go_right(right[0])
                at = right[1]
                from_ = at
            elif starts(output, at, len(output), "\r\x1b[2K"):
                self.terminal.write(Span(output)[from_:at])
                self.terminal.write("\x1b[9999D\x1b[J".as_bytes())  # From the line's first row on.
                at += 5
                from_ = at
            else:
                at += 1
        self.terminal.write(Span(output)[from_:])

    def go_right(mut self, count: Int):
        var left = count
        while left > 0:
            var column = self.cursor_at(3)
            if column + left < self.columns or not self.goes_on():
                self.terminal.write(String("\x1b[", left, "C").as_bytes())
                return
            self.terminal.write("\x1b[E".as_bytes())
            left -= self.columns - column

    def cursor_at(self, which: Int32) -> Int:
        """The cursor's column (3) or row (4), GhosttyTerminalData's numbers."""
        var at = UInt16(0)
        _ = external_call["ghostty_terminal_get", Int32](self.terminal.handle, which, Pointer(to=at))
        return Int(at)

    def goes_on(self) -> Bool:
        """Whether the cursor's row goes on in the next."""
        var cell = List[UInt8](length=16, fill=0)  # GhosttyGridRef.
        var row = UInt64(0)
        var wraps = False
        if external_call["terminal_grid_ref", Int32](self.terminal.handle, UInt16(0), UInt32(self.cursor_at(4)), cell.unsafe_ptr()) != 0:
            return False
        _ = external_call["ghostty_grid_ref_row", Int32](cell.unsafe_ptr(), Pointer(to=row))
        _ = external_call["ghostty_row_get", Int32](row, Int32(1), Pointer(to=wraps))  # GHOSTTY_ROW_DATA_WRAP.
        return wraps

    def send(mut self, bytes: Span[UInt8, _]):
        external_call["terminal_send", NoneType](self.master.fd, bytes.unsafe_ptr(), len(bytes))

    def key(mut self, record: Record) raises:
        var bytes = List[UInt8](self.keys.encode(record, self.terminal.handle))
        if len(bytes) == 0:
            return
        self.mouse.view.stop()
        self.terminal.bottom()
        if len(bytes) == 1 and bytes[0] == 13 and self.goes_on():
            self.send("\x05".as_bytes())  # To the line's end first: what the command says would go over the line's other rows.
        self.send(bytes)

    def paste(mut self) raises:
        self.mouse.view.stop()
        self.terminal.bottom()
        self.terminal.paste(read_clip().as_bytes())

    # The pointer

    def over(self, x: Float64, y: Float64) -> Bool:
        return (
            x >= Float64(self.place.x) and x < Float64(self.place.x + self.place.width)
            and y >= Float64(self.place.y) and y < Float64(self.place.y + self.place.height)
        )

    def geometry(self) -> Geometry:
        return Geometry(
            self.place.width - self.painter.margin, self.place.height, self.painter.cell_width, self.painter.cell_height, self.columns, self.rows,
            offset=self.terminal.offset,
        )

    def pointer(mut self, record: Record) raises:
        var inside = record.copy()
        inside.x = max(inside.x - Int32(self.place.x + self.painter.margin), 0)
        inside.y = min(max(inside.y - Int32(self.place.y), 0), Int32(self.place.height - 1))
        self.send(self.mouse.pointer(self.terminal, inside, self.geometry()))

    def wheel(mut self, record: Record):
        self.mouse.scroll(record, self.geometry())

    # The picture

    def look(mut self) raises:
        """The rows as they are now."""
        var status = Int32(0)
        if external_call["waitpid", Int32](self.shell, Pointer(to=status), NO_HANG) == self.shell:
            self.ended = True  # What it left running may hold the pty still.
        if self.mouse.view.moving():
            self.send(self.mouse.advance(self.terminal, self.geometry()))
        var now = nanoseconds()
        if self.output_since and now - self.output_last < SETTLES and now - self.output_since < SETTLES_AT_MOST:
            return
        self.output_since = 0
        var dirty = List[Int]()
        var lines = List[List[Cell]]()
        if self.terminal.frame(FOREGROUND, BACKGROUND, ACCENT, dirty, lines, self.cursor, self.whole or self.terminal.moved != 0):
            for i in range(len(dirty)):
                if dirty[i] >= 0 and dirty[i] <= self.rows and len(lines[i]) == self.columns:
                    self.cells[dirty[i]] = lines[i].copy()
        self.terminal.moved = 0
        self.painter.offset = self.terminal.offset
        self.whole = False

    def paint(mut self, mut compositor: Compositor, mut draws: List[Draw]) raises:
        var list = DrawList()
        var shown = self.rows + (1 if self.painter.offset != 0 else 0)
        for row in range(shown):
            self.painter.row(compositor, row, self.cells[row], list)
        if self.cursor.row >= 0 and self.cursor.row < shown and self.cursor.column < self.columns:
            self.painter.cursor(compositor, self.cursor, self.cells[self.cursor.row][self.cursor.column], list)
        for one in list.draws:
            var draw = one
            draw.x += Int32(self.place.x)
            draw.y += Int32(self.place.y)
            draws.append(draw.clipped(self.place))

    def told(self) -> String:
        """Its place, its cursor and its rows' words, for whoever asks at a shell."""
        var out = String("terminal ", self.place.x + self.painter.margin, " ", self.place.y, " ", self.painter.cell_width, " ", self.painter.cell_height, " ",
            self.columns, " ", self.rows, "\ncursor ", self.cursor.column, " ", self.cursor.row, "\n")
        for row in range(self.rows):
            out += "row "
            for ref cell in self.cells[row]:
                out += chr(Int(cell.text)) if cell.text > 32 else " "
            out += "\n"
        return out^
