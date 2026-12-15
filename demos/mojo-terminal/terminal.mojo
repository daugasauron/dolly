"""The terminal in Mojo: a shell on a pty, its screen in libghostty-vt, drawn by whitney in a
/dev/win window on aretha's GPU path or its CPU one. Under a desktop's manager it is a window among
others; where there is none, solo makes it the page.

Usage: terminal [COLUMNS ROWS]. It ends with the shell, when its window is closed, or at SIGTERM.
"""

from std.ffi import external_call
from std.sys import argv

from aretha import Rect
from tina import CLOSE, FRAME, KEY, POLL_HANG_UP, POLL_IN, RESIZE, TEXT, Ending, File, PollFd, Record, poll
from whitney import Atlas, DrawList, Font, Window

from ghostty import Terminal
from keys import Keys
from paint import Cell, Cursor, Painter

comptime FONT = "/usr/share/fonts/IosevkaTerm-SemiBold.ttf"
comptime PIXELS = 20
comptime BACKGROUND: UInt32 = 0xFF1C1C1C  # RGBA words, red in the low byte: the site's palette.
comptime FOREGROUND: UInt32 = 0xFF5CD4F2
comptime CURSOR: UInt32 = 0xFF5CD4F2


struct Screen:
    """The shell's screen as the window shows it: libghostty-vt's state, each row's cells as last
    painted, and the painter's atlas in the window's compositor."""

    var window: Window
    var painter: Painter
    var terminal: Terminal
    var master: File  # The pty's: the shell's output in, its keys out.
    var columns: Int
    var rows: Int
    var cells: List[List[Cell]]
    var cursor: Cursor
    var dirty: List[Int]
    var lines: List[List[Cell]]

    def __init__(out self, columns: Int, rows: Int) raises:
        self.window = Window("terminal", 8, 8)
        self.painter = Painter(Atlas(Font(FONT, PIXELS), self.window.compositor), self.window.compositor, BACKGROUND)
        self.window.resize(columns * self.painter.cell_width, rows * self.painter.cell_height)
        self.columns = columns
        self.rows = rows
        var shell = Int32(0)
        var master = external_call["terminal_shell", Int32](Int32(rows), Int32(columns), Pointer(to=shell))
        if master < 0:
            raise Error("terminal: no pty or no shell")
        self.master = File(fd=master)
        self.terminal = Terminal(columns, rows, master)
        self.terminal.resize(columns, rows, self.painter.cell_width, self.painter.cell_height)
        self.cells = List[List[Cell]]()
        self.cursor = Cursor(0, -1, 0, CURSOR)
        self.dirty = List[Int]()
        self.lines = List[List[Cell]]()
        self._blank()

    def _blank(mut self):
        self.cells = List[List[Cell]](length=self.rows, fill=List[Cell](length=self.columns, fill=Cell(0, FOREGROUND, BACKGROUND, 0)))

    def resize(mut self, width: Int, height: Int) raises:
        """The window at the size its manager gives, as many cells as fit."""
        self.columns = max(width // self.painter.cell_width, 1)
        self.rows = max(height // self.painter.cell_height, 1)
        self.window.resize(width, height)
        self.terminal.resize(self.columns, self.rows, self.painter.cell_width, self.painter.cell_height)
        external_call["terminal_resize", NoneType](self.master.fd, Int32(self.rows), Int32(self.columns), Int32(width), Int32(height))
        self._blank()

    def present(mut self) raises -> Bool:
        """The rows that changed and the cursor's rows before and after, painted and shown; False
        where nothing changed."""
        self.dirty.clear()
        self.lines.clear()
        var last = self.cursor.row
        if not self.terminal.frame(FOREGROUND, BACKGROUND, CURSOR, self.dirty, self.lines, self.cursor):
            return False
        var paint = List[Int]()
        for at in range(len(self.dirty)):
            var row = self.dirty[at]
            if row >= 0 and row < self.rows:
                self.cells[row] = self.lines[at].copy()
                paint.append(row)
        for row in [last, self.cursor.row]:
            if row >= 0 and row < self.rows and row not in paint:
                paint.append(row)
        var list = DrawList()
        var damage = List[Rect]()
        for row in paint:
            self.painter.row(self.window.compositor, row, self.cells[row], list)
            damage.append(self.painter.row_rect(row, self.columns))
        if self.cursor.row >= 0 and self.cursor.row < self.rows and self.cursor.column < self.columns:
            self.painter.cursor(self.window.compositor, self.cursor, self.cells[self.cursor.row][self.cursor.column], list)
        self.window.present(list.draws, damage)
        return True


def main() raises:
    var columns = Int(argv()[1]) if len(argv()) > 2 else 80
    var rows = Int(argv()[2]) if len(argv()) > 2 else 24
    var ending = Ending()
    var screen = Screen(columns, rows)
    var keys = Keys()
    var records = List[Record]()
    var output = List[UInt8](length=65536, fill=0)
    var waiting = False  # For the manager's FRAME: the last frame is not on the screen yet.
    var running = True
    while running:
        var fds: List[PollFd] = [
            PollFd(screen.master.fd, POLL_IN, 0), PollFd(screen.window.descriptor(), POLL_IN, 0),
            PollFd(ending.descriptor(), POLL_IN, 0),
        ]
        _ = poll(Span(fds), -1)
        if fds[2].revents != 0:
            break
        if fds[0].revents & (POLL_IN | POLL_HANG_UP):
            var count: Int
            try:
                count = screen.master.read(Span(output))
            except:
                count = 0  # EIO: the shell and everything on its pty have gone.
            if count == 0:
                break
            screen.terminal.write(Span(output)[:count])
        if fds[1].revents & POLL_IN:
            records.clear()
            _ = screen.window.read(records)
            for ref record in records:
                if record.type == KEY:
                    _ = screen.master.write(keys.encode(record, screen.terminal.handle))
                elif record.type == TEXT:
                    _ = screen.master.write(record.text().as_bytes())
                elif record.type == RESIZE:
                    screen.resize(Int(record.x), Int(record.y))
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE:
                    running = False
        if running and not waiting:
            waiting = screen.present()
