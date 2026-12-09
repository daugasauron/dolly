# The Craft apps as snappy as they can be: input to frame, scrolling, typing, frames, first frame

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: craft,performance

The owner, 2026-12-05: "go through the craft packages, especially gridcraft, and do a pass
focusing on improving performance. I want it to be as snappy as possible." GridCraft first, then
WordCraft and DeckCraft (PhotoCraft if time allows), in Chrome and the installed Firefox on the
GPU, on the app's own page and on the X11 desktop. No patches to the apps' upstream sources: where
upstream is slow, the evidence is recorded here.

## State (2026-12-05, 16:35)

Branch `fix/craft-perf` (worktree `work/craftperf`) on round 6, with its images built for
GridCraft, WordCraft and DeckCraft (`x11-window`, zenity and the three apps and their pages;
PhotoCraft's, Godot's and Blender's pins moved with `x11-window` and are not built here). Measured
after, and before again at the same load (below). The three apps' browser tests pass in Chrome
and Firefox. Left: the items at the end.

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

## After (round 6 with this branch), and before at the same load (2026-12-05, 15:50-16:30)

The morning's figures were taken with a round building (load average about 25); by the afternoon
the machine was quiet (load average 3-8), and on the page most of the difference was the load's.
So "before" was measured again in the same hour: main at `83518dadd` (this branch's base, round
5's images, the old page code) as served on 9076, and work/deckcraft's DeckCraft on 9075.

On the page (`demos/craft/test/craft-latency.mjs`, first frame and median of seven inputs):

| | before Chrome | after Chrome | before Firefox | after Firefox |
|---|---|---|---|---|
| GridCraft first frame (five loads, median) | 2.10 s | 1.41 s | 2.13 s | 2.70 s (one load 9 s) |
| GridCraft ArrowDown / digit / wheel / pointer | 8 / 7 / 31 / 19 ms | 7 / 7 / 28 / 21 ms | 8 / 7 / 6 / 6 ms | 10 / 7 / 6 / 6 ms |
| WordCraft first frame | 1.54 s | 1.35 s | 2.37 s | 2.41 s |
| WordCraft letter typed; 90 characters | 12 ms; 152 frames | 13 ms; 165 frames | 12 ms; 175 | 13 ms; 178 |
| DeckCraft first frame | 1.52 s | 1.38 s | 2.05 s | 2.21 s |
| DeckCraft letter typed; 90 characters | 23 ms; 147 frames | 12 ms; 169 frames | 19 ms; 175 | 15 ms; 176 |

Firefox's first frames scatter (2-11 s) as tasks/20261205-034353-firefox-boot-stall says.

What each change gave, measured apart:
- The release profile: the apps' main threads spent less CPU on the same inputs (Chrome traces of
  seven arrow keys and seven digits in GridCraft, 231-236 frames; of 9 letters, 5 spaces and 90
  characters in WordCraft, about 805 frames): GridCraft 599 -> 527 ms (egui's pass 507 -> 445),
  WordCraft 760 -> 606 ms (egui's pass 630 -> 502), 12% and 20%. Their waits for gpu@0's batches
  stayed as they were (851 and 882 ms, 1265 and 1206 ms): at 100 frames a second in an animation
  they are the frame queue's pacing. DeckCraft, the same release build with the old page code:
  a letter 30 ms where the morning's dev build took 70-94 under load.
- Threads kept for the next thread: DeckCraft's release build, old and new page code alternated
  (Chrome): a letter 30 -> 16 ms, 90 characters 142 -> 154 frames.
- The device made at boot: GridCraft's first frame in Chrome, as in Changes.
- The X window's changes only (`x11-window`): GridCraft maximized on the desktop, from a key to
  the first frame whose pixels differ from the frame before it (display@0's last frame, asked for
  in a loop, about 6 ms an ask): Chrome, arrows 119-143 ms -> 42-57 ms, a digit 73 -> 36, Escape
  183 -> 52; Firefox, arrows 67-81 -> 36-44, a digit 55 -> 20, Escape 74 -> 23. By display@0's
  frames (the probe's DESKTOP=1), the frames an input makes fell and settled sooner (Chrome: ArrowDown
  16 frames over 339 ms -> 7 over 214, a wheel notch 20 over 577 -> 13 over 288; Firefox: 13 over
  237 -> 8 over 153), while its first display frame came later (Chrome ArrowDown 22 -> 35 ms): the
  old first frames were the app's redraws with nothing changed, which are no longer sent; the
  pointer moving over cells made 6-9 such frames and now makes none.

Builds (one build slot, 9 GB): GridCraft 29 min at one crate at a time, 7.7 GB; WordCraft 31 min,
6.7 GB; DeckCraft 35 min at two, 8.4 GB. At two, GridCraft's and WordCraft's were killed at the
slot's 9 GB. Code: GridCraft 44.8 MB in 52,459 functions (dev 44.0 MB in 60,758), DeckCraft 47.0
MB in 52,839 (44.8 MB in 60,970).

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
- `e6f8b43dd`, `6c8e87ffa`, `80f6ee860` the release profile for GridCraft, WordCraft and
  DeckCraft (upstream's, with `panic = "abort"`); GridCraft and WordCraft one crate at a time to
  fit a 9 GB build slot. Pins: `f2ae103ed`, `b0ca45ad3`, `4d8bfcf29`; READMEs `6d02b8794`.
- `f9e032c9f` `demos/craft/test/craft-latency.mjs`: the measurements above, printed.
- `4c9393938`, `38e9e5f91`, `3a8927a09` gpu@0: the device made while the page boots, the
  page's canvas configured at the first surface. GridCraft's first frame in Chrome, old and new
  page code alternated, medians of five loads: 1.95 and 2.00 s -> 1.80 and 1.73 s; the kept threads
  alone left it where it was (1.77-1.79 s -> 1.81-1.96 s). Firefox's within its noise (medians
  3.2-3.6 s either way). It was reverted for a while (`3011c0824`) for loads where Firefox's boot
  stopped for good, then restored: alternated sets of 30, under the round's load, stopped 4 of 60
  with it and 4 of 60 without (tasks/20261205-034353-firefox-boot-stall). With the canvas
  configured at boot too (`4c9393938` alone) about one in ten stopped, which `38e9e5f91` changed.

## Left

- The Firefox boot stall (tasks/20261205-034353-firefox-boot-stall).
- The X window's read-back: its MAP_READ waits for the frame's GPU work and Chrome's map (about
  8 ms a frame in Chrome under load) and its 22 READs of 256 KiB; only what changed now goes on
  to the X server.
- gpu@0's batch round trip (1-2 ms a frame, the Worker's own work 0.3 ms), and the frame queue
  that lets an app draw 100 frames a second in an animation where 60 are shown.
- Idle, the runtime Worker's animation frames cost about 3% of a core while an app is open.
- `craft-latency.mjs` DESKTOP=1 times display@0's first frame, not the first that changes.
- PhotoCraft: not rebuilt (its pins moved with `x11-window`); first frame 4.8 s, its batches
  6.5 ms each in the GPU Worker.

## Closed, 9 December 2026

The measured work is merged (`fix/craft-perf`, in v0.1.10), with its numbers above. The items under
"Left" were not done; they are dropped with this task (the triage of 9 December: no open tasks).
