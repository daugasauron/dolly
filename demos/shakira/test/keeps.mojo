"""The file's bytes on the standard output, for a reader of PNG that is not ours."""
from std.sys import argv
from keepsake import png


def main() raises:
    var pixels = List[UInt32]()
    for y in range(301):
        for x in range(403):
            pixels.append(UInt32(x & 255) | UInt32(y & 255) << 8 | UInt32((x * y) & 255) << 16)
    with open(argv()[1], "w") as f:
        f.write_bytes(png(pixels, 403, 301))
