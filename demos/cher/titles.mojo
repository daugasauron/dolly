"""Window titles drawn into a desk's title bars, and its keys panel's lines, with text.c's glyphs
(stb_truetype), linked in by the program: cher's and nest's."""

from std.ffi import external_call

from desk import BORDER, PANEL_LINE, TITLE, Desk


def relabel(mut desk: Desk, index: Int, font: Bool) raises:
    """The window's title glyphs as coverage over its bar: 14 pixels tall, 8 in from the left."""
    ref w = desk.windows[index]
    var width = w.width + 2 * BORDER
    var glyphs = List[UInt8](length=width * TITLE, fill=0)
    if font:
        var title = w.title + "\0"  # A C string.
        external_call["text_coverage", NoneType](
            glyphs.unsafe_ptr(), UInt32(width), UInt32(TITLE), Int32(8), Int32(4), Float32(14), title.unsafe_ptr()
        )
    desk.compositor.write_mask(w.title_mask, glyphs.unsafe_ptr().as_imm())
    w.relabel = False
    desk.touch(index)


def panel(mut desk: Desk, lines: List[String], font: Bool) raises:
    """The keys panel shown with a line each, 14 pixels tall, in columns of the screen's width."""
    desk.show_panel(min(len(lines), 8))
    if desk.panel < 0:
        return
    var width = desk.width
    var glyphs = List[UInt8](length=width * desk.panel_height, fill=0)
    if font:
        var columns = (len(lines) + 7) // 8
        for i in range(len(lines)):
            var line = lines[i] + "\0"  # A C string.
            var x = 12 + i // 8 * (width // columns)
            external_call["text_coverage", NoneType](
                glyphs.unsafe_ptr(), UInt32(width), UInt32(desk.panel_height), Int32(x), Int32(8 + i % 8 * PANEL_LINE), Float32(14), line.unsafe_ptr()
            )
    desk.compositor.write_mask(desk.panel, glyphs.unsafe_ptr().as_imm())
