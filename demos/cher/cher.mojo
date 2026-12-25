"""The window manager cher in Mojo: a desktop's, over /dev/win, its files around the desk (desk.mojo).

It holds the display's, input@0's and the clipboard's leases (tina's), reads /dev/win/wm's changes,
draws the desk with aretha (each window's pixels its frame file's) and shows it on the display, and
writes each window's records to its events file, but for the keys bound in its file (bindings.mojo),
which it acts on itself. A title's glyphs come from text.c (stb_truetype), linked in.

Fingers (touch@0, a phone's) reach the same keys: a swipe up from the bottom edge, a finger held on
the bar for half a second (a shorter one is a tap there), or the page's keys
button (shown once a finger has touched), opens the keys panel as a band of tiles at the bottom; a tap on a tile types its
key (a group's opens its own), a swipe to the right goes back a step, a tap elsewhere ends it; any
other finger is a pointer to the window under it. On a phone's narrow screen a sideways drag on the
bar, a finger's or the mouse's, moves between the workspaces (desk.mojo).

Its state goes to /tmp/cher/state for the bar and anyone (`workspaces`, the ones with windows;
`shown`; `next WIDTH HEIGHT`, the size a window opened now is asked; `scale`, the screen's in thousandths; `waits WORKSPACE NAME`, what is started when that is first shown (the keys file's `start`);
`keys unused` until the leader has been typed; `fingers` while a finger is what points; `held` while one is down on the bar; `handheld` on a phone's screen; `windows framed` or `full`, how a window that asks for the screen opens now; a line `window
ID WORKSPACE FLAGS X Y WIDTH HEIGHT TITLE` for each window bottom to top, FLAGS those of focused,
minimized, maximized, full and desktop it is, joined by commas, or -, then its frame on the screen
(its decorations included); `fps`, the frames it showed in the last
second), and its process ID to /tmp/cher/pid. A program tells it a command (an action and its
argument, as in the keys file: `fullscreen`, `maximize`, `minimize`, `workspace 3`, `window ID` (shown,
raised and focused; minimized where it was so already, on a wide screen), `desktop` (the desktop
alone), a line each) by writing it to /tmp/cher/command and sending it SIGUSR1: every command is a
key's, and every click's is one too, but `place TITLE WORKSPACE`, the keys file's setting as a
command: the next window whose title begins so opens on that workspace, whichever is shown then, and
`not-started NAME`: what `start` began has failed, and is begun again when its workspace is shown again;
`await NAME` and `ended NAME`: the sender opens NAME for the shown workspace, which says so, until it is over;
`asked NAME` and `opens NAME`: NAME has to be installed first, and is, and opens: beside the window in use where somebody typed in between. Usage: cher [COMMAND], until SIGTERM ends it (its keys and leases given
back). `cher COMMAND` starts the command by the shell as it begins, as its child: what that runs may
take the page over cher (an application that draws the page itself), and gives it back as it ends.
"""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns

from bindings import Binding, Bindings
from desk import LONG_MS, SLOP, Desk, Waiting
from held import Leases
from pace import Pace
from screen import FrameTimes, Screen
from titles import ground, panel, relabel, tile_at, touch_panel
from tina import DAMAGE, FOCUS, FRAME, KEY, MOVE, POINTER, POLL_IN, PRESS, PRIMARY, RELEASE, Change, Manager, PollFd, Record, Told, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Fingers, Touch

comptime STATE = "/tmp/cher/state"
comptime COMMAND = "/tmp/cher/command"
comptime SECOND_NS = 1_000_000_000
comptime UNSEEN_NS = 3 * SECOND_NS  # What was on the page before cher stays so long at most, for a first program that has not drawn.
comptime EDGE = 40  # The bottom's band a swipe up opens the keys panel from.
comptime SWIPE = 60  # A finger moved so far is a swipe, not a tap.


