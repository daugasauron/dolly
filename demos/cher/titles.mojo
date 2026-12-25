"""Window titles drawn into a desk's title bars, and its keys panel's lines, with text.c's glyphs
(stb_truetype), linked in by the program: cher's and nest's."""

from std.ffi import external_call

from aretha import Rect
from desk import Desk

comptime TILE_WIDTH = 200  # The touch panel's tiles at least so wide, as many to a row as fit, in CSS pixels.
comptime TILE_GAP = 8


def relabel(mut desk: Desk, index: Int, font: Bool) raises:
    """The window's title glyphs as coverage over its bar: 13 CSS pixels tall, 8 in from the left."""
    var size = desk.css(13)
    var height = desk.title
    var left = desk.css(8)
    ref w = desk.windows[index]
    var width = w.width + 2 * desk.border
    var glyphs = List[UInt8](length=width * height, fill=0)
    if font:
        var title = w.title + "\0"  # A C string.
        external_call["text_coverage", NoneType](
            glyphs.unsafe_ptr(), UInt32(width), UInt32(height), Int32(left), Int32((height - size) // 2), Float32(size), title.unsafe_ptr()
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


def ground(mut desk: Desk, said: String, font: Bool) raises:
    """The line on an empty workspace, 18 CSS pixels tall; none for "", or without a font."""
    var shown = String(desk.width, " by ", desk.height, " ", said)
    if shown == desk.ground_said:
        return
    if not said or not font:
        desk.show_ground(shown, 0, 0)
        return
    var size = desk.css(18)
    # A phone's screen may be narrower than the line: smaller then.
    size = min(size, size * (desk.width - desk.css(24)) // max(text_width(said, size), 1))
    var width = text_width(said, size) + 2
    var height = size * 3 // 2
    desk.show_ground(shown, width, height)
    var glyphs = List[UInt8](length=width * height, fill=0)
    write(glyphs, width, height, 0, (height - size) // 2, size, said)
    desk.compositor.write_mask(desk.ground, glyphs.unsafe_ptr().as_imm())


def panel(mut desk: Desk, lines: List[Tuple[String, String]], font: Bool, text: Int) raises:
    """The keys panel with a line for each key that may follow, its text TEXT CSS pixels tall: the key in
    the accent, then what it does. A column on the right or left as wide as its widest line, else a
    band across the screen in columns of eight lines; none for no lines."""
    desk.panel_touch = False
    desk.panel_tiles.clear()
    if len(lines) == 0 or not font:
        desk.show_panel(0, 0)
        return
    var size = desk.css(text)
    var pad = desk.css(16)
    var line_height = size * 3 // 2
    var gap = size
    var area = desk.area()
    var band = desk.panel_side == "top" or desk.panel_side == "bottom"
    var rows = min(len(lines), 8) if band else len(lines)
    # Each column's left edge, and its descriptions'; the last left edge is the panel's right one.
    var lefts: List[Int] = [pad]
    var middles = List[Int]()
    for first in range(0, len(lines), rows):
        var keys_width = 0
        var widest = 0
        for i in range(first, min(first + rows, len(lines))):
            keys_width = max(keys_width, text_width(lines[i][0], size))
            widest = max(widest, text_width(lines[i][1], size))
        middles.append(lefts[len(lefts) - 1] + keys_width + gap)
        lefts.append(middles[len(middles) - 1] + widest + (3 * gap if band else pad))
    var height = min(rows * line_height + pad, area.height)
    desk.show_panel(lefts[1] if not band else area.width, height)
    var panel_area = desk.panel_area()
    var keys = List[UInt8](length=panel_area.width * panel_area.height, fill=0)
    var texts = List[UInt8](length=panel_area.width * panel_area.height, fill=0)
    for i in range(len(lines)):
        var top = pad // 2 + (i % rows) * line_height
        write(keys, panel_area.width, panel_area.height, lefts[i // rows], top, size, lines[i][0])
        write(texts, panel_area.width, panel_area.height, middles[i // rows], top, size, lines[i][1])
    desk.compositor.write_mask(desk.panel_keys, keys.unsafe_ptr().as_imm())
    desk.compositor.write_mask(desk.panel, texts.unsafe_ptr().as_imm())


def tile_rects(desk: Desk, count: Int, size: Int) -> List[Rect]:
    """The touch panel's tiles in a band at the bottom of the screen beside the bar: as many to a
    row as are TILE_WIDTH CSS pixels wide (two at least), each three lines of SIZE tall, a thumb's."""
    var area = desk.area()
    var gap = desk.css(TILE_GAP)
    var columns = max(2, area.width // desk.css(TILE_WIDTH))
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
    var pixels = desk.css(size)
    if len(tiles) == 0 or not font:
        desk.panel_touch = False
        desk.show_panel(0, 0)
        return
    desk.panel_touch = True
    var rects = tile_rects(desk, len(tiles), pixels)
    var area = desk.area()
    desk.show_panel(area.width, area.y + area.height - rects[0].y + desk.css(TILE_GAP))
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
