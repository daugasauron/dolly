# Makes what the page shows and rings while Blender starts, from the bench itself on Linux: wide.png and wide.bin, or upright ones.
#   BELL_FILE=church.body FIRST_TONES=church.tones FIRST=public/wide blender ... --python demos/bell/first.py    (1600x900, or 900x1600)
# wide.bin: float32 columns, rows, tones; a tone: float32 hertz, seconds, left, right, scale; a cell of the picture: int8 1 where the bell is,
# then an int8 a tone, how much a blow of 1 m/s there wakes it, times that scale. The formula is voice.c's.
import os
exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bell.py")).read(), "bell.py", "exec"))
COLUMNS, ROWS = 96, 54


# Its picture is the bench without words and bar, which the bench itself then stands in the place of.
def bare(self):
    self.drawn += 1


Bench.draw = bare


def write():
    app = bpy.app.driver_namespace.get("bell")
    if not app or app.drawn < 60:
        return 0.5
    global COLUMNS, ROWS
    if app.region.height > app.region.width:
        COLUMNS, ROWS = ROWS, COLUMNS
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-video_size", f"{app.window.width}x{app.window.height}", "-i", os.environ["DISPLAY"], "-frames:v", "1", os.environ["FIRST"] + ".png"], stdin=subprocess.DEVNULL)
    with open(os.environ["FIRST_TONES"], "rb") as file:
        count, points = np.fromfile(file, np.int32, 2)
        weight, _ = np.fromfile(file, np.float32, 2)
        tones = np.fromfile(file, np.float32, count * 4).reshape(-1, 4)
        shapes = np.fromfile(file, np.int16, count * points).reshape(count, points)
    assert points == len(app.points)
    ball = weight / 30
    radius, give = (3 * ball / (4 * math.pi * 7200)) ** (1 / 3), (1 - 0.34 ** 2) / 105e9 + (1 - 0.27 ** 2) / 170e9
    x = 2 * tones[:, 0] * 2.87 * (ball * ball * give * give / radius) ** 0.2
    woken = (shapes.T * tones[:, 3] * tones[:, 2] * np.abs(np.cos(np.pi / 2 * x) / (1 - x * x)) * ball * 1.5).astype(np.float32)
    woken *= 0.22 / np.sqrt((woken ** 2).sum(1)).max()
    side = 0.35 * np.sin(2.4 * np.arange(count))
    scale = np.abs(woken).max(0) / 127
    cells = np.zeros((ROWS, COLUMNS, count + 1), np.int8)
    for row in range(ROWS):
        for column in range(COLUMNS):
            if app.hits(app.region.x + (column + 0.5) * app.region.width / COLUMNS, app.region.y + app.region.height - (row + 0.5) * app.region.height / ROWS):
                at = np.argmin(((app.points - np.array(app.met[0], np.float32)) ** 2).sum(1))
                cells[row, column, 0], cells[row, column, 1:] = 1, np.rint(woken[at] / scale)
    with open(os.environ["FIRST"] + ".bin", "wb") as file:
        np.array([COLUMNS, ROWS, count], np.float32).tofile(file)
        np.stack([tones[:, 0], tones[:, 1], np.sqrt(0.5 + side / 2), np.sqrt(0.5 - side / 2), scale], 1).astype(np.float32).tofile(file)
        cells.tofile(file)
    print("FIRST", cells[..., 0].sum(), "cells", flush=True)
    app.hand.terminate()
    os._exit(0)


bpy.app.timers.register(write)