struct Finger(Movable):
    """The finger followed, the first down: where it went down, and what it is; and the further ones
    that went down in its window meanwhile, contacts of their own there."""

    var id: Int  # -1: none.
    var x: Int
    var y: Int
    var edge: Bool  # Down on the bottom's band: a swipe up opens the panel.
    var pointer: Bool  # A pointer to the windows.
    var held: Bool  # Down on the bar: its press waits, a swipe once it goes sideways, a tap at its lift or the leader at LONG_MS.
    var since: Int  # When it went down (perf_counter_ns).
    var further: List[Tuple[Int, UInt64]]  # Each further finger, and its window until it lifts.

    def __init__(out self):
        self.id = -1
        self.x = 0
        self.y = 0
        self.edge = False
        self.pointer = False
        self.held = False
        self.since = 0
        self.further = []


def as_pointer(touch: Touch, action: UInt32, primary: Bool = True) -> Record:
    """A finger as the pointer: its contact (from 1) and pressure, and whether it is the first."""
    var record = Record.of(POINTER, action, Int(touch.x), Int(touch.y))
    record.flags = PRIMARY if primary else 0
    record.a = touch.id + 1
    record.b = touch.pressure
    return record^


def further(mut desk: Desk, mut finger: Finger, touch: Touch) raises:
    """A finger that is not the one followed: its down where the first has a window, in that window,
    makes it a contact there until it lifts, whichever lifts first."""
    var at = -1
    for i in range(len(finger.further)):
        if finger.further[i][0] == Int(touch.id):
            at = i
    if touch.phase == DOWN and at < 0 and finger.pointer and finger.id >= 0:
        var window = desk.shared(Int(touch.x), Int(touch.y))
        if window != 0:
            finger.further.append((Int(touch.id), window))
            desk.contact(window, as_pointer(touch, PRESS, primary=False))
    elif at >= 0:
        var ended = touch.phase == UP or touch.phase == CANCEL
        var window = finger.further[at][1]
        if ended:
            _ = finger.further.pop(at)
        desk.contact(window, as_pointer(touch, RELEASE if ended else MOVE, primary=False))


