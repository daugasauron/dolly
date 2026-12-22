"""The terminal's screen in libghostty-vt (ghostty/vt.h): the screen's state, fed the program's output, and
its render state, whose dirty rows are read into `Cell`s for the painting (paint.mojo).

libghostty-vt's replies to the program (a cursor report, say) go to the pty through its write
callback. The render state says which rows changed since it was last cleaned; each frame reads
those, the cursor, and cleans it.
"""

from std.ffi import external_call
from std.memory import OpaquePointer

from paint import BLOCK, BOLD, ITALIC, STRIKETHROUGH, TAIL, UNDERLINE, WIDE, Cell, Cursor

# The data keys this reads (render.h, screen.h) and the options it sets (terminal.h).
comptime _STATE_DIRTY: Int32 = 3
comptime _STATE_ROW_ITERATOR: Int32 = 4
comptime _STATE_CURSOR_STYLE: Int32 = 10
comptime _STATE_CURSOR_VISIBLE: Int32 = 11
comptime _STATE_CURSOR_IN_VIEW: Int32 = 14
comptime _STATE_CURSOR_X: Int32 = 15
comptime _STATE_CURSOR_Y: Int32 = 16
comptime _ROW_CELLS: Int32 = 3
comptime _CELL_RAW: Int32 = 1
comptime _CELL_STYLE: Int32 = 2
comptime _CELL_GRAPHEMES: Int32 = 4
comptime _CELL_BACKGROUND: Int32 = 5
comptime _CELL_FOREGROUND: Int32 = 6
comptime _CELL_SELECTED: Int32 = 7
comptime _CELL_WIDE: Int32 = 3
comptime _OPT_USERDATA: Int32 = 1
comptime _OPT_WRITE_PTY: Int32 = 2
comptime _OPT_FOREGROUND: Int32 = 12
comptime _OPT_BACKGROUND: Int32 = 13
comptime _OPT_CURSOR: Int32 = 14
comptime _OPT_PALETTE: Int32 = 15
comptime _OPT_SCROLLBACK_BYTES: Int32 = 28
comptime _OPT_MODE: Int32 = 35
comptime _DATA_TITLE: Int32 = 12
comptime _DATA_MODE: Int32 = 37
# Synchronized output, DEC private mode 2026: GhosttyTerminalModeConfig is the mode (a uint16, ANSI in its
# top bit) and its value (a bool).
comptime _SYNCHRONIZED_OUTPUT: UInt16 = 2026
comptime TITLE_LENGTH = 100
comptime SCROLLBACK = 16 << 20  # Bytes of the screen's history, as the kernel's terminal keeps.
# GhosttyStyle's flags, a uint16 at offset 12 of its 16 bytes.
comptime _BOLD: UInt16 = 1 << 0
comptime _ITALIC: UInt16 = 1 << 1
comptime _FAINT: UInt16 = 1 << 2
comptime _INVERSE: UInt16 = 1 << 4
comptime _INVISIBLE: UInt16 = 1 << 5
comptime _STRIKE: UInt16 = 1 << 6
comptime _UNDERLINE_STYLE: UInt16 = 0x7 << 8


def _rgba(colour: List[UInt8]) -> UInt32:
    """GhosttyColorRgb's three bytes as an RGBA word, red in the low byte."""
    return UInt32(0xFF000000) | UInt32(colour[2]) << 16 | UInt32(colour[1]) << 8 | UInt32(colour[0])


def _rgb(colour: UInt32) -> List[UInt8]:
    """An RGBA word as GhosttyColorRgb's three bytes."""
    return [UInt8(colour & 0xFF), UInt8((colour >> 8) & 0xFF), UInt8((colour >> 16) & 0xFF)]


def _faint(colour: UInt32, background: UInt32) -> UInt32:
    """Halfway to the background, as display.c draws faint text."""
    var mixed = UInt32(0xFF000000)
    for shift in [0, 8, 16]:
        mixed |= (((colour >> UInt32(shift)) & 0xFF) + ((background >> UInt32(shift)) & 0xFF)) // 2 << UInt32(shift)
    return mixed


