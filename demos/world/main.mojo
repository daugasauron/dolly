"""A world whose height is twenty lines of C: this is the loop and the hands' way in. words.c keeps the text, fly.c the lands and the eye
over them; world_picture.mojo and world.mojo draw it. Called as `world FOLDER`, where land.c, fields.c, land.h and build.sh are."""

from std.ffi import external_call
from std.math import sqrt
from std.sys import argv
from std.time import perf_counter_ns

from world_picture import Host, Picture
from held import Leases
from pace import Pace
from tina import CONTROL, KEY, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, PollFd, Record, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import OnDisplay

comptime SLOW: Float32 = 0.0185  # A picture's time, in seconds, over which fewer pixels are found.
comptime FEW: Float32 = 0.5  # Of the screen's pixels a side: fewer only where 30 pictures a second need it.
comptime FEWEST: Float32 = 0.30


struct Detail(Movable):
    """How many of the screen's pixels a side are found, by how long pictures take: at once as few as should do, back where that made it
    no faster (then the card is not what is slow), and more again after a while in which all went well."""

    var full: Float32
    var part: Float32
    var before: Float32  # The part and the time before the last step down; 0 where the last step was none.
    var was: Float32
    var rose: Bool
    var rest: Int  # Rounds until it steps again.
    var well: Int  # Rounds that went well, and how many it takes to try more.
    var enough: Int
    var time: Float32  # This round's.
    var pictures: Int

    def __init__(out self, full: Float32):
        self.full = full
        self.part = full
        self.before = 0
        self.was = 0
        self.rose = False
        self.rest = 2
        self.well = 0
        self.enough = 50
        self.time = 0
        self.pictures = 0

    def after(mut self, seconds: Float32) -> Bool:
        """A picture took so long: whether the part is now another."""
        if seconds >= 0.5:
            return False  # The page was away, or a kernel was made.
        self.time += seconds
        self.pictures += 1
        if self.pictures < 12 and (self.time < 0.7 or self.pictures < 4):
            return False
        var mean = self.time / Float32(self.pictures)
        self.time = 0
        self.pictures = 0
        var old = self.part
        if self.was > 0:
            if mean > self.was * 0.9:
                self.part = self.before
                self.rest = self.enough
            self.was = 0
        elif self.rest > 0:
            self.rest -= 1
        elif mean > SLOW and (self.part > FEW or mean > 0.033):
            self.before = self.part
            self.was = mean
            self.part = max(self.part * sqrt(0.0155 / mean).clamp(0.5, 0.9), FEW) if self.part > FEW else max(self.part * sqrt(0.029 / mean).clamp(0.5, 0.9), FEWEST)
            if self.rose:
                self.enough = min(self.enough * 2, 1600)
            self.well = 0
            if self.part == old:
                self.was = 0
        elif self.part < self.full and mean < SLOW:
            self.well += 1
            if self.well >= self.enough:
                self.well = 0
                self.part = min(self.part * 1.2, self.full)
        self.rose = self.part > old
        return self.part != old


def pointer(id: Int, phase: Int, x: Float32, y: Float32, ms: UInt32):
    external_call["words_pointer", NoneType](Int32(id), Int32(phase), x, y, ms)


def key(record: Record) raises:
    var letters = String(record.key()) + "\0"
    external_call["words_key", NoneType](letters.unsafe_ptr(), Int32(record.action == RELEASE))


def fitting(width: Int, height: Int, scale: Float32) -> Float32:
    """Of the screen's pixels a side, how many are found at first: a phone's are small and many."""
    var most: Float32 = 1.0e6 if scale >= 2 else 2.1e6
    var part: Float32 = 1
    while Float32(width * height) * part * part > most:
        part *= 0.92
    return part


def send(picture: Picture) raises:
    """What is recorded goes to the page now: a batch that fills up while kernels are recorded can end in an empty submit, which the page
    refuses and the program ends. So a new size, what is large, and the kernels go apart. Out again once the Mojo runtime's `submit()` makes
    no room for itself (demos/mojo/Dollyfile-max; sizes-browser.mjs is the test)."""
    _ = picture.device.surface_handle(picture.head_at)


