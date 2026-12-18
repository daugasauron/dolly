"""Window titles drawn into a desk's title bars, and its keys panel's lines, with text.c's glyphs
(stb_truetype), linked in by the program: cher's and nest's."""

from std.ffi import external_call

from aretha import Rect
from desk import BORDER, TITLE, Desk

comptime TILE_WIDTH = 200  # The touch panel's tiles at least so wide, as many to a row as fit, in CSS pixels.
comptime TILE_GAP = 8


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


def text_width(text: String, size: Int) -> Int:
    var line = text + "\0"  # A C string.
    return Int(external_call["text_width", Int32](Float32(size), line.unsafe_ptr()))


def write(mut coverage: List[UInt8], width: Int, height: Int, x: Int, y: Int, size: Int, text: String):
    var line = text + "\0"
    external_call["text_coverage", NoneType](
        coverage.unsafe_ptr(), UInt32(width), UInt32(height), Int32(x), Int32(y), Float32(size), line.unsafe_ptr()
    )


def panel(mut desk: Desk, lines: List[Tuple[String, String]], font: Bool, size: Int) raises:
    """The keys panel with a line for each key that may follow, its text SIZE pixels tall: the key in
    the accent, then what it does. A column on the right or left as wide as its widest line, else a
    band across the screen in columns of eight lines; none for no lines."""
    desk.panel_touch = False
    desk.panel_tiles.clear()
    if len(lines) == 0 or not font:
        desk.show_panel(0, 0)
        return
    var line_height = size * 3 // 2
    var keys_width = 0
    var widest = 0
    for line in lines:
        keys_width = max(keys_width, text_width(line[0], size))
        widest = max(widest, text_width(line[1], size))
    var gap = size
    var column = 16 + keys_width + gap + widest + 16
    var area = desk.area()
    var band = desk.panel_side == "top" or desk.panel_side == "bottom"
    var rows = min(len(lines), 8) if band else len(lines)
    var height = min(rows * line_height + 16, area.height)
    desk.show_panel(column if not band else area.width, height)
    var panel_area = desk.panel_area()
    var keys = List[UInt8](length=panel_area.width * panel_area.height, fill=0)
    var texts = List[UInt8](length=panel_area.width * panel_area.height, fill=0)
    var columns = (len(lines) + rows - 1) // rows
    for i in range(len(lines)):
        var left = 16 + (i // rows) * (panel_area.width // columns if band else 0)
        var top = 8 + (i % rows) * line_height
        write(keys, panel_area.width, panel_area.height, left, top, size, lines[i][0])
        write(texts, panel_area.width, panel_area.height, left + keys_width + gap, top, size, lines[i][1])
    desk.compositor.write_mask(desk.panel_keys, keys.unsafe_ptr().as_imm())
    desk.compositor.write_mask(desk.panel, texts.unsafe_ptr().as_imm())


def css(desk: Desk, pixels: Int) -> Int:
    """CSS pixels as the screen's: a phone's are two or three of them (the page's scale)."""
    return pixels * (Int(desk.scale) if desk.scale > 0 else 1000) // 1000


def tile_rects(desk: Desk, count: Int, size: Int) -> List[Rect]:
    """The touch panel's tiles in a band at the bottom of the screen beside the bar: as many to a
    row as are TILE_WIDTH CSS pixels wide (two at least), each three lines of SIZE tall, a thumb's."""
    var area = desk.area()
    var gap = css(desk, TILE_GAP)
    var columns = max(2, area.width // css(desk, TILE_WIDTH))
    var rows = (count + columns - 1) // columns
    var height = size * 3
    var width = (area.width - gap) // columns - gap
    var top = area.y + area.height - rows * (height + gap) - gap
    var rects = List[Rect]()
    for i in range(count):
        var x = area.x + gap + (i % columns) * (width + gap)
        rects.append(Rect(x, top + gap + (i // columns) * (height + gap), width, height))
    return rects^


def tile_at(desk: Desk, x: Int, y: Int) -> Int:
    """The touch panel's tile under the point, or -1."""
    for i in range(len(desk.panel_tiles)):
        ref tile = desk.panel_tiles[i]
        if x >= tile.x and x < tile.x + tile.width and y >= tile.y and y < tile.y + tile.height:
            return i
    return -1


def touch_panel(mut desk: Desk, tiles: List[Tuple[String, String, String]], font: Bool, size: Int) raises:
    """The keys panel for fingers: a tile for each key that may follow (bindings.tiles), its key in
    the accent, then what it does, in a band at the bottom, SIZE CSS pixels tall; none for no tiles."""
    desk.panel_tiles.clear()
    var pixels = css(desk, size)
    if len(tiles) == 0 or not font:
        desk.panel_touch = False
        desk.show_panel(0, 0)
        return
    desk.panel_touch = True
    var rects = tile_rects(desk, len(tiles), pixels)
    var area = desk.area()
    desk.show_panel(area.width, area.y + area.height - rects[0].y + css(desk, TILE_GAP))
    var band = desk.panel_area()
    var keys = List[UInt8](length=band.width * band.height, fill=0)
    var texts = List[UInt8](length=band.width * band.height, fill=0)
    for i in range(len(tiles)):
        var left = rects[i].x - band.x + pixels
        var top = rects[i].y - band.y + pixels
        write(keys, band.width, band.height, left, top, pixels, tiles[i][1])
        write(texts, band.width, band.height, left + text_width(tiles[i][1], pixels) + pixels, top, pixels, tiles[i][2])
    desk.compositor.write_mask(desk.panel_keys, keys.unsafe_ptr().as_imm())
    desk.compositor.write_mask(desk.panel, texts.unsafe_ptr().as_imm())
    desk.panel_tiles = rects^