def _reply(terminal: Int, userdata: Int, data: ImmPointer[UInt8, ImmUntrackedOrigin], length: Int) abi("C"):
    """libghostty-vt's answer to the program, to the pty whose descriptor is the userdata."""
    external_call["terminal_send", NoneType](Int32(userdata), data, length)


def _address[T: TrivialRegisterPassable](function: T) -> Int:
    """A C function's address, as libghostty-vt's options take it (the stdlib's own cast for
    CPython's function slots)."""
    var pointer: OpaquePointer[MutUntrackedOrigin] = {
        _mlir_value = __mlir_op.`pop.pointer.bitcast`[_type = OpaquePointer[MutUntrackedOrigin]._mlir_type](function)
    }
    return Int(pointer)


struct Terminal(Movable):
    """libghostty-vt's terminal and render state, with the iterators the frames reuse."""

    var handle: Int  # GhosttyTerminal.
    var state: Int  # GhosttyRenderState.
    var rows: Int  # GhosttyRenderStateRowIterator.
    var cells: Int  # GhosttyRenderStateRowCells.

    def __init__(out self, columns: Int, rows: Int, pty: Int32) raises:
        var handles = List[Int](length=4, fill=0)
        if (
            external_call["ghostty_terminal_new", Int32](0, handles.unsafe_ptr(), UInt16(columns), UInt16(rows)) != 0
            or external_call["ghostty_render_state_new", Int32](0, handles.unsafe_ptr().unsafe_offset(1)) != 0
            or external_call["ghostty_render_state_row_iterator_new", Int32](0, handles.unsafe_ptr().unsafe_offset(2)) != 0
            or external_call["ghostty_render_state_row_cells_new", Int32](0, handles.unsafe_ptr().unsafe_offset(3)) != 0
        ):
            raise Error("terminal: libghostty-vt's terminal")
        self.handle = handles[0]
        self.state = handles[1]
        self.rows = handles[2]
        self.cells = handles[3]
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_USERDATA, Int(pty))
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_WRITE_PTY, _address(_reply))
        var scrollback = SCROLLBACK
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_SCROLLBACK_BYTES, Int(Pointer(to=scrollback)))
        _ = scrollback  # Its address went as an integer.

    def __deinit__(deinit self):
        external_call["ghostty_render_state_row_cells_free", NoneType](self.cells)
        external_call["ghostty_render_state_row_iterator_free", NoneType](self.rows)
        external_call["ghostty_render_state_free", NoneType](self.state)
        external_call["ghostty_terminal_free", NoneType](self.handle)

    def colours(self, background: UInt32, foreground: UInt32, cursor: UInt32, named: List[UInt32]):
        """The terminal's colours, RGBA words: its defaults, and the 16 programs name; the other 240
        are libghostty-vt's."""
        var palette = List[UInt8](length=256 * 3, fill=0)
        external_call["ghostty_color_palette_default", NoneType](palette.unsafe_ptr())
        for at in range(min(len(named), 16)):
            var rgb = _rgb(named[at])
            for channel in range(3):
                palette[at * 3 + channel] = rgb[channel]
        var fg = _rgb(foreground)
        var bg = _rgb(background)
        var cur = _rgb(cursor)
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_FOREGROUND, Int(fg.unsafe_ptr()))
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_BACKGROUND, Int(bg.unsafe_ptr()))
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_CURSOR, Int(cur.unsafe_ptr()))
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_PALETTE, Int(palette.unsafe_ptr()))
        # Their addresses went as integers: held until libghostty-vt has copied them.
        _ = fg^
        _ = bg^
        _ = cur^
        _ = palette^

    def write(self, bytes: Span[UInt8, _]):
        """The program's output."""
        external_call["ghostty_terminal_vt_write", NoneType](self.handle, bytes.unsafe_ptr(), len(bytes))

    def scroll(self, rows: Int):
        """The viewport `rows` rows toward older output where negative, toward the newest where not."""
        external_call["terminal_scroll", NoneType](self.handle, Int32(0), rows)

    def bottom(self):
        """The viewport on the active screen again."""
        external_call["terminal_scroll", NoneType](self.handle, Int32(1), 0)

    def paste(self, text: Span[UInt8, _]):
        """A user's paste, to the program as its modes ask (bracketed or not)."""
        _ = external_call["terminal_paste", Int32](self.handle, text.unsafe_ptr(), len(text))

    def title(self) -> String:
        """The title the program gave (OSC 0 or 2), its first TITLE_LENGTH characters; empty for none."""
        var string = List[Int](length=2, fill=0)  # GhosttyString: its bytes' address and their count.
        if external_call["ghostty_terminal_get", Int32](self.handle, _DATA_TITLE, string.unsafe_ptr()) != 0 or string[1] == 0:
            return String()
        # SAFETY: the bytes are libghostty-vt's until the terminal's next write; they are copied here.
        var bytes = Span(unsafe_ptr=ImmPointer[UInt8, ImmUntrackedOrigin](unsafe_from_address=string[0]), length=string[1])
        var title = String()
        var count = 0
        for letter in String(from_utf8_lossy=bytes).codepoint_slices():
            if count == TITLE_LENGTH:
                break
            if letter >= " ":  # A line of the window's ctl: no control characters.
                title += String(letter)
                count += 1
        return title^

    def synchronized(self) -> Bool:
        """Whether the program holds the screen (synchronized output, mode 2026): it is mid-update."""
        var config: List[UInt8] = [UInt8(_SYNCHRONIZED_OUTPUT & 0xFF), UInt8(_SYNCHRONIZED_OUTPUT >> 8), 0, 0]
        if external_call["ghostty_terminal_get", Int32](self.handle, _DATA_MODE, config.unsafe_ptr()) != 0:
            return False
        return config[2] != 0

    def release(self):
        """Ends the program's hold (mode 2026 reset), as when it ends the hold itself."""
        var config: List[UInt8] = [UInt8(_SYNCHRONIZED_OUTPUT & 0xFF), UInt8(_SYNCHRONIZED_OUTPUT >> 8), 0, 0]
        _ = external_call["ghostty_terminal_set", Int32](self.handle, _OPT_MODE, Int(config.unsafe_ptr()))

    def resize(self, columns: Int, rows: Int, cell_width: Int, cell_height: Int):
        _ = external_call["ghostty_terminal_resize", Int32](
            self.handle, UInt16(columns), UInt16(rows), UInt32(cell_width), UInt32(cell_height)
        )

    def frame(
        mut self, foreground: UInt32, background: UInt32, cursor_colour: UInt32, mut dirty: List[Int],
        mut lines: List[List[Cell]], mut cursor: Cursor, every: Bool = False,
    ) raises -> Bool:
        """The rows changed since the last frame (`every`: all of them, for a window painted whole,
        whether the terminal counts them changed or not), their cells, and the cursor; False where
        nothing changed. A cursor that only moved (Neovim's past a space it typed, no cell written) is
        a change with no rows. The render state is then clean."""
        _ = external_call["ghostty_render_state_update", Int32](self.state, self.handle)
        var word = Int32(0)
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_DIRTY, Pointer(to=word))
        if word == 0 and not every:
            var now = self.cursor(cursor_colour)
            if now.column == cursor.column and now.row == cursor.row and now.style == cursor.style:
                return False
            cursor = now
            _ = external_call["ghostty_render_state_clean", Int32](self.state)
            return True
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_ROW_ITERATOR, Pointer(to=self.rows))
        var colour = List[UInt8](length=4, fill=0)
        var style = List[UInt8](length=16, fill=0)
        var codepoint = List[UInt32](length=2, fill=0)  # A cell's first two: a letter and its accent.
        var graphemes: List[Int] = [Int(codepoint.unsafe_ptr()), 2, 0]  # GhosttyCodepointBuffer.
        var raw = UInt64(0)
        var y = UInt16(0)
        var row_at = 0  # Each row in viewport order, where every row is read.
        while True:
            if every:
                if not external_call["ghostty_render_state_row_iterator_next", Bool](self.rows):
                    break
                y = UInt16(row_at)
                row_at += 1
            elif not external_call["ghostty_render_state_row_iterator_next_dirty", Bool](self.rows, Pointer(to=y)):
                break
            _ = external_call["ghostty_render_state_row_get", Int32](self.rows, _ROW_CELLS, Pointer(to=self.cells))
            var row = List[Cell]()
            while external_call["ghostty_render_state_row_cells_next", Bool](self.cells):
                var bg = background
                if external_call["ghostty_render_state_row_cells_get", Int32](self.cells, _CELL_BACKGROUND, colour.unsafe_ptr()) == 0:
                    bg = _rgba(colour)
                var fg = foreground
                if external_call["ghostty_render_state_row_cells_get", Int32](self.cells, _CELL_FOREGROUND, colour.unsafe_ptr()) == 0:
                    fg = _rgba(colour)
                _ = external_call["ghostty_render_state_row_cells_get", Int32](self.cells, _CELL_STYLE, style.unsafe_ptr())
                var flags = UInt16(style[12]) | UInt16(style[13]) << 8
                _ = external_call["ghostty_render_state_row_cells_get", Int32](self.cells, _CELL_GRAPHEMES, graphemes.unsafe_ptr())
                _ = external_call["ghostty_render_state_row_cells_get", Int32](self.cells, _CELL_RAW, Pointer(to=raw))
                var wide = Int32(0)
                _ = external_call["ghostty_cell_get", Int32](raw, _CELL_WIDE, Pointer(to=wide))
                if flags & _INVERSE:
                    var swapped = fg
                    fg = bg
                    bg = swapped
                var selected = False
                _ = external_call["ghostty_render_state_row_cells_get", Int32](self.cells, _CELL_SELECTED, Pointer(to=selected))
                if selected:
                    bg = cursor_colour
                    fg = background
                if flags & _FAINT:
                    fg = _faint(fg, bg)
                var marks = UInt8(0)
                if flags & _BOLD:
                    marks |= BOLD
                if flags & _ITALIC:
                    marks |= ITALIC
                if flags & _UNDERLINE_STYLE:
                    marks |= UNDERLINE
                if flags & _STRIKE:
                    marks |= STRIKETHROUGH
                if wide == 1:
                    marks |= WIDE
                elif wide == 2:
                    marks |= TAIL
                var shown = graphemes[2] > 0 and not (flags & _INVISIBLE)
                var text = codepoint[0] if shown else UInt32(0)
                var mark = codepoint[1] if shown and graphemes[2] > 1 else UInt32(0)
                row.append(Cell(text, fg, bg, marks, mark))
            dirty.append(Int(y))
            lines.append(row^)
        cursor = self.cursor(cursor_colour)
        _ = external_call["ghostty_render_state_clean", Int32](self.state)
        return True

    def cursor(self, colour: UInt32) -> Cursor:
        """Where the render state has the cursor: its row -1 where it is hidden or out of view."""
        var shown = False
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_CURSOR_IN_VIEW, Pointer(to=shown))
        var visible = False
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_CURSOR_VISIBLE, Pointer(to=visible))
        var x = UInt16(0)
        var y = UInt16(0)
        var kind = Int32(BLOCK)
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_CURSOR_X, Pointer(to=x))
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_CURSOR_Y, Pointer(to=y))
        _ = external_call["ghostty_render_state_get", Int32](self.state, _STATE_CURSOR_STYLE, Pointer(to=kind))
        return Cursor(Int(x), Int(y) if shown and visible else -1, Int(kind), colour)