def touched(mut desk: Desk, mut bindings: Bindings, mut finger: Finger, touch: Touch, font: Bool) raises:
    """A finger's record: the panel's tiles, its gestures, else the pointer."""
    if touch.phase == BUTTON:  # The page's keys button: the leader's panel.
        finger.id = -1  # The button's own finger, if the page gave it, went to the button.
        bindings.end()
        _ = bindings.typed_chord(String(bindings.leader))
        touch_panel(desk, bindings.tiles(), font, bindings.panel_text)
        return
    var x = Int(touch.x)
    var y = Int(touch.y)
    if touch.phase == DOWN and (finger.id < 0 or finger.id == Int(touch.id)):  # The same again: its UP was lost.
        var tiles = len(bindings.typed) > 0 and desk.panel_touch
        finger.id = Int(touch.id)
        finger.x = x
        finger.y = y
        finger.edge = not tiles and y >= desk.height - EDGE
        var at = desk.window_at(x, y)
        finger.held = not tiles and at >= 0 and desk.windows[at].workspace == 0
        finger.since = Int(perf_counter_ns())
        finger.pointer = not tiles and not finger.edge and not finger.held
        if finger.pointer:
            if bindings.typed:  # The keys' panel, ended by a finger as by a click.
                bindings.end()
                panel(desk, bindings.panel(), font, bindings.panel_text)
            desk.route(as_pointer(touch, PRESS))
        return
    if Int(touch.id) != finger.id:
        further(desk, finger, touch)
        return
    var ended = touch.phase == UP or touch.phase == CANCEL
    if finger.held and not ended:
        var across = abs(x - finger.x)
        var down_or_up = abs(y - finger.y)
        if across >= desk.css(SLOP) and across > down_or_up and desk.swipes(finger.x, finger.y):
            finger.held = False
            finger.edge = False
            finger.pointer = True
            var down = as_pointer(touch, PRESS)
            down.x = Int32(finger.x)
            down.y = Int32(finger.y)
            desk.route(down^)
            desk.route(as_pointer(touch, MOVE))
        elif across > SWIPE and across > down_or_up or down_or_up > SWIPE and not finger.edge:
            finger.held = False  # Pulled to nowhere: no tap where it lifts, and no keys.
            finger.id = -1
        return
    if finger.held:
        finger.held = False
        if not finger.edge or finger.y - y <= SWIPE:  # Not up from a bar at the bottom.
            finger.id = -1
            if touch.phase == UP:  # A tap on the bar: its press and release.
                for action in [PRESS, RELEASE]:  # Where it began: that is what it was aimed at.
                    var tap = as_pointer(touch, action)
                    tap.x = Int32(finger.x)
                    tap.y = Int32(finger.y)
                    desk.route(tap^)
            return
    if finger.pointer:
        desk.route(as_pointer(touch, RELEASE if ended else MOVE))
    if not ended or finger.pointer:
        if ended:
            finger.id = -1
        return
    finger.id = -1
    var dx = x - finger.x
    var dy = finger.y - y
    if finger.edge:
        if dy > SWIPE:
            bindings.end()
            _ = bindings.typed_chord(String(bindings.leader))
            touch_panel(desk, bindings.tiles(), font, bindings.panel_text)
        return
    if dx > SWIPE and dx > abs(dy):  # To the right: a step back.
        _ = bindings.typed_chord(String(bindings.back))
    else:
        var at = tile_at(desk, finger.x, finger.y)
        if at < 0:
            if finger.y < desk.panel_area().y:  # Between two tiles it missed, and may try again.
                bindings.end()
        else:
            var taken = bindings.typed_chord(bindings.tiles()[at][0])
            if taken[1]:
                act(desk, bindings, taken[1].value())
    touch_panel(desk, bindings.tiles(), font, bindings.panel_text)


def held_long(mut desk: Desk, mut bindings: Bindings, mut finger: Finger, font: Bool) raises:
    """A finger held on the bar LONG_MS: the leader's panel, as a swipe up opens it; its lift is no
    tap then."""
    if not finger.held or Int(perf_counter_ns()) - finger.since < LONG_MS * 1_000_000:
        return
    finger.held = False
    finger.id = -1
    bindings.end()
    _ = bindings.typed_chord(String(bindings.leader))
    touch_panel(desk, bindings.tiles(), font, bindings.panel_text)


def act(mut desk: Desk, mut bindings: Bindings, binding: Binding):
    """A bound key's action, or a command's: one that cannot be done (`workspace two`) is said, and cher
    goes on."""
    try:
        carry_out(desk, bindings, binding)
    except e:
        print("cher: not done:", binding.action, binding.argument, e)


def carry_out(mut desk: Desk, mut bindings: Bindings, binding: Binding) raises:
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
    elif binding.action == "maximize":
        desk.toggle_maximized(desk.find(desk.focused))
    elif binding.action == "minimize":
        desk.minimize(desk.find(desk.focused))
    elif binding.action == "window":
        desk.show_window(UInt64(Int(binding.argument)))
    elif binding.action == "desktop":
        desk.show_desktop()
    elif binding.action == "align":
        desk.align(toward(binding.argument))
    elif binding.action == "go":
        desk.go(toward(binding.argument))
    elif binding.action == "grow":
        var where = toward(binding.argument)
        desk.grow("narrower" if where == "left" else "wider" if where == "right" else "taller" if where == "bottom" else "shorter" if where == "top" else where)
    elif binding.action == "keys":
        bindings.end()  # The leader's panel, as its key opens it.
        _ = bindings.typed_chord(String(bindings.leader))
    elif binding.action == "float":
        desk.float()
    elif binding.action == "not-started":
        desk.not_started(binding.argument)
    elif binding.action == "await":
        desk.await_program(binding.argument)
    elif binding.action == "asked":
        desk.installs_now(binding.argument)
    elif binding.action == "opens":
        desk.opens_now(binding.argument)
    elif binding.action == "ended":
        desk.ended(binding.argument)
    elif binding.action == "place":
        # A command's (the keys file's line is a setting): the next window of that title opens there.
        var words = binding.argument.split()
        if len(words) == 2:
            desk.places.append((String(words[0]), Int(String(words[1]))))
    elif binding.action == "run":
        run(binding.argument)
    elif binding.action == "reload":
        try:
            settle(desk, bindings)
        except e:
            print("cher: keys not read again:", e)


