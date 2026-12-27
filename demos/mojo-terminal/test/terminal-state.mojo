"""The terminal's screen in libghostty-vt, through ghostty.mojo, and a scroll found by its rows: its
text, colours, inverse, an underline, a wide cell, an accent, the cursor and the dirty rows, and a
reply to the program through its pty."""

from std.ffi import external_call
from std.testing import assert_equal, assert_false, assert_true

from ghostty import Terminal
from paint import TAIL, UNDERLINE, WIDE, Cell, Cursor, scrolled

comptime BACKGROUND: UInt32 = 0xFF1C1C1C
comptime FOREGROUND: UInt32 = 0xFFF2D45C
comptime CURSOR: UInt32 = 0xFFFFFFFF


struct Screen:
    var terminal: Terminal
    var dirty: List[Int]
    var lines: List[List[Cell]]
    var cursor: Cursor

    def __init__(out self, pty: Int32) raises:
        self.terminal = Terminal(20, 5, pty)
        self.dirty = List[Int]()
        self.lines = List[List[Cell]]()
        self.cursor = Cursor(0, 0, 0, 0)

    def frame(mut self) raises -> Bool:
        self.dirty.clear()
        self.lines.clear()
        return self.terminal.frame(FOREGROUND, BACKGROUND, CURSOR, self.dirty, self.lines, self.cursor)


def main() raises:
    var pipe = List[Int32](length=2, fill=0)
    assert_equal(external_call["pipe", Int32](pipe.unsafe_ptr()), 0)
    var screen = Screen(pipe[1])
    assert_true(screen.frame())
    assert_equal(len(screen.dirty), 5)
    assert_false(screen.frame())

    screen.terminal.write("hi \x1b[31mred\x1b[0m \x1b[7mX\x1b[0m \x1b[4mu\x1b[0m 世".as_bytes())
    assert_true(screen.frame())
    assert_equal(len(screen.dirty), 1)
    assert_equal(screen.dirty[0], 0)
    ref row = screen.lines[0]
    assert_equal(len(row), 20)
    assert_equal(row[0].text, UInt32(ord("h")))
    assert_equal(row[0].fg, FOREGROUND)
    assert_equal(row[0].bg, BACKGROUND)
    assert_equal(row[2].text, UInt32(ord(" ")))
    assert_equal(row[19].text, 0)
    var red = row[3].fg
    assert_true(red & 0xFF > (red >> 8) & 0xFF and red & 0xFF > (red >> 16) & 0xFF)
    assert_equal(row[7].text, UInt32(ord("X")))
    assert_equal(row[7].fg, BACKGROUND)
    assert_equal(row[7].bg, FOREGROUND)
    assert_equal(row[9].flags, UNDERLINE)
    assert_equal(row[11].text, 0x4E16)
    assert_equal(row[11].flags, WIDE)
    assert_equal(row[12].flags, TAIL)
    assert_equal(screen.cursor.column, 13)
    assert_equal(screen.cursor.row, 0)
    screen.terminal.write("e\u0301".as_bytes())  # A letter and its combining accent: one cell.
    assert_true(screen.frame())
    assert_equal(screen.lines[0][13].text, UInt32(ord("e")))
    assert_equal(screen.lines[0][13].mark, 0x301)
    assert_equal(screen.cursor.column, 14)

    screen.terminal.write("\x1b[6n".as_bytes())
    var reply = List[UInt8](length=16, fill=0)
    var length = external_call["read", Int](pipe[0], reply.unsafe_ptr(), 16)
    assert_equal(String(unsafe_from_utf8=Span(reply)[:length]), "\x1b[1;15R")

    # The title a program gives.
    assert_equal(screen.terminal.title(), "")
    screen.terminal.write("\x1b]2;notes.md - vi\x1b\\".as_bytes())
    assert_equal(screen.terminal.title(), "notes.md - vi")

    screen.terminal.write("\r\n\x1b[?25l".as_bytes())
    assert_true(screen.frame())
    assert_equal(screen.cursor.row, -1)
    # A scroll found by its rows: three up, none, and nothing alike.
    var painted = List[List[Cell]]()
    for row in range(10):
        painted.append(List[Cell](length=20, fill=Cell(UInt32(65 + row), FOREGROUND, BACKGROUND, 0)))
    var now = List[List[Cell]]()
    for row in range(10):
        now.append(painted[row + 3].copy() if row < 7 else List[Cell](length=20, fill=Cell(0, FOREGROUND, BACKGROUND, 0)))
    assert_equal(scrolled(painted, now), 3)
    assert_equal(scrolled(painted, painted), 0)
    var other = List[List[Cell]](length=10, fill=List[Cell](length=20, fill=Cell(90, FOREGROUND, BACKGROUND, 0)))
    assert_equal(scrolled(painted, other), 0)
    print("terminal state: checks passed")
