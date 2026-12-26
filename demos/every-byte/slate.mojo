"""The terminal on the desk: a shell on a pty, its screen kept by libghostty-vt (demos/mojo-terminal's), as cells for the kernel."""

from std.ffi import external_call

from tina import POLL_HANG_UP, POLL_IN, POLL_OUT, File, PollFd, Record, read_clip

from ghostty import Terminal
from keys import Keys
from paint import Cell, Cursor

comptime BACKGROUND: UInt32 = 0xFF141619
comptime FOREGROUND: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2


def named() -> List[UInt32]:
    return [
        0xFF262626, 0xFF6A6AF0, 0xFF7FC88F, 0xFF5CD4F2, 0xFFFAB85C, 0xFFD08CC8, 0xFFC8C070, 0xFFD7E3E8,
        0xFF6C7377, 0xFF8A8AFF, 0xFF9FE8AF, 0xFF5CD4F2, 0xFFFFC87C, 0xFFF0ACE8, 0xFFE8E090, 0xFFFFFFFF,
    ]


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


struct Slate(Movable):
    var terminal: Terminal
    var keys: Keys
    var master: File
    var shell: Int  # Its pid.
    var columns: Int
    var rows: Int
    var cells: List[UInt32]  # Three a cell: its letter, its colour, its ground's.
    var cursor: Int
    var changed: Bool
    var ended: Bool
    var output: List[UInt8]

    def __init__(out self, columns: Int, rows: Int) raises:
        var shell = Int32(0)
        var master = external_call["terminal_shell", Int32](Int32(rows), Int32(columns), Pointer(to=shell))
        if master < 0:
            raise Error("every-byte: no pty or no shell")
        self.master = File(fd=master)
        self.shell = Int(shell)
        self.terminal = Terminal(columns, rows, master)
        self.terminal.colours(BACKGROUND, FOREGROUND, ACCENT, named())
        self.keys = Keys()
        self.columns = columns
        self.rows = rows
        self.cells = List[UInt32](length=columns * rows * 3, fill=0)
        self.cursor = -1
        self.changed = True
        self.ended = False
        self.output = List[UInt8](length=65536, fill=0)

    def fit(mut self, columns: Int, rows: Int) raises:
        """As many cells as that, the shell told."""
        if columns == self.columns and rows == self.rows:
            return
        self.columns = columns
        self.rows = rows
        self.cells = List[UInt32](length=columns * rows * 3, fill=0)
        self.cursor = -1
        self.changed = True
        self.terminal.resize(columns, rows, 9, 19)
        external_call["terminal_resize", NoneType](self.master.fd, Int32(rows), Int32(columns), Int32(columns * 9), Int32(rows * 19))
        self.look()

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
            self.terminal.write(Span(without_notices(self.output, count)))
            self.look()

    def look(mut self) raises:
        var dirty = List[Int]()
        var lines = List[List[Cell]]()
        var cursor = Cursor(0, -1, 0, ACCENT)
        if not self.terminal.frame(FOREGROUND, BACKGROUND, ACCENT, dirty, lines, cursor, True):
            return
        for i in range(len(dirty)):
            if dirty[i] < 0 or dirty[i] >= self.rows:
                continue
            for column in range(min(len(lines[i]), self.columns)):
                var at = (dirty[i] * self.columns + column) * 3
                self.cells[at] = lines[i][column].text
                self.cells[at + 1] = lines[i][column].fg
                self.cells[at + 2] = lines[i][column].bg if lines[i][column].bg != BACKGROUND else 0
        self.cursor = cursor.row * self.columns + cursor.column if cursor.row >= 0 else -1
        self.changed = True

    def key(mut self, record: Record) raises:
        var bytes = self.keys.encode(record, self.terminal.handle)
        if len(bytes) > 0:
            self.terminal.bottom()
            external_call["terminal_send", NoneType](self.master.fd, bytes.unsafe_ptr(), len(bytes))

    def send(mut self, text: String):
        var bytes = text.as_bytes()
        external_call["terminal_send", NoneType](self.master.fd, bytes.unsafe_ptr(), len(bytes))

    def paste(mut self) raises:
        self.terminal.bottom()
        self.terminal.paste(read_clip().as_bytes())

    def scroll(mut self, lines: Int) raises:
        _ = self.terminal.scroll(lines, 1)  # By whole rows.
        self.look()
