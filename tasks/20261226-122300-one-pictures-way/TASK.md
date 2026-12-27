# One picture's way from the wheel to the screen, and what holds it up

- STATUS: OPEN
- PRIORITY: 220
- TAGS: gpu,performance,firefox

## State, 26 December 2026

Measured on the release's `gpu@0` (a queue for each program, 7c4c306ee). No mend: Dolly's pacing keeps every beat. What was taken for a lost beat is
Chrome on a virtual display. One fault stands, in Firefox alone, beside a page that itself changes in every frame. mariah's own wheel on the release's
images is not measured yet.

## The way, each wait and who ends it

| step | waits for | ended by |
|---|---|---|
| wheel in the page, into the input ring, to the manager, to the window | the process' poll | the kernel's Worker |
| the program begins a drawing | FRAME since its last | the manager, `demos/cher/pace.mojo` |
| each request to `gpu@0`: program, kernel's Worker, GPU Worker | the GPU Worker taking it (`Atomics.wait` in `host/gpu/bridge.mjs`) | the GPU Worker's event loop |
| the manager composes and presents | a place among three frames (`frameRoom`, `host/gpu/worker.mjs`) | the card, and the kernel Worker's animation frame |
| the manager says FRAME | at once if nothing is on its way, else the page's next animation frame, asked for each millisecond | `host/display/display.mjs` |
| the canvas's picture on the screen | the browser's compositor | the browser |

A beat could be lost where three frames are pending, and where FRAME comes after the page's frame has passed. Neither happened in these plays:
nobody waited for a place, and all 240 records were drawn and presented one by one.

## Measured

A wheel record in every page frame (240), the smallest whitney window (one fill, its colour the number of records read), 1600x900, RTX 5070, load 24 to 33 beside
the catalog. The bare page is the same browser and display without Dolly. The screen was read 120 times a second.

**Chrome without a window** (`--headless=new --ozone-platform=headless --disable-vulkan-surface`), under `cher`, two phases: the page's frames 16.7 ms apart, 95% 17.3 and 17.1, worst 18.3 and 19.3;
240 of 240 drawn and presented; the drawing 1 ms, the manager's present 1.9 ms after it began.

**In a window on Xvfb**, medians in ms:

| | page's frames apart | pictures on the screen apart | record to screen |
|---|---|---|---|
| Chrome, bare page: a strip of CSS colour | 29.4 | 33.2 | 83.7 |
| Chrome, bare page: a Worker's WebGPU canvas | 16.8 | 33.4 | 56.8 |
| Chrome, Dolly under `cher` | 16.5 | 33.3 | 59.7 |
| Chrome, Dolly under `solo` | 16.5 | 33.4 | 71.2 |
| Firefox, bare page: a Worker's WebGPU canvas | 17.0 | 16.7 | 41.0 |
| Firefox, Dolly under `cher` | 17.1 | 16.7 | 28.5 |
| Firefox, Dolly under `solo` | 17.0 | 16.8 | 38.3 |

So Chrome on Xvfb shows about 30 pictures a second whatever draws them, and an "empty page at 16.7 ms" beside it proves nothing, since nothing on it changes. A program's frame times in Chrome
are to be taken without a window, with the flags above. How Chrome does on a real screen is not measured here.

**mariah's wheel**, the same flags, on the old `gpu@0` (one queue for all; three plays of 180 records): pictures 16.7 ms apart, 95% 33 to 50, worst 67 to 83; 137 to 142 of 180
shown. GPUI's frame took 11 to 13 ms of the 16.7 at load 32. To be repeated on the catalog's image.

## The fault: Firefox holds the GPU Worker while the page paints

With the strip of CSS changing in each frame beside the wheel, Dolly's window in Firefox drew 152 to 206 of 240 records where it draws 238 to 240 without
the strip, and a record took 48 to 82 ms to the screen (medians of five phases) against 26 to 40. In a sixth it stood still for up to 1.8 s.

- The program's call reaches the kernel's Worker in 0.6 ms as always. The GPU Worker takes it 3.9 ms later (95% 13.5, worst 79) instead of 0.1.
- In that phase the GPU Worker's thread was silent 174 times for more than 12 ms, 3.4 s of about 5, with none of our code running.
- A bare page does the same: its Worker was silent once and 4 times without the strip, 38 and 50 times with it. It then loses a few pictures, but no program waits in it.

So Firefox stops a Worker that presents a canvas while the page paints (which call holds it is not known). Every program's requests pass through that one Worker, so
all of them wait.

**Where it bites.** A page around Dolly that moves by itself in every frame, in Firefox. Of ours one thing does: the bar without a number (`page/look.mjs`,
`dolly-ui-busy`) in the dialog of a session's first, named save. No animation runs during a start (32 starts looked at).

| beside a wheel, Firefox, two phases each | drawn of 240 |
|---|---|
| nothing moving | 240, 240 |
| the bar as it is (`background-position`) | 181, 177 |
| the same moved by `transform` | 170, 201 |

So a movement the compositor makes alone is no mend. Chrome without a window drew 236 to 240 in all of them.

**Ways**
1. The page around keeps still: no CSS animation beside a running program. For the bar: fewer steps a second (`steps()`), not tried.
2. The canvas presented by another Worker than the one that answers requests. The page's side of `host/gpu`, no image rebuilt; a device can't be shared between Workers, so the picture would have to be copied. Large.

## Pi GPUI's wheel, first numbers

26 December, the round's image of the afternoon (before its `href` mend), under cher, beside the catalog's builds. Four runs a play, up and down in turns, of 240 wheel
steps of 14 pixels, one a page frame. Pictures are counted where they are handed to the browser, not on the screen; Chrome without a window.

