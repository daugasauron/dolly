"""The terminal in Mojo: a shell on a pty, its screen in libghostty-vt, drawn by whitney in a
/dev/win window with aretha on tina's device. Under a desktop's manager it is a window among
others; where there is none, solo makes it the page.

Usage: terminal [COLUMNS ROWS]. It ends with the shell, when its window is closed, or at SIGTERM.
"""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns

from aretha import Rect
from tina import (
    CLOSE, CONTROL, FRAME, KEY, POINTER, POLL_HANG_UP, POLL_IN, POLL_OUT, RELEASE, RESIZE, SCROLL, TEXT, Ending, File, PollFd,
    Record, poll, read_clip,
)
from whitney import DrawList, Window, default_atlas

from ghostty import Terminal
from keys import Keys
from mouse import Geometry, Mouse
from paint import Cell, Cursor, Painter, same, scrolled

comptime PIXELS = 20  # The font's lines at first, on a screen of scale 1; Ctrl+= and Ctrl+- change them.
comptime NARROW = 500  # A window narrower, in CSS pixels, is a phone's screen: a finger is the pointer.
# A program's hold of the screen (synchronized output, mode 2026) ends after this, as Ghostty's own does
# (src/termio/Thread.zig's sync_reset_ms): a program that stops mid-update cannot freeze the screen.
comptime STEP_MS = 4  # Between a scroll's steps where no frame paces them: less than a pixel, or a program's own.
comptime HOLD_NS = 1_000_000_000
# A program writes a line in pieces (a shell's redraw: a carriage return, the line, the cursor moved
# back), and a frame between them shows the cursor where it is not: the output is shown once none
# has come for SETTLE_NS, or SETTLE_MOST_NS after it began coming, so a flood is still shown.
comptime SETTLE_NS = 2_000_000
comptime SETTLE_MOST_NS = 8_000_000
# The kernel's terminal's colours where the page sets none (host/display/display.mjs): RGBA words,
# red in the low byte.
comptime BACKGROUND: UInt32 = 0xFF262626
comptime FOREGROUND: UInt32 = 0xFFD7E3E8
comptime ACCENT: UInt32 = 0xFF5CD4F2
comptime DIM: UInt32 = 0xFF6C7377


def named_colours() -> List[UInt32]:
    """The 16 colours programs name: black is the background, yellow and bright yellow the accent,
    bright black dimmed, the rest the text's colour."""
    var named = List[UInt32](length=16, fill=FOREGROUND)
    named[0] = BACKGROUND
    named[3] = ACCENT
    named[8] = DIM
    named[11] = ACCENT
    return named^


