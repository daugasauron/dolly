# A simple Dolly window system: windows as files (/dev/win), composed on the GPU, a replaceable window manager, X as one client

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: display,desktop,design,gpu

demos/windows is demos/cher since 15 December (the owner's name), its images cher, cher-phone and
cher-build; the paths below are the new ones.

## Shared GPU surfaces, the consumer (lane B, 15 December evening)

On feature/aretha, after proto/shared-surfaces (gpu@0's IMPORT, max build 13) was merged:
- aretha's `Compositor.surface(image, handle)`: an image is another program's GPU buffer, imported;
  as its rows change they are copied on the GPU into its place in the pixels buffer, which the
  one kernel reads as before; nothing goes through the host.
- `wm` and `phone-shell` import a window's surface whenever its state line names one (their cores
  name the images; the programs import, Dolly's alone). A failed import (a resize's old handle) is
  caught and leaves the file.
- `solo` presents the imported buffer itself (`enqueue_present`), its scanout ended; imported again
  at each size, a failed present caught.
- whitney's window on the GPU names its compositor's screen as its surface with its first frame at
  a size, and writes no frame file: the Mojo terminal's GPU path has no readback.
- `test/surface-browser.mjs`: surface-window draws on the GPU; under `wm` and `solo` the page shows
  its changing pixels where the window is (an import that failed would leave it black), and its
  frames run to their end. Passed once in Chrome and in Firefox.

Damage to shown, surface-window's whole window each frame (evidence `surfaces/`):

| | frame file | surface |
| --- | --- | --- |
| Chrome 640 by 400, `wm`, two 240 by 160 windows | 32.6, 32.6 ms (34.3, 33.9) | 20.5, 9.0 ms (27.0, 10.6) |
| Chrome 640 by 400, `solo`, one | 16.4 ms (17.2), scanout | 8.1 ms (10.3), presented |
| Firefox, `wm`, one 480 by 320 | | 13.8 ms (15.7) |
| Firefox, `solo`, one 480 by 320 | | 14.0 ms (14.7) |

- surface-window's own measure (damage written to FRAME read) is unreliable in Chrome: at 480 by
  320 it gives 0.1 ms under `wm`, which no frame can be. A manager's frame wait returns at once when
  a page frame has passed since its last, so FRAME there says the frame went, not that it was shown.
  A page-side measure (gpu@0's presents against the damage) is the next step before Chrome's
  numbers count; Firefox's agree with a frame's pacing.

## For the core round (batched; decided 15 December evening)

Changes the Mojo terminal showed (tasks/20261215-132930-mojo-terminal), all small, all waiting for
the next core round's batch:

1. **The page's palette as a file**, contract v0's addition. Today the colours an embedding sets reach
   only the kernel's display driver (display@0's mailbox, `dolly_display_palette`); no program can
   read them, so the Mojo terminal and the managers use Dolly's defaults.
   - `/dev/theme`: any program reads it; none writes it. Display@0's kernel side serves it from the
     mailbox's palette words, the values display.c gets (unset, Dolly's: host/display/display.mjs).
   - Its text: 19 lines of `NAME #rrggbb`, in this order: `background`, `foreground`, `cursor`,
     `color0` to `color15`.
   - When the page's palette changes, each window gets a record THEME (69, no fields) and the
     manager a line `theme` on /dev/win/wm; each reads the file again.
2. **Keys reach a program as typed** (the owner's standing rule: never steal keys from a focused
   terminal). Today, with a lease, the page turns Ctrl+V, Cmd+V and Shift+Insert into the browser's
   paste and sends the chord only after the text, when there is any (host/input/input.mjs,
   `programPaste`, `deliverPaste`), so no program reads ^V.
   - The page forwards every chord to the lease holder unchanged. A paste event the browser
     delivers only updates /dev/clip (and the clipboard's copy word).
   - Each program decides which chord pastes. The terminal pastes on Ctrl+Shift+V, Cmd+V and
     Shift+Insert and passes Ctrl+V on as ^V (vim's block mode); GUI programs may paste on Ctrl+V.
   - The phone's Paste button, which has no chord of its own, sends the key `Paste` (W3C's), after
     /dev/clip; the terminal pastes on it too.
   - Until then, the terminal reads a Ctrl+V the page sends after a paste as ^V.
3. **The screen's scale in RESIZE** (done on feature/aretha, page side only). A phone's screen is in
   device pixels (2.625 to a CSS pixel on a Pixel 7), and the Mojo terminal's 20-pixel font was 7.6
   CSS pixels there; display.c scales its font by display@0's surface scale, which no lease holder
   could read.
   - input@0's SURFACE has the device's scale in thousandths (500 to 4000, as display@0's) in its
     first reserved word (`host/input/input.mjs`); the managers send it in every RESIZE, and a
     window's font follows it (docs/display.md). Rebuilds nothing.
   - `host/input/input.h` documents the SURFACE record's fields; its comment waits for the next
     rebuild of libdolly-input, since any edit of that header rebuilds every image that includes it.

## For the owner's decision (15 December 2026, 07:00)

**Merging `feature/window-system` adds to the core** 574 lines, all kernel or page, no ABI:
- `kernel/windows.c` (327 lines, new) and the open hook in `kernel/process-kernel.c`: `/dev/win`.
  - `/dev/win/new` opens a window: its `ctl` takes `title`, `size`, `damage` lines.
  - `/dev/win/N/frame` holds its RGBA pixels; `/dev/win/N/events` gives input@0's 128-byte records.
  - `/dev/win/wm` tells the manager each window's appearance, changes and end.
  - The kernel only keeps the files; a manager composes them (`demos/cher`).
- `/dev/input` and `/dev/touch` (`host/input/kernel.c`, `host/touch/kernel.c`): the lease holder
  reads its records from a descriptor that `poll` waits on.
- Page: `host/input/input.mjs` and `page/browser.mjs`, 24 lines:
  - the Keyboard button beside a touch holder's buttons;
  - the browser's Back as the key BrowserBack to the lease holder;
  - the corner notes above the bar.

**What rebuilds:**
- The kernel and page parts: no image (`scripts/core-impact.sh`).
- SDL2's window driver and the Xsdl change: SDL2 and the 32 demo images built on it (desktop, the
  games, imgui, cyndi). No seed or system image. Best in the next round's batch.

**Perimeter:**
- The window table is kernel memory, assumed compromised like the rest.
- The managers' gpu@0 packets are any program's, bounded by gpu@0.
- One page change gains authority: the page adds one history entry when a user presses while a
  program holds input@0, and Back takes it. No userspace value reaches a sink.
- `docs/browser-boundary.md`'s input@0 row says so.

**Evidence:**
- 60 of 60 alone per browser after merging main's round 11o (02:59-05:30 today): the windows, the
  phone shell, and SDL programs and the X server under them. 60 of 60 before the merge.
- 486 of 486 source tests.
- On an emulated Android phone: apps, gestures, switcher, edge Back and the keyboard's resize; touch
  to frame in a median of 15 ms.

**Open:**
- (b) the 1-pixel size change at app switches on the emulated phone, below: Chrome's, not Dolly's
  layout, as far as can be told without the emulator.
- Android memory: an app's first large allocation fails under the shell (task
  android-memory-growth, on main).
