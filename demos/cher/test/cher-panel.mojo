"""The keys panel for fingers (titles.mojo) on a screen whose height changes under it, as the page's own buttons do to
it after a visitor's first finger: every word inside its tile, every tile on the screen, a finger on a word that tile's.
With text.c linked: mojo build ... -Xlinker text.o -Xlinker -lm."""

from std.ffi import external_call
from std.testing import assert_equal, assert_false, assert_true

from aretha import Rect
from desk import Desk
from tina import Record
from titles import tile_at, touch_panel

comptime WIDTH = 780


def words_outside(mut desk: Desk, height: Int) raises -> Int:
    """The panel's bright pixels that are in no tile, its edge line apart; each tile's own words are there."""
    _ = desk.draw()
    var screen = List[UInt32](length=WIDTH * height, fill=0)
    desk.compositor.read(Rect(0, 0, WIDTH, height), screen.unsafe_ptr(), WIDTH)
    var outside = 0
    var inside = List[Int](length=len(desk.panel_tiles), fill=0)
    var edge = desk.panel_edge()
    for y in range(edge.y + edge.height, height):
        for x in range(WIDTH):
            if screen[y * WIDTH + x] >> 8 & 0xFF > 0x90:  # The words' green, light or in the accent.
                var at = tile_at(desk, x, y)
                if at < 0:
                    outside += 1
                else:
                    inside[at] += 1
    for count in inside:
        assert_true(count > 20 or outside > 0)
    return outside


def main() raises:
    assert_equal(external_call["text_open", Int32](), 0)
    var desk = Desk(WIDTH, 1688, files=False)
    desk.route(Record.of_resize(WIDTH, 1688, 2000))
    var tiles: List[Tuple[String, String, String]] = [("a", "space", "find and open"), ("b", "t", "terminal"), ("c", "o", "files"),
        ("d", "q", "close window"), ("e", "w", "+workspaces"), ("f", "b", "back")]
    touch_panel(desk, tiles, True, 15)
    assert_equal(len(desk.panel_tiles), len(tiles))
    assert_false(desk.panel_moved())
    assert_equal(words_outside(desk, 1688), 0)
    for height in [1632, 1100, 1688]:
        desk.route(Record.of_resize(WIDTH, height, 2000))
        assert_true(desk.panel_moved())
        assert_true(words_outside(desk, height) > 0)
        touch_panel(desk, tiles, True, 15)
        assert_false(desk.panel_moved())
        assert_equal(words_outside(desk, height), 0)
        for tile in desk.panel_tiles:
            assert_true(tile.y >= 0 and tile.y + tile.height <= height)
    print("cher panel: checks passed")
