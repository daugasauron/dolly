"""A world whose height is twenty lines of C: this is the loop and the hands' way in. words.c keeps the text, fly.c the lands and the eye
over them; world_picture.mojo and world.mojo draw it. Called as `world FOLDER`, where land.c, fields.c, land.h and build.sh are."""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns

from world_picture import Picture
from held import Leases
from pace import Pace
from tina import CONTROL, KEY, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, PollFd, Record, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import OnDisplay

comptime SLOW: Float32 = 0.022  # A picture's time, in seconds, over which fewer pixels are found.


def pointer(id: Int, phase: Int, x: Float32, y: Float32):
    external_call["words_pointer", NoneType](Int32(id), Int32(phase), x, y)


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
    var pace = Pace()
    var records = List[Record]()
    var touches = List[Touch]()
    var start = Int(perf_counter_ns())
    var last = start
    var buttoned = False
    var slow: Float32 = 0
    var was: Float32 = 0  # A picture's time before the last step down.
    var waits = 0
    var counted = 0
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
            if touches and not buttoned:
                fingers.value().buttons(["done"])  # Leaves the code. The page puts its Paste and Keyboard beside it.
                buttoned = True
            for touch in touches:
                if touch.phase == BUTTON:
                    var done = String("Escape\0")
                    external_call["words_key", NoneType](done.unsafe_ptr(), Int32(0))
                else:
                    pointer(Int(touch.id) + 1, 0 if touch.phase == DOWN else (2 if touch.phase == UP or touch.phase == CANCEL else 1), Float32(touch.x), Float32(touch.y))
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
                            picture.resize(width, height, fitting(width, height, scale))
                elif record.type == KEY:
                    if record.modifiers & CONTROL != 0 and record.action != RELEASE:
                        if record.key() == "c":
                            return
                    else:
                        key(record)
                elif record.type == POINTER:
                    pointer(0, 0 if record.action == PRESS else (2 if record.action == RELEASE else 1), Float32(Int(record.x)), Float32(Int(record.y)))
        _ = pace.ready(display)
        if pace.owes():
            continue
        var now = Int(perf_counter_ns())
        var dt = Float32(Float64(now - last) / 1e9)
        last = now
        external_call["words_tick", NoneType](Float64(now - start) / 1e9, Float64(min(dt, Float32(0.05))))
        # Too slow for this device: fewer pixels; back where that made it no faster.
        if dt < 0.5:
            slow += dt
            counted += 1
            if counted == 45:
                var mean = slow / 45
                if was > 0 and mean > was * 0.88:
                    picture.resize(width, height, min(picture.part * 1.25, 1))
                    external_call["words_again", NoneType]()
                    waits = 12
                    was = 0
                elif waits > 0:
                    waits -= 1
                elif mean > SLOW and picture.part > 0.40:
                    was = mean
                    picture.resize(width, height, picture.part * 0.8)
                    external_call["words_again", NoneType]()
                else:
                    was = 0
                slow = 0
                counted = 0
        picture.draw(external_call["words_paint", Int32]() != 0)
        _ = shown.show(display, picture.device, picture.screen, width, height, [Rect(0, 0, width, height)])
        _ = pace.presented(display)
