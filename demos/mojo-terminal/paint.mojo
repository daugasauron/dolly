"""The terminal's painting: a screen's dirty rows of cells as whitney draws, with their damage.

libghostty-vt's render state says which rows changed, and each cell's text, colours and style
(`ghostty.mojo` reads them into `Cell`s). Each dirty row is painted again whole:
- the row in the default background;
- runs of cells sharing another background, a fill each;
- each cell's text from the glyph atlas;
- underlines and strikethroughs;
- the cursor over its cell.
The damage is the dirty rows, and the cursor's row before and after it moved.
"""

from aretha import Compositor, Draw, Rect
from whitney import Atlas, DrawList

comptime UNDERLINE: UInt8 = 1
comptime STRIKETHROUGH: UInt8 = 2
comptime WIDE: UInt8 = 4  # The cell's text spans it and the next.
comptime TAIL: UInt8 = 8  # The second half of a wide cell: nothing of its own.
comptime BOLD: UInt8 = 16  # With ITALIC, the cell's face as whitney numbers them: flags >> 4.
comptime ITALIC: UInt8 = 32

comptime BAR = 0  # libghostty-vt's cursor styles (GhosttyCursorStyle).
comptime BLOCK = 1
comptime UNDER = 2
comptime HOLLOW = 3


struct Cell(Copyable, Movable, TrivialRegisterPassable):
    """A cell as it is drawn: inverse, faint and selection already applied to its colours."""

    var text: UInt32  # Its codepoint, or 0 for none.
    var fg: UInt32  # RGBA words, red in the low byte.
    var bg: UInt32
    var flags: UInt8
    var mark: UInt32  # Its grapheme's second codepoint (a combining accent), or 0.

    def __init__(out self, text: UInt32, fg: UInt32, bg: UInt32, flags: UInt8, mark: UInt32 = 0):
        self.text = text
        self.fg = fg
        self.bg = bg
        self.flags = flags
        self.mark = mark


@fieldwise_init
struct Cursor(Copyable, Movable, TrivialRegisterPassable):
    var column: Int
    var row: Int  # -1 when it is not shown.
    var style: Int
    var colour: UInt32


