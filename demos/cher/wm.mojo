"""The window manager wm in Mojo: a desktop's, over /dev/win, its files around the desk (desk.mojo).

It holds the display's, input@0's and the clipboard's leases (tina's), reads /dev/win/wm's changes,
draws the desk with aretha (each window's pixels its frame file's) and shows it on the display, and
writes each window's records to its events file. A title's glyphs come from text.c (stb_truetype),
linked in. Usage: wm, until SIGTERM ends it (its keys and leases given back).
"""

from std.ffi import external_call
from std.time import perf_counter_ns

from desk import Desk
from held import Leases
from pace import Pace
from screen import Screen, report
from titles import relabel
from tina import DAMAGE, FRAME, POLL_IN, Change, Manager, PollFd, Record, poll, read_records


def main() raises:
    var manager = Manager()
    var screen = Screen()
    var leases = Leases()
    var desk = Desk(screen.width(), screen.height(), space=manager.path)
    var changes = List[Change]()
    var records = List[Record]()
    var took = List[Int]()  # Each frame, drawn and presented, in nanoseconds.
    var pace = Pace()  # When the windows drawn into a frame are told FRAME.
    var drawn = List[Int]()  # Each frame's drawing alone.
    var font = external_call["text_open", Int32]() == 0
    if not font:
        print("wm: no font: titles go without text")
    print("wm:", screen.width(), "x", screen.height(), "on the GPU" if desk.compositor.on_gpu() else "on the CPU")
    while True:
        # Idle, it waits for a window's change or a record.
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(leases.ending.descriptor(), POLL_IN, 0),
        ]
        # A frame is drawn while none awaits the page's; meanwhile input still goes through.
        var timeout = pace.timeout()
        if not pace.owes() and (desk.dirty() or screen.behind()):
            timeout = 0
        _ = poll(Span(ready), timeout)
        if ready[2].revents & POLL_IN:
            break
        if ready[1].revents & POLL_IN:
            records.clear()
            _ = read_records(leases.input.records, records)
            for record in records:
                desk.route(record.copy())
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == DAMAGE:
                desk.damaged(change.id, change.y, change.height)
            else:
                desk.manage(change)
        # Windows drawn on the GPU into their own buffers: imported, composed from with no upload.
        for surfaced in desk.surfaced:
            try:
                desk.compositor.surface(surfaced[0], surfaced[1])
            except:
                pass  # A handle that names no buffer of its size (a resize on its way): its file meanwhile.
        desk.surfaced.clear()
        for i in range(len(desk.windows)):
            if desk.windows[i].relabel:
                relabel(desk, i, font)
        var tell = False
        if not pace.owes() and (desk.dirty() or screen.behind()):
            var start = perf_counter_ns()
            var damage = desk.draw()
            drawn.append(perf_counter_ns() - start)
            if screen.show(desk.compositor, damage):
                took.append(perf_counter_ns() - start)
                if len(took) % 100 == 0:
                    report("wm", took, drawn)
            tell = pace.presented(screen.display)
        if pace.ready(screen.display) or tell:
            # The windows drawn into it are told FRAME: at once, or once the page shows what was on its way.
            for id in desk.framed:
                _ = manager.send(id, Record.of(FRAME))
            desk.framed.clear()
        screen.point(desk.cursor)
        manager.deliver(desk.outbox)
    if took:
        report("wm", took, drawn)
