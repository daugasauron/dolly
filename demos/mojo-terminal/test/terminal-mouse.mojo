"""The terminal's history, pointer and paste (mouse.mojo, ghostty.mojo): the wheel scrolls back
through the history, and the viewport comes back; the primary button's drag selects cells, drawn in
the cursor's colour; a program that asks for the mouse reads SGR reports of a press and a release,
and the wheel as its buttons; a paste is bracketed where the program asks."""

from std.ffi import external_call
from std.testing import assert_equal
from std.time import sleep

from ghostty import Terminal
from mouse import Geometry, Mouse
from paint import Cell, Cursor
from tina import MOVE, POINTER, PRESS, RELEASE, SCROLL, Record

comptime SELECTED: UInt32 = 0xFF00FF00  # The cursor's colour, a selected cell's background.


def top(mut terminal: Terminal) raises -> List[Cell]:
    """The viewport's top row's cells, once libghostty-vt has said it changed."""
    var dirty = List[Int]()
    var lines = List[List[Cell]]()
    var cursor = Cursor(0, 0, 0, 0)
    _ = terminal.frame(0, 0, SELECTED, dirty, lines, cursor)
    terminal.moved = 0  # As the program does once a frame is painted.
    for at in range(len(dirty)):
        if dirty[at] == 0:
            return lines[at].copy()
    return List[Cell]()


def first_row(mut terminal: Terminal) raises -> String:
    var text = String()
    for cell in top(terminal):
        if cell.text != 0:
            text += chr(Int(cell.text))
    return text^


def string(bytes: List[UInt8]) -> String:
    return String(unsafe_from_utf8=Span(bytes))


def touch(action: UInt32, x: Int, y: Int) -> Record:
    var record = Record.of(POINTER, action, x, y)
    record.a = 1
    return record^


def settle(mut mouse: Mouse, mut terminal: Terminal, at: Geometry) -> List[UInt8]:
    """Steps until the view stands still: what the program was told."""
    var told = List[UInt8]()
    while mouse.view.moving():
        told += mouse.advance(terminal, at)
        sleep(0.002)
    return told^


def between(mut terminal: Terminal) raises -> Tuple[String, Int]:
    """The row below the viewport, as a frame gives it, and the cursor's row."""
    var dirty = List[Int]()
    var lines = List[List[Cell]]()
    var cursor = Cursor(0, 0, 0, 0)
    _ = terminal.frame(0, 0, SELECTED, dirty, lines, cursor)
    terminal.moved = 0  # As the program does once a frame is painted.
    var text = String()
    for at in range(len(dirty)):
        if dirty[at] == 5:
            for cell in lines[at]:
                if cell.text != 0:
                    text += chr(Int(cell.text))
    return (text^, cursor.row)


def selected(mut terminal: Terminal) raises -> Int:
    """The first row whose second cell is selected, -1 for none."""
    var dirty = List[Int]()
    var lines = List[List[Cell]]()
    var cursor = Cursor(0, 0, 0, 0)
    _ = terminal.frame(0, 0, SELECTED, dirty, lines, cursor)
    terminal.moved = 0
    var found = -1
    for at in range(len(dirty)):
        if lines[at][1].bg == SELECTED and (found < 0 or dirty[at] < found):
            found = dirty[at]
    return found


