# Chromium: gpu@0's WebGPU device lost mid-match under heavy load (desktop-xonotic loaded run 6, 13 December)

- STATUS: CLOSED
- PRIORITY: 360
- TAGS: gpu,chromium,bug,0.1.11

## State (13 December 2026, 19:15)

Seen once; cause unknown. Lane B's series run with Playwright's browser log (DEBUG=pw:browser) in
each run's log, so a next occurrence tells a GPU-process restart from anything else. A proposal for
gpu@0's lost-device handling is below (reading only, no code change): a gpu@0 contract change is a
core decision for a batch (coordinator).

## Seen

fix/xonotic-stall's series (tasks/20261212-053654-xonotic-replay-load), desktop-xonotic loaded
Chromium run 6 on :154, 09:40 to 09:56 on 13 December (log: work/evidence-2026-12-13/chromium-device-lost/).
The page reported `Dolly GPU: GPU device lost: A valid external Instance reference no longer exists.`,
then `Dolly GPU: Invalid readback` and 847 times `Dolly GPU: GPU scope lost`; desktop()'s check for
no WebGPU or page errors failed. The game went on: match-window waited 48 s for a frame (0 frames a
second at its end), then the match drew fullscreen at 23 frames a second and both replays ended
(8.6 and 50.5 fps), every stage passing.

Load average 33 at its start and 50 after it: the run pinned to CPUs 0-7 with lane B's 16 busy
loops there, and lane A's lanea-cyndi-loaded at the same time (8 busy loops on CPUs 8-15 and its
own browser tests on the GPU: two Playwright Chromes, a Firefox). Loaded runs 1 to 5 beside lane B's
loops alone (load 12 to 21), and 4 and 5 beside both (30 to 33), had no error.

No GPU fault in the kernel's log; Chrome's log is not captured by the test (Playwright drops it), so
whether its GPU process restarted is not known.

## Question: should the page recover from a lost device?

The game carried on after the loss (its later stages drew and ended), while gpu@0 reported 847
"GPU scope lost". Whether gpu@0 should take a lost device as an event it recovers from (a new device,
the programs' resources made again or the programs told their device is gone, as WebGPU's own
`device.lost` lets a page do) rather than a stream of errors is a question of its lost-device
handling, open here. A browser loses devices for its own reasons too (a driver update, a GPU reset,
its GPU process restarting), so it is not only about load.

## What gpu@0 does on a lost device (read, 13 December, host/gpu/worker.mjs)

- WebGPU's `device.lost` resolves: the worker drops the device, marks every open scope lost, lets
  batches waiting for a shown frame go on, and posts one status, "GPU device lost: ..." (the page's
  console says "Dolly GPU: ..." and hides the GPU box).
- Every later request on a lost scope but OPEN fails with EIO, and the worker posts a status for
  each, "GPU scope lost": run 6's 847 console warnings, the page's, one a request (Xonotic's
  dpgpurast sends a batch and a frame read-back a frame, and warns of a failed packet once). CLOSE
  fails so too, and still frees the scope: the kernel releases its lease after any CLOSE
  (kernel/device-lease.c) and cancels it.
