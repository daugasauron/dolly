"""A whitney program's window: drawn with aretha on its CPU or GPU path, shown through /dev/win
(tina's window, contract v0) under whatever manager runs: a desktop's, a phone's or solo.

A frame is the program's draws and its damage (`present`): aretha draws them into the window's
screen, the damaged rows go into the window's frame file, and the manager is told. The program
draws its next frame once the manager says FRAME; its events are tina's records.
"""

from aretha import Compositor, Draw, Rect, merged
from tina import Record, SystemError
from tina import Window as TinaWindow


struct Window(Movable):
    var window: TinaWindow
    var compositor: Compositor  # The window's pixels as aretha draws them, on the GPU or the CPU.
    var rows: List[UInt32]  # Damaged rows on their way to the frame file.
    var moved: List[Rect]  # Rows moved since the last frame: shown with its damage, not drawn.

    def __init__(out self, title: StringSlice, width: Int, height: Int) raises:
        self.window = TinaWindow.open(title, width, height)
        self.compositor = Compositor(width, height)
        self.rows = List[UInt32]()
        self.moved = List[Rect]()

    def width(self) -> Int:
        return self.window.width

    def height(self) -> Int:
        return self.window.height

    def resize(mut self, width: Int, height: Int) raises:
        """The window at another size, black: the next frame's damage is all of it."""
        self.window.resize(width, height)
        self.compositor.resize(width, height)
        self.moved.clear()

    def command(self, line: StringSlice) raises SystemError:
        """A ctl line for the manager: `fill 0|1`, `cursor WORD`, `title TEXT`."""
        self.window.command(line)

    def read(self, mut records: List[Record]) raises SystemError -> Int:
        """The window's records that came, appended; their count."""
        return self.window.read(records)

    def descriptor(self) -> Int32:
        """The events file's, to poll."""
        return self.window.events.fd

    def move(mut self, top: Int, rows: Int, to: Int) raises:
        """The window's rows from `top`, `rows` of them, moved to start at `to` (a scroll), shown with
        the next frame: rows that only move are not drawn again."""
        self.compositor.move(top, rows, to)
        self.moved.append(Rect(0, to, self.window.width, rows))

    def present(mut self, draws: List[Draw], damage: List[Rect]) raises:
        """The draws over the damage, shown: drawn, their rows and those moved in the frame file, the
        damage said."""
        self.compositor.draw(draws, damage)
        var width = self.window.width
        var shown = damage.copy()
        shown += self.moved^
        self.moved = List[Rect]()
        for rect in merged(shown):
            var area = Rect(0, max(rect.y, 0), width, min(rect.y + rect.height, self.window.height) - max(rect.y, 0))
            if area.height <= 0:
                continue
            self.rows.resize(area.height * width, 0)
            self.compositor.read(area, self.rows.unsafe_ptr(), width)
            self.window.write_rows(area.y, area.height, Span(self.rows))
            self.window.damage(0, area.y, width, area.height)