def run(command: String):
    """A child of cher's own: the display lets only one that descends from who holds the page take it (`blender`)."""
    var line = command + "\0"  # A C string.
    _ = external_call["manager_start", Int32](line.unsafe_ptr())


def toward(key: String) -> String:
    """The side a key is for: Neovim's h, j, k and l, or an arrow; any other word as it is."""
    var names: List[Tuple[String, String]] = [("h", "left"), ("j", "bottom"), ("k", "top"), ("l", "right"), ("ArrowLeft", "left"), ("ArrowDown", "bottom"), ("ArrowUp", "top"), ("ArrowRight", "right")]
    var plain = String(key.removeprefix("S-"))
    for name in names:
        if plain == name[0] or (plain.byte_length() == 1 and plain.lower() == name[0]):
            return name[1]
    return key


def settle(mut desk: Desk, mut bindings: Bindings) raises:
    """The keys file read, its settings the desk's."""
    bindings.load()
    desk.places = bindings.places.copy()
    for start in bindings.starts:
        if start[1] not in desk.known:  # Read again, the file starts nothing twice.
            desk.known.append(start[1])
            desk.waits.append(Waiting(start[0], start[1], start[2], False, False))
    desk.begin()
    desk.key = String("Ctrl+", bindings.leader.removeprefix("C-")) if bindings.leader.startswith("C-") else bindings.leader
    desk.popups = bindings.popups.copy()
    desk.desktops = bindings.desktops.copy()
    desk.open_full = bindings.open_full
    desk.open_framed = bindings.open_framed
    desk.open_tiled = bindings.open_tiled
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
        var argument = String(line.strip().removeprefix(words[0]).strip())
        act(desk, bindings, Binding(List[String](), String(words[0]), argument, String()))


def state(desk: Desk, fps: Int, used: Bool, held: Bool) -> String:
    var text = String("workspaces")
    for workspace in desk.workspaces():
        text += String(" ", workspace)
    text += String("\nshown ", desk.workspace)
    for wait in desk.waits:
        text += String("\nwaits ", wait.workspace, " ", wait.name)
    var next = desk.opens_at()
    text += String("\nnext ", next[0], " ", next[1])
    text += String("\nscale ", desk.css(1000))
    text += "" if used else "\nkeys unused"
    text += "\nfingers" if desk.fingers() else ""
    text += "\nheld" if held else ""
    text += "\nhandheld" if desk.handheld() else ""
    text += String("\nwindows ", "framed" if desk.frames() else "full")
    for w in desk.windows:
        if w.workspace > 0:
            var frame = desk.frame(w)
            text += String("\nwindow ", w.id, " ", w.workspace, " ", desk.flags(w), " ", frame.x, " ", frame.y, " ", frame.width, " ", frame.height, " ", w.title)
    text += String("\nfps ", fps, "\n")
    return text^


