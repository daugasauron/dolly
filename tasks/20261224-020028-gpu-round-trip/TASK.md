# Asking the graphics card something takes 0.7 to 4 ms

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: gpu,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A simulation split between the processor and the graphics card must hand results back and forth each step: compute, read a number, decide, compute. Through `gpu@0` each such question costs 0.7 ms in Chrome and 2 to 4 ms in Firefox, natively 0.03. A frame of 16 ms has room for a handful. Reading a large block back is also three to four times slower than a plain web page manages.

**Measured** (RTX 5070, 24 December, load 25 to 45; best of five runs. The bare page is the same shaders and sizes in a plain Worker, so it is the ceiling, not native.)

| | native (wgpu) | bare page, Chrome | Dolly, Chrome | bare page, Firefox | Dolly, Firefox |
| --- | --- | --- | --- | --- | --- |
| dispatch and read 64 bytes | 0.032 ms | 0.46 ms | 0.74 ms | 2.0 to 2.3 ms | 2.3 to 3.8 ms |
| read back 16 MiB | 5.1 GB/s | 3.3 GB/s | 0.87 GB/s | 1.8 to 4.0 GB/s | 0.5 to 1.16 GB/s |
| upload 16 MiB | 7.0 GB/s | 1.06 GB/s | 0.96 GB/s | 1.3 to 2.3 GB/s | 0.7 to 1.2 GB/s |
| compute itself, f32 | 11.9 TFLOP/s | not trusted | 13.2 | 11.7 | 11.7 |

So the card's arithmetic arrives whole; upload in Chrome is the browser's own limit; read back, and part of the round trip, is ours. In Firefox most of the round trip is Firefox's.

Again: `demos/hardware` on `swarm/hardware`: `./hardware gpu` in Dolly, `node demos/hardware/bare.mjs chromium` for the page, `native/build.sh` for native.

**Where** (`host/gpu/worker.mjs` at edf841846)
- Line 168, `settled()`: each wait for the card sets 33 timers, 2 to 98 ms apart, to push Firefox along (its bug 1870699), in Chrome too.
- Line 740, MAP_READ: the batch isn't answered until the map is ready, and nothing else of the program is served meanwhile.
- Line 1700, `readback()`: each piece is copied with `slice()` and then again into the reply; a piece is at most 256 KiB (`DOLLY_GPU_REPLY_BYTES`), so 16 MiB are 64 requests one after another.
- Lines 469 and 1660: an answer is announced by `postMessage`, which waits its turn in the event loop.

**What it would unlock.** Physics shared by processor and card, picking under a finger without a frame's delay, Godot's timestamps (agent 06 asked for a read that doesn't wait), textures and simulations saved to files, language models that choose each token on the processor.

**Ways to do it**
1. On the page's side only: one shared pusher in place of 33 timers and none where the browser settles by itself; the map waited for by its first READ; answers rung through a shared word; views in place of slices. No contract change, no image rebuilt, nothing the page allows gets wider: the same bounds are checked on the same bytes. Written on `swarm/fast-gpu-transfer` (6f7500259). The GPU render test passed in Chrome on an earlier state of it; in Firefox the test's last run failed and was not repeated. After, one run each, load 40 to 53: in Firefox dispatch and read 2.99 ms before, 1.32 with the branch; read back 0.87 and 1.76 GB/s; upload 0.83 and 1.37 GB/s. In Chrome read back is 1.86 GB/s with the branch against 0.87 in the earlier run, but dispatch and read is 1.42 ms against 0.74: it did not get faster there and may have got slower. Chrome's run without the branch failed that time (the test display was taken), so its figures are not a pair.
2. A larger reply, or the reply straight into the program's memory. The process's memory is held by its own Workers alone, so this changes the contract and the model of who sees whose memory: large.

**How to know it's done.** In Chrome the round trip is at most 1.2 times the bare page's, read back at least 0.7 of it; the GPU tests pass in both browsers.

**No screen in it.** Every row was measured without a surface: the device is opened at 0 by 0 and the draws go into a 1024 by 1024 texture, on the bare page too, so nothing was presented and no frame copied to a display.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
