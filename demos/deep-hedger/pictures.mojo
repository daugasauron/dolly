"""The pictures' kernels: the futures as light, and curves, over what the compositor has drawn."""

from std.math import exp, floor, log, sqrt

from law import Floats, number
from tina.device import Words

# The futures' picture, in `FAN` words, then each column's day.
comptime STRIDE = 0
comptime LEFT = 1
comptime TOP = 2
comptime TALL = 3
comptime LOW = 4  # The logarithm of the stock at the bottom and at the top.
comptime HIGH = 5
comptime COUNT = 6
comptime LIGHT = 7
comptime LAST = 8  # The last day.
comptime FAN = 16

# A panel of curves, in PANEL words, then CURVE words and its points a curve.
comptime POINTS = 4
comptime CURVES = 5
comptime ACROSS = 6
comptime PANEL = 8
comptime RED = 0
comptime ALPHA = 3
comptime HALF = 4  # Half the line's width.
comptime UNDER = 5  # How strongly the colour fills what is under the curve.
comptime CURVE = 6
comptime NOWHERE = Float32(-1e6)


@always_inline
def mixed(pixel: UInt32, red: Float32, green: Float32, blue: Float32, alpha: Float32) -> UInt32:
    var r = Float32(pixel & 255)
    var g = Float32((pixel >> 8) & 255)
    var b = Float32((pixel >> 16) & 255)
    r += (red - r) * alpha
    g += (green - g) * alpha
    b += (blue - b) * alpha
    return UInt32(Int32(r + 0.5)) | (UInt32(Int32(g + 0.5)) << 8) | (UInt32(Int32(b + 0.5)) << 16) | 0xFF000000


def fan[width: Int](x: Int, y: Int, glow: Floats, paths: Floats, data: Floats, wide: Int32):
    """A pixel of the futures: every future's line through it adds its light. The dear part of a
    picture, so only new futures are worked out: `lit` draws them."""
    glow[unsafe_offset=y * Int(wide) + x] = 0
    var count = number(data, COUNT)
    var day = data[unsafe_offset=FAN + x]
    var last = data[unsafe_offset=LAST]
    if day < 0 or day > last:
        return
    var t = min(Int(Int32(floor(day))), Int(Int32(last)) - 1)
    var part = day - Float32(t)
    var tall = data[unsafe_offset=TALL]
    var scale = tall / (data[unsafe_offset=HIGH] - data[unsafe_offset=LOW])
    # How many days a pixel to the side is.
    var step = abs(data[unsafe_offset=FAN + x + (1 if x == 0 else -1)] - day)
    var here = (data[unsafe_offset=HIGH]) * scale - Float32(y) - 0.5
    var sum = Float32(0)
    var row = t * count * 2
    var next = (t + 1) * count * 2
    for p in range(count):
        # `paths` has the logarithms.
        var a = paths[unsafe_offset=row + p * 2]
        var b = paths[unsafe_offset=next + p * 2]
        var off = (a + (b - a) * part) * scale - here
        if abs(off) < 40:
            var slope = (b - a) * scale * step
            var long = sqrt(1 + slope * slope)
            # A steep piece crosses more pixels: each gets less, so a day has the same light wherever it is drawn.
            sum += max(1.2 - abs(off) / long, 0) / long
    glow[unsafe_offset=y * Int(wide) + x] = 1 - exp(-sum * data[unsafe_offset=LIGHT])


def lit[width: Int](x: Int, y: Int, screen: Words, glow: Floats, shown: Floats, data: Floats, wide: Int32, was: Floats, ghost: Int32):
    """A pixel of the futures as shown, a part of its way to `glow`; with a ghost, in blue, where they were and are no more."""
    var at = y * Int(wide) + x
    var light = shown[unsafe_offset=at] + 0.2 * (glow[unsafe_offset=at] - shown[unsafe_offset=at])
    shown[unsafe_offset=at] = light
    var gone = max(was[unsafe_offset=at] - light - 0.08, 0) if ghost != 0 else Float32(0)
    if gone > 0.01:
        var at = (number(data, TOP) + y) * number(data, STRIDE) + number(data, LEFT) + x
        screen[unsafe_offset=at] = mixed(screen[unsafe_offset=at], 84, 168, 255, min(gone * 1.3, 0.9))
    if light > 0.002:
        var at = (number(data, TOP) + y) * number(data, STRIDE) + number(data, LEFT) + x
        # From a dark yellow to nearly white where many go.
        screen[unsafe_offset=at] = mixed(screen[unsafe_offset=at], 200 + 55 * light, 168 + 80 * light, 60 + 130 * light * light, light)


def logarithms[width: Int](x: Int, y: Int, paths: Floats, logs: Floats, count: Int32):
    """Each future's stock as its logarithm."""
    var at = (y * Int(count) + x) * 2
    logs[unsafe_offset=at] = log(paths[unsafe_offset=at])


def lines[width: Int](x: Int, y: Int, screen: Words, data: Floats, at: Int32):
    """A pixel of the panel of curves at word `at`."""
    var p = Int(at)
    var points = number(data, p + POINTS)
    var across = data[unsafe_offset=p + ACROSS]
    var where = (Float32(x) + 0.5) / across * Float32(points - 1)
    var i = min(Int(Int32(floor(where))), points - 2)
    var part = where - Float32(i)
    var middle = Float32(y) + 0.5
    var to = (number(data, p + TOP) + y) * number(data, p + STRIDE) + number(data, p + LEFT) + x
    var pixel = screen[unsafe_offset=to]
    var touched = False
    for c in range(number(data, p + CURVES)):
        var r = p + PANEL + c * (CURVE + points)
        var a = data[unsafe_offset=r + CURVE + i]
        var b = data[unsafe_offset=r + CURVE + i + 1]
        if a > NOWHERE and b > NOWHERE:
            var slope = (b - a) * Float32(points - 1) / across
            var v = a + (b - a) * part
            var cover = max(Float32(0), min(Float32(1), data[unsafe_offset=r + HALF] + 0.5 - abs(v - middle) / sqrt(1 + slope * slope)))
            if middle < min(a, b) - 1.5 or middle > max(a, b) + 1.5:
                cover = 0
            cover *= data[unsafe_offset=r + ALPHA]
            if middle > v:
                cover = max(cover, data[unsafe_offset=r + UNDER])
            if cover > 0:
                pixel = mixed(pixel, data[unsafe_offset=r + RED], data[unsafe_offset=r + RED + 1], data[unsafe_offset=r + RED + 2], cover)
                touched = True
    if touched:
        screen[unsafe_offset=to] = pixel
