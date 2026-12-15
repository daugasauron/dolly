"""A whitney program's window: drawn with aretha on its CPU or GPU path, shown through /dev/win
(tina's window, contract v0) under whatever manager runs: a desktop's, a phone's or solo.

A frame is the program's draws and its damage (`present`): aretha draws them into the window's
screen and the manager is told. On the GPU the screen is the window's surface, which the manager
imports, so the pixels stay on the GPU; on the CPU the damaged rows go into the window's frame
file. The program draws its next frame once the manager says FRAME; its events are tina's records.
"""

from aretha import Compositor, Draw, Rect, Triangle, merged
from tina import Record, SystemError
from tina import Window as TinaWindow


struct Window(Movable):
    var window: TinaWindow
    var compositor: Compositor  # The window's pixels as aretha draws them, on the GPU or the CPU.
    var rows: List[UInt32]  # Damaged rows on their way to the frame file.
    var moved: List[Rect]  # Rows moved since the last frame: shown with its damage, not drawn.
    var surfaced: Bool  # The manager was given its surface since its last resize.

    def __init__(out self, title: StringSlice, width: Int, height: Int) raises:
        self.window = TinaWindow.open(title, width, height)
        self.compositor = Compositor(width, height)
        self.rows = List[UInt32]()
        self.moved = List[Rect]()
        self.surfaced = False

    def width(self) -> Int:
        return self.window.width

    def height(self) -> Int:
        return self.window.height

    def resize(mut self, width: Int, height: Int) raises:
        """The window at another size, black: the next frame's damage is all of it."""
        self.window.resize(width, height)
        self.compositor.resize(width, height)
        self.moved.clear()
        self.surfaced = False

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

    def present(mut self, draws: List[Draw], damage: List[Rect], triangles: List[Triangle] = List[Triangle]()) raises:
        """The draws over the damage, shown: drawn, their rows and those moved in the frame file, the
        damage said."""
        self.compositor.draw(draws, damage, triangles)
        var shown = damage.copy()
        shown += self.moved^
        self.moved = List[Rect]()
        show(self.window, self.compositor, shown, self.surfaced, self.rows)


def show(mut window: TinaWindow, mut compositor: Compositor, shown: List[Rect], mut surfaced: Bool, mut rows: List[UInt32]) raises:
    """A compositor's screen, drawn, shown as a tina window's pixels over the rows `shown` covers: on
    the GPU the screen is the window's surface, on the CPU the rows go into its frame file (`rows`
    their way there); `surfaced` says the manager was given the surface since the window's size."""
    var width = window.width
    if compositor.on_gpu():
        # The compositor's screen is the window's surface, which the manager imports: named with the
        # first frame at a size. Its handle sends the frame's work to WebGPU's one queue, not waiting
        # for it: the manager's present of the damage comes after it there, and the next frame's work
        # after that present (it waits for FRAME).
        ref device = compositor.device.value()
        var handle = device.ctx.surface_handle(device.screen)
        if not surfaced:
            window.command(String("surface ", handle))
            surfaced = True
        for rect in merged(shown):
            var top = max(rect.y, 0)
            var count = min(rect.y + rect.height, window.height) - top
            if count > 0:
                window.damage(0, top, width, count)
        return
    for rect in merged(shown):
        var area = Rect(0, max(rect.y, 0), width, min(rect.y + rect.height, window.height) - max(rect.y, 0))
        if area.height <= 0:
            continue
        rows.resize(area.height * width, 0)
        compositor.read(area, rows.unsafe_ptr(), width)
        window.write_rows(area.y, area.height, Span(rows))
        window.damage(0, area.y, width, area.height)
