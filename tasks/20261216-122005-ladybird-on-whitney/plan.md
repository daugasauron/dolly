# Ladybird on whitney on workspace 2, feeling native: plan for the first steps

17 December 2026, 09:40 JST (second version: the owner's goal moved at 09:32 from the ImGui drag to
Ladybird). Read and planned only: no code changed, nothing built, no browser run. Read: the owner's
messages of 13-17 December (`owner-messages.md` beside this file), the memory notes on the Mojo
stack, `work/desktop-design-2026-12-15.md`, the tasks of section 10, the code of `work/laneb-win`
at 6bcaa1f17 (feature/cher-day), `demos/ladybird`, and upstream's `UI/` at the pinned 48f845b3b
(from `.cache/ladybird-68f4ca76….tar.gz`). What is marked "predicted" comes from reading code and
is not a fact until measured.

## 1. The goal, in the owner's words

- 17 Dec 09:32, after the whitney drag numbers: "This is a lot better. The next step is to get
  ladybird running on whitney on workspace 2."
- 17 Dec: "The goal of the new mojo stack is that it feels native." "Especially dragging windows
  around stutters and isn't smooth. This is what I want to be smooth on the mojo stack."
- 17 Dec: "I want nothing SDL related on cher. workspace 1 is terminal, workspace 2 is a demo of
  some imgui app using whitney. Thats it. The current setup with the top pane, keybinds etc is ok."
- 16 Dec: "My idea was to replace Qt in ladybird with whitney, since I do NOT want to use X at all
  in this env, only aretha and the mojo stack." "I think the APIs needed to render ladybird is a
  great foundation of what kind of calls/function is needed in tina."
- 17 Dec: "they use the tina library inside the compiled program ... programs don't need to know
  anything about aretha.. they only need whitney".
- 15 Dec: "I want performance and hardware acceleration to be priority one in this experiment."
  "Absolute focus on snappiness and performance." "I want to be able to spam F1 F2 F1 F2 and it
  should be instant to switch." The managers "should ONLY manage windows".
- 10 Dec: "I want A LOT OF PROGRESS before warranting a rebuild." 8 Dec: "There should be NO flaky
  tests in the suite." 17 Dec: "I want the first steps to be done right."

So the cher image becomes: cher + bar, the Mojo terminal on workspace 1, Ladybird on whitney on
workspace 2 (imgui-whitney there only until the browser runs), nothing of SDL, X or Qt. Each step
on the way is judged by the native-feel measurement, not by "a page appears".

## 2. "Feels native" as numbers

R is the refresh interval (16.7 ms at 60 Hz, the private Xvfb's). Measured on the screen (the X
framebuffer), each beside the control: a plain page that draws with WebGPU in a Worker at the
pointer, the best this browser gives on this display under this load.

| # | What | Target | Today |
| --- | --- | --- | --- |
| N1 | Frames while something moves steadily (a scroll, a drag) | a new position in at least 99% of refresh intervals, when the program's own frame fits in one | imgui-whitney under load 30: Firefox 54.8/s, Chrome 19.5/s (page's own 29.5/s) |
| N2 | Pacing | interval between two positions: median 1 R, 99th percentile at most 2 R, never 3 R | same run: Firefox median 17.1, worst 103 ms; Chrome median 61.6, worst 131 ms |
| N3 | Input to photon | median at most the control's + 1 R, 95th percentile + 2 R, plus the program's own frame | not measured |
| N4 | Work per frame shown | program frames and cher presents 1.0 each per page frame; bytes to the GPU: the lists, and pixels only where the program's pixels are born on the CPU | 211 frames counted by the GPU Worker against 119 page frames (1.8) |
| N5 | Idle | cher presents 0/s; cher's kernel calls at most 2/s | not measured |
| N6 | `` ` w 1 `` / `` ` w 2 `` and a key's echo in the terminal | the control's + 1 R | not measured |

**For Ladybird**, whose pixels are painted on the CPU by WebContent (Skia, in Wasm), the stack is
judged by what it adds, and LibWeb's own time is reported beside it as upstream's:

