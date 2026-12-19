"""solo: the window manager of a screen with one window, as a program has when no desktop runs.

It shows the newest window, asked to take the screen's size, and has the kernel scan it out: the
display's lease is set to the window's size (the page scales it to the canvas), and each damage of
the window is presented by the kernel with no copy through solo. A window drawn into its own buffer on
the device (its surface) is presented from that buffer instead, imported, with no copy at all. The
window is told FRAME at once, or once the page shows what was on its way (pace.mojo). Keys, text,
the pointer and scrolls go to it meanwhile, the pointer's shape is its own, and a window gone shows the one before.
Usage: solo, until SIGTERM ends it.
"""

from held import Leases
from pace import Pace
from tina import (
    CAPTURE, CAPTURED, DAMAGE, FOCUS, FRAME, GONE, KEY, MOTION, NEW, POINTER, POLL_IN, RESIZE, SCROLL, SHOWN, Change, Manager, PollFd, Record,
    poll, read_records,
)
from tina import TEXT as TEXT_RECORD
from tina.device import Buffer, Device
from tina.leases import Display


@fieldwise_init
struct Shown(Copyable, Movable):
    var id: UInt64
    var width: Int
    var height: Int
    var cursor: String
    var surface: UInt64  # Its surface's handle, 0 for its frame file.


def main() raises:
    var manager = Manager()
    var display = Display()
    var leases = Leases()
    var width = Int(display.surface.width)
    var height = Int(display.surface.height)
    var scale: UInt32 = 0  # The screen's, in thousandths: 0 until the page says.
    var windows = List[Shown]()  # The newest last: the one shown.
    var scanned: UInt64 = 0  # The window shown, by the kernel's scanout or from its surface; 0: none.
    var device = Optional[Device](None)  # Made when a window first has a surface.
    var surface = Optional[Buffer](None)  # The shown window's, imported.
    var presented: UInt64 = 0  # That surface's handle, 0: none.
    var presented_size = (0, 0)  # The size it was imported at: a window's new size needs its new surface.
    var cursor = String("default")  # The pointer's shape, as last set.
    var damaged = False  # The shown window has damage to show.
    var pace = Pace()  # When it is told FRAME after its damage is shown.
    var fresh = False  # A surface just imported, shown once with no damage of the window's.
    var changes = List[Change]()
    var records = List[Record]()
    var held = False  # The page holds the pointer for the window.
    print("solo:", width, "x", height)
    while True:
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(leases.ending.descriptor(), POLL_IN, 0),
        ]
        # While a present awaits the page's frame, input still goes through.
        _ = poll(Span(ready), pace.timeout())
        if ready[2].revents & POLL_IN:
            break
        var front = windows[len(windows) - 1].id if windows else UInt64(0)
        if ready[1].revents & POLL_IN:
            records.clear()
            _ = read_records(leases.input.records, records)
            for record in records:
                if record.type == RESIZE and record.x > 0 and record.y > 0:
                    width = Int(record.x)
                    height = Int(record.y)
                    scale = record.scale()
                    if front != 0:
                        _ = manager.send(front, Record.of_resize(width, height, scale))
                elif front != 0 and (record.type == KEY or record.type == TEXT_RECORD or record.type == POINTER or record.type == SCROLL or record.type == MOTION or record.type == CAPTURE):
                    _ = manager.send(front, record.copy())
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == NEW:
                if front != 0:
                    _ = manager.send(front, Record.of(FOCUS, 0))
                    _ = manager.send(front, Record.of(SHOWN, 0))
                windows.append(Shown(change.id, change.width, change.height, change.cursor, change.surface))
                _ = manager.send(change.id, Record.of_resize(width, height, scale))
                _ = manager.send(change.id, Record.of(SHOWN, 1))
                _ = manager.send(change.id, Record.of(FOCUS, 1))
            elif change.kind == GONE:
                for i in range(len(windows)):
                    if windows[i].id == change.id:
                        _ = windows.pop(i)
                        break
                if windows and change.id == front:
                    _ = manager.send(windows[len(windows) - 1].id, Record.of(SHOWN, 1))
                    _ = manager.send(windows[len(windows) - 1].id, Record.of(FOCUS, 1))
            elif change.kind == DAMAGE:
                damaged = damaged or change.id == scanned
            else:
                for i in range(len(windows)):
                    if windows[i].id == change.id:
                        windows[i] = Shown(change.id, change.width, change.height, change.cursor, change.surface)
        # The newest window: from its surface, imported (again when it is another), or at its size
        # scanned out (again after it resized); the pointer held for it while its cursor is `captured`.
        front = windows[len(windows) - 1].id if windows else UInt64(0)
        var wants = front != 0 and windows[len(windows) - 1].cursor == CAPTURED
        if wants != held:
            try:
                leases.input.relative(wants)
                held = wants
            except e:
                print("solo: the pointer not held:", e)
        if front != 0 and windows[len(windows) - 1].surface != 0:
            ref shown = windows[len(windows) - 1]
            if presented != shown.surface or scanned != front or presented_size[0] != shown.width or presented_size[1] != shown.height:
                if scanned != 0 and presented == 0:
                    manager.scanout(0)
                if not device:
                    device = Device()
                surface = None
                presented = 0
                try:
                    surface = device.value().import_surface(shown.surface, shown.width * shown.height)
                    presented = shown.surface
                    presented_size = (shown.width, shown.height)
                except:
                    pass  # A handle that names no buffer of its size (a resize on its way): at the next change.
                scanned = front
                fresh = True
        elif front != 0:
            ref shown = windows[len(windows) - 1]
            if presented != 0:
                surface = None
                presented = 0
                scanned = 0
            if Int(display.surface.width) != shown.width or Int(display.surface.height) != shown.height:
                display.set_size(shown.width, shown.height)
                scanned = 0
            if scanned != front:
                try:
                    manager.scanout(front)
                    scanned = front
                except:
                    pass  # The display is not at its size yet (another lease over it): at the next change.
        if front != 0 and windows[len(windows) - 1].cursor != cursor:
            cursor = windows[len(windows) - 1].cursor
            display.set_cursor("hidden" if cursor == CAPTURED else cursor)
        if (damaged or fresh) and presented != 0:
            fresh = False
            try:
                device.value().present(surface.value(), presented_size[0], presented_size[1])
            except:
                pass  # Not shown; the window still draws its next.
        var tell = False
        if damaged:
            damaged = False
            tell = pace.presented(display)
        if pace.ready(display) or tell:
            _ = manager.send(scanned, Record.of(FRAME))