struct Painter(Movable):
    """The terminal's cells, rows and cursor as draws: a cell is the font's advance wide and a line high."""

    var atlas: Atlas
    var cell_width: Int
    var cell_height: Int
    var margin: Int  # Left of the first cell, half of one: letters against a window's edge read badly.
    var baseline: Int  # From a row's top.
    var background: UInt32
    var offset: Int  # Pixels of the first row above the window.

    def __init__(out self, var atlas: Atlas, mut compositor: Compositor, background: UInt32) raises:
        self.atlas = atlas^
        self.cell_width = 0
        self.cell_height = 0
        self.margin = 0
        self.baseline = 0
        self.background = background
        self.offset = 0
        self.measure(compositor)

    def measure(mut self, mut compositor: Compositor) raises:
        """The cells at the atlas's size, after it changed."""
        var m = self.atlas.glyph(compositor, ord("M"))
        self.cell_width = (m.advance + 32) // 64
        self.margin = self.cell_width // 2
        self.cell_height = self.atlas.font.line_height()
        self.baseline = self.atlas.font.ascent

    def top(self, row: Int) -> Int:
        return row * self.cell_height - self.offset

    def row_rect(self, row: Int, columns: Int) -> Rect:
        return Rect(0, self.top(row), self.margin + columns * self.cell_width, self.cell_height)

    def row(mut self, mut compositor: Compositor, row: Int, cells: List[Cell], mut list: DrawList) raises:
        """The row painted whole, its background first."""
        var top = self.top(row)
        list.rect(self.row_rect(row, len(cells)), self.background)
        var column = 0
        while column < len(cells):
            var run = column
            while run + 1 < len(cells) and cells[run + 1].bg == cells[column].bg:
                run += 1
            if cells[column].bg != self.background:
                list.rect(Rect(self.margin + column * self.cell_width, top, (run - column + 1) * self.cell_width, self.cell_height), cells[column].bg)
            column = run + 1
        for at in range(len(cells)):
            ref cell = cells[at]
            if cell.flags & TAIL:
                continue
            var left = self.margin + at * self.cell_width
            var span = self.cell_width * (2 if cell.flags & WIDE else 1)
            self.text(compositor, cell, left, top, span, cell.fg, list)
            if cell.flags & UNDERLINE:
                list.rect(Rect(left, top + self.cell_height - 2, span, 1), cell.fg)
            if cell.flags & STRIKETHROUGH:
                list.rect(Rect(left, top + self.cell_height // 2, span, 1), cell.fg)

    def text(mut self, mut compositor: Compositor, cell: Cell, left: Int, top: Int, span: Int, colour: UInt32, mut list: DrawList) raises:
        """The cell's text and its mark in the colour, each glyph centred in the cell's span (a
        fallback font's glyph, a combining accent over its letter)."""
        for codepoint in [cell.text, cell.mark]:
            if codepoint <= 32:
                continue
            var glyph = self.atlas.glyph(compositor, Int(codepoint), Int(cell.flags >> 4))
            if glyph.width > 0 and glyph.height > 0:
                var origin = left + (span - (glyph.advance + 32) // 64) // 2
                list.add(Draw.mask(
                    Rect(origin + glyph.left, top + self.baseline + glyph.top, glyph.width, glyph.height),
                    self.atlas.mask, colour, glyph.x, glyph.y,
                ))

    def cursor(mut self, mut compositor: Compositor, cursor: Cursor, cell: Cell, mut list: DrawList) raises:
        """The cursor over its cell, after the cell's row; a block shows the cell's text in the background colour."""
        if cursor.row < 0:
            return
        var cell_rect = Rect(self.margin + cursor.column * self.cell_width, self.top(cursor.row), self.cell_width, self.cell_height)
        if cursor.style == BLOCK:
            list.rect(cell_rect, cursor.colour)
            self.text(compositor, cell, cell_rect.x, cell_rect.y, self.cell_width, self.background, list)
        elif cursor.style == BAR:
            list.rect(Rect(cell_rect.x, cell_rect.y, 2, cell_rect.height), cursor.colour)
        elif cursor.style == UNDER:
            list.rect(Rect(cell_rect.x, cell_rect.y + cell_rect.height - 2, cell_rect.width, 2), cursor.colour)
        else:
            list.rect(Rect(cell_rect.x, cell_rect.y, cell_rect.width, 1), cursor.colour)
            list.rect(Rect(cell_rect.x, cell_rect.y + cell_rect.height - 1, cell_rect.width, 1), cursor.colour)
            list.rect(Rect(cell_rect.x, cell_rect.y, 1, cell_rect.height), cursor.colour)
            list.rect(Rect(cell_rect.x + cell_rect.width - 1, cell_rect.y, 1, cell_rect.height), cursor.colour)


def same(a: List[Cell], b: List[Cell]) -> Bool:
    """Whether two rows are drawn the same."""
    if len(a) != len(b):
        return False
    for at in range(len(a)):
        if a[at].text != b[at].text or a[at].fg != b[at].fg or a[at].bg != b[at].bg or a[at].flags != b[at].flags or a[at].mark != b[at].mark:
            return False
    return True


def scrolled(painted: List[List[Cell]], now: List[List[Cell]], rows: Int) -> Int:
    """How many rows up a screen of so many moved since it was painted (a scroll): the move under which more
    rows are as painted than in place; 0 for none."""
    var best = 0
    var matched = 0
    for row in range(rows):
        if same(now[row], painted[row]):
            matched += 1
    if matched == rows:
        return 0
    for up in range(1, rows):
        if rows - up <= matched:
            break  # No move can match more rows than are left.
        var count = 0
        for row in range(rows - up):
            if same(now[row], painted[row + up]):
                count += 1
        if count > matched:
            best = up
            matched = count
    return best
