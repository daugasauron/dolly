"""sweep [-t] [-j THREADS] [-f FILE [-x TIMES] | -w DAYS | -l] [-a FILE] [FOLDER [TEXT]]: a folder's files as a city, a search over them seen as it
goes, or with -t only its times, and with -f what others read and write there (acts.mojo), a record TIMES as fast, or
with -w which files changed in the last DAYS,
with -l which change from now on. With -a a question about a file is written to FILE, for an agent.

Type and every key searches all the files again. The search is real and runs on every thread; it is over sooner than
an eye can follow, so it is shown slower, and the screen says how much. In a window (DOLLY_WINDOWS set) it draws into
a surface of its own; else it has the display."""

from std.ffi import external_call
from std.os import getenv, makedirs
from std.os.path import exists
from std.sys import argv
from std.time import perf_counter_ns, sleep

from acts import Acts
from town import City, Hands, act, progress
from held import Leases
from pace import Pace
from space import Vec, vec
from tina import CLOSE, CLOSE_ON_EXEC, CONTROL, CREATE, KEY, READ_WRITE, File, FRAME, MOVE, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, PollFd, Record, Window, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import OnDisplay, show_in_window


struct Room(Movable):
    """shakira's room, where the window hangs in one: it tells after each of its frames where its eye is."""

    var eye: Optional[File]
    var last: Vec

    def __init__(out self, id: UInt64):
        self.eye = None
        self.last = vec(0, 0, 0)
        try:
            if exists("/tmp/shakira/pid"):
                var folder = String("/tmp/shakira/window/", id)
                makedirs(folder, exist_ok=True)
                with open(folder + "/kind", "w") as file:
                    file.write("object\n")
                self.eye = File.open(folder + "/eye", READ_WRITE | CREATE | CLOSE_ON_EXEC)
        except:
            pass  # An ordinary window then.

    def tell(mut self, mut city: City) raises:
        if not self.eye:
            return
        var numbers = List[Float32](length=32, fill=0)
        var bytes = Span(unsafe_ptr=numbers.unsafe_ptr().unsafe_bitcast[UInt8](), length=128)
        if external_call["pread", Int](self.eye.value().fd, bytes.unsafe_ptr(), 128, 0) != 128:
            return
        var eye = vec(numbers[0], numbers[1], numbers[2]) if numbers[11] > 0.5 else vec(0, 0, 0)
        if abs(eye.x - self.last.x) + abs(eye.y - self.last.y) + abs(eye.z - self.last.z) > 0.5:
            self.last = eye
            city.eye = eye
            city.still = 0


def search_on(seconds: Float32) -> Bool:
    """Searches on between two frames, where the program has no threads: Mojo's in Dolly."""
    return external_call["tree_search_on", Int32](seconds) != 0


def on_display(var folder: String, side: Int, text: String, threads: Int, var acts: Optional[Acts], days: Float32, asks: String) raises:
    var display = Display()
    var shown = OnDisplay()
    var leases = Leases()
    var fingers: Optional[Fingers] = None
    try:
        fingers = Fingers()
    except:
        pass  # No fingers here.
    var width = Int(display.surface.width)
    var height = Int(display.surface.height)
    var city = opened(folder, side, width, height, text, threads, acts^, days, asks)
    var hands = Hands()
    var pace = Pace()
    var records = List[Record]()
    var touches = List[Touch]()
    var last = Int(perf_counter_ns())
    var drew = 0
    var busy = True
    var searches_for: Float32 = 0.008  # Between two frames: half of what the last one took.
    var buttoned = False
    while True:
        var ready: List[PollFd] = [PollFd(leases.input.records.fd, POLL_IN, 0), PollFd(leases.ending.descriptor(), POLL_IN, 0)]
        if fingers:
            ready.append(PollFd(fingers.value().records.fd, POLL_IN, 0))
        var searches = search_on(searches_for)
        _ = poll(Span(ready), 0 if searches else (1 if pace.owes() else (0 if busy else 60)))
        if ready[1].revents & POLL_IN or city.over:
            city.tell()
            return
        if len(ready) > 2 and ready[2].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            if touches and not buttoned:
                fingers.value().buttons(["next", "open", "all", "clear"])
                buttoned = True
            for touch in touches:
                if touch.phase == BUTTON:
                    city.key(Record.of_key("Tab" if touch.id == 0 else ("Enter" if touch.id == 1 else ("Home" if touch.id == 2 else "Escape")), PRESS))
                    continue
                var over = touch.phase == UP or touch.phase == CANCEL
                var record = Record.of(POINTER, PRESS if touch.phase == DOWN else (RELEASE if over else MOVE))
                record.a = touch.id + 1
                record.x = touch.x
                record.y = touch.y
                act(city, hands, record)
            busy = True
        if ready[0].revents & POLL_IN:
            records.clear()
            _ = leases.input.read(records)
            for record in records:
                if record.type == RESIZE:
                    if record.x > 0 and record.y > 0:
                        city.scale = max(Float32(Int(record.scale())) / 1000, Float32(1))
                        if Int(record.x) != city.width or Int(record.y) != city.height:
                            city.resize(Int(record.x), Int(record.y), city.part)
                        city.told = "?"
                    continue
                act(city, hands, record)
                # The whole screen's keys come without their text, which cher adds for a window.
                if record.type == KEY and record.action != RELEASE and record.modifiers & CONTROL == 0:
                    var letter = String(record.key())
                    if letter.count_codepoints() == 1:
                        city.type(letter)
            busy = True
        _ = pace.ready(display)
        if pace.owes():
            continue
        var now = Int(perf_counter_ns())
        var dt = Float32(Float64(now - last) / 1e9)
        busy = city.draw(min(dt, Float32(0.05)))
        searches_for = (dt * 0.5).clamp(0.008, 0.05)
        last = now
        if busy:
            if drew > 20:
                city.frames.append(dt)
                city.pace(dt)
            drew += 1
            var all: List[Rect] = [Rect(0, 0, city.stage.width, city.stage.height)]
            _ = shown.show(display, city.stage.device, city.stage.screen, city.stage.width, city.stage.height, all)
            _ = pace.presented(display)
            city.stage.lap(5)
        else:
            drew = 0


