"""The window manager cher in Mojo: a desktop's, over /dev/win, its files around the desk (desk.mojo).

It holds the display's, input@0's and the clipboard's leases (tina's), reads /dev/win/wm's changes,
draws the desk with aretha (each window's pixels its frame file's) and shows it on the display, and
writes each window's records to its events file, but for the keys bound in its file (bindings.mojo),
which it acts on itself. A title's glyphs come from text.c (stb_truetype), linked in.

Its state goes to /tmp/cher/state for the bar and anyone (`workspaces`, the ones with windows;
`shown`; `fps`, the frames it showed in the last second), and its process ID to /tmp/cher/pid. A
program tells it a command (an action and its argument, as in the keys file: `fullscreen`,
`workspace 3`) by writing it to /tmp/cher/command and sending it SIGUSR1: every command is a
key's, and every click's is one too. Usage: cher, until SIGTERM ends it (its keys and leases given
back).
"""

from std.ffi import external_call
from std.time import perf_counter_ns

from bindings import Binding, Bindings
from desk import Desk
from held import Leases
from pace import Pace
from screen import Screen, report
from titles import panel, relabel
from tina import DAMAGE, FRAME, POINTER, POLL_IN, PRESS, Change, Manager, PollFd, Record, Told, poll, read_records

comptime STATE = "/tmp/cher/state"
comptime COMMAND = "/tmp/cher/command"
comptime SECOND_NS = 1_000_000_000


def act(mut desk: Desk, mut bindings: Bindings, binding: Binding) raises:
    """A bound key's action, or a command's."""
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
    elif binding.action == "fullscreen":
        desk.toggle_full()
    elif binding.action == "align":
        desk.align(binding.argument)
    elif binding.action == "run":
        var command = binding.argument + " &\0"  # A C string; the shell returns at once.
        _ = external_call["system", Int32](command.unsafe_ptr())
    elif binding.action == "reload":
        try:
            settle(desk, bindings)
        except e:
            print("cher: keys not read again:", e)


def settle(mut desk: Desk, mut bindings: Bindings) raises:
    """The keys file read, its settings the desk's."""
    bindings.load()
    desk.places = bindings.places.copy()
    desk.settings(bindings.bar_bottom, bindings.panel_side)


def told(mut desk: Desk, mut bindings: Bindings) raises:
    """The command another program left in /tmp/cher/command, done."""
    var text: String
    try:
        with open(COMMAND, "r") as f:
            text = f.read()
    except:
        return
    var path = String(COMMAND) + "\0"
    _ = external_call["unlink", Int32](path.unsafe_ptr())
    for line in text.splitlines():
        var words = line.split()
        if len(words) == 0:
            continue
        var argument = String(" ").join(words[1:]) if len(words) > 1 else String()
        act(desk, bindings, Binding(List[String](), String(words[0]), argument, String()))


def state(desk: Desk, fps: Int) -> String:
    var text = String("workspaces")
    for workspace in desk.workspaces():
        text += String(" ", workspace)
    text += String("\nshown ", desk.workspace)
    text += String("\nfps ", fps, "\n")
    return text^


def publish(text: String):
    """The state file replaced whole: a reader sees the old or the new."""
    var temporary = String(STATE) + ".new"
    try:
        with open(temporary, "w") as f:
            f.write(text)
    except:
        return
    var from_path = temporary + "\0"
    var to_path = String(STATE) + "\0"
    _ = external_call["rename", Int32](from_path.unsafe_ptr(), to_path.unsafe_ptr())


def main() raises:
    var manager = Manager()
    var screen = Screen()
    var leases = Leases()
    var tell_me = Told()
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
    try:
        settle(desk, bindings)
    except e:
        print("cher: no keys bound:", e)
    var directory = String("/tmp/cher\0")
    _ = external_call["mkdir", Int32](directory.unsafe_ptr(), UInt32(0o755))
    try:
        with open("/tmp/cher/pid", "w") as f:
            f.write(String(external_call["getpid", Int32]()), "\n")
    except:
        pass
    var shown_frames = 0  # Since the second began.
    var second = Int(perf_counter_ns())
    var fps = 0
    var published = String()
    print("cher:", screen.width(), "x", screen.height(), "on", desk.compositor.device.name())
    while True:
        # Idle, it waits for a window's change, a record or a command; a second at most (the FPS).
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(leases.ending.descriptor(), POLL_IN, 0), PollFd(tell_me.descriptor(), POLL_IN, 0),
        ]
        # A frame is drawn while none awaits the page's; meanwhile input still goes through.
        var timeout = pace.timeout()
        var left_ms = max(0, (second + SECOND_NS - Int(perf_counter_ns())) // 1_000_000 + 1)
        timeout = left_ms if timeout < 0 else min(timeout, left_ms)
        if not pace.owes() and (desk.dirty() or screen.behind()):
            timeout = 0
        _ = poll(Span(ready), timeout)
        if ready[2].revents & POLL_IN:
            break
        if ready[3].revents & POLL_IN:
            tell_me.taken()
            told(desk, bindings)
        if ready[1].revents & POLL_IN:
            records.clear()
            _ = read_records(leases.input.records, records)
            var typed = len(bindings.typed)
            for record in records:
                if record.type == POINTER and record.action == PRESS and bindings.typed:
                    bindings.end()  # A click anywhere ends a sequence begun: its panel goes.
                var taken = bindings.take(record)
                if taken[1]:
                    act(desk, bindings, taken[1].value())
                if not taken[0]:
                    desk.route(record.copy())
            # The panel of the keys that may follow, at once, as the sequence goes; gone at its end.
            if typed != 0 or len(bindings.typed) != 0:
                panel(desk, bindings.panel(), font, bindings.panel_text)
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
                shown_frames += 1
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
        var now = Int(perf_counter_ns())
        if now - second >= SECOND_NS:
            fps = shown_frames * SECOND_NS // (now - second)
            shown_frames = 0
            second = now
        var current = state(desk, fps)
        if current != published:
            publish(current)
            published = current^
    if took:
        report("cher", took, drawn)