def main() raises:
    if len(argv()) < 2:
        print("usage: world FOLDER")
        return
    var folder = String(argv()[1])
    var land = folder + "/land.c\0"
    folder += "\0"
    _ = external_call["text_open", Int32]()
    if external_call["land_open", Int32](folder.unsafe_ptr()) == 0:
        raise Error("world: the land did not start")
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
    var scale: Float32 = 1
    if external_call["words_open", Int32](Int32(width), Int32(height), scale, land.unsafe_ptr()) == 0:
        raise Error("world: no land.c in " + String(argv()[1]))
    var picture = Picture(width, height, fitting(width, height, scale))
    picture.open(external_call["words_opening", Host]())
    # Twice: a program's first present is never seen (work/swarm/needs/10-first-present-unseen.md), and the next comes only after every kernel.
    for _ in range(2):
        _ = shown.show(display, picture.device, picture.screen, width, height, [Rect(0, 0, width, height)])
    var pace = Pace()
    var records = List[Record]()
    var touches = List[Touch]()
    var start = Int(perf_counter_ns())
    var last = start
    var buttoned = False
    var detail = Detail(picture.part)
    var least = picture.part
    while True:
        var ready: List[PollFd] = [PollFd(leases.input.records.fd, POLL_IN, 0), PollFd(leases.ending.descriptor(), POLL_IN, 0)]
        if fingers:
            ready.append(PollFd(fingers.value().records.fd, POLL_IN, 0))
        _ = poll(Span(ready), 1 if pace.owes() else 0)
        if ready[1].revents & POLL_IN:
            return
        if len(ready) > 2 and ready[2].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            for touch in touches:
                if touch.phase == BUTTON:
                    var done = String("Escape\0")
                    external_call["words_key", NoneType](done.unsafe_ptr(), Int32(0))
                else:
                    pointer(Int(touch.id) + 1, 0 if touch.phase == DOWN else (2 if touch.phase == UP or touch.phase == CANCEL else 1), Float32(touch.x), Float32(touch.y), touch.time)
                    if touch.phase == UP and not buttoned:
                        # Leaves the code. The page puts its Paste and Keyboard beside it, and gets shorter: never under a finger.
                        fingers.value().buttons(["done"])
                        buttoned = True
        if ready[0].revents & POLL_IN:
            records.clear()
            _ = leases.input.read(records)
            for record in records:
                if record.type == RESIZE:
                    if record.x > 0 and record.y > 0:
                        var by = max(Float32(Int(record.scale())) / 1000, Float32(1))
                        if Int(record.x) != width or Int(record.y) != height or by != scale:
                            width = Int(record.x)
                            height = Int(record.y)
                            scale = by
                            external_call["words_resize", NoneType](Int32(width), Int32(height), scale)
                            detail = Detail(fitting(width, height, scale))
                            picture.resize(width, height, detail.part)
                            send(picture)
                elif record.type == KEY:
                    if record.modifiers & CONTROL != 0 and record.action != RELEASE:
                        if record.key() == "c":
                            print("world:", external_call["land_fell", Int32](), "lands fell; of the pixels a side it drew", picture.part, "last,", least, "at least,", width, "x", height)
                            return
                    else:
                        key(record)
                elif record.type == POINTER:
                    pointer(0, 0 if record.action == PRESS else (2 if record.action == RELEASE else 1), Float32(Int(record.x)), Float32(Int(record.y)), 0)
        _ = pace.ready(display)
        if pace.owes():
            continue
        var now = Int(perf_counter_ns())
        var dt = Float32(Float64(now - last) / 1e9)
        last = now
        external_call["words_tick", NoneType](Float64(now - start) / 1e9, Float64(min(dt, Float32(0.05))))
        if detail.after(dt):
            picture.resize(width, height, detail.part)
            send(picture)
            least = min(least, detail.part)
            external_call["words_again", NoneType]()
        var new_words = external_call["words_paint", Int32]() != 0
        picture.bring(new_words)
        send(picture)
        picture.draw(new_words)
        _ = shown.show(display, picture.device, picture.screen, width, height, [Rect(0, 0, width, height)])
        _ = pace.presented(display)
