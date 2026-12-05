# The Craft apps as snappy as they can be: input to frame, scrolling, typing, frames, first frame

- STATUS: OPEN
- PRIORITY: 250
- TAGS: craft,performance

The owner, 2026-12-05: "go through the craft packages, especially gridcraft, and do a pass
focusing on improving performance. I want it to be as snappy as possible." GridCraft first, then
WordCraft and DeckCraft (PhotoCraft if time allows), in Chrome and the installed Firefox on the
GPU, on the app's own page and on the X11 desktop. No patches to the apps' upstream sources: where
upstream is slow, the evidence is recorded here.

## State (2026-12-05, 12:55)

Branch `fix/craft-perf` (worktree `work/craftperf`, from round 5's images). Measured on the page
and the desktop, profiled in Chrome. Verified without new images: thread Workers kept for the
process's next threads (DeckCraft's renders) and the GPU device made at boot. Waiting for round
6's images to be built: the `x11-window` damage, the X frame's merged batch, and the release
profile for GridCraft and WordCraft (DeckCraft's recipe is on round 6: same change). Found:
Firefox's boot stops for good in some loads on a busy machine, with or without these changes
(tasks/20261205-034353-firefox-boot-stall). Left: on round 6's images (built 12:52), build
GridCraft, WordCraft and DeckCraft with these changes, measure page and desktop in both browsers,
and DeckCraft with its threads kept.

## How it is measured

Playwright on the private Xvfb `:148`: Chrome on Vulkan (NVIDIA) and the installed Firefox (with
`dom.webgpu.allow-present-without-readback` off, as the apps' tests run it), viewport 1600x900,
under a round's load (load average about 25 on 16 processors; the round's builders at nice 10).
On the page, from the input to the first frame gpu@0's SUBMIT reports to the page (status
message), and to the last frame before 250 ms without one: from the event's `timeStamp` for the
pointer and the wheel, from just before Playwright sends it for a key (the page's own listener
stops it). The median of 5 to 9. On the desktop the same by display@0's frames
(`data-frame-sequence`). First frame: from `goto` to the first SUBMIT, five loads. Profiles:
Chrome traces with V8's sampler (`disabled-by-default-v8.cpu_profiler`), by thread.

## Before (round 5's images, 2026-12-05)

GridCraft, `gridcraft-sales` on the page:

| | Chrome | Firefox |
|---|---|---|
| first frame after load | 2.09-2.45 s (median 2.18) | 3.24-3.88 s (median 3.74; first load 6.4) |
| click on a cell | 21-31 ms, settled 200 ms (11-14 frames) | 25 ms, 203 ms (14) |
| ArrowDown / ArrowRight | 16-17 ms, settled 180 ms (10-12 frames: the selection's glide) | 18-19 ms, 172-182 ms (13) |
| a digit typed into a cell | 16-19 ms, settled 55-126 ms (4) | 18 ms, 48 ms (4) |
| a wheel notch | 30-40 ms, settled 250-290 ms (14-16) | 10 ms, 235-250 ms (17) |
| pointer onto a cell | 14-20 ms (3) | 15 ms (3) |
| idle 5 s | 0 frames, renderer 2-3% CPU | 0 frames |

Chrome dispatches a wheel event one display frame after its `timeStamp` (13 ms on a bare page,
measured beside), as all rAF-aligned input; the rest of the wheel's figure is the probe's.

GridCraft maximized on the desktop (`desktop`, `amy install gridcraft`), Chrome: a click 45-48 ms
to the first display frame, settled 610-650 ms; ArrowDown 43 ms, settled 500-610 ms (17-23 frames);
a digit 38 ms, settled 280-720 ms; a wheel notch 54-74 ms, settled 640-750 ms; the pointer onto a
cell 38-50 ms (9-17 frames). Firefox: a click 24 ms, settled 330 ms; ArrowDown 37 ms, settled
280-380 ms (14-18 frames); a digit 23 ms, settled 140-200 ms; a wheel notch 24 ms, settled 550 ms;
the pointer onto a cell 33 ms (7-10 frames).

WordCraft, `wordcraft-handbook` on the page, Chrome: first frame 2.5-2.6 s; a letter typed 31-33
ms to the first frame (8-10 frames over 150 ms), space 30-32, Backspace 26-31, Enter 28-32,
ArrowLeft 10-14; 90 characters typed 30 ms apart drew 125-132 frames in 3 s; a wheel notch 27-31
ms.

DeckCraft, `deckcraft-aurora` on the page (work/deckcraft's server), Chrome: a letter typed 70-94
ms to the first frame; 90 characters typed 30 ms apart drew 32-43 frames in 3 s; a wheel notch
72-78 ms; ArrowLeft 15 ms.

## What the profiles show

- GridCraft on the page: a frame is 4-8 ms of egui's pass (the app's UI), 0.5 ms tessellation and
  one gpu@0 batch, whose round trip (program, kernel, GPU Worker, back) is 1-2 ms while the
  Worker's own work is 0.3 ms. A key reaches the app's event loop 0.3-2 ms after the page's event.
  Of the app's own CPU time (excluding waits), its workspace crates (built at opt-level 1) take
  27%, egui 28%, other dependencies (opt-level 2) 35%; WordCraft 33/33/25%. The dev profile the
  images built (`cargo build`, no `--release`) is the build's choice, not upstream's: upstream
  releases at opt-level 3 with thin LTO.
- GridCraft's start: 1.27 s of the page's boot before its first process, 0.25 s to GridCraft's,
  then 0.9 s in GridCraft: 130 ms reading the workbook, 134 ms in its first gpu@0 OPEN (the GPU
  Worker's `requestAdapter` 42 ms and `requestDevice` 90 ms, the Worker idle meanwhile), 400 ms of
  font setup and egui's first passes (upstream's font probing opens and stats files 35 ms), 80 ms
  of batches.
- On the desktop, 40% of GridCraft's time in a probe was `paint_and_update_textures`, of which 60%
  was `XPutImage` of the whole 1600x870 frame (5.6 MB) waiting for the X server to read its socket,
  30% the read-back's MAP_READ (the frame's GPU work and Chrome's map), 6% the 22 READs of 256 KiB.
  The X server spent its time receiving the image (`recvmsg`) and copying its damage to the page
  (`SDL_UpdateWindowSurfaceRects`).
- WordCraft: the frame a typed letter makes takes 15-30 ms of egui's pass (the document laid out
  again), later frames 4-8 ms. A frame is one batch (189 records, 246 KiB); a letter whose glyph
  is new makes egui's font atlas a new texture, about 3 MB in three more batches of 1 MiB (the
  packet's size), 1.5-3 ms each.
