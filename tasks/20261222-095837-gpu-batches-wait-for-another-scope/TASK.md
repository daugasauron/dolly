# A program's GPU batch waits behind another program's

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: gpu,cher,performance,0.1.12

Under cher in Chrome on a hardware adapter an app's frames are slower than in Firefox: Pi GPUI's 95% under 22 to 39 ms
against 6 to 12 (ten runs each, 22 December). Its agent traced it once in Chrome: 46 of 242 frames took 18 ms or more, 36 on
average, 25.6 of them waiting for the frame's GPU batch to be answered. During the long waits (1,134 ms together) the GPU
Worker is idle for 1,068 ms, and cher is blocked in one call that ends within 2 ms of the app's in 48 of 57 cases.

Read from host/gpu/worker.mjs, not proved: every scope's batches are answered in one queue, and a scope with three
unfinished frames waits before its next one (`queueFull`), so that an app's batch waits behind cher's. Open: whether cher's
frames finish late for the GPU or for the page's next frame, and why Firefox does not show it (not traced).

Evidence: work/evidence-2026-12-22-pi-gpui/evidence/pi-gpui/chrome-gpu-frames-wait-behind-cher/trace.json.gz, and notes-G.md
in 20261222-035650-pi-gpui-and-padu. Page side only: a fix rebuilds no image, but its order of batches is a contract:
one scope's stay in order, and a batch that uses another scope's shared surface must keep its place.

Done when two programs that draw at once do not wait for each other's frames, by a test that fails today, and Pi
GPUI's frames under cher in Chrome are measured again.

Closed 25 December 2026, not done: the same queue as 20261225-015038-programs-wait-for-each-other-on-the-card, which has the measurements and a prototype.