- A READ of a buffer the lost device never mapped fails "Invalid readback" (run 6's one).
- The next OPEN makes a new device (`getDevice` calls `makeDevice` once `device` is null): a program
  that closes its scope and opens another draws again. Xonotic did at its fullscreen `vid_restart`,
  which reopens its renderer: run 6's match-fullscreen drew at 23 frames a second and both replays
  ended. So the page already recovers for a program that reopens; what it lacks is quiet about the
  loss and a way for the program to know it should reopen.

## Proposal: minimal recovery

What each path rebuilds is scripts/core-impact.sh's: page-side JS and docs none, client.c its images
(libdolly-gpu and the 16 recipes that use it), a header under host/gpu/ every image (and gpu.h's
bytes are in DOLLY_GPU_ABI_DIGEST, which every gpu@0 executable records).

1. One notice, quiet failures (host/gpu/worker.mjs). A request on a lost scope fails as now and posts
   no status of its own; the loss was said once. Contract unchanged (same errno, same meaning).
   Rebuilds nothing. A program goes on failing until it reopens (Xonotic draws nothing until its
   next `vid_restart`), and a test still fails on the one "GPU device lost", which is a real event.
2. A lost-device signal (2a: host/gpu/worker.mjs and docs/gpu.md; 2b: gpu.h). A request on a lost
   scope fails with ENODEV, the errno OPEN already gives when there is no adapter, documented as:
   the scope's device is gone with every object it made; CLOSE it (which frees it even so) and OPEN
   again for a new device. With 1's single notice. Contract change: an errno's meaning (EIO to ENODEV for a lost scope).
   2a, said in docs/gpu.md only: rebuilds nothing; each program adopts recovery when it is next
   built (dpgpurast first: on ENODEV, the reopen its `vid_restart` does; wgpu's backend has a
   device-lost callback to map it to; local-llm's engine aborts on any error already). 2b, said in
   gpu.h as well: every image, so best in a batch that changes gpu.h anyway.
3. End the GPU program (client.c, or the kernel side). libdolly-gpu exits the program with a message
   on a lost scope (its images), or host/gpu/kernel.c signals the scope's process (the kernel, no
   image, but a new rule there). Contract change: a lost device ends its programs. It loses the
   user's work (Godot's editor, Blender) for what a reopen recovers, and Xonotic's run would end.

Recommended: 1 with 2a, page side and docs only, rebuilding nothing; programs take up recovery one at
a time, dpgpurast first; 2b with the next batch that touches gpu.h; not 3.

## Completion

The cause found and fixed, or shown to be the browser's own under CPU starvation beyond what the
tests ask for (then said so where the tests' load is set).

## Decision (coordinator, 13 December)

Option 1 with 2a, for the next batch: one "GPU device lost" notice, then quiet failures; a request on
a lost scope fails with ENODEV, stated in docs/gpu.md as "the device and its objects are gone; CLOSE
and OPEN again". Page side and docs only, rebuilds nothing. 2b (the same in gpu.h) waits for a batch
that changes gpu.h anyway. Not option 3: a reopen already recovers, and ending the program loses the
user's work. Lane B implements it, with a test that loses the device (destroy()) and checks one
notice, ENODEV on the next request, and a program that reopens drawing again.

## Done (lane A, 14 December 2026; fix/gpu-device-lost)

Evidence: `work/evidence-2026-12-15/gpu-lost/`. Option 1 with 2a, as decided:

- host/gpu/worker.mjs: a lost device is said once ("GPU device lost: ..."); every request of a scope
  opened on it fails with ENODEV and no notice of its own, as does one in flight when it was lost;
  CLOSE of such a scope frees it (0); OPEN makes a new device. docs/gpu.md says so.
- Found by the test: after a loss Firefox never drew a surface again until the page was reloaded:
  OPEN asked the canvas for its context a second time, which Firefox refuses ("Cannot update created
  context to different thread"). The context is made once now and configured again for each device.
- Tests: `test/fixtures/gpu-lost-worker.mjs` is the GPU Worker with a message that destroys its
  device (`GPUDevice.destroy()`). `gpuDeviceLostProof` (gpu-boundary.mjs): one notice, ENODEV for
  INFO, BATCH, WAIT and READ, CLOSE 0, and a copy read back on the new device. gpu-render makes the
  page's own GPU Worker from that wrapper (an init script wraps `Worker`: Firefox's Playwright
  evaluates in no Worker), loses the device under `gpu-render --hold`, and checks one notice and that
  the next gpu-render passes. With main's worker.mjs the test fails (33 "lost" notices in Chromium,
  `before-fix-chromium.log`).
- On :151, round 11n's images, alone: gpu-render and gpu-explicit 10 of 10 per browser, gpu-indicator
  passed (`runs.log`). Page side and docs: rebuilds nothing but the docs package (docs/gpu.md).
- Left: 2b (the same in gpu.h) waits for a batch that changes gpu.h; programs take up recovery one
  at a time (dpgpurast's reopen on ENODEV first). The cause of round 11's loss under load is not
  known; with this, a loss costs one notice and a reopen.

## Closed (17 December 2026)

fix/gpu-device-lost is in main (a loss costs one notice and a reopen, both browsers). Left, not worked on now: 2b, the same rule in gpu.h, for the batch that next changes gpu.h; the cause of round 11's loss under load is unknown.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
