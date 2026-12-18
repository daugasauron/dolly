"""nest: a window that is a window space of its own, managed as cher manages a desktop.

It opens its window where it runs (its manager's space, DOLLY_WINDOWS), makes a space of its own
(tina's Space, /dev/win/sN), runs the command there with DOLLY_WINDOWS set to it (nest.c), and
manages the windows there with cher's desk (desk.mojo), composed into its own window with whitney's
`show`: where the device's buffers are shared, a child's surface is imported and the desk's screen
is nest's surface, so no pixel passes through the program. Its window's records go to the desk, in its own coordinates (RESIZE
sizes the desk); its own FRAME, from its manager, is passed on to the windows drawn into that frame.
When nest ends its space closes, and each window there is told CLOSE. Usage: nest COMMAND
"""

from std.ffi import external_call
from std.sys import argv

from desk import Desk
from tina import CLOSE, DAMAGE, FRAME, POLL_IN, RESIZE, Change, Ending, Manager, PollFd, Record, Space, Window, poll, read_records
from titles import relabel
from whitney import show


def main() raises:
    var window = Window.open("nest", 640, 400)
    var space = Space()
    var manager = Manager(space.path)
    var command = String(" ").join(argv()[1:]) + "\0"
    var path = space.path + "\0"
    if external_call["nest_spawn", Int32](path.unsafe_ptr(), command.unsafe_ptr()) < 0:
        raise Error("nest: the command did not start")
    var ending = Ending()
    var font = external_call["text_open", Int32]() == 0
    var desk = Desk(window.width, window.height, space=space.path)
    var surfaced = False
    var rows = List[UInt32]()
    var waiting = False  # Its last frame awaits its manager's FRAME.
    var told = List[UInt64]()  # The windows drawn into it, told FRAME with it.
    var records = List[Record]()
    var changes = List[Change]()
    var running = True
    while running:
        var ready: List[PollFd] = [
            PollFd(window.events.fd, POLL_IN, 0), PollFd(manager.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0),
        ]
        _ = poll(Span(ready), 0 if desk.dirty() and not waiting else -1)
        if ready[2].revents & POLL_IN:
            break
        records.clear()
        _ = read_records(window.events, records)
        for record in records:
            if record.type == FRAME:
                waiting = False
                for id in told:
                    _ = manager.send(id, Record.of(FRAME))
                told.clear()
            elif record.type == CLOSE:
                running = False
            else:
                desk.route(record.copy())  # Keys, the pointer and scrolls to its windows; RESIZE sizes it.
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == DAMAGE:
                desk.damaged(change.id, change.y, change.height)
            else:
                desk.manage(change)
        for item in desk.surfaced:
            try:
                desk.compositor.surface(item[0], item[1])
            except:
                pass  # A handle that names no buffer of its size (a resize on its way): its file meanwhile.
        desk.surfaced.clear()
        for i in range(len(desk.windows)):
            if desk.windows[i].relabel:
                relabel(desk, i, font)
        if desk.dirty() and not waiting:
            if desk.width != window.width or desk.height != window.height:
                window.resize(desk.width, desk.height)
                surfaced = False
            var damage = desk.draw()
            show(window, desk.compositor, damage, surfaced, rows)
            told += desk.framed^
            desk.framed = List[UInt64]()
            waiting = True
        manager.deliver(desk.outbox)
    _ = space^  # Its handle open until nest ends: the space lasts as long.