| # | What | Target | Reference |
| --- | --- | --- | --- |
| L1 | The stack's share of a frame: from `on_ready_to_paint` to the manager's present submitted (frontend, whitney, aretha, the upload, cher) | at most 4 ms for a 1600x850 view | predicted 10 ms or more for the upload alone (section 4, P6) |
| L2 | A wheel's notch on the long page of `demos/ladybird/test/ladybird-latency.mjs`: to its first frame | no slower under cher than the Qt build alone on the display lease: 32 to 48 ms | Qt on the lease 32-48 ms; Qt on X 62-94 ms (tasks/20261124-220902-ladybird-app) |
| L3 | Steady scrolling (a notch every R for 5 s): N1 and N2 | N1 at least min(99%, R / WebContent's paint time); no gap of 3 R | not measured |
| L4 | A key in the address line | N6's target | Qt: 17 ms to its first frame |
| L5 | The closure | no qtbase, no X, no SDL in the package; its size written down | today 223 MB with Qt |

The budget of one frame of the stack's own work (it must fit in 12 ms of 16.7 beside the program):

| Stage | Budget |
| --- | --- |
| page's pointer event to a record cher can read | 1.0 ms |
| cher: wake, read, route, write the window's events | 0.5 ms |
| program: its own frame (ImGui 2 ms; Ladybird: LibWeb's, reported apart) | - |
| whitney + aretha: the list, bins, encoding, a bitmap's upload, the batch sent | 2.5 ms |
| cher: wake on the damage, draws, batch, present | 1.0 ms |
| GPU Worker: both batches parsed, encoded, submitted | 1.5 ms |
| GPU: the program's dispatch, the copy, cher's dispatch, the present pass | 3.0 ms |
| kernel round trips per frame shown | program at most 8, cher at most 8, none while waiting for the page's frame |

## 3. The frame path, hop by hop (laneb-win 6bcaa1f17)

A "round trip" is one system call: the program's Worker copies the request into its mailbox in
kernel memory and blocks; the kernel Worker wakes, runs the call, answers and notifies
(`page/process-supervisor.mjs`, `#syscall`, `#signal`). Every program's calls and every GPU
dispatch go through that one Worker.

### Down: the pointer to the program (any whitney program)

| # | Hop | Code | Copies, calls, waits |
| --- | --- | --- | --- |
| 1 | The browser gives the page a `pointermove` | `host/input/input.mjs` | Chrome aligns moves to its frames: a wait of up to 1 R that is the browser's |
| 2 | Page to the runtime Worker | `post` -> `send` | one message |
| 3 | The Worker writes the record into input@0's ring and notifies | `writeRecord`; `serviceOnNotify` -> `serviceDeferred` | every blocked call of every process is tried again (watch; small with six processes) |
| 4 | cher's `poll` returns; it reads `/dev/input` | `demos/cher/cher.mojo`, `tina.read_records` | 2 round trips |
| 5 | cher routes the record into the window's own pixels | `desk.mojo` `route`, `forward` | none |
| 6 | cher writes it to the window's events pipe | `Manager.deliver`: one `write` a record | 1 round trip a record |
| 7 | The program reads its records | imgui: `main.cpp` (`poll`, `whitney_read` twice); Ladybird: a `Core::Notifier` on `whitney_fd` | 2 to 3 round trips |
| 8 | Ladybird only: the frontend makes a `Web::MouseEvent` or `KeyEvent` and LibWebView sends it to WebContent | `enqueue_input_event`; WebContent is a thread of the same process here (`demos/ladybird/README.md`) | IPC over a socket pair inside the process: kernel round trips, count unknown |

### Up: the program's frame to the page

| # | Hop | Code | Copies, calls, waits |
| --- | --- | --- | --- |
| 9 | The program makes its frame | ImGui: draw data. Ladybird: WebContent paints the view into a shared BGRA bitmap and says so (`on_ready_to_paint`) | Ladybird: Skia on the CPU, the whole view, LibWeb's time |
| 10 | The frame becomes whitney draws | ImGui: a fill and a triangle a triangle. Ladybird: the bitmap into a whitney image (`whitney_image_rows`), one `whitney_blit`, the chrome line (`whitney_fill`, `whitney_text`) | Ladybird, predicted: a copy of the whole bitmap into aretha's image (`compositor.mojo` `write_rows`, 5.4 MB), after a byte swap if the image cannot take BGRA |
| 11 | aretha bins and encodes; an image's changed rows go up | `_draw_gpu`, `_take_up` -> `write_image` -> libmojo-gpu `upload` (512 KiB a record, 1 MiB a gpu@0 packet) | ImGui: lists only. Ladybird, predicted: 11 packets a frame, each copied program -> mailbox -> GPU Worker -> `writeBuffer`, each a round trip through the kernel Worker |
| 12 | One compute dispatch into the window's own buffer, its surface | `gpu.mojo` `Resident.compose` | on the GPU |
| 13 | The batch goes; the window says what changed | `whitney/window.mojo` `show` (`surface_handle` -> `send`), `Window.damage` | 2 round trips; the GPU Worker runs all programs' batches one at a time |
| 14 | cher's `poll` returns; it reads `/dev/win/wm` | `Manager.changes` (reads until EAGAIN, and on every pass of the loop) | 3 round trips, +1 on every pass with nothing |
| 15 | cher composes: the changed rows copied from the surface into cher's pixels buffer, one dispatch into its screen buffer, a present pass | `desk.mojo` `draw`, `_take_up` -> `copy_surface`, `screen.mojo` `show` -> `enqueue_present` | three passes over the window on the GPU; 1 round trip |
| 16 | The GPU Worker copies the scope's texture into the canvas's and submits | `host/gpu/worker.mjs` `DOLLY_GPU_SUBMIT` | a fourth pass |
| 17 | The browser shows the Worker's canvas | the browser | 1 to 2 R that are the browser's |
| 18 | cher learns the page showed a frame and tells the windows FRAME | `pace.mojo`, `Display.shown`; a 1 ms `poll` meanwhile | 3 round trips each pass, every 1 to 4 ms, then a `write` a window |

## 4. What the code and the first figures predict

First figures of the whitney path (main agent, 17 December about 09:25; the morning's probe, 2 s
drag of an ImGui window, frames counted inside the page; **under load 30 on 16 cores**; rows in
`/tmp/claude-1000/s/372183105665/scratchpad/drag/wdrag-firefox.json` and
`/tmp/claude-1000/s/372183105665/scratchpad/drag/wdrag-chromium.json`): Firefox 54.8 frames shown a
second (SDL path 33), gaps median 17.1, 90th percentile 19.6, worst 103 ms, page's own frames
59.3/s, GPU Worker 211 frames in the 2 s; Chrome 19.5 shown a second, gaps 61.6 / 94 / 131 ms,
page's own frames 29.5/s; imgui-whitney's own counter 22.97 ms a frame idle. They are not a
baseline (the load), they do not show the screen, and in Chrome the browser's own frames were
starved, which only the control separates from Dolly's doing.

- **P1. Two frames drawn for each one shown.** `Pace.presented` tells FRAME at once when nothing
  is on its way; the program draws again within milliseconds; cher is not yet "owed" and presents
  that one too in the same refresh. 211 frames against 119 page frames fits. For Ladybird this
  would be two bitmap uploads a refresh.
- **P2. cher's wait is system calls**: the 1 ms poll, a `read` that is not readable and a `shown`
  each pass (hop 18).
- **P3. ImGui pays for the whole window every frame.** No longer on the way: imgui-whitney leaves
  workspace 2 when the browser runs. Not acted on.
- **P4. Four passes over the screen on the GPU** for one window that fills it. Measured; acted on
  only if the GPU's stage is over 3 ms.
- **P5. Every wake retries every blocked call.** Core; watch.
- **P6. Ladybird's pixels cross the CPU-to-GPU edge every frame, through the kernel Worker.** A
  1600x850 view is 5.4 MB. Through whitney as it is: a swap, a copy into aretha's image, then 11
  gpu@0 packets. This morning's trace of the SDL path, where cher uploaded about 140 MB/s of rows
  the same way, had the kernel Worker 26% in the GPU's dispatch: about 1.9 ms a megabyte, so about
  10 ms a Ladybird frame, four times L1's budget, before LibWeb's own paint. It is the SDL path's
  disease again unless the bitmap path is settled first. It can be measured and fixed without
  Ladybird, with a stand-in program (step 3).
- **P7. Mojo's objects in a threaded program.** Ladybird is linked `-pthread`, its helpers threads
  of one shared memory (threads@0, dso@0). libwhitney.a is a Mojo object with Mojo's runtime
  (`-lmojo-rt -lmojo-gpu`), whose runtime "is one thread". Whether it links into and runs in such
  a program is unknown, and finding out inside a 47-minute build is the wrong place: a 30-line
  threaded program answers it in minutes (step 2).

## 5. Where each change lives

| Place | What | Cost |
| --- | --- | --- |
| `demos/whitney` | the package, the BGRA image, the bitmap's way up, clip functions | minutes: its users' packages |
| `demos/aretha` | an image's format, the upload | natively in 15 s for logic (`work/mojo-native`); images for the GPU path |
| `demos/tina` | the bindings; feature/tina-library (queued for the next round) makes it the compiled carrier of aretha@0's record | whitney's users |
| `demos/ladybird` | the stages, UI/Dolly, the recipes | **2,847 s (47 min) for the `ladybird` image today, deps reused; 1,224 s more if `ladybird-deps` is reached** (measured this morning in the round's tree) |
| `demos/cher` | the image, the keys' place, pacing, the loop | minutes |
| `demos/mojo` (libmojo-gpu in Dollyfile-max) | how uploads become gpu@0 packets | max and everything on it: near-core, batch |
| core: `host/gpu`, `host/display`, `host/aretha/kernel.c`, `page/` | packet sizes, the frame clock, the system call path | waits for a round, weighed first |

The frontend includes `whitney.h` and nothing else of Dolly's: not `<dolly/aretha.h>`, not
`tina.h`, no path under `/dev`. whitney links tina; tina (compiled, feature/tina-library) carries
aretha@0's record, so Ladybird records it with no line of its own. Two corrections to
`tasks/20261216-122005-ladybird-on-whitney` follow: its recipe `USE`s whitney, not
`libdolly-aretha`, and declares no `aretha@0` itself; the clipboard is `whitney_clip_read` and
`whitney_clip_write`, which whitney forwards to tina, not `tina.h` in the frontend.

### How Ladybird is verified without rebuilding it

1. **Everything below the frontend is settled with stand-ins first**, built in a session in
   minutes: the threaded program of P7, and a bitmap window that paints as Ladybird's view does
   (a BGRA bitmap of the whole view each frame). The harness judges them.
2. **The build is cut in two stages** (step 4): `ladybird-libs` (LibWeb and the rest, the helpers'
   objects: the 47 minutes, kept) and the frontend's stage (UI/Dolly compiled, the link,
   `wasm-opt`). The frontend's sources enter only the last stage as their own `SOURCE`, so an edit
   of the frontend costs the link, not the libraries. The first build pays the 47 minutes once.
3. **The frontend's logic that needs no engine is plain C++** in files of its own (the DOM code
   table, click counting, the chrome line's editing), compiled and run by a session test in
   seconds.
4. **What needs the engine is checked by the page's own signal**: a test page writes what it got
   into `document.title`; the title is the window's (`title` line), read from `/dev/win/ID/ctl`.
   No pixel guess, no sleep.
5. Before any Ladybird build: `npm run image -- ladybird --plan` in `work/laneb-win`. Its
   `ladybird-deps` is of 13 December; if the plan would rebuild it, wait for round 16's images
   (built this morning on the new seed) rather than pay 20 minutes twice. The round's tree is not
   touched while it runs; no `dist` is copied whole.

## 6. The first steps, in order, and why

1. **The harness** (`feel-harness`). The judge: a 1-pixel capture of the X framebuffer
   (`ffmpeg -f x11grab`), the pointer and wheel through the browser's own input path, Firefox and
   Chrome, beside the control. Two scenarios: the ImGui drag (exists today) and a scroll of a
   banded page (the stand-in of step 3, then Ladybird). First because every step after it ends
   with its table, and the control says how much is the browser's.
2. **whitney as a package, and the threaded program** (`whitney-package`). `libwhitney.a` and
   `whitney.h` exported by a recipe (today they are built inside imgui-whitney's); the clip
   functions; a threaded C program that links it and draws while a second thread runs (P7).
   Second because Ladybird cannot `USE` what is not a package, and P7 is the one unknown that
   could change the design (a frontend on tina's C side with its own blit, if Mojo cannot live in
   a threaded program).
3. **The bitmap's way up** (`whitney-bitmap`). A BGRA image in whitney and aretha (the order
   changed on the GPU or in the blit, never per frame on the CPU), no second copy of the bitmap,
   and the upload measured with a stand-in program that paints 1600x850 every frame: L1's 4 ms.
   Third because P6 is the largest predicted cost of the whole goal, it is the stack's and not
   Ladybird's, and it is found and fixed here in minutes a try.
4. **Ladybird's build in two stages** (`ladybird-stages`). Recipes only. Its first build is the
   47 minutes: start it as soon as step 2 has answered P7, and do step 3 while it runs.
5. **UI/Dolly, the first page** (`ladybird-ui-dolly`). The frontend after upstream's UI/Gtk on
   `whitney.h`: the view shown, resize, pointer, wheel, keys and text, the title, the cursor,
   close, one flat chrome line with the address. Each build is the short stage.
6. **Ladybird on workspace 2 of cher** (`cher-ladybird`). The image's recipe, the keys' `place`,
   the home page; L1 to L5 and N6 measured by the harness; imgui-whitney leaves the image.
7. **cher's own costs, by what steps 1 and 6 measured**: one frame drawn per frame shown
   (`cher-pace`, P1), no empty system calls (`cher-loop-calls`, P2), the page's frame as a
   descriptor (`frame-descriptor`, core, next round), and the test that guards the counts
   (`feel-test`). After the browser runs because the owner's next step is the browser, and
   because Ladybird's frames, not ImGui's, are what they must be tuned on; `cher-pace` moves up
   to before step 6 if the harness's first run shows two frames a refresh (it doubles step 3's
   upload).

Each step ends with the harness's table before and after, in its task.

## 7. Not first, and why

- **ImGui's damage and aretha's cost of a frame of triangles** (written as tasks in this plan's
  first version, closed unstarted): imgui-whitney leaves workspace 2, and Ladybird draws one image.
- **LibWeb's own paint time.** Upstream's, in Wasm; reported beside every figure, not attacked
  here. (Skia's GPU backend into a gpu@0 buffer that is the window's surface would remove P6 and
  the paint from the CPU both; a project of its own, after the first page.)
- **Showing a window's surface with no copy** (P4), only if the GPU's stage is over 3 ms.
- **A wider gpu@0 packet or pixels taken from the program's memory** (core). Only if step 3 cannot
  reach 4 ms inside `demos/`; then weighed in that task for the next round's batch.
- **Dialogs, menus, tabs, the inspector, downloads**: after the first page.
- **The Qt build**: stays as it is for the X desktop demo and `ladybird-browser` until UI/Dolly
  passes its tests; then `ladybird-browser` becomes whitney under solo and Qt leaves the closure.
- **The colours in Firefox**: tasks/20261215-230803-yellow-turns-blue.

## 8. Rules the steps keep

- Measure first; every number names tree, browser, display and load. Timed runs are compared only
  with the control taken in the same minute. The first figures were at load 30: none is a baseline.
- Round 16 is building in `work/night-1201`: that tree is not touched; no hardware-GPU browser from
  its suites to its end; never `:1`.
- No test asserts a time; tests wait on the program's own signal; 10 of 10 alone in each browser
  before a round.
- Nothing in the core changes for this goal except what a measurement names; `frame-descriptor`
  is designed on a branch and waits for the next round with feature/terminal-at-open and
  feature/tina-library.
- The frontend knows whitney only. cher only manages windows. Nothing of X, SDL or Qt in the image.
- One Ladybird build at a time, and never for a question a stand-in can answer.

## 9. For the owner

- The refresh rate of the screen cher is judged on (the gate is written for 60 Hz).
- Nothing else: the Qt build's fate, the package split and the frontend's shape are decided above.

## 10. Tasks

Under `/home/daug/dev/dolly/tasks/`, in the order of section 6:

1. `20261217-003101-feel-harness`
2. `20261217-003901-whitney-package`
3. `20261217-003902-whitney-bitmap`
4. `20261217-003903-ladybird-stages`
5. `20261217-003904-ladybird-ui-dolly`
6. `20261217-003905-cher-ladybird`
7. `20261217-003102-feel-baseline`, `20261217-003103-cher-pace`, `20261217-003104-cher-loop-calls`,
   `20261217-003107-frame-descriptor`, `20261217-003108-feel-test`

Closed unstarted (section 7): `20261217-003105-imgui-whitney-damage`,
`20261217-003106-aretha-triangle-frame`; delete the two directories instead if preferred.

They hang under `20261216-122005-ladybird-on-whitney` (the design) and
`20261216-235134-cher-native-feel`. Related: `20261216-232328-tina-library`,
`20261216-125756-tina-h`, `20261215-132928-shared-gpu-surfaces`, `20261215-133140-whitney`,
`20261124-220902-ladybird-app` (the Qt build's latencies).
