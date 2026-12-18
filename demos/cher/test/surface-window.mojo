"""A window whose frames aretha's compositor draws, then how long each damage took to be shown:
`surface-window gpu|file WIDTH HEIGHT FRAMES LOG`. On `gpu` the compositor's device is the
program's accelerator and its screen the window's surface (`surface HANDLE`), which the manager
imports; on `file` it is the CPU and the rows go into the frame file, as window.c's do (tina's
`show_in_window` either way). Each frame
draws the whole window, names it as damage, and waits for FRAME (the last damage is on the
screen); the log gets "shown after MEDIAN ms (median), P95 ms (95th percentile)"."""

from std.pathlib import Path
from std.sys import argv
from std.time import perf_counter_ns

from aretha import Rect
from aretha.compositor import Compositor
from aretha.draws import Draw
from tina.device import Device
from tina.files import PollFd, POLL_IN, poll
from tina.shown import show_in_window
from tina.windows import FRAME, Record, Window


def main() raises:
    var on_gpu = argv()[1] == "gpu"
    var width = Int(argv()[2])
    var height = Int(argv()[3])
    var frames = Int(argv()[4])
    var window = Window.open("surface", width, height)
    var compositor = Compositor(width, height, Device(cpu=not on_gpu))
    var surfaced = False
    var rows = List[UInt32]()
    var shown = List[Float64]()
    var records = List[Record]()
    var waiting = List[PollFd]()
    waiting.append(PollFd(window.events.fd, POLL_IN, 0))
    for frame in range(frames):
        var draws = List[Draw]()
        draws.append(Draw.fill(Rect(0, 0, width, height), 0xFF1C1C1C + UInt32(frame % 64)))
        draws.append(Draw.fill(Rect(frame * 7 % (width - 64), height // 3, 64, 64), 0xFF5CD4F2))
        compositor.draw(draws, [Rect(0, 0, width, height)])
        var damaged = perf_counter_ns()  # From the damage's writing: the manager may run before it returns.
        show_in_window(window, compositor.device, compositor.screen, [Rect(0, 0, width, height)], surfaced, rows)
        var drawn = False
        while not drawn:
            _ = poll(Span(waiting), -1)
            records.clear()
            _ = window.read(records)
            for record in records:
                drawn = drawn or record.type == FRAME
        shown.append(Float64(perf_counter_ns() - damaged) / 1e6)
    sort(shown)
    Path(argv()[5]).write_text(String(
        "shown after ", shown[len(shown) // 2], " ms (median), ", shown[len(shown) * 95 // 100],
        " ms (95th percentile), ", "gpu" if on_gpu else "file", " ", width, "x", height, "\n"))
