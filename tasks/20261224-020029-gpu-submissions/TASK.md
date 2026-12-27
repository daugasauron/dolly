# Many small draws, and many small submissions, cost the page more than the card

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: gpu,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A city or a forest is thousands of draw calls a frame. Through `gpu@0` Chrome gets through 1.9 million a second and Firefox 0.6 to 1.0, where a plain page does 5 and 8 to 14 million: 10 000 draws take 5 to 15 ms of a 16 ms frame before anything is seen. The triangle figure shows the second cost: one draw of 262 144 triangles a submission reaches 734 million triangles a second, natively and on a page several thousand million. The card isn't slower; each submission takes about 0.36 ms in Chrome and 0.46 in Firefox (262 144 divided by the rate), and 0.07 and 0.05 on the page.

**Measured** (RTX 5070, load 25 to 45, best of five)

| | native | bare page, Chrome | Dolly, Chrome | bare page, Firefox | Dolly, Firefox |
| --- | --- | --- | --- | --- | --- |
| draw calls, 2000 a pass | 8.7 M/s | 5.2 M/s | 1.9 M/s | 7.7 to 14.5 M/s | 0.64 to 1.02 M/s |
| triangles, one draw a submission | 5463 M/s | 3676 M/s | 734 M/s | 5308 to 5669 M/s | 391 to 566 M/s |
| pixels blended | 206 G/s | 191 G/s | 140 G/s | 189 to 206 G/s | 44 to 78 G/s |

Again: `./hardware gpu` as in `09-gpu-round-trip.md`.

**Where.** `host/gpu/worker.mjs`: `records()` makes a DataView and an object for every record; line 1789 copies the whole packet, up to 1 MiB, into fresh memory each time; line 801 sets the 33 timers of `settled()` for every submission; a packet holds about 1000 records in the measurement, so 2000 draws are two or three requests, each through the kernel.

**What it would unlock.** Engines that draw thing by thing: Godot, Xonotic, 0 A.D., Blender's viewport.

**The way round today, which costs nothing in Dolly.** Few, large, instanced or indirect draws, and one submission a frame: `demos/currents` draws 786 432 instances with five draws and 0.15 ms of the program's time a frame (native).

**Ways to do it**
1. Page side only: one reusable reader for all records, one kept buffer for the packet, the timers shared. No contract, no rebuild. On `swarm/fast-gpu-transfer` (6f7500259), tried once in each browser, load 40 to 53:

   | | Dolly before, Firefox | the branch, Firefox | the branch, Chrome | bare page the same night, Firefox / Chrome |
   | --- | --- | --- | --- | --- |
   | draw calls | 0.89 M/s | 4.06 M/s | 1.41 M/s | 4.9 / 5.2 M/s |
   | triangles | 448 M/s | 4026 M/s | 1317 M/s | 4687 / 4210 M/s |
   | submit one copy | 475 us | 88 us | 154 us | 24 / 32 us |

   So in Firefox the branch closes most of the gap. In Chrome draws are no better than the 1.9 M/s measured before it (another run, another load); that browser's run without the branch failed this time, so there is no pair for it.
2. Render bundles as a new record: the page replays a recorded list. A contract addition; helps only what doesn't change.

**How to know it's done.** 2000 draws a pass reach at least half the bare page's rate in both browsers, and the triangle row at least 0.7 of it.

**No screen in it.** Every row was measured without a surface: the device is opened at 0 by 0 and the draws go into a 1024 by 1024 texture, on the bare page too, so nothing was presented and no frame copied to a display.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