- Not done here:
  - GPU-resident frames (rows are still uploaded);
  - GTK 4's, Qt's and Godot's backends;
  - the desktop image starting X under `wm`;
  - docs/display.md.

**Recommendation:** approve the files' shape and merge with the next round's batch. It is
mechanism only, measured, and changes nothing for programs that keep the lease.

## The owner, 15 December 2026, after the prototype

"For the window manager, I've been thinking (it should have been in the task notes) to use mojo.
Especially since because of the CPU/GPU optional target for it."

The owner's shape (15 December, through the coordinator; no threads: "I prefer SIMD/GPU"):
1. A display library in Mojo: compositing, scaling, blending, decorations, text, thumbnails.
   Reusable, with a C ABI, so that SDL's C driver and other layers can call it later.
2. Both window managers in Mojo over it.
3. Later the other layers (SDL2's renderer first) on the same library.

**The design** (lane B, before the code):
- **`compose`**, a Mojo package and a static library with a C ABI (`@export("compose_…") def …
  abi("C")`, and `compose.h`), in `demos/cher/compose/`. Its recipe builds it with the mojo
  package. An image carries the linked code; only build images carry the compiler.
- **Its operations**, on 32-bit RGBA pixels. Each is written once, as a row function generic over a
  SIMD width:
  - `fill`: a rectangle of one colour;
  - `blit`: source pixels scaled into a rectangle (nearest first): windows and thumbnails;
  - `over`: alpha compositing of a source over the destination;
  - `mask`: a colour through a coverage mask (text's glyphs, decorations' edges).
  Decorations are fills and masks; a thumbnail is a blit. The glyphs' coverage comes from
  stb_truetype in C at first.
- **Two launchers** of the same operation:
  - GPU: a kernel per operation, one thread a pixel (width 1: the WGSL target has no SIMD
    vectors), through `DeviceContext.enqueue_function` on gpu@0. Each window's frame is a
    `DeviceBuffer` that its damaged rows update. The composed screen reaches the canvas by a copy
    and present of `libmojo-gpu` (new: `mojo_gpu_present`).
  - CPU: the same function over each row with `vectorize[simd_width_of[…]()]`, one thread. It
    writes straight into the display lease's frame, reading the windows' rows from their frame
    files as today.
- **SIMD on the CPU**: Mojo's Dolly target gets `+simd128` in `compiler.patch` (beside atomics,
  exception-handling, tail-call), not cc's defaults. `+relaxed-simd` is measured too. Scalar
  against simd128 is measured on a composite benchmark.
- **The managers** are Mojo programs over `compose` and the files of `/dev/win`. input@0,
  touch@0 and display@0 come through their C libraries. `kernel/windows.c` stays C.
- **Not in Dolly's Mojo**: `TileTensor` (MAX's `layout` package, not shipped). Kernels take
  `MutPointer`/`ImmPointer` with untracked origins, as Dolly's own fixtures do.
- **What rebuilds**: the mojo package once (`+simd128`, `mojo_gpu_present`). That is the compiler
  alone, about 12 minutes; `mojo-llvm` stays. Then `cher-build`, `cher` and
  `cher-phone`. No core.
- **Measured against today's C**:
  - the linked size of the managers and the library;
  - the frame time on the GPU and on the CPU with and without SIMD;
  - the build time.
  Then the three tests, 10 times alone per browser.

The owner approved it (15 December): "SIMD is incredibly important. Name it aretha. Include the
max package to get TileTensor and upgrade to latest stable mojo. This is the highest priority
project for now." The library is **aretha**, a package of its own. The current Mojo with MAX's
`layout` and `max.gpu` packages, `+simd128` and the present call are task mojo-current (lane A).
aretha is written against them, in the skills' syntax and TileTensor style.

On the managers: "it should get rewritten to use this as a first example of it working, but the
important part of the window manager(s) is that they should have a SMALL responsibility that
doesn't grow, follow unix philosophy strictly. They should ONLY manage windows."

**The managers' boundary**:
- **They do**:
  - create: take each new window of `/dev/win`;
  - place: a new window's position, a dock's edge;
  - focus: which window gets the keys;
  - raise: the stacking order;
  - move, resize, minimize, close;
  - decorations: the frame, the title, the close and minimize boxes;
  - the phone shell's one window at a time at the screen's size, its switcher and its edge
    gestures;
  - draw all of that with aretha.
- **They never**:
  - start programs: a session's script starts the manager and its programs;
  - draw a taskbar, a dock, a home grid, a launcher, a clock, a wallpaper or a menu;
  - give notifications, settings or themes beyond the decorations;
  - touch sound, the clipboard, input methods, files or the network;
  - have keyboard shortcuts other than for windows.
- **Separate programs, each a window like any other**: the taskbar or dock, the phone's home grid
  (a launcher), a clock.
- **What those need from `/dev/win`**: two lines of the existing files (`kernel/windows.c`, 80 lines
  with the request stream). Whatever a program could learn from the files already, it does:
  - **`kind WORD`**, a program's line to its own window: `dock` or `home` (`normal` otherwise). It
    is shown in each state line, `ID WIDTH HEIGHT KIND TITLE`. Needed because nothing else tells the
    manager that a window is the taskbar, to lay it along the bottom undecorated and above the rest,
    or the launcher, to show it when no app is.
  - **`raise`**, written to `/dev/win/ID/ctl` opened for writing by any program, read by the
    manager as `raise ID`. Needed because a taskbar's button must bring back a window the manager
    minimized, and only the manager can.
  - **Not added**:
    - The window list and titles: a program lists `/dev/win` and reads each `ctl`; the taskbar does
      so every half second.
    - **Not the wm stream either**: `/dev/win/wm` belongs to the manager alone.
      - It has one opener at a time: a second open fails with EBUSY.
      - Reading it consumes: a read clears each window's pending marks (new, changed, damage,
        raise) and the list of the gone. A taskbar reading it would take lines the manager needs.
      - A feed for the taskbar would mean pending marks per reader in the kernel, or the manager
        passing changes on, which widens its scope.
      - The polling is a few small reads twice a second (one `ctl` per window). It was not
        measured; reading input@0 every 4 ms was not measurable either (idle CPU, above).
    - The windows' state (focused, minimized): the taskbar does without it; a button always
      raises.
    - Requests to minimize or close: the windows' own boxes do that.
