"""A city of bricks, each some lines of the engine that moves it. This is the loop and the hands' way in; gravity.c and
Called as `gravity SOURCE BUILD`. ui.c keep everything, picture.mojo and stone.mojo draw it."""

from std.ffi import external_call
from std.sys import argv
from std.time import perf_counter_ns

from held import Leases
from pace import Pace
from picture import Picture
from tina import CONTROL, KEY, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SCROLL, PollFd, Record, poll
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import OnDisplay

comptime SLOW: Float32 = 0.024  # A picture's time, in seconds, over which fewer pixels are found.
comptime STILL = 90  # Pictures of a city at rest until nothing more is drawn.


def pointer(id: Int, phase: Int, x: Float32, y: Float32, other: Bool = False):
    external_call["ui_pointer", NoneType](Int32(id), Int32(phase), x, y, Int32(other))


def key(record: Record) raises:
    var name = String(record.key())
    var letters = name + "\0"
    var control = record.modifiers & CONTROL != 0
    if name.count_codepoints() == 1 and not control:
        external_call["ui_text", NoneType](letters.unsafe_ptr())
    _ = external_call["ui_key", Int32](letters.unsafe_ptr(), Int32(control))


def fitting(width: Int, height: Int, scale: Float32) -> Float32:
    """Of the screen's pixels a side, how many are found at first: a phone's are small and many."""
    var most: Float32 = 0.8e6 if scale >= 2 else 1.5e6
    var pixels = Float32(width * height)
    var part: Float32 = 1
    while pixels * part * part > most:
        part *= 0.92
    return part


def main() raises:
    if len(argv()) < 3:
        print("usage: gravity SOURCE BUILD")
        return
    var root = String(argv()[1]) + "\0"
    var build = String(argv()[2]) + "\0"
    _ = external_call["text_open", Int32]()
    var began = Int(perf_counter_ns())
    var bricks = Int(external_call["gravity_open", Int32](root.unsafe_ptr(), build.unsafe_ptr()))
    if bricks < 1:
        raise Error("gravity: no sources in " + String(argv()[1]))
    print("gravity:", bricks, "bricks after", (Int(perf_counter_ns()) - began) // 1_000_000, "ms")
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
    _ = external_call["ui_open", Int32](Int32(width), Int32(height), scale)
    var picture = Picture(bricks, width, height, fitting(width, height, scale))
    var pace = Pace()
    var records = List[Record]()
    var touches = List[Touch]()
    var eye = List[Float32](length=16, fill=0)
    var seen = List[Float32](length=16, fill=0)
    var start = Int(perf_counter_ns())
    var last = start
    var still = 0
    var buttoned = False
    var slow: Float32 = 0
    var was: Float32 = 0  # A picture's time before the last step down.
    var part_was: Float32 = 1
    var waits = 0
    var counted = 0
    while True:
        var ready: List[PollFd] = [PollFd(leases.input.records.fd, POLL_IN, 0), PollFd(leases.ending.descriptor(), POLL_IN, 0)]
        if fingers:
            ready.append(PollFd(fingers.value().records.fd, POLL_IN, 0))
        _ = poll(Span(ready), 1 if pace.owes() else (0 if still < STILL else 30))
        if ready[1].revents & POLL_IN:
            return
        if len(ready) > 2 and ready[2].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            for touch in touches:
                if touch.phase == BUTTON:
                    var save = String("s\0")
                    _ = external_call["ui_key", Int32](save.unsafe_ptr(), Int32(1))
                else:
                    pointer(Int(touch.id) + 1, 0 if touch.phase == DOWN else (2 if touch.phase == UP or touch.phase == CANCEL else 1), Float32(touch.x), Float32(touch.y))
            if not buttoned and len(touches) > 0 and touches[len(touches) - 1].phase == UP:
                # The page gets shorter for them: never under a finger, whose end would then be told elsewhere.
                fingers.value().buttons(["compile"])  # The page puts its Paste and Keyboard beside it.
                buttoned = True
            still = 0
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
                            _ = external_call["ui_open", Int32](Int32(width), Int32(height), scale)
                            picture.resize(width, height, fitting(width, height, scale))
                elif record.type == KEY and record.action != RELEASE:
                    if record.modifiers & CONTROL != 0 and record.key() == "c":
                        return
                    key(record)
                elif record.type == POINTER:
                    pointer(0, 0 if record.action == PRESS else (2 if record.action == RELEASE else 1), Float32(Int(record.x)), Float32(Int(record.y)), record.a == 2)
                elif record.type == SCROLL:
                    external_call["ui_scroll", NoneType](Float32(Float64(Int(record.y)) / (100_000.0 if record.action == 0 else 3_000.0)))
            still = 0
        _ = pace.ready(display)
        if pace.owes():
            continue
        var now = Int(perf_counter_ns())
        var dt = Float32(Float64(now - last) / 1e9)
        last = now
        _ = external_call["gravity_tick", Int32](Float64(now - start) / 1e9, Float64(min(dt, Float32(0.05))))
        var fresh = external_call["ui_frame", Int32](min(dt, Float32(0.05)), eye.unsafe_ptr()) != 0
        var moving = external_call["ui_moving", Int32]() != 0
        var gone: Float32 = 0
        for i in range(16):
            gone += abs(eye[i] - seen[i])
            seen[i] = eye[i]
        if fresh or moving or gone > 0.002:
            still = 0
        still += 1
        if still > STILL:
            continue
        # Too slow for this device: fewer pixels, then no light off other things; back where that made it no faster.
        if still < STILL and dt < 0.5:
            slow += dt
            counted += 1
            if counted == 45:
                var mean = slow / 45
                if was > 0 and mean > was * 0.88:
                    picture.bounce = True
                    if picture.part != part_was:
                        picture.resize(width, height, part_was)
                        external_call["ui_again", NoneType]()
                    waits = 12
                    was = 0
                elif waits > 0:
                    waits -= 1
                elif mean > SLOW and picture.bounce:
                    was = mean
                    part_was = picture.part
                    if picture.part > 0.42:
                        picture.resize(width, height, picture.part * 0.8)
                        external_call["ui_again", NoneType]()
                    else:
                        picture.bounce = False
                else:
                    was = 0
                slow = 0
                counted = 0
        picture.draw(eye, fresh, Int(external_call["ui_state", Int32]()), moving)
        _ = shown.show(display, picture.device, picture.screen, width, height, [Rect(0, 0, width, height)])
        _ = pace.presented(display)
