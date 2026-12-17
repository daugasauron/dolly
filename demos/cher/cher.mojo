"""The window manager cher in Mojo: a desktop's, over /dev/win, its files around the desk (desk.mojo).

It holds the display's, input@0's and the clipboard's leases (tina's), reads /dev/win/wm's changes,
draws the desk with aretha (each window's pixels its frame file's) and shows it on the display, and
writes each window's records to its events file, but for the keys bound in its file (bindings.mojo),
which it acts on itself. A title's glyphs come from text.c (stb_truetype), linked in. Usage: cher,
until SIGTERM ends it (its keys and leases given back).
"""

from std.ffi import external_call
from std.time import perf_counter_ns

from bindings import Binding, Bindings
from desk import Desk
from held import Leases
from pace import Pace
from screen import Screen, report
from titles import panel, relabel
from tina import DAMAGE, FRAME, POLL_IN, Change, Manager, PollFd, Record, poll, read_records


def act(mut desk: Desk, mut bindings: Bindings, binding: Binding) raises:
    """A bound key's action."""
    if binding.action == "workspace":
        desk.switch(Int(binding.argument))
    elif binding.action == "next":
        desk.switch(desk.step(1))
    elif binding.action == "previous":
        desk.switch(desk.step(-1))
    elif binding.action == "new":
        desk.switch(desk.empty())
    elif binding.action == "move":
        desk.move(Int(binding.argument))
    elif binding.action == "cycle":
        desk.cycle()
    elif binding.action == "close":
        desk.close_focused()
    elif binding.action == "run":
        var command = binding.argument + " &\0"  # A C string; the shell returns at once.
        _ = external_call["system", Int32](command.unsafe_ptr())
    elif binding.action == "reload":
        try:
            bindings.load()
            desk.places = bindings.places.copy()
            desk.layout(bindings.full)
        except e:
            print("cher: keys not read again:", e)


# The keys panel shows once a sequence pauses this long, as which-key's: a quick one (the leader, w,
# 2) goes through without it flashing up.
comptime PANEL_DELAY_NS = 400_000_000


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
        print("cher: no font: titles go without text")
    var bindings = Bindings()
    var panel_due = 0  # When the keys panel shows, its sequence paused; 0: none due.
    try:
        bindings.load()
        desk.places = bindings.places.copy()
        desk.layout(bindings.full)
    except e:
        print("cher: no keys bound:", e)
    print("cher:", screen.width(), "x", screen.height(), "on", desk.compositor.device.name())
    while True:
        # Idle, it waits for a window's change or a record.
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(leases.ending.descriptor(), POLL_IN, 0),
        ]
        # A frame is drawn while none awaits the page's; meanwhile input still goes through.
        var timeout = pace.timeout()
        if panel_due != 0:
            var wait = max(0, (panel_due - Int(perf_counter_ns())) // 1_000_000 + 1)
            timeout = wait if timeout < 0 else min(timeout, wait)
        if not pace.owes() and (desk.dirty() or screen.behind()):
            timeout = 0
        _ = poll(Span(ready), timeout)
        if ready[2].revents & POLL_IN:
            break
        if ready[1].revents & POLL_IN:
            records.clear()
            _ = read_records(leases.input.records, records)
            var typed = len(bindings.typed)
            for record in records:
                var taken = bindings.take(record)
                if taken[1]:
                    act(desk, bindings, taken[1].value())
                if not taken[0]:
                    desk.route(record.copy())
            if len(bindings.typed) == 0:
                panel_due = 0
                if typed != 0:
                    panel(desk, List[String](), font)  # The sequence ended: the panel goes.
            elif desk.panel >= 0:
                panel(desk, bindings.panel(), font)  # Shown: it follows the sequence.
            elif panel_due == 0:
                panel_due = Int(perf_counter_ns()) + PANEL_DELAY_NS
        if panel_due != 0 and Int(perf_counter_ns()) >= panel_due:
            panel_due = 0
            if len(bindings.typed) != 0:
                panel(desk, bindings.panel(), font)
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == DAMAGE:
                desk.damaged(change.id, change.y, change.height)
            else:
                desk.manage(change)
        # Windows drawn into their own buffers on the device (surfaces): imported, composed from with no upload.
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
                    report("cher", took, drawn)
            tell = pace.presented(screen.display)
        if pace.ready(screen.display) or tell:
            # The windows drawn into it are told FRAME: at once, or once the page shows what was on its way.
            for id in desk.framed:
                _ = manager.send(id, Record.of(FRAME))
            desk.framed.clear()
        screen.point(desk.cursor)
        manager.deliver(desk.outbox)
    if took:
        report("cher", took, drawn)
