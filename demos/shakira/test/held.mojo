"""The room behind a phone's glass, natively: the phone is turned to every side, as /dev/motion would tell it.
Checks that what hangs at the glass stays where it is on the screen, and writes the frames, RGBA, to the
file named.  Usage: held WIDTH HEIGHT PICTURES FILE"""

from std.ffi import external_call
from std.math import cos, sin
from std.sys import argv

from hall import ARC, Hall
from look import add
from space import Turn, vec
from stage import Sheet, Stage
from tina import NEW, Change


def main() raises:
    var width = Int(argv()[1])
    var height = Int(argv()[2])
    _ = external_call["text_open", Int32]()
    var hall = Hall(width, height)
    var stage = Stage(width, height)
    var sheets = List[Sheet]()
    add(stage, sheets, "ocean", 960, 540, "sailing.mp4")
    add(stage, sheets, "fluid", 960, 540, "fluid")
    add(stage, sheets, "blocks", 900, 660, "ClassiCube")
    add(stage, sheets, "airtime", 960, 540, "Airtime")
    add(stage, sheets, "term", 960, 600, "terminal")
    for i in range(len(sheets)):
        hall.open(Change(NEW, UInt64(i + 1), sheets[i].width, sheets[i].height, 0, 0, False, "default", 0, "window"))
        var kept = hall.sheets[i].copy()
        hall.sheets[i] = sheets[i].copy()
        hall.sheets[i].at = kept.at
        hall.sheets[i].seen = 0
        hall.sheets[i].lit = kept.lit
        hall.fit(i)
        hall.windows[i].opened = True
    hall.lay(ARC)
    # Held leaning back, facing anywhere: that is straight ahead.
    var start = Turn.of(2.1, -0.6)
    var farthest: Float32 = 0
    var widest: Float32 = 0
    var at_first = vec(0, 0, 0)
    with open(String(argv()[4]), "w") as out:
        for f in range(420):
            var t = Float32(f) / 60
            var way = max(t - 2, Float32(0))
            var turned = Turn.of(2.1, -0.6) * Turn.about(vec(0, 1, 0), 0.42 * sin(way * 1.9)) * Turn.about(vec(1, 0, 0), 0.30 * sin(way * 1.2))
            # As the page rounds it.
            hall.tilt.take(
                Turn(
                    Float32(Int(turned.x * 1000)) / 1000, Float32(Int(turned.y * 1000)) / 1000, Float32(Int(turned.z * 1000)) / 1000,
                    Float32(Int(turned.w * 1000)) / 1000,
                ).whole()
            )
            hall.now = f * 1000 // 60
            _ = hall.step(1.0 / 60)
            stage.floor = hall.floor()
            stage.metre = hall.metre()
            stage.set(hall.shown(), hall.eye, t, 0.1)
            stage.draw()
            if f > 118:
                var i = hall.find(hall.focused())
                var hit = stage.meet(i, hall.eye.at, stage.ray(hall.eye, Float32(width) * 0.3, Float32(height) * 0.5))
                if f == 119:
                    at_first = vec(hit.x, hit.y, 0)
                farthest = max(farthest, max(abs(hit.x - at_first[0]), abs(hit.y - at_first[1])))
                widest = max(widest, abs(hall.eye.across))
            stage.device.synchronize()
            var pixels = List[UInt32](length=width * height, fill=0)
            stage.device.read(stage.screen, 0, pixels.unsafe_ptr(), len(pixels))
            out.write_bytes(Span(unsafe_ptr=pixels.unsafe_ptr().unsafe_bitcast[UInt8](), length=len(pixels) * 4))
    print("the eye went", widest, "pixels to the side; the front window's points", farthest, "pixels at most")