struct Screen:
    """The shell's screen as the window shows it: libghostty-vt's state, each row's cells as last
    painted, and the painter's atlas in the window's compositor."""

    var window: Window
    var painter: Painter
    var terminal: Terminal
    var master: File  # The pty's: the shell's output in, its keys out.
    var pixels: Int  # The font's size on a screen of scale 1.
    var scale: Int  # The screen's, in thousandths.
    var columns: Int
    var rows: Int
    var cells: List[List[Cell]]  # As painted: the viewport's rows, and the one below it where the view is between two.
    var cursor: Cursor
    var title: String  # The program's, as the window's shows it.
    var whole: Bool  # The next frame paints the window whole: it was resized, or the font was.
    var dirty: List[Int]
    var lines: List[List[Cell]]

    def __init__(out self, columns: Int, rows: Int) raises:
        self.window = Window("terminal", 8, 8)
        # The screen, where a manager has one to give (cher's full window, solo's); its size follows.
        self.window.command("fill 1")
        self.pixels = PIXELS
        self.scale = 1000
        self.painter = Painter(default_atlas(self.window.compositor, PIXELS), self.window.compositor, BACKGROUND)
        self.window.resize(self.painter.margin + columns * self.painter.cell_width, rows * self.painter.cell_height)
        self.columns = columns
        self.rows = rows
        var shell = Int32(0)
        var master = external_call["terminal_shell", Int32](Int32(rows), Int32(columns), Pointer(to=shell))
        if master < 0:
            raise Error("terminal: no pty or no shell")
        self.master = File(fd=master)
        self.terminal = Terminal(columns, rows, master)
        self.terminal.colours(BACKGROUND, FOREGROUND, ACCENT, named_colours())
        self.cells = List[List[Cell]]()
        self.cursor = Cursor(0, -1, 0, ACCENT)
        self.title = String()
        self.whole = True
        self.dirty = List[Int]()
        self.lines = List[List[Cell]]()
        self.fit()

    def fit(mut self) raises:
        """As many cells as the window holds, the shell told; the next frame whole."""
        var width = self.window.width()
        var height = self.window.height()
        self.columns = max((width - self.painter.margin) // self.painter.cell_width, 1)
        self.rows = max(height // self.painter.cell_height, 1)
        self.terminal.resize(self.columns, self.rows, self.painter.cell_width, self.painter.cell_height)
        external_call["terminal_resize", NoneType](self.master.fd, Int32(self.rows), Int32(self.columns), Int32(width), Int32(height))
        self.cells = List[List[Cell]](length=self.rows + 1, fill=List[Cell](length=self.columns, fill=Cell(0, FOREGROUND, BACKGROUND, 0)))
        self.whole = True

    def resize(mut self, width: Int, height: Int, scale: UInt32) raises:
        """The window at the size its manager gives, the font at the screen's scale (0 unknown)."""
        self.window.resize(width, height)
        if scale != 0 and Int(scale) != self.scale:
            self.scale = Int(scale)
            self.font_size(self.pixels)
        else:
            self.fit()

    def font_size(mut self, pixels: Int) raises:
        """The font at lines of `pixels` (within 8 and 72) times the screen's scale, and the cells the
        window holds then."""
        self.pixels = min(max(pixels, 8), 72)
        self.painter.atlas.size(self.pixels * self.scale // 1000)
        self.painter.measure(self.window.compositor)
        self.fit()

    def retitle(mut self) raises:
        """The window's title after the program's; `terminal` first, by which its manager knows it."""
        var title = self.terminal.title()
        if title != self.title:
            self.window.command(String("title terminal", ": " if title else "", title))
            self.title = title^

    def send(self, bytes: Span[UInt8, _]):
        """Input to the program: what its pty does not take now goes as it reads."""
        external_call["terminal_send", NoneType](self.master.fd, bytes.unsafe_ptr(), len(bytes))

    def geometry(self) -> Geometry:
        return Geometry(
            self.window.width() - self.painter.margin, self.window.height(), self.painter.cell_width, self.painter.cell_height, self.columns, self.rows,
            self.window.width() * 1000 < NARROW * self.scale, self.scale, self.terminal.offset,
        )

    def present(mut self) raises -> Bool:
        """The screen as it is now, shown: what only moved (a scroll) moved within the window, the
        rows that changed or came into view painted, with the cursor's before and after; False where
        nothing changed."""
        self.dirty.clear()
        self.lines.clear()
        var last = self.cursor.row
        # Painted whole (its cells blank since a resize), every row is read: the terminal gives only
        # the rows it changed.
        var changed = self.terminal.frame(FOREGROUND, BACKGROUND, ACCENT, self.dirty, self.lines, self.cursor, self.whole)
        var up = self.terminal.moved  # Rows the view went on,
        var offset = self.terminal.offset
        var before = self.painter.offset
        if not changed and up == 0 and offset == before:
            return False
        self.terminal.moved = 0
        self.painter.offset = offset
        # The rows libghostty-vt says changed, over those as last painted.
        var now = self.cells.copy()
        for at in range(len(self.dirty)):
            var row = self.dirty[at]
            if row >= 0 and row <= self.rows:
                now[row] = self.lines[at].copy()
        var list = DrawList()
        var damage = List[Rect]()
        var paint = List[Int]()
        var tall = self.rows * self.painter.cell_height
        var shown = self.rows + (1 if offset != 0 else 0)
        if self.whole:
            # The margins round the cells too.
            var all = Rect(0, 0, self.window.width(), self.window.height())
            list.rect(all, BACKGROUND)
            damage.append(all)
            paint = [row for row in range(shown)]
        else:
            if up == 0 and offset == 0 and before == 0:
                up = scrolled(self.cells, now, self.rows)
            var shift = up * self.painter.cell_height + offset - before  # and the pixels.
            if shift > 0:
                self.window.move(shift, tall - shift, 0)
            elif shift < 0:
                self.window.move(0, tall + shift, -shift)
            for row in range(shown):
                var top = max(self.painter.top(row), 0)
                var bottom = min(self.painter.top(row + 1), tall)
                var was = row + up  # The painted row its pixels are, where all of them were in the window.
                if (
                    row == self.cursor.row or was == last or top + shift < 0 or bottom + shift > tall
                    or not same(now[row], self.cells[was])
                ):
                    paint.append(row)
                    damage.append(Rect(0, top, self.painter.row_rect(row, self.columns).width, bottom - top))
        self.cells = now^
        if not damage and up == 0 and offset == before:
            return False  # Said to have changed, and as it was: the manager answers no frame without damage.
        for row in paint:
            self.painter.row(self.window.compositor, row, self.cells[row], list)
        if self.cursor.row >= 0 and self.cursor.row < shown and self.cursor.column < self.columns:
            self.painter.cursor(self.window.compositor, self.cursor, self.cells[self.cursor.row][self.cursor.column], list)
        if self.whole:  # The row at the lower edge ends with the cells.
            list.rect(Rect(0, tall, self.window.width(), self.window.height() - tall), BACKGROUND)
            self.whole = False
        self.window.present(list.draws, damage)
        return True


def paste_key(record: Record) -> Bool:
    """The terminal's paste chords, as a native terminal's: Ctrl+Shift+V, Cmd+V and Shift+Insert,
    and the key Paste (a phone's Paste button). Ctrl+V is the program's ^V. The text is /dev/clip's,
    where the page puts a user's paste."""
    var shift = record.modifiers & 1 != 0
    var control = record.modifiers & 2 != 0
    var command = record.modifiers & 8 != 0
    var code = record.code()
    return record.action != RELEASE and (
        code == "KeyV" and (control and shift or command) or code == "Insert" and shift and not control and not command
        or code == "Paste"
    )


def font_key(record: Record) -> Int:
    """Ctrl+= and Ctrl+- as the font's change in pixels, 0 for any other key."""
    if record.action == RELEASE or not (record.modifiers & CONTROL):
        return 0
    var code = record.code()
    if code == "Equal" or code == "NumpadAdd":
        return 1
    if code == "Minus" or code == "NumpadSubtract":
        return -1
    return 0


def report(total: Int, var took: List[Int]):
    """Its frames, and how long one took to paint and put in the window's frame file, in
    microseconds: the median and the 95th percentile."""
    if len(took) == 0:
        return
    sort(took)
    print("terminal:", total, "frames, last", len(took), "painting took", took[len(took) // 2] // 1000, "us (median),",
        took[len(took) * 95 // 100] // 1000, "us (95th percentile)")


def main() raises:
    var columns = Int(argv()[1]) if len(argv()) > 2 else 80
    var rows = Int(argv()[2]) if len(argv()) > 2 else 24
    var ending = Ending()
    var screen = Screen(columns, rows)
    var keys = Keys()
    var mouse = Mouse(screen.terminal)
    var records = List[Record]()
    var output = List[UInt8](length=65536, fill=0)
    var waiting = False  # For the manager's FRAME: the last frame is not on the screen yet.
    var held_since = 0  # When the program's hold of the screen was first seen (perf_counter_ns), 0 for none.
    var output_since = 0  # When output not yet shown began coming (perf_counter_ns), 0 for none.
    var output_last = 0  # When its last bytes came.
    var total = 0
    var took = List[Int]()  # The last 100 painted frames, reported on exit.
    var running = True
    while running:
        var fds: List[PollFd] = [
            PollFd(screen.master.fd, POLL_IN | (POLL_OUT if external_call["terminal_unsent", Int]() > 0 else 0), 0), PollFd(screen.window.descriptor(), POLL_IN, 0),
            PollFd(ending.descriptor(), POLL_IN, 0),
        ]
        var timeout = -1  # While a hold is on, until it must end; while output settles, until it has.
        if held_since != 0 and not waiting:
            timeout = max(0, (HOLD_NS - (Int(perf_counter_ns()) - held_since)) // 1_000_000 + 1)
        if output_since != 0 and not waiting:
            var now = Int(perf_counter_ns())
            var settled = min(output_last + SETTLE_NS, output_since + SETTLE_MOST_NS)
            var until = max(0, (settled - now) // 1_000_000 + 1)
            timeout = until if timeout < 0 else min(timeout, until)
        if mouse.view.moving() and not waiting:
            timeout = STEP_MS if timeout < 0 else min(timeout, STEP_MS)
        _ = poll(Span(fds), timeout)
        if fds[2].revents != 0:
            break
        if fds[0].revents & POLL_OUT:
            external_call["terminal_flush", NoneType](screen.master.fd)
        if fds[0].revents & (POLL_IN | POLL_HANG_UP):
            var count: Int
            try:
                count = screen.master.read(Span(output))
            except:
                count = 0  # EIO: the shell and everything on its pty have gone.
            if count == 0:
                break
            screen.terminal.write(Span(output)[:count])
            output_last = Int(perf_counter_ns())
            if output_since == 0:
                output_since = output_last
        if fds[1].revents & POLL_IN:
            records.clear()
            _ = screen.window.read(records)
            for ref record in records:
                if record.type == KEY and font_key(record) != 0:
                    screen.font_size(screen.pixels + font_key(record))
                elif record.type == KEY and paste_key(record):
                    mouse.view.stop()
                    screen.terminal.bottom()
                    screen.terminal.paste(read_clip().as_bytes())
                elif record.type == KEY:
                    var bytes = keys.encode(record, screen.terminal.handle)
                    if len(bytes) > 0:
                        mouse.view.stop()
                        screen.terminal.bottom()  # Typing shows the newest output again.
                        screen.send(bytes)
                elif record.type == POINTER:
                    var inside = record.copy()  # From the first cell, not the window's edge.
                    inside.x = max(inside.x - Int32(screen.painter.margin), 0)
                    screen.send(mouse.pointer(screen.terminal, inside, screen.geometry()))
                elif record.type == SCROLL:
                    mouse.scroll(record, screen.geometry())
                elif record.type == TEXT:
                    screen.send(record.text().as_bytes())
                elif record.type == RESIZE:
                    screen.resize(Int(record.x), Int(record.y), record.scale())
                    waiting = False
                elif record.type == FRAME:
                    waiting = False
                elif record.type == CLOSE:
                    running = False
        var now = Int(perf_counter_ns())
        var settling = output_since != 0 and now - output_last < SETTLE_NS and now - output_since < SETTLE_MOST_NS
        if running and not waiting and not settling:
            output_since = 0
            if mouse.view.moving():
                screen.send(mouse.advance(screen.terminal, screen.geometry()))
            # A program mid-update (synchronized output) is shown once it is done, never half drawn.
            var held = screen.terminal.synchronized()
            if held and held_since == 0:
                held_since = Int(perf_counter_ns())
            if held and Int(perf_counter_ns()) - held_since >= HOLD_NS:
                screen.terminal.release()
                held = False
            if not held:
                held_since = 0
                screen.retitle()
                var start = perf_counter_ns()
                waiting = screen.present()
                if waiting:
                    var elapsed = Int(perf_counter_ns() - start)
                    if len(took) < 100:
                        took.append(elapsed)
                    else:
                        took[total % 100] = elapsed
                    total += 1
    _ = mouse^  # Before the terminal, whose references its selection gesture holds.
    _ = screen^
    report(total, took^)