- **Done on feature/aretha** (15 December):
  - wm and phone-shell manage windows only;
  - `taskbar.c` is a dock window, `launcher.c` the home window;
  - a session's script starts them (`DOLLY_WINDOWS=/dev/win`), and SIGTERM ends a manager;
  - cher-browser (a window minimized by its box comes back by the taskbar's button),
    phone-shell-browser and sdl-cher-browser passed once in Chrome, on the GPU and the CPU;
  - the try-it images run the same way.
- **A race the split brought, found by the 10x series** (15 December, 6 of 60 runs failed, all on
  the CPU path, while the machine was loaded):
  - a program opens `/dev/win/new` and then writes `kind dock` or `kind home`; the manager may read
    the window's `new` line in between, with kind `normal`;
  - wm then focused the taskbar (window two's title bar in the shade), and the phone shell brought
    the launcher in front as an app and never made it the home screen (an app's tile tapped showed
    the home screen's background);
  - not a test sampling too soon: the managers did not follow a kind that changed on a `ctl` line;
  - fixed in the managers, C and Mojo: a window that becomes a dock gives up the focus, and an app
    that becomes `home` leaves the apps and is the home screen. The desks' native tests cover it.
  - The rerun after the fix: 39 of 40. cher-browser in Firefox once missed window one's
    `press 10 100`, which the window had logged. The test read both logs from the terminal's
    visible text, and the logs, longer since the taskbar's steps, had scrolled its top away. Now
    the test reads each fact as a short line of its own (`F press1 1`), as phone-shell-browser
    already did.
  - After both fixes (15 December):
    - phone-shell-browser passed 20 of 20 alone, 10:04-10:26 (`series-fix.log`);
    - cher-browser passed 20 of 20 alone, 10:28-10:43 (`series-fix2.log`);
    - each passed once per browser beside 12 busy loops on the same CPUs, 10:43-10:52
      (`series-load.log`).

**aretha's design rule** (the owner, 15 December): "Ideally for this, there is one CPU + simd path
and one GPU path. And thanks to mojo, they can reuse a lot of code but have separate implementations
based on the available devices." With "performance and hardware acceleration ... priority one":
- **Exactly two paths**: the GPU, and the CPU with SIMD. No third, no threads.
- **Shared**:
  - the pixel math (blend, scale, coverage, colour) as functions generic over the SIMD width;
  - the TileTensor data model;
  - the API and its C ABI: a frame is a draw list (fills, window images, glyph masks, each with its
    rectangle) and its damage.
- **Separate where the device warrants it**:
  - the GPU composes the frame in one batched dispatch, from window pixels resident on the GPU
    (only damaged rows uploaded), and presents without a readback;
  - the CPU walks the list over the damaged rows with `vectorize`.
- **Chosen at run time by device**: the GPU where gpu@0 has an adapter, else the CPU. Callers (the
  managers, later SDL) never see which.
- **Avoid work**: draw only the damage (with the frame before's, where the display's buffers
  alternate), clear nothing about to be overdrawn, skip windows covered.
- **The headline**: a window's damage-to-shown time and the frame time in Chrome, on the GPU and on
  the CPU, against the C managers. Kernel benchmarks support it.
- **The code against it** (15 December): the pixel math is shared and the CPU path vectorizes. Not
  yet:
  - the GPU path is a kernel per operation, not one dispatch over a draw list;
  - the managers call the CPU's operations themselves.
  Next: the draw list and a compositor that chooses its path; the desk drawing through it,
  damage only.

**The Mojo managers against the C ones, on the CPU** (15 December, feature/aretha, Mojo 1.2.0 with
simd128). Headless Chrome, no adapter. Each manager runs 20 seconds in the same session; both
binaries are stripped. Logs `compare-*-cpu-final.log`, drivers `compare-wm.mjs` and
`compare-phone.mjs`, all in the evidence.

- Desktop: a 1280 by 800 screen, two 480 by 320 windows of `test/window.c`.
- Phone: a Pixel 7 (1080 by about 2000), one app in front at the screen's size.
- Each window redraws a row every frame it is told, or itself whole (`window … whole`).
- Drawing is a frame's work up to the present, the windows' rows read included; a frame is that plus
  the wait for the page's frame.

| | damage to shown, median (95th) | drawing, median (95th) |
| --- | --- | --- |
| wm, rows: C | 16.56 and 16.53 ms (33.28, 17.04) | 4.64 ms (5.62) |
| wm, rows: Mojo | 16.61 and 16.53 ms (33.58, 20.31) | 0.08 ms (0.14) |
| wm, whole: C | 32.67 and 30.65 ms (33.86, 33.54) | 4.12 ms (8.12) |
| wm, whole: Mojo | 32.75 and 16.12 ms (34.10, 17.42) | 0.49 ms (0.77) |
| phone, rows: C | 16.48 ms (18.44) | 1.23 ms (6.62) |
| phone, rows: Mojo | 16.55 ms (17.46) | 0.04 ms (2.70) |
| phone, whole: C | 9.58 ms (10.54) | 1.33 ms (7.38) |
| phone, whole: Mojo | 10.04 ms (10.86) | 1.46 ms (2.54) |

| stripped size | C | Mojo |
| --- | --- | --- |
| wm | 142,432 bytes | 187,191 bytes |
| phone shell | 113,980 bytes | 143,599 bytes |

- Both present once a page's frame (`dolly_display_wait_frame`). So a damage shows at the next
  frame under either, 16.5 ms at 60 Hz, or the one after when the window's drawing misses it. A
  window shown every other frame is the scenario's phase, not a manager's.
- The C managers redraw the whole screen and read whole windows each frame (1.5 GB in 20 s on the
  desktop, 11 GB on the phone).
- The Mojo ones draw the damaged rectangles only, with the frame before's.
  - A window is its frame file (`Compositor.file_image`).
  - Where it shows opaque and unscaled, its damaged rows are read in one `pread` into the screen,
    as C does; else into a scratch first.
  - One `pread` a row cost 19 ms a phone frame: a call into the kernel is dear.
- So the Mojo managers do a 10th to a 60th of the C ones' work, except a whole phone app: one read
  of 8.6 MB either way.
- Its 95th percentile (2.5 to 2.7 ms) is the switcher's scaled cards, which read whole files. On the
  GPU those are resident.
- Size: Mojo's runtime, aretha and the compositor make the managers 30% larger.
  - Strip a shipped Mojo binary (`-Xlinker --strip-all`); the names were 30.6 KB.
  - Keep its reports integer, in µs: Float64 printing brings Mojo's float formatter (16.7 KB).
  - Parse the stream's numbers by hand (`win.number`): `atol` is 7.2 KB.
- Next: the GPU path in Chrome once lane A's Part B runs kernels there.

**The GPU path, written and checked natively** (15 December, `aretha/gpu.mojo`; CUDA, an RTX 5070):
- What stays on the device (`Resident`):
  - the screen;
  - every image, as words of one buffer;
  - every mask, as bytes of another, four to a word (WGSL stores no bytes).
- One buffer each, because a dispatch binds a few buffers, not one per image.
- The device copies follow the host's:
  - the compositor writes an image's changed rows up, read from its file;
  - when a buffer is full, it grows and every image is written up again.
- A frame is one dispatch:
  - its draws go up as 8 words each, the image's offset and the source's size included;
  - only the draws that reach the damage are sent;
  - the tiles of 16 by 16 under the damage go up as a word each;
  - one block draws one tile and one thread one pixel, from the topmost opaque draw over the pixel
    up, with `pixels.mojo`'s functions at width 1.
- The screen stays on the device, so the frame before's damage isn't drawn again. Whole tiles are
  drawn, so the damage must cover every change (as on the CPU, which leaves the rest as it was).
- `test/gpu.mojo`:
  - a whole frame, then a damaged one, both equal to the CPU path's in every pixel;
  - natively, a 1600 by 1000 frame took 243 µs on the CPU and 78 µs on the GPU, synchronised;
  - a row took 0 µs on the CPU and 11 µs on the GPU, the dispatch's round trip.
- The per-operation GPU kernels are gone, now that the batched one replaces them.

**Phase 1 of tasks/20261215-135440-minimal-desktop** (15 December, feature/aretha):
- Kernel v0:
  - `kind`, `raise` and the requests stream are gone;
  - `fill` and `cursor` are stored for the manager;
  - the state line is `ID W H FILL CURSOR TITLE`;
  - `/dev/clip`;
  - `scanout ID` (below).
- The managers are Mojo's, on aretha and tina: `wm`, `phone-shell`, `solo`.
  - Back is the key BrowserBack; a finger is a POINTER with its contact.
  - `-home TITLE` finds the phone's home; `fill` takes the screen below the title bar.
  - Each holds the clipboard's lease. While it runs, the terminal's signal keys (Ctrl+C) are the
    windows' (ISIG off): until then, Ctrl+C under wm interrupted the session's foreground shell.
  - SIGTERM is a descriptor they poll (tina's Ending), so they give back what they hold.
- The three browser tests build the Mojo managers (`test/managers.mjs`); the desktop test also
  copies in one window and pastes in another.
- Found on the way:
  - Dolly's errno numbers are WASI's (EAGAIN 6);
  - a signal ends a poll with EINTR (27), which tina's poll takes as no events;
  - a GPU present is paced by the page's frame wait, not by waiting for the present's work (two
    frames in Chrome's canvas pipeline: lane A).

**The GPU headline** (15 December, max build 12): the Mojo wm on aretha's GPU path (one dispatch,
`enqueue_present`, paced by the page's frame) against the C wm (compose.c on gpu@0). Headed Chrome
on the hardware GPU (Xvfb :154), 1280 by 800, two 480 by 320 windows of `test/window.c`, 20 s each
(`gpu-headline/` in the evidence):

| | damage to shown, median (95th) | a frame, median (95th) | frames |
| --- | --- | --- | --- |
| a row a frame: C wm | 27.74, 23.90 ms (59.60, 58.04) | 16.26 ms (53.68) | 894 |
| a row a frame: Mojo wm | 29.33, 28.09 ms (62.54, 62.60) | 17.69 ms (55.43) | 850 |
| whole each frame: C wm | 48.20, 48.76 ms (95.82, 92.45) | 22.52 ms (62.82) | 716 |
| whole each frame: Mojo wm | 44.46, 45.23 ms (79.49, 80.07) | 18.23 ms (60.64) | 756 |

Again where the browser's own swap keeps up (lane A found the extra frames above are Xvfb's: Chrome
reads each frame back into the X server, 27-39 ms a swap at 1280 by 800, so it shows 20 to 30
frames a second there whatever the page does; work/evidence-2026-12-15/mojo/present-latency):

| | damage to shown, median (95th) | a frame, median (95th) | frames |
| --- | --- | --- | --- |
| Chrome 640 by 400, a row: C wm | 17.23, 17.43 ms (43.50, 42.55) | 15.96 ms (33.81) | 1101 |
| Chrome 640 by 400, a row: Mojo wm | 16.78, 16.65 ms (35.76, 34.38) | 15.87 ms (24.32) | 1182 |
| Chrome 640 by 400, whole: C wm | 30.14, 30.20 ms (42.26, 43.71) | 15.98 ms (28.28) | 1183 |
| Chrome 640 by 400, whole: Mojo wm | 30.69, 30.23 ms (41.63, 41.24) | 15.82 ms (25.84) | 1151 |
| Firefox 1280 by 800, a row: C wm | 16.38, 16.50 ms (33.64, 32.90) | 15.56 ms (21.24) | 1188 |
| Firefox 1280 by 800, a row: Mojo wm | 16.24, 16.64 ms (32.36, 33.10) | 15.62 ms (19.26) | 1188 |
| Firefox 1280 by 800, whole: C wm | 28.74, 29.24 ms (37.22, 37.10) | 15.74 ms (22.02) | 1190 |
| Firefox 1280 by 800, whole: Mojo wm | 26.66, 26.74 ms (34.00, 33.52) | 15.64 ms (19.72) | 1199 |

- Both keep the page's 60 frames a second; a row is on the screen one frame after its damage, a
  window drawn whole two. The Mojo wm's 95th percentiles are the lower in every case.
- The Mojo wm's own work, its draws enqueued, is 65 µs a frame (110 drawn whole).
- Both wait for the page: a damage is shown two to three page frames after it, under either. The
  rows a window wrote still go through its frame file, read and uploaded; shared GPU surfaces
  (tasks/20261215-132928-shared-gpu-surfaces) take that copy away.

**solo and the kernel's scanout** (15 December, minimal-desktop Phase 1, the owner's Q3: one path):
- `solo` (`demos/cher/solo.mojo`, on tina, no aretha) shows the newest window, asked to take the
  screen's size. It sets the display lease to the window's size (the page scales it), writes
  `scanout ID` on /dev/win/wm, and sends FRAME once the page has shown a damage.
- The kernel then presents each `damage` of that window itself:
  - it reads the damaged rows, and the ones last presented, from the frame file into the display's
    next buffer, and presents it;
  - there is no copy through the manager;
  - it is about 70 lines in `kernel/windows.c`, and a buffer and a present in display@0's kernel side;
  - EINVAL where the manager's lease is not shown at the window's size; it ends when the window
    resizes or goes, or the manager goes.
- Measured, headless Chrome, 1280 by 800, a window redrawn whole each frame, 20 s each
  (`scanout/` in the evidence):

  | | handed over to shown, median (95th) | frames |
  | --- | --- | --- |
  | window under the Mojo solo, scanout | 8.47 ms (14.60) | 1202 |
  | display lease, the same redraw | 13.56 ms (17.99) | 1201 |

  A C copy of solo's loop measured the same before the Mojo package built: 9.16 ms (15.12).

  Both are paced by the page at 60 Hz. Scanout costs the window one copy into its frame file and
  the kernel one read into the display: as much as the lease.

**Draws binned by tile, and glyphs from an atlas** (15 December, the terminal's first step, for
tasks/20261215-132930-mojo-terminal):
- `draws.Bins`, made once a frame, holds:
  - the damage in 16 by 16 tiles;
  - each tile's floor, the topmost opaque draw covering it whole (by arithmetic, not a per-tile test);
  - for the GPU (`list`), each tile's draws from its floor up.
- The GPU kernel walks its tile's bin. Only the draws a bin holds go up.
- The CPU skips a draw whose tiles all have a floor above it. That replaces the test of each draw
  against every draw above it.
- Both paths draw the damage only, so the interface is the same on both:
  - the damage is cut by tiles into pieces;
  - each piece's bin holds the draws reaching it;
  - the GPU writes no pixel outside its piece.
  A caller gives the draws that reach the damage (a terminal: its changed rows'). At first the GPU
  drew whole tiles, which `test/glyphs.mojo` found.
- A mask draw names the point of its mask it shows from (`Draw.mask(…, from_x, from_y)`): one atlas
  for every glyph. On the GPU a mask's offset is in bytes, from that point.
- `test/glyphs.mojo`, natively, on a machine at load average 35 (rough), 200 by 60 cells of 10 by
  20 pixels, 13,716 draws:
  - both paths' frames are equal;
  - a whole redraw: CPU 9.6 ms, GPU 1.25 ms;
  - a line changed: CPU 175 µs, GPU 333 µs (the GPU's dispatch round trip, and the binning over
    every draw).
- Binning costs about 40 µs over a whole 1600 by 1000 screen on the CPU (one fill: 55 to 100 µs).
- whitney's text (`demos/whitney`, natively, IosevkaTerm at 20 pixels):
  - stb_truetype's glyphs go into one aretha mask (`Compositor.write_mask_rect`, which uploads only
    the rows it changes);
  - a line of text becomes mask draws;
  - both paths' frames are equal;
  - 60 lines of 200 characters, the draws made each frame: whole CPU 4.5 ms, GPU 1.2 ms; one line
    changed, with only that line's draws, CPU 58 µs, GPU 38 µs.
- A draw has a clip (`Draw.clipped`):
  - binning takes where the draw shows, its rectangle inside its clip;
  - the CPU draws inside the clip and the damage;
  - the GPU tests the shown rectangle, so a draw is 12 words.
  A clipped scaled image draws as a damage of that part would, on both paths.
- whitney's `DrawList` makes a frame's draws with a stack of clips.

**One interface, the path chosen at run time** (`aretha/compositor.mojo`):
- `Compositor(width, height)` asks `DeviceContext.number_of_devices()`, then makes the context and
  its buffers. If none is there, or any of it raises, it takes the CPU path. `gpu=False` forces the
  CPU (tests, comparisons).
- Asking first matters: natively, a context made with no device visible (`CUDA_VISIBLE_DEVICES=`)
  crashed in `AsyncRT_DeviceContext_create` rather than raise.
- In Dolly (lane A, tested with gpu@0's no-adapter mock): with no adapter or a lost device,
  `number_of_devices()` is 0 and `DeviceContext()` raises.
- An image without gpu@0 has no fallback in the process: the loader refuses the process before
  `main`. So the window-system images declare `REQUIRES HOST gpu@0`, as they already do (the
  coordinator, 15 December), and the run-time choice covers every case with no adapter. Optional
  host modules are no core change now.
- A present is tested only with a GPU window: in headless Chrome on SwiftShader, drawing on the
  canvas loses the device.
- Both paths keep a screen that keeps what was drawn:
  - `draw(draws, damage)`;
  - `read(rect, pixels, stride)`, into the same place of an image;
  - `resize(width, height)`;
  - images, masks and rows the same on both.
- The managers' presenter (`io.Display.show`) copies into display@0's frame the damage since the
  frame before plus that frame's own, since the display's two buffers take turns.
  - The managers no longer keep the frame before's damage.
  - On the CPU this copy costs a copy of the damaged area. Until `enqueue_present` (Part B) shows
    the GPU's screen without a copy, the GPU path is read back the same way.
- Checked natively, each test on both paths (CUDA, and `CUDA_VISIBLE_DEVICES=`):
  - `test/gpu.mojo`, with "no GPU, so the CPU's path" printed and its frames equal;
  - the cores' tests `wm-desk.mojo` and `phone-desk.mojo`.
- Size: the managers now reach the GPU path. Natively their objects carry the CUDA kernel (wm.o
  308 KB, phone-shell.o 287 KB, from 164 and 138 KB). In Dolly the kernel is WGSL, so the size is
  measured with Part B.

**aretha, first version** (15 December, `demos/aretha`, on feature/window-system): `fill`, `blit`,
`over` and `mask`, written once over a SIMD width on TileTensors.
- The CPU launcher (`vectorize`, `unsafe_memcpy` for a row that is copied) and the GPU launcher
  (one pixel a thread, `enqueue_function`) are both written.
- The C ABI (`abi.mojo`, `aretha.h`) is written.
- It was tested natively on Mojo 1.2.0 with MAX 26.7.0 (PyPI, in `work/laneb-mojo-native`), until
  Dolly's mojo package has them:
  - the CPU's checks pass;
  - the GPU (CUDA, an RTX 5070) draws a frame equal to the CPU's in every pixel;
  - C calls all four operations.

**The skills against the Mojo used**:
- Lambda arguments must be parenthesized and typed (`lambda (i: Int) -> UInt8: …`), in v1.1.0 and
  1.2.0. The skills' `lambda i: …` does not parse.
- A memory copy is `std.memory.unsafe_memcpy(dest=, src=, count=)` in 1.2.0. The GPU's names are
  `max.gpu` and `max.gpu.host`, as the skills write, in 1.2.0 with MAX; v1.1.0 in Dolly has `gpu`
  and `gpu.host`.
- A launcher takes a tensor of any origin (`_`). `enqueue_function` gives the kernel its untracked
  one. A pixel function is called with its width named (`over[1](…)`): it is not inferred through a
  `rebind`.
- In 1.2.0, a bracket literal bound to an untyped `var` is an `Array`. A `List` needs the type
  (`var damage: List[Rect] = […]`).
- In 1.2.0, a pointer's cast is `unsafe_bitcast`, and a span over one is
  `Span(unsafe_ptr=…, length=…)`.
- Mojo declares `open` itself, with another signature: aretha calls `openat`.
- Dolly's libc numbers errno as WASI does (EAGAIN 6, ENOENT 44, EINVAL 28): tina picks its constants
  by `CompilationTarget.is_linux()`, Linux's for its native test.
- In 1.2.0 a `List` takes no negative index: `x[len(x) - 1]`, not `x[-1]`. There's no
  `InlineArray` either.

**The first CPU measurement** (15 December, v1.1.0 without `+simd128`, so Mojo's vectors are
scalarized; median microseconds of a frame over a 1600 by 1000 screen, Chrome headless):

| | fill screen | 2 windows copied | 1 window over | thumbnail | 20 glyph rows |
| --- | --- | --- | --- | --- | --- |
| C (cc -O2) | 365 | 325 | 4700 | 160 | |
| C (cc -O2 -msimd128) | 210 | 285 | 1605 | 155 | |
| Mojo | 605 | 1715 | 4685 | 170 | 765 |
| C through the Mojo C ABI | 359 | 720 | 3360 | 180 | 575 |

- The C ABI works: the exports, `--emit object` and `ar`, linked by cc with `-lmojo-rt`. The
  object is 4.6 KB; the program grew by 4 KB.
- The copy should be a `memcpy` per row: C's loop becomes a bulk copy, Mojo's scalarized vector
  loop does not.
- Simd128's effect on Mojo is measured after the upgrade; on C it was 2.9 times for `over`.

## State (15 December 2026)

Designed and prototyped on `feature/window-system` (lane B, night of 14 to 15 December), below:
- the kernel's `/dev/win`;
- two managers over it, a desktop's (`wm`) and a phone's (`phone-shell`), both programs on
  today's gpu@0, input@0 and touch@0;
- browser tests in Chrome and Firefox. `demos/cher/test/cher-browser.mjs` and
  `phone-shell-browser.mjs` each passed 10 of 10 alone per browser, 22:53-23:20 on 14 December
  (`work/evidence-2026-12-15/window-system/ten.log`, `ten/`).
- Screenshots: `shot-wm.png`, `shot-phone-home.png`, `shot-phone-app.png`,
  `shot-phone-switcher.png` there.
- Existing SDL programs run unchanged under both managers (15 December). SDL2's Dolly driver
  opens a window of `/dev/win` when `DOLLY_WINDOWS` is set, which `wm` and `phone-shell` set for
  what they start. `demos/cher/test/sdl-cher-browser.mjs` runs Dear ImGui's upstream SDL2
  example (`imgui-demo`), and in each case a click or tap folds the example's "Hello, world!"
  window:
  - two under `wm`, each closed by its close box;
  - one under the phone shell at the screen's size, closed from the switcher;
  - the X server (Xsdl, an SDL program) as one window under `wm`, the same example inside it as
    an X client (`imgui-x11`), the click passing through both. Its close box ends X: Xsdl
    takes a manager's close as SIGTERM.
  All three passed in Chrome and Firefox, 02:54-02:59 on 15 December (`sdl-imgui-*.png`,
  `sdl-x-under-wm-cpu.png` on the CPU path).
- After main's round 11o was merged in, `sdl-cher-browser.mjs`, `cher-browser.mjs` and
  `phone-shell-browser.mjs` passed 10 of 10 alone per browser, 60 of 60, 02:59-05:30 on 15
  December (`series.log`, `series/`).

Waiting for the owner: the files' shape is the contract to approve. Not merged. The kernel part
rebuilds no image (`scripts/core-impact.sh`: none).

## The owner (10 December 2026)

"I want to keep things SIMPLE. It feels like wayland have added so much stuff. Each app has a buffer
of pixels, there are some windows with open/close/minimize, some generic taskbar and thats it? The
focus for me is simplicity in the unix spirit." After the sketch below: "Add it as a task, there is
no rush with 0.1.11. I like the idea you presented."

Background, the alternatives weighed (Plan 9's rio, SerenityOS's WindowServer, Wayland, X11) and
the GPU-resident model are in tasks/20261210-110930-gpu-resident-rendering/TASK.md.

## The design

**Windows are files (as Plan 9's rio).** Opening `/dev/win/new` gives a window directory
`/dev/win/N/`:
- `ctl`: write `title …`, `size W H`, `close`, `minimize`, `raise`; read the state.
- `frame`: write a frame of pixels with optional damage rectangles, or name a gpu@0 texture the
  window shows, so GPU apps render straight into it.
- `events`: read keys, the pointer in window coordinates, focus, and resize and close requests.
- Popups and menus: child windows placed relative to their parent.

Any program in any language uses plain file I/O. There is no protocol library.

**Mechanism apart from policy:**
- **The kernel and the page (mechanism):** the windows, their z-order, composing the visible ones on
  the GPU with decorations, presenting without a CPU round trip, and routing input to the focused
  window. Composition is the Mojo kernel library's first use (scale, composite, decorations,
  shadows: gpu-resident-rendering).
- **A small guest program, the window manager (policy):** the taskbar, placement, focus and
  minimize, by writing `ctl` files. It is replaceable.

**Apps don't change.** Their Dolly backends do, from holding the display lease to opening windows.
Those backends draw to display@0 today: GTK 4, Qt (Ladybird), SDL2, Godot, Blender (GHOST), Wine,
winit (the Craft apps), Ghostty.

**The X server becomes one client:** one window showing its whole screen, so IceWM and every X
app keep working inside it.

**Left out on purpose:**
- drag and drop between apps;
- several outputs, fractional scaling;
- client-side decorations;
- subsurfaces other than popups;
- any capture protocol: the userspace is one trust domain.

**Kept minimal, because real toolkits need them:** popups, resize negotiation, focus, the
clipboard (clipboard@0) and IME text (input@0).

## The design, worked out (lane B, 15 December 2026)

One change from the sketch above: **the window manager composes**, not the page. The kernel keeps
what a window is, and a program, the manager, does everything else on today's contracts:
- placement, focus and decorations;
- composing the windows on gpu@0's surface;
- routing input@0's and touch@0's records.

Why:
- nothing new crosses the browser boundary: no page code, import, mailbox or message;
- composition is policy as much as placement (a desktop's frames, a phone's switcher), so it is
  replaced with the manager;
- the kernel part is small and in Wasm, outside the perimeter.

The cost is two copies more of the rows that change (the manager reads them and uploads them),
measured below.

**The files** (`kernel/windows.c`, about 330 lines):

| File | The window's program | The manager |
| --- | --- | --- |
| `/dev/win/new` | Opened: a new window N. The descriptor is its ctl, and the window lasts while one is open (exit and kill end it). | - |
| ctl (that descriptor) | Writes lines `title TEXT`, `size W H`, `damage X Y W H`; reads `N W H TITLE`. | - |
| `/dev/win/N/frame` | A regular file of W×H×4 bytes, RGBA rows top to bottom: writes the rows it drew. | Reads the rows named as damage. |
| `/dev/win/N/events` | A pipe: reads 128-byte input@0 records, the pointer in window pixels. | Writes them. |
| `/dev/win/N/ctl` | Opened by anyone: the state line once, as `/proc/processes`. | - |
| `/dev/win/wm` | - | One at a time. Reads `new N W H TITLE`, `ctl N W H TITLE`, `damage N X Y W H`, `gone N`, each window's changes merged until read, so it never overflows. A new manager is told of every window: a manager restarts without losing them. |

The events beyond input@0's own (`demos/cher/win.h`):
- the manager asks for a size with input@0's SURFACE record;
- CLOSE asks the window to close;
- FRAME: its last damage is on the screen, so an animating program draws its next frame then. It
  is Wayland's frame callback: pacing at the display's rate.
- SHOWN 0 or 1: a program may stop drawing while hidden, and a hidden window gets no FRAME;
- BACK: a phone's back gesture;
- INSETS: the left, top, right and bottom edges the manager covers (a gesture bar, an on-screen
  keyboard).

**Copies.** Today the X desktop copies the whole 1600×900 frame (5.76 MB) about six times a frame,
whatever changed:
- SDL's surface into the display library's buffer;
- that buffer into 1 MiB packets;
- the packets into the kernel's mailbox;
- the mailbox into the framebuffer;
- the framebuffer into an ImageData, then an alpha pass;
- `putImageData` into the canvas.

Through `/dev/win` only the changed rows move:
- the program's `pwrite` into the frame file (packet, file);
- the manager's `pread` (file, packet);
- gpu@0's `WRITE_BUFFER` (packet, `queue.writeBuffer`).

The GPU composes, and the page copies nothing.

**Measured** (Xvfb `:154`, Chrome 156 and Firefox 159.0.1, RTX 5070; medians; evidence in
`work/evidence-2026-12-15/window-system/`).

The X desktop today, the page's paint of each 1600×900 frame (`x-desktop.mjs`, an instrumented
display.mjs served in its place):

| Measure | Chrome | Firefox |
| --- | ---: | ---: |
| Copy out of shared memory | 0.60 ms | 0.50 ms |
| The alpha pass | 0.96 ms | 0.78 ms |
| `putImageData` | 0.37 ms | 0.42 ms |
| Paint, 95th percentile | 2.5 ms | 2.7 ms |
| Frames/s typing in Ghostty, a key every 20 ms | 38 | 39 |
| Frames/s dragging a window | 43 | 50 |

What a program waits for a frame (`bench.c`):

| Path | Chrome | Firefox |
| --- | ---: | ---: |
| display@0, a full 1600×900 `present` (the copies into the kernel) | 1.0 ms, 59 frames/s paced | 1.0 ms, 59 frames/s |
| `/dev/win`, a full 1600×900 frame until FRAME | 24-25 ms, 42-45 frames/s | 16.9 ms, 59.5 frames/s |
| `/dev/win`, 16 rows (a line of text) until FRAME | 16.9 ms, 57 frames/s | 17.0 ms, 59.6 frames/s |
| `/dev/win`, the test windows' animation (damage to FRAME), p95 | 16.5 ms, 22-24 ms | 16.9 ms, 20-22 ms |

- A line of text is shown at the next display frame in both browsers.
- A whole new frame each frame is slower in Chrome (its `writeBuffer` of 5.76 MB a frame).
  Programs that redraw everything (games, video) want GPU textures as window contents (below).

**The desktop manager** (`demos/cher/wm.c`, over `compose.c`, the composition both managers
share):
- cascaded windows, a title bar with minimize and close boxes, a taskbar;
- a press focuses and raises a window, then goes to it; the title bar drags it;
- keys go to the focused window, the pointer to the window under it, or to the one it was pressed
  in until release.

One process orders the press, the focus change and the keys after them, so the first key after a
focus-changing click cannot reach the old window (x11-lost-keys' fault inside X).

**A phone shell over the same files** (the owner, 15 December: "something similar to X11 but for
phones, where the app takes fullscreen and you can use familiar swipe patterns to switch between
apps"). `demos/cher/phone-shell.c`, the same apps, unchanged:
- one app at a time, at the screen's size (SURFACE), with the gesture bar's INSETS;
- a home screen of tiles that start programs; a switcher of every app, scaled live from its
  buffer, with no capture contract: the frames are files;
- in the switcher both apps are SHOWN and draw; elsewhere only the app in front does.
- The shell holds touch@0. Gestures that start at an edge are its own:
  - up from the bottom edge: a short swipe goes home, a long one to the switcher;
  - along the bottom edge: the app used before;
  - in from a side: BACK to the app.
- Other fingers reach the app as pointer records. An app that reads fingers would ask for touch@0
  records instead, with a ctl line (not built).
- A turn or resize of the page is input@0's SURFACE: every app gets the new size.

**Polled, and on the CPU** (later on 15 December):
- **Waiting in poll.** A module may answer a file of its own in /dev (`dolly_kernel_module.device_file`).
  `/dev/input` and `/dev/touch` give the records of the lease their opener holds, from a
  descriptor `poll` waits on. Both managers now wait on them and `/dev/win/wm` together.
  - Kernel only, no image rebuilds: Gap 1 (b) below, built.
  - Measured idle CPU (`idle-cpu.mjs`): the browser's processes over 20 idle seconds, wm with one
    window that drew once. No difference was measurable: Chrome 0.24-0.30 s reading input every
    4 ms against 0.20-0.26 s in poll; Firefox 0.34 against 0.31-0.37.
  - So the gain is not CPU. It is the up to 4 ms a window's change waited while the manager slept
    in input@0's read, and one wait instead of two.
- **Composing on the CPU.** Where gpu@0 has no adapter (`ENODEV`), `compose.c` draws the same
  rectangles into the display lease's frames. Both tests run both ways in both browsers.

**On an emulated phone** (Android 17, its Chrome 145, KVM, three-button navigation: the touch lab's
AVD run read-only; `work/evidence-2026-12-15/phone-emulator/`):
- Setup:
  - the default image from lane B's tree (adb reverse);
  - `nena enable gpu touch http`;
  - the binaries compiled in a desktop session;
  - fingers through Android's input manager (`input touchscreen`).
- Chrome on this emulator gives no WebGPU adapter, so this was the CPU path.
- Results:
  - **The apps and gestures work** (`phone-1-home.png` to `phone-7-…png`):
    - home tiles with their labels;
    - a tile starts its app full screen, with SURFACE and INSETS 0 0 0 48;
    - a short swipe up goes home, a long one to the switcher;
    - a card brings its app back; a card swiped up closes it;
    - a left-edge swipe reached the app as BACK, and the page stayed;
    - both apps closed and the shell ended 0.
  - **Touch to frame**: from a gesture's last touch event in the page to the frame it brought,
    5-180 ms, median 15 ms (14 transitions, `checks.mjs`).
  - **The on-screen keyboard shrinks the canvas**, as the page's
    `interactive-widget=resizes-content` asks: 1079×2063 to 1079×1215 device pixels (innerHeight
    786 to 498 CSS pixels). A lease holder gets that as SURFACE.
- **Found, and what became of it** (each a test in `phone-shell-browser.mjs`, which passed in both
  browsers, both ways):
  1. **Keyboard.** While the shell held touch@0, the page's bar showed only touch@0's buttons, so
     nothing opened the keyboard for an app.
     - Now the page shows its Keyboard beside a holder's buttons. A holder that shows none (a
       game) still gets no bar.
     - The shell shows one button, Back.
     - Page side: `host/input/input.mjs`.
  2. **Back.** On a phone with gesture navigation Android takes side-edge swipes as its own Back,
     and Chrome lets a page exclude no edge. This emulator aborts when gesture navigation is on, so
     it was not tried.
     - Now the browser's Back reaches the lease holder as the key BrowserBack, once for each press
       on the page. The press adds one history entry, which Back takes again; it goes when the
       lease ends.
     - The shell makes it the app's back.
     - Page side: `host/input/input.mjs`.
  3. **The corner notes covered the bar.** On the phone, "No GPU …"'s link lay over the bar's
     buttons, so a tap on Back opened the link.
     - Now the notes sit in the frame's cell, above the bar: `page/browser.mjs`, one CSS line.
     - The indicators, gpu-indicator, phone and touch tests pass.
  4. **SURFACE alternates** at each app switch on the phone: the canvas's box goes from 411 to
     412 CSS pixels and back within 150 ms (8 times in a minute, `checks4.mjs`), each a refit of
     the apps.
     - Earlier runs had three Dolly tabs open, one per `am start`, which made it worse.
     - Width and height grow together (411×463 to 412×464), which only the page's scale does.
       Nothing of Dolly's lays the canvas out by its content: it fills a `minmax(0, 1fr)` cell,
       the bar wraps in its row, the notes are absolute, and `html, body` hide overflow.
     - The emulator's page is 1080 / 2.625 = 411.43 pixels wide, so a change of 0.02% crosses
       the rounding of `clientWidth`.
     - The same switches in Chrome at an exact 411 pixels, at 2.625, mobile and touch (CPU path,
       `surface-repro.mjs`, `surface-repro.log`): no resize in 12 switches.
     - So likely Android Chrome's scale moving during the gesture. Not confirmed: no emulator
       while round 11p runs. Open.
  5. **Memory.** The CPU path no longer keeps a copy of each window: it reads the rows from the
     frame file into the frame it composes, so the manager's share of a full-screen window is gone.
     The failure stays, though:
     - under the shell on the emulated phone, an app's first frame of 8.5 MB fails to allocate
       (ENOMEM), with one tab and one app;
     - the same binary run alone allocated it, and a lone process allocated 1.5 GB in 64 MB steps.
     So the window system's copies are not the cause. Open: its own task, with these scripts.

**Changes for the owner's decision** (feature/window-system):

| Change | Where | Rebuilds |
| --- | --- | --- |
| `/dev/win`: windows as files | `kernel/windows.c`, the open hook in `kernel/process-kernel.c` | none (kernel only) |
| `/dev/input`, `/dev/touch`: a lease's records from a descriptor `poll` waits on; a module may answer a file of its own in /dev | `dolly_kernel_module.device_file`, `host/input/kernel.c`, `host/touch/kernel.c` | none (kernel only) |
| Keyboard beside a touch holder's buttons | `host/input/input.mjs` | none (page) |
| The browser's Back as the lease holder's BrowserBack, once a press | `host/input/input.mjs` | none (page) |
| The page's corner notes above the bar | `page/browser.mjs` | none (page) |
| The managers, the composition, the tests | `demos/cher/` | none: no image reads them yet |

**How the rest fits:**
- **display@0's lease stays** for one program that owns the screen (a game, Godot's editor). A
  manager takes it too, for the screen's size and to rest the terminal. A program sees a manager
  by its environment, as X programs see `DISPLAY`, and opens a window, or else takes the lease:
  one build, chosen at start (the owner, 23 November).
- **SDL2** (done): its Dolly driver writes the changed rows to the window's frame file and reads
  its events, the records it already decodes, plus CLOSE, SHOWN and BACK (SDL's window close,
  shown/hidden and `AC_BACK`). Under a manager it has no one-window limit. The pointer's shape
  and relative mode stay the manager's.
- **The X server** is one window showing its screen (Xsdl over SDL, done): IceWM and every X app
  inside it.
- **GTK 4, Qt, Godot, Wine, winit**: their Dolly backends change the same way, each from lease to
  window.
- **The terminal**: the resident Ghostty stays the boot terminal. A terminal window is a program
  (libghostty-vt drawing into a frame file).
- **GPU programs** read their frames back today (an offscreen surface) to put them in an X
  window: the CPU round trip. The same readback can be written to a frame file at once. Without
  it, one gpu@0 addition: a window names a texture of its program's scope, and the manager's
  scope samples it. It is one device in one Worker, so this is a lookup. It grants nothing, since
  scopes are the userspace's, and its bytes are counted already. That is the GPU-resident step
  (gpu-resident-rendering), and a page change.

**The perimeter:** unchanged.
- The window table is kernel memory, assumed compromised like the rest.
- The managers' packets are any program's, bounded and checked by gpu@0.
- Windows count in kernel memory (`ENOSPC`, `ENOMEM`), their buffers in gpu@0's bytes.

**Gaps found, candidates for the core batch:**
1. **input@0's and touch@0's leases are no descriptors.**
   - Today a manager cannot wait on them and on `/dev/win/wm` at once, so it reads input every 4 ms
     while idle: a wakeup and a call each time, and up to 4 ms before a window's damage is seen.
   - Choice (a): a pollable descriptor from each lease, a new operation in `input.h` and `touch.h`.
     Those headers are in the seed and the modules' ABI digests change: every image, one round.
   - Choice (b), proposed: the lease holder opens `/dev/input` (and `/dev/touch`) and reads the
     same records from a descriptor that `poll` waits on. Kernel only (host/input/kernel.c,
     host/touch/kernel.c, the open hook): no image rebuilds.
2. **The on-screen keyboard.**
   - No inset is needed. The page's viewport is `interactive-widget=resizes-content`, so the
     keyboard shrinks the canvas, and the manager gets input@0's SURFACE and fits the app above it.
     This is read from the code and not yet seen on a phone (the emulator's next run).
   - An app cannot ask for the keyboard. Browsers open it only from a user's tap, which is the
     page's Keyboard button today. No core change can do better.
3. **Titles**: the managers draw no text yet. IosevkaTerm with stb_truetype, as the display
   library draws it, is the way, in the managers (no core change).

**Next, in order:**
1. The owner approves the files.
2. The desktop image's X under `wm`: its init starts Xsdl and its clients itself.
3. GTK 4's and Qt's backends.
4. Gap 1 (b) with the kernel part, in one core batch.
5. docs/display.md.

## Rules it lives under

- **A core change** (AGENTS.md, "Changing the core"):
  - display@0's contract and the kernel's `/dev/win`;
  - display.h reaches about 295 images through the base toolchains, so it is designed once and
    lands in one batch;
  - the contract's shape is the owner's decision.
- **The browser boundary:** composition and input routing on the page stay short and reviewable
  (docs/browser-boundary.md). Every window, texture and frame counts in quotas, and the page
  validates everything after complete Wasm compromise.

## Plan

1. **Design note:** the files and their formats, the display@0 contract change, quotas, what the
   page validates, the window manager's interface. For the owner to approve.
2. **Prototype (days):**
   - the windows as files;
   - page-side composition on WebGPU with decorations;
   - a taskbar window manager;
   - two or three apps through their backends, for example a GTK app, an SDL game, and Ghostty
     as a window;
   - measured against today's single-lease path.
3. **Migration (weeks):**
   - every backend;
   - GPU textures as window contents (with gpu-resident-rendering);
   - the X server as a client;
   - the desktop image moved over;
   - then one round.

## Done when

- Apps open, close, minimize and raise windows.
- A taskbar lists them.
- Each window's frames are composed on the GPU and presented with no CPU round trip.
- The X desktop runs inside one window.
- Browser tests pass 10 of 10 alone per browser.
- docs/display.md describes it.

## Closed (17 December 2026, 10:10): superseded, not done as written

Its prototype became the stack the owner then shaped: windows as files are aretha@0's
(tasks/20261216-125756-aretha-module, in round 16), the managers are cher's
(tasks/20261216-235134-cher-native-feel), the design is the minimal desktop's
(tasks/20261215-135440-minimal-desktop). Its done-when is replaced by the owner's later decisions: a
taskbar is a program and no concept of the window system (15 Dec), no minimize or raise in the
contract, no X in the owner's environment (16 Dec) and nothing of SDL or X on cher (17 Dec).

