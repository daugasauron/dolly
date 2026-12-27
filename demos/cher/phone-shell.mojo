"""The phone shell in Mojo: a phone's window manager over /dev/win, its files around its desk
(shell.mojo).

It holds the display's, input@0's, touch@0's and the clipboard's leases (tina's), shows Back on the
page's bar, reads /dev/win/wm's changes, draws with aretha (each window's pixels its frame file's)
and shows it on the display, and writes each window's records to its events file. Usage:
phone-shell [-home TITLE], until SIGTERM ends it (its keys and leases given back).
"""

from std.sys import argv
from std.time import perf_counter_ns

from held import Leases
from pace import Pace
from screen import FrameTimes, Screen
from shell import Shell
from tina import DAMAGE, FOCUS, FRAME, POLL_IN, Change, Manager, PollFd, Record, poll
from tina.leases import Fingers, Touch


def main() raises:
    var home = String()
    if len(argv()) == 3 and argv()[1] == "-home":
        home = String(argv()[2])
    elif len(argv()) != 1:
        print("usage: phone-shell [-home TITLE]")
        return
    var manager = Manager()
    var screen = Screen()
    var leases = Leases()
    var fingers = Fingers()
    # Back on the page's bar, beside its Keyboard, for a phone whose own back gesture is the browser's.
    fingers.buttons(["Back"])
    var shell = Shell(screen.width(), screen.height(), home, space=manager.path)
    var changes = List[Change]()
    var records = List[Record]()
    var touches = List[Touch]()
    var times = FrameTimes()
    var pace = Pace()  # When the windows drawn into a frame are told FRAME.
    print("phone-shell:", screen.width(), "x", screen.height(), "on", shell.compositor.device.name())
    while True:
        # Idle, it waits for a window's change, a finger or a key.
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(fingers.records.fd, POLL_IN, 0), PollFd(leases.ending.descriptor(), POLL_IN, 0),
        ]
        # A frame is drawn while none awaits the page's; meanwhile input still goes through.
        var timeout = pace.timeout()
        if not pace.owes() and (shell.dirty() or screen.behind()):
            timeout = 0
        _ = poll(Span(ready), timeout)
        if ready[3].revents & POLL_IN:
            break
        if ready[2].revents & POLL_IN:
            touches.clear()
            _ = fingers.read(touches)
            for touch in touches:
                shell.touch(touch)
        if ready[1].revents & POLL_IN:
            records.clear()
            _ = leases.input.read(records)
            for record in records:
                if record.type == FOCUS and record.action == 1:  # Back from a program that had the page: its picture is there.
                    shell.everything()
                    screen.lost(shell.width, shell.height)
                shell.key(record.copy())
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == DAMAGE:
                shell.damaged(change.id, change.y, change.height)
            else:
                shell.manage(change)
        # Windows drawn into their own buffers on the device (surfaces): imported, composed from with no upload.
        for surfaced in shell.surfaced.items():
            try:
                shell.compositor.surface(surfaced.key, surfaced.value)
            except:
                pass  # A handle that names no buffer of its size (a resize on its way): its file meanwhile.
        shell.surfaced.clear()
        var tell = False
        if not pace.owes() and (shell.dirty() or screen.behind()):
            var start = perf_counter_ns()
            var damage = shell.draw()
            var draw = Int(perf_counter_ns() - start)
            if screen.show(shell.compositor, damage):
                times.shown("phone-shell", Int(perf_counter_ns() - start), draw)
            tell = pace.presented(screen.display)
        if pace.ready(screen.display) or tell:
            # The windows drawn into it are told FRAME: at once, or once the page shows what was on its way.
            for id in shell.framed:
                _ = manager.send(id, Record.of(FRAME))
            shell.framed.clear()
        manager.deliver(shell.outbox)
    times.report("phone-shell")