| play | load | pictures for 240 steps | GPUI's own frame: median, 95 % |
|---|---|---|---|
| Chrome 1 | 51 | 247, 235, 249, 238 | 13.7, 18.4 ms |
| Chrome 2 | 40 | 227, 224, 252, 249 | 14.5, 20.9 ms |
| Firefox 1 | 46 | 232, 203, 170, 165 | 18.4, 33.8 ms |
| Firefox 2 | 38 | 199, 152, 209, 214 | 20.0, 37.2 ms |
| smallest window, Chrome | 35 | 240, 240 | draws in 1 ms, 95 % 3 |
| smallest window, Firefox | 46 | 240, 239 | draws in 2 ms, 95 % 6 |

So the way to the screen keeps up under this load in both browsers, and what is lost is lost in GPUI's own frame, which in Firefox is longer than the screen's 16.7 ms.
To be repeated on the quiet PC with the released images, mariah's with them. The probe and its reader: `work/swarm/scratch-10/sweep/wheel{-probe.mjs,.py,.sh}`.

## Pi GPUI's frame: where it went, and the mend

Where a frame of the old image went while a long answer was scrolled (load about 35, in ms):

| part | Chrome, 13.8 in all |
|---|---|
| calls to the kernel | 4.1 |
| layout, and asking for it | 1.6 and 1.3 |
| shaping text | 1.3 |
| text placed, painted | 0.9, 1.0 |
| Pi's view built, painted | 0.9, 0.8 |
| handing the picture over | 1.2 |
| the rest | 0.7 |

Firefox: 11.1 ms, the same shape. GPUI's `list` leaves out whole rows only, and a long answer is one row: each frame built all of its blocks.

`swarm/pi-gpui-sight` (one commit, `demos/pi-gpui/config/pi-gpui.patch` alone): where the blocks lay is kept once all were laid out, and a frame then
builds those in sight. All are built again when the list's width, a text size or a font changes, while text is found, and in an answer whose text is
being selected. And a project's setup is looked for only where a setup has projects, which was two path lookups a frame.

Old and mended image in turns, 240 wheel steps, four runs a play, beside the catalog's builds (load 35 to 50; `ZED_MEASUREMENTS` itself costs about 0.7 ms a frame):

| answer | browser | pictures, old | mended | GPUI's frame, old: median, 95 % | mended |
|---|---|---|---|---|---|
| one long | Chrome | 224 to 249 | 246 to 271 | 13.2, 19.3 and 13.5, 19.2 ms | 7.5, 12.0 and 7.8, 12.0 ms |
| one long | Firefox | 235 to 266 | 239 to 268 | 14.1, 21.2 and 14.4, 20.3 ms | 10.1, 17.1 and 9.9, 16.4 ms |
| many short | Chrome | 264 to 284 | 274 to 287 | 10.6, 15.4 and 11.2, 16.9 ms | 10.6, 15.6 and 9.9, 14.6 ms |
| many short | Firefox | 258 to 270 | 254 to 280 | 13.3, 20.1 and 14.7, 21.7 ms | 13.7, 20.1 and 11.8, 17.5 ms |

Many short answers are no worse: each is a row of its own, which the list left out before too.

Compared picture by picture (`same-probe.mjs`, 46 steps each in Chrome and Firefox): an answer still written, while one reads above and while one stands at its end; flings;
the scrollbar's drag; another width; a selection over many blocks and its copied text; search. All settled pictures are the same but for the clock's time and
the scrollbar's own colour; no empty strip in a fling, no block at an old place after a change of width (20 pictures in a row).

Left: a wide code block can't be moved sideways by the wheel in Dolly, before and after the mend. The page passes on `deltaY` alone (`host/input/input.mjs`,
`input-scroll`), so no program hears a sideways wheel. That is the input module's contract, not Pi GPUI's.

## Firefox's slow start

Starts of 7 to 30 s in Firefox beside a loaded PC. Four of 48 were caught with marks (6.9 to 7.7 s): `navigator.storage.getDirectory()` took 2.2 to 2.9 s in three,
`createWritable()` up to 2.8 s in one. The store waits at most 5 s for the first (cc6dd5c18) and for every write. The starts of 17 to 30 s did not come again, so their
cause is likely the same but not shown.

`swarm/pack-store-beside` (82cf58745) writes beside the reading: at 32 MiB not written the start waits, 5 s at most without progress. 24 starts each in turns, with the branch's
first form (64 MiB, no waiting): median 3.4 s and 2.8 s, worst 5.3 and 4.5. Chrome holds 26 MiB of a 58 MB image. Left out of the release for WebKit: two pages started at once,
over and over, were refused the kernel's memory in 15 of 48 starts, and 11 of 48 with a tiny limit, against 1 of 48 with the store before. Why is not known; the next step is
whether a page left during its writing gives its memory back later.
The runs, their logs and both stores: `work/swarm/scratch-10/webkit-pairs/` (`pairs.sh` runs all six). They ran in a copy of the built release at 66fcfac43 with the files of `work/swarm/scratch-10/pace-tools/` over it, since deleted for its room.
Before `swarm/pack-store-beside` is merged again, revert e5d59eb9f, which took it out of the release: git counts its first commits as merged.

## Done when

mariah's and Pi GPUI's wheels are measured on the release's images with Chrome's flags above and in Firefox, and the strip beside a wheel in Firefox costs no more than the bare page loses.

Again: `work/swarm/scratch-10/sweep/pace.sh`, `control.sh`, `pace.py`, `ops.py`, `took.py`; the marks and the tests are in `work/swarm/play-10-pace`.