def fetching() -> String:
    """What the bar says is being fetched, `ladybird 12 of 66 MB`, or how it is started, or ""."""
    try:
        with open("/tmp/cher/fetching", "r") as f:
            return String(f.read().strip())
    except:
        return String()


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
    var times = FrameTimes()
    var pace = Pace()  # When the windows drawn into a frame are told FRAME.
    var font = external_call["text_open", Int32]() == 0
    if not font:
        print("cher: no font: titles go without text")
    var bindings = Bindings()
    try:
        settle(desk, bindings)
    except e:
        print("cher: no keys bound:", e)
    var finger = Finger()
    var touches = List[Touch]()
    var fingers: Optional[Fingers] = None
    var buttoned = False  # The page's keys button, once a finger has touched: a desktop's page keeps no bar.
    try:
        if bindings.fingers:
            fingers = Fingers()
    except:
        pass  # Not the foreground's: keys and the pointer alone.
    var directory = String("/tmp/cher\0")
    _ = external_call["mkdir", Int32](directory.unsafe_ptr(), UInt32(0o755))
    try:
        with open("/tmp/cher/pid", "w") as f:
            f.write(String(external_call["getpid", Int32]()), "\n")
    except:
        pass
    if len(argv()) > 1:
        var command = String(" ").join(argv()[1:]) + "\0"
        if external_call["manager_start", Int32](command.unsafe_ptr()) < 0:
            print("cher: its command did not start")
    var shown_frames = 0  # Since the second began.
    var second = Int(perf_counter_ns())
    var unseen_until = second + UNSEEN_NS  # Until then no frame of cher's while there is nothing to look at but the bar; 0: it is over.
    var fps = 0
    var published = String()
    var used = False  # The keys have been: until then the bar says how.
    # A program cher started has the page over it (the display gave no frame): nothing is drawn, and
    # no present waited for, until the page's records come again, or the second's turn tries.
    var covered = False
    print("cher:", screen.width(), "x", screen.height(), "on", desk.compositor.device.name())
    while True:
        # Idle, it waits for a window's change, a record or a command; a second at most (the FPS).
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(leases.ending.descriptor(), POLL_IN, 0), PollFd(tell_me.descriptor(), POLL_IN, 0),
        ]
        if fingers:
            ready.append(PollFd(fingers.value().records.fd, POLL_IN, 0))
        # A frame is drawn while none awaits the page's; meanwhile input still goes through.
        var timeout = pace.timeout()
        var left_ms = max(0, (second + SECOND_NS - Int(perf_counter_ns())) // 1_000_000 + 1)
        timeout = left_ms if timeout < 0 else min(timeout, left_ms)
        if finger.held:  # Woken when a finger held on the bar becomes the leader.
            var hold_ms = max(0, (finger.since + LONG_MS * 1_000_000 - Int(perf_counter_ns())) // 1_000_000 + 1)
            timeout = min(timeout, hold_ms)
        desk.now = Int(perf_counter_ns()) // 1_000_000
        var keeps_ms = desk.keeps()
        if keeps_ms >= 0:  # A window that may keep its size, looked at again.
            timeout = min(timeout, keeps_ms + 1)
        if desk.swipe.settling:  # A swipe's settle moves on with the clock.
            timeout = min(timeout, 1)
        if unseen_until != 0:
            timeout = min(timeout, max(0, (unseen_until - Int(perf_counter_ns())) // 1_000_000 + 1))
        elif not covered and not pace.owes() and (desk.dirty() or screen.behind()):
            timeout = 0
        _ = poll(Span(ready), timeout)
        desk.now = Int(perf_counter_ns()) // 1_000_000
        if ready[2].revents & POLL_IN:
            break
        if ready[3].revents & POLL_IN:
            tell_me.taken()
            told(desk, bindings)
            if bindings.typed:  # The bar's word for the keys.
                if desk.fingers():  # A line of the other panel takes no tap.
                    touch_panel(desk, bindings.tiles(), font, bindings.panel_text)
                else:
                    panel(desk, bindings.panel(), font, bindings.panel_text)
        if len(ready) > 4 and ready[4].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            for touch in touches:
                unseen_until = 0
                touched(desk, bindings, finger, touch, font)
                # Beside the page's keyboard: the keys panel for fingers. Once the first has lifted, since
                # the buttons' row makes the frame shorter under it.
                if not buttoned and (touch.phase == UP or touch.phase == CANCEL):
                    fingers.value().buttons(["keys"])
                    buttoned = True
        held_long(desk, bindings, finger, font)
        if ready[1].revents & POLL_IN:
            covered = False  # The input is cher's again: so is the page.
            records.clear()
            _ = leases.input.read(records)
            var typed = len(bindings.typed)
            var keyed = False  # A key, or a click that ended the sequence: the panel follows the keys.
            for record in records:
                if record.type == FOCUS and record.action == 1:  # Back from a program that had the page: its picture is there.
                    desk.everything()
                    screen.lost(desk.width, desk.height)
                if record.type == POINTER and record.action == PRESS and bindings.typed:
                    bindings.end()  # A click anywhere ends a sequence begun: its panel goes.
                    keyed = True
                keyed = keyed or record.type == KEY
                if record.type == KEY or record.type == POINTER and record.action == PRESS:
                    unseen_until = 0
                var taken = bindings.take(record)
                if taken[1]:
                    act(desk, bindings, taken[1].value())
                if not taken[0]:
                    desk.route(record.copy())
            # The panel of the keys that may follow, at once, as the sequence goes; gone at its end.
            if keyed and (typed != 0 or len(bindings.typed) != 0):
                panel(desk, bindings.panel(), font, bindings.panel_text)
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == DAMAGE:
                desk.damaged(change.id, change.y, change.height)
            else:
                desk.manage(change)
        # Windows drawn into their own buffers on the device (surfaces): imported, composed from with no upload.
        for surfaced in desk.surfaced.items():
            try:
                desk.compositor.surface(surfaced.key, surfaced.value)
            except:
                pass  # A handle that names no buffer of its size (a resize on its way): its file meanwhile.
        desk.surfaced.clear()
        if desk.panel_moved():  # The screen changed under the keys panel, as the page's buttons do to it after the first finger.
            if desk.panel_touch:
                touch_panel(desk, bindings.tiles(), font, bindings.panel_text)
            else:
                panel(desk, bindings.panel(), font, bindings.panel_text)
        for i in range(len(desk.windows)):
            if desk.windows[i].relabel:
                relabel(desk, i, font)
        _ = desk.animate()
        var fetched = fetching()
        desk.look_for(fetched)
        ground(desk, desk.ground_says(fetched), font)
        if unseen_until != 0 and (not desk.unseen(fetched) or Int(perf_counter_ns()) >= unseen_until):
            unseen_until = 0
        var tell = False
        if unseen_until == 0 and not covered and not pace.owes() and (desk.dirty() or screen.behind()):
            var start = perf_counter_ns()
            var damage = desk.draw()
            var draw = Int(perf_counter_ns() - start)
            if screen.show(desk.compositor, damage):
                shown_frames += 1
                times.shown("cher", Int(perf_counter_ns() - start), draw)
                tell = pace.presented(screen.display)
            else:
                covered = True
        if pace.ready(screen.display) or tell:
            # The windows drawn into it are told FRAME: at once, or once the page shows what was on its way.
            for id in desk.framed:
                _ = manager.send(id, Record.of(FRAME))
            desk.framed.clear()
        # The pointer held for the window that asks for it while it is focused and shown, else let go.
        var wanted = desk.capture_wanted()
        if wanted != desk.captured:
            try:
                leases.input.relative(wanted != 0)
                desk.captured = wanted
            except e:
                print("cher: the pointer not held:", e)
        screen.point(desk.cursor)
        manager.deliver(desk.outbox)
        var now = Int(perf_counter_ns())
        if now - second >= SECOND_NS:
            fps = shown_frames * SECOND_NS // (now - second)
            shown_frames = 0
            second = now
            covered = False
        for command in desk.starts:
            run(command)
        desk.starts.clear()
        used = used or len(bindings.typed) > 0
        var current = state(desk, fps, used, finger.held)
        if current != published:
            publish(current)
            published = current^
    times.report("cher")