def in_window(var folder: String, side: Int, text: String, threads: Int, var acts: Optional[Acts], days: Float32, asks: String) raises:
    var window = Window.open("sweep", 1200, 750)
    var city = opened(folder, side, window.width, window.height, text, threads, acts^, days, asks)
    var hands = Hands()
    var records = List[Record]()
    var rows = List[UInt32]()
    var surfaced = False
    var waits = False  # For the manager's FRAME.
    var room = Room(window.id)
    var last = Int(perf_counter_ns())
    var busy = True
    var searches_for: Float32 = 0.008  # Between two frames: half of what the last one took.
    while True:
        var ready: List[PollFd] = [PollFd(window.events.fd, POLL_IN, 0)]
        var searches = search_on(searches_for)
        _ = poll(Span(ready), 0 if searches else (200 if waits else (0 if busy else (12 if room.eye else 60))))
        records.clear()
        _ = window.read(records)
        for record in records:
            if record.type == CLOSE or city.over:
                city.tell()
                return
            elif record.type == FRAME:
                waits = False
            elif record.type == RESIZE:
                city.scale = max(Float32(Int(record.scale())) / 1000, Float32(1))
                if Int(record.x) != window.width or Int(record.y) != window.height:
                    window.resize(Int(record.x), Int(record.y))
                    city.resize(window.width, window.height, 1)
                    surfaced = False
                city.told = "?"
            else:
                act(city, hands, record)
        if waits:
            continue
        room.tell(city)
        var now = Int(perf_counter_ns())
        var dt = Float32(Float64(now - last) / 1e9)
        busy = city.draw(min(dt, Float32(0.05)))
        searches_for = (dt * 0.5).clamp(0.008, 0.05)
        last = now
        if busy:
            show_in_window(window, city.stage.device, city.stage.screen, [Rect(0, 0, window.width, window.height)], surfaced, rows)
            waits = True
            city.stage.lap(5)


def opened(var folder: String, side: Int, width: Int, height: Int, text: String, threads: Int, var acts: Optional[Acts], days: Float32, asks: String) raises -> City:
    var began = Int(perf_counter_ns())
    _ = external_call["text_open", Int32]()
    var path = folder + "\0"
    var files = Int(external_call["tree_open", Int32](path.unsafe_ptr(), Int32(side)))
    if files < 1:
        raise Error("sweep: no files in " + folder)
    var walked = Int(perf_counter_ns())
    if acts and days > 0:
        acts.value().changed_lately(days)
    elif acts and days < 0:
        acts.value().watch()
    var city = City(files, side, width, height, text, threads, acts^)
    city.asks = asks
    print("sweep:", files, "files laid out in", (walked - began) // 1_000_000, "ms, on", city.stage.device.name(), "in", (Int(perf_counter_ns()) - walked) // 1_000_000, "ms")
    return city^


def print_times(folder: String, text: String) raises:
    """The search alone, twice at each count of threads: the first time reads what no search has read yet."""
    var root = folder + "\0"
    var began = perf_counter_ns()
    var files = external_call["tree_open", Int32](root.unsafe_ptr(), Int32(1024))
    print(files, "files found in", (perf_counter_ns() - began) // 1_000_000, "ms")
    var c = text + "\0"
    for threads in [1, 2, 4, 8, 16]:
        for _ in range(2):
            external_call["tree_search", NoneType](c.unsafe_ptr(), Int32(threads))
            while progress().running:
                if not search_on(1):
                    sleep(0.002)
            var p = progress()
            print(threads, "threads:", Int(p.seconds * 1000), "ms,", p.read, "files,", p.bytes // 1_000_000, "MB,", p.matches, "in", p.matched)


def main() raises:
    var threads = 0
    var follows = String()
    var speed: Float32 = 1
    var times = False
    var days: Float32 = 0
    var asks = String()
    var words = List[String]()
    var at = 1
    while at < len(argv()):
        var word = String(argv()[at])
        if word == "-j" and at + 1 < len(argv()):
            threads = Int(argv()[at + 1])
            at += 1
        elif word == "-f" and at + 1 < len(argv()):
            follows = String(argv()[at + 1])
            at += 1
        elif word == "-w" and at + 1 < len(argv()):
            days = Float32(Float64(argv()[at + 1]))
            at += 1
        elif word == "-a" and at + 1 < len(argv()):
            asks = String(argv()[at + 1])
            at += 1
        elif word == "-l":
            days = -1
        elif word == "-t":
            times = True
        elif word == "-x" and at + 1 < len(argv()):
            speed = Float32(Float64(argv()[at + 1]))
            at += 1
        else:
            words.append(word)
        at += 1
    var folder = words[0] if len(words) > 0 else String(".")
    var text = words[1] if len(words) > 1 else String()
    if times:
        print_times(folder, text)
        return
    var acts: Optional[Acts] = None
    if follows or days != 0:
        acts = Acts(follows, speed, folder)
    # A cell is a file's least; a record's folder is smaller, its houses larger.
    var side = 1024 if follows or days != 0 else 2048
    if getenv("DOLLY_WINDOWS"):
        in_window(folder, side, text, threads, acts^, days, asks)
    else:
        on_display(folder, side, text, threads, acts^, days, asks)
