# The harness that judges "feels native": a drag measured on the screen, beside the browser's own best

- STATUS: OPEN
- PRIORITY: 648
- TAGS: cher,whitney,aretha,performance,tests

## State (17 December 2026, 09:40)

Not started. Step 1 of `work/fable-cher-plan/PLAN.md`; under
`tasks/20261216-235134-cher-native-feel`. Touches only `demos/cher/test/`; rebuilds nothing.

## Why

The owner, 17 December: "Especially dragging windows around stutters and isn't smooth. This is what
I want to be smooth on the mojo stack." and "I want the first steps to be done right." Every later
step is judged by one tool, so it comes first.

This morning's probe (`/tmp/claude-1000/s/372183105665/scratchpad/drag/measure.mjs`) counts
`__dolly.gpu.stats.frames` at the page's animation frames and sends synthetic `pointermove`s from
inside the page. It cannot say:
- whether a counted frame showed a new place of the window (two presents in one refresh count
  twice; a present of an old frame counts once);
- how long the pointer's place took to reach the screen (input to photon);
- how much of either is the browser's and the machine's: under load 30 Chrome's own page got 29.5
  frames a second, so its 19.5 shown is not Dolly's alone.

## What it measures

A drag of the ImGui window "Hello, world!" on workspace 2 of the cher image, 10 s at a constant
600 px/s, left and right along one row, so its title bar stays on one screen row. R is the refresh
interval (16.7 ms on Xvfb).

- **N1 frame rate**: refresh intervals in which the title bar took a new place, of all of them.
- **N2 pacing**: the intervals between two places: median, 95th and 99th percentile, worst.
- **N3 input to photon**: for each place seen, how long before it the pointer was there: median,
  95th percentile.
- The same three for **the control**, run in the same minute, and the load average.

**A second scenario, the one Ladybird is judged by** (the owner, 17 December 09:32: "The next step
is to get ladybird running on whitney on workspace 2"): a scroll. A window whose content is
horizontal bands of colour 40 px high (the stand-in `bitmap-window` of
`tasks/20261217-003902-whitney-bitmap`, then Ladybird on the long page of
`demos/ladybird/test/ladybird-latency.mjs`, whose lines are such bands) is scrolled by wheel
notches through the browser's own input path (`page.mouse.wheel`), one notch for L2 of the plan
(to its first frame) and a notch every refresh for 5 s for N1 and N2. The capture is a 1-pixel-wide
column (`-video_size 1x850`); a "place" is the offset of the bands in it; N3 is the lag of that
offset behind the notches sent. Same control (the control page scrolls a banded canvas on `wheel`),
same analysis; the scenario is an argument (`drag` or `scroll`). Build `drag` first, since its
program exists today; `scroll` is added with the stand-in.

## Steps

1. `demos/cher/test/feel-measure.mjs` (not named `-browser`: the suites do not run it, and
   importing a browser test runs it). Usage:
   `DISPLAY=:160 node demos/cher/test/feel-measure.mjs firefox|chromium URL|control OUT`.
   Take the launch lines from the morning's probe (Chrome: `--enable-unsafe-webgpu
   --use-angle=vulkan --enable-features=Vulkan,VulkanFromANGLE --ozone-platform=x11`; Firefox:
   `dom.webgpu.enabled`), viewport 1600x900, headful. It refuses `DISPLAY=:1` and an unset one.
2. The pointer through the browser's own input path: `page.mouse.down()`, then `page.mouse.move`
   at 125 a second from Node, each logged as (wall-clock ms, x). Not `dispatchEvent`: synthetic
   events skip the browser's own alignment of moves to frames, which a real mouse gets. (`xdotool`
   is not installed; do not install it for this.)
3. The screen: `ffmpeg -f x11grab -framerate 120 -video_size 1600x1 -i $DISPLAY+X,Y` with
   `-use_wallclock_as_timestamps 1`, raw RGB to a pipe: one row of pixels through the title bar,
   4.8 KB a capture, each with its wall-clock time (`-vf showinfo`, or the first capture's time
   plus n/120 if they agree within a millisecond over 10 s: check once and keep the simpler). The
   row's Y is found once before the drag from a screenshot: the row where ImGui's active title
   colour (StyleColorsDark's TitleBgActive) runs longest under the pointer.
4. The analysis, in the same file: the title bar's left edge in each capture (first pixel of the
   title colour); a "place" is a run of captures with the same edge. N1 and N2 from the places'
   times. N3: the pointer's log is a straight ramp between turns, so each place maps to the time
   the pointer was there; the lag is the capture's time minus that, less the grab offset inside
   the window (constant, taken from the first second at rest). Captures within 150 ms of a turn
   are left out. Output: one JSON line and a table row.
5. The control: `demos/cher/test/feel-control.html` with its Worker, served by the harness itself
   on a port of its own: `pointermove` on the page, a `postMessage` to a Worker, a WebGPU pass on a
   transferred canvas that draws a bar of the title colour at the pointer's x on the same row. No
   Dolly code. `feel-measure.mjs ... control` measures it with the same pointer, capture and
   analysis. Its N1 to N3 are the best this browser gives on this display under this load.
6. A check of the tool itself, before any Dolly number is believed: the control at rest gives one
   place; the control dragged with nothing else running gives N1 of at least 99% in both browsers
   (if it does not, the display or the capture is the limit: say so in this task and fix the setup,
   not the target).
7. Keep the in-page counters of the morning's probe as a second column (frames counted by gpu@0,
   the page's animation frames): they are what step 2's counts start from.

No sleeps as waits for readiness: the harness waits for `__dolly.gpu.stats.frames` to grow, for the
workspace key's effect by a screenshot's title colour, and for the capture's first frame.

## Rules

- A private Xvfb with the hardware adapter, as this morning; never `:1`.
- No run from the core round's suites to its end (`work/night-1201`): it uses the hardware GPU.
  Building stages load the CPUs: record `/proc/loadavg` with every run, and when the load is over
  4 pin the browser (`taskset`) to CPUs the round is kept off, or wait.
- It is a measuring tool, not a test: it asserts nothing and is in no suite.

## Verify

- The control, quiet machine: N1 at least 99%, N2 median 1 R, in Firefox and Chrome; N3 printed
  (expected 2 to 3 R; it is the browser's).
- The SDL path cannot be run again (cher dropped it), so the tool is checked against this
  morning's whitney figures taken the old way: Firefox 54.8 shown a second, Chrome 19.5, both
  under load 30. Under comparable load the new N1 must not be higher than those (it counts fewer
  frames, never more).
- Three runs of the same build in the same minute: N1 within 2 points, N3's median within 4 ms. If
  not, the tool is not ready.

## Done when

- `feel-measure.mjs`, `feel-control.html` and its Worker are on feature/cher-day; a run prints N1,
  N2, N3 for cher and for the control, with tree, browser, display and load.
- The control's and the repeat figures above are written into this task.
- `tasks/20261217-003102-feel-baseline` can start.