def main() raises:
    var pipe = List[Int32](length=2, fill=0)
    assert_equal(external_call["pipe", Int32](pipe.unsafe_ptr()), 0)
    var terminal = Terminal(20, 5, pipe[1])
    for line in range(30):
        terminal.write(String("line ", line, "\r\n").as_bytes())
    assert_equal(first_row(terminal), "line 26")
    var mouse = Mouse(terminal)
    var at = Geometry(200, 100, 10, 20, 20, 5)
    mouse.scroll(Record.of(SCROLL, 1, 0, -3000), at)  # Three lines back.
    assert_equal(len(settle(mouse, terminal, at)), 0)
    assert_equal(first_row(terminal), "line 23")
    terminal.bottom()
    assert_equal(first_row(terminal), "line 26")

    _ = mouse.pointer(terminal, Record.of(POINTER, PRESS, 5, 5), at)  # From the first cell past the fourth's middle.
    _ = mouse.pointer(terminal, Record.of(POINTER, MOVE, 38, 5), at)
    _ = mouse.pointer(terminal, Record.of(POINTER, RELEASE, 38, 5), at)
    var row = top(terminal)
    assert_equal(row[0].bg, SELECTED)
    assert_equal(row[3].bg, SELECTED)
    assert_equal(row[5].bg, 0)

    terminal.write("\x1b[?1000h\x1b[?1006h".as_bytes())  # The mouse's presses, reported as SGR.
    assert_equal(string(mouse.pointer(terminal, Record.of(POINTER, PRESS, 25, 65), at)), "\x1b[<0;3;4M")
    assert_equal(string(mouse.pointer(terminal, Record.of(POINTER, RELEASE, 25, 65), at)), "\x1b[<0;3;4m")
    mouse.scroll(Record.of(SCROLL, 1, 0, -1000), at)
    assert_equal(string(settle(mouse, terminal, at)), "\x1b[<64;3;4M")

    # A phone's finger: a drag scrolls, the text following it, in the program's wheel buttons or in the
    # history; a tap is a click; held still first (the secondary button), a drag selects.
    var phone = Geometry(200, 100, 10, 20, 20, 5, True)
    assert_equal(len(mouse.pointer(terminal, Record.of(POINTER, PRESS, 25, 25), phone)), 0)
    assert_equal(len(mouse.pointer(terminal, Record.of(POINTER, MOVE, 25, 65), phone)), 0)
    assert_equal(string(mouse.advance(terminal, phone)), "\x1b[<64;3;4M" * 2)
    sleep(0.06)  # It rests before it lifts: no fling.
    assert_equal(len(mouse.pointer(terminal, Record.of(POINTER, RELEASE, 25, 65), phone)), 0)
    assert_equal(len(mouse.pointer(terminal, Record.of(POINTER, PRESS, 25, 65), phone)), 0)
    assert_equal(string(mouse.pointer(terminal, Record.of(POINTER, RELEASE, 25, 65), phone)), "\x1b[<0;3;4M\x1b[<0;3;4m")
    terminal.write("\x1b[?1000l".as_bytes())
    _ = mouse.pointer(terminal, Record.of(POINTER, PRESS, 25, 5), phone)
    _ = mouse.pointer(terminal, Record.of(POINTER, MOVE, 25, 65), phone)
    sleep(0.06)
    _ = mouse.pointer(terminal, Record.of(POINTER, RELEASE, 25, 65), phone)
    assert_equal(len(settle(mouse, terminal, phone)), 0)
    assert_equal(first_row(terminal), "line 23")
    var hold = Record.of(POINTER, PRESS, 5, 5)
    hold.flags = 2 << 8
    _ = mouse.pointer(terminal, hold, phone)
    _ = mouse.pointer(terminal, Record.of(POINTER, MOVE, 38, 5), phone)
    _ = mouse.pointer(terminal, Record.of(POINTER, RELEASE, 38, 5), phone)
    assert_equal(top(terminal)[3].bg, SELECTED)
    terminal.bottom()

    # A finger on a wide screen, told by its contact: a tremble is none, a drag scrolls; still for half a second first, it selects.
    _ = mouse.pointer(terminal, touch(PRESS, 25, 5), at)
    _ = mouse.pointer(terminal, touch(MOVE, 25, 9), at)
    assert_equal(first_row(terminal), "line 26")
    _ = mouse.pointer(terminal, touch(MOVE, 25, 65), at)
    sleep(0.06)
    _ = mouse.pointer(terminal, touch(RELEASE, 25, 65), at)
    _ = settle(mouse, terminal, at)
    assert_equal(first_row(terminal), "line 23")
    _ = mouse.pointer(terminal, touch(PRESS, 5, 5), at)
    sleep(0.6)
    _ = mouse.pointer(terminal, touch(MOVE, 14, 5), at)
    _ = mouse.pointer(terminal, touch(MOVE, 38, 5), at)
    _ = mouse.pointer(terminal, touch(RELEASE, 38, 5), at)
    assert_equal(top(terminal)[3].bg, SELECTED)
    _ = mouse.pointer(terminal, touch(PRESS, 105, 5), at)  # A tap takes the selection away.
    _ = mouse.pointer(terminal, touch(RELEASE, 105, 5), at)
    assert_equal(top(terminal)[3].bg, 0)

    # A slow drag along a row selects nothing and scrolls nothing, on either screen, also where its first move comes late.
    for screen in [at, phone]:
        for first in [18, 70]:  # The second is more than three rows away.
            _ = top(terminal)
            _ = mouse.pointer(terminal, touch(PRESS, 5, 5), screen)
            if first == 70:
                sleep(0.6)
            _ = mouse.pointer(terminal, touch(MOVE, first, 5), screen)
            if first == 18:
                sleep(0.6)
            _ = mouse.pointer(terminal, touch(MOVE, 80, 5), screen)
            _ = mouse.pointer(terminal, touch(RELEASE, 80, 5), screen)
            assert_equal(len(top(terminal)), 0)  # Nothing to draw again.
            assert_equal(mouse.selecting, False)
    terminal.bottom()

    # Between two rows: a touchpad's pixels are followed one to one, the row below the viewport comes with the frame, the cursor on it
    # where it is; nothing changed is no frame; the ends hold; output leaves the view where it is, and the newest is a whole row's.
    _ = first_row(terminal)
    mouse.scroll(Record.of(SCROLL, 0, 0, -7000), at)
    _ = settle(mouse, terminal, at)
    assert_equal(terminal.offset, 13)
    var under = between(terminal)
    assert_equal(under[0], "")  # The prompt's row, still empty.
    assert_equal(under[1], 5)
    assert_equal(first_row(terminal), "")  # Nothing changed since.
    mouse.scroll(Record.of(SCROLL, 0, 0, -20000), at)
    _ = settle(mouse, terminal, at)
    assert_equal(terminal.offset, 13)
    under = between(terminal)
    assert_equal(under[0], "line 29")
    assert_equal(under[1], -1)
    var there = Geometry(200, 100, 10, 20, 20, 5, False, 1000, terminal.offset)
    # A selection there: in the row under the finger, on the row below the viewport too, and gone with a tap.
    for y in [30, 95]:
        _ = mouse.pointer(terminal, touch(PRESS, 5, y), there)
        sleep(0.6)
        for x in [14, 38]:
            _ = mouse.pointer(terminal, touch(MOVE, x, y), there)
        _ = mouse.pointer(terminal, touch(RELEASE, 38, y), there)
        assert_equal(selected(terminal), (y + 13) // 20)
    _ = mouse.pointer(terminal, touch(PRESS, 105, 5), there)
    _ = mouse.pointer(terminal, touch(RELEASE, 105, 5), there)
    assert_equal(selected(terminal), -1)
    terminal.write("more\r\n".as_bytes())
    assert_equal(terminal.offset, 13)
    assert_equal(first_row(terminal), "line 24")
    mouse.scroll(Record.of(SCROLL, 0, 0, 900000), at)
    _ = settle(mouse, terminal, at)
    assert_equal(terminal.offset, 0)
    assert_equal(first_row(terminal), "line 27")
    # A finger that lifts in motion lets it run out, to the oldest row at most; the next touch stops it, and is no tap.
    _ = mouse.pointer(terminal, touch(PRESS, 25, 5), at)
    for y in [25, 45, 65]:
        sleep(0.008)
        _ = mouse.pointer(terminal, touch(MOVE, 25, y), at)
    _ = mouse.pointer(terminal, touch(RELEASE, 25, 65), at)
    _ = mouse.advance(terminal, at)
    var lifted = terminal.place()[0]
    sleep(0.02)
    _ = mouse.advance(terminal, at)
    assert_equal(mouse.view.moving(), True)
    _ = mouse.pointer(terminal, touch(PRESS, 25, 5), at)
    assert_equal(mouse.view.moving(), False)
    _ = mouse.pointer(terminal, touch(RELEASE, 25, 5), at)
    assert_equal(terminal.place()[0] < lifted, True)
    assert_equal(terminal.place()[0] > 0, True)
    terminal.bottom()

    terminal.write("\x1b[?2004h".as_bytes())  # Bracketed paste.
    terminal.paste("hi".as_bytes())
    var reply = List[UInt8](length=32, fill=0)
    var length = external_call["read", Int](pipe[0], reply.unsafe_ptr(), 32)
    assert_equal(String(unsafe_from_utf8=Span(reply)[:length]), "\x1b[200~hi\x1b[201~")
    print("terminal mouse: checks passed")