- PhotoCraft (`photocraft-photos`, Chrome, a short probe): first frame 4.8 s; 4 frames in 5 idle
  seconds; a wheel notch 28-32 ms (14-17 frames); the GPU Worker's batches take 6.5 ms each on
  average (343 MB of textures).
- DeckCraft renders the slide with vello_cpu on each change, and each render makes a rayon pool of
  `available_parallelism()` threads (`RenderContext::new_with`, upstream's `threads()`, 0 only on
  wasm32): on Dolly each thread is a new Worker, 45-50 ms from the kernel's launch to running
  (Worker start about 12 ms, receiving the program's module 13-21 ms, instantiating 3-5 ms) while
  the main thread spins in crossbeam's `try_recv`. That is most of its 70-94 ms per key.
  vello_cpu's SIMD runs its scalar fallback (`fearless_simd::generated::fallback`).
- Upstream work recomputed every frame, recorded and left: GridCraft derives its theme's colours
  (`craft_theme::derive::colors`, `Oklch::gamut_map`, `pow`) in each pass.
- A clock read is answered in the program's Worker, but enters the kernel once a millisecond (for
  pending signals): one such on GridCraft's main thread waited 5.6 ms for the runtime Worker,
  under the machine's load.
- Idle, a page with GridCraft open spends about 3% of a core (410 ms of CPU in 10 s, Chrome): the
  runtime Worker's animation frames (display@0's presenter while a program holds the display,
  gpu@0's frame count while a surface is active) and the compositor's frames for them.

## Changes

- `dae778488` threads@0: a thread's Worker runs the process's next thread (page-side). The
  supervisor keeps up to eight Workers a process whose threads ended; the next thread enters
  `dolly_thread_start` on one, its program still instantiated. 3000 threads started and ended two
  at a time (`test/thread-workers-browser.mjs` before its change): Chrome 20.0 s -> 1.2 s, Firefox
  17.4 s -> 2.9 s.
- `f8549e230` x11-window: a frame sends the server only what changed (bands of changed rows,
  each as wide as its changed columns; an unchanged frame sends nothing). Needs GridCraft's,
  WordCraft's, DeckCraft's, PhotoCraft's, zenity's, Godot's and Blender's images rebuilt. A
  native check of the bands against a fake server passed.
- `436d187e2` Craft platform: an X window's frame copied and mapped in one batch (one round trip
  less a frame). Needs the apps rebuilt.
- `e6f8b43dd` the release profile for GridCraft and WordCraft (upstream's, with
  `panic = "abort"`). Needs their images rebuilt; its build time to be measured.
- `f9e032c9f` `demos/craft/test/craft-latency.mjs`: the measurements above, printed.
- `4c9393938`, `38e9e5f91`, `3a8927a09` gpu@0: the device made while the page boots, the
  page's canvas configured at the first surface. GridCraft's first frame in Chrome, old and new
  page code alternated, medians of five loads: 1.95 and 2.00 s -> 1.80 and 1.73 s; the kept threads
  alone left it where it was (1.77-1.79 s -> 1.81-1.96 s). Firefox's within its noise (medians
  3.2-3.6 s either way). It was reverted for a while (`3011c0824`) for loads where Firefox's boot
  stopped for good, then restored: alternated sets of 30, under the round's load, stopped 4 of 60
  with it and 4 of 60 without (tasks/20261205-034353-firefox-boot-stall). With the canvas
  configured at boot too (`4c9393938` alone) about one in ten stopped, which `38e9e5f91` changed.
