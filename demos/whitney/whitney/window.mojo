"""A whitney program's window: drawn with aretha on tina's device, shown through /dev/win (tina's
window, contract v0) under whatever manager runs: a desktop's, a phone's or solo.

A frame is the program's draws and its damage (`present`): aretha draws them into the window's
screen, which tina shows as the window's pixels, and the manager is told. The program draws its
next frame once the manager says FRAME; its events are tina's records.
"""

from aretha import Compositor, Draw, Rect, Triangle, merged
from tina import Record, SystemError, read_records
from tina import Window as TinaWindow
from tina.shown import InWindow


struct Window(Movable):
    var window: TinaWindow
    var compositor: Compositor  # The window's pixels as aretha draws them.
    var moved: List[Rect]  # Rows moved since the last frame: shown with its damage, not drawn.
    var given: InWindow  # What of it the manager was given.

    def __init__(out self, title: StringSlice, width: Int, height: Int) raises:
        self.window = TinaWindow.open(title, width, height)
        self.compositor = Compositor(width, height)
        self.moved = List[Rect]()
        self.given = InWindow()

    def width(self) -> Int:
        return self.window.width

    def height(self) -> Int:
        return self.window.height

    def resize(mut self, width: Int, height: Int) raises:
        """The window at another size, black: the next frame's damage is all of it. At its own size,
        nothing: the kernel would blacken it and end a manager's scanout of it."""
        if width == self.window.width and height == self.window.height:
            return
        self.given.resize(self.window, self.compositor.device, width, height)
        self.compositor.resize(width, height)
        self.moved.clear()

    def command(self, line: StringSlice) raises SystemError:
        """A ctl line for the manager: `fill 0|1`, `cursor WORD`, `title TEXT`."""
        self.window.command(line)

    def read(self, mut records: List[Record]) raises SystemError -> Int:
        """The window's records that came, appended; their count."""
        return self.window.read(records)

    def read_contacts(self, mut records: List[Record]) raises SystemError -> Int:
        """The same with every finger: a further one's records have its own contact and are not PRIMARY."""
        return read_records(self.window.events, records)

    def descriptor(self) -> Int32:
        """The events file's, to poll."""
        return self.window.events.fd

    def move(mut self, top: Int, rows: Int, to: Int) raises:
        """The window's rows from `top`, `rows` of them, moved to start at `to` (a scroll), shown with
        the next frame: rows that only move are not drawn again."""
        self.compositor.move(top, rows, to)
        self.moved.append(Rect(0, to, self.window.width, rows))

    def present(mut self, draws: List[Draw], damage: List[Rect], triangles: List[Triangle] = List[Triangle]()) raises:
        """The draws over the damage, shown: drawn, their rows and those moved in the frame file, the
        damage said."""
        self.compositor.draw(draws, damage, triangles)
        var shown = damage.copy()
        shown += self.moved^
        self.moved = List[Rect]()
        self.given.show(self.window, self.compositor.device, self.compositor.screen, shown)
