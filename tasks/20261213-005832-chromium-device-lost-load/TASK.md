# Chromium: gpu@0's WebGPU device lost mid-match under heavy load (desktop-xonotic loaded run 6, 13 December)

- STATUS: OPEN
- PRIORITY: 360
- TAGS: gpu,chromium,bug,0.1.11

## State (13 December 2026, 09:58)

Seen once; cause unknown. Lane B's series now run with Playwright's browser log (DEBUG=pw:browser:
the browser's own stderr, Chrome's GPU process's messages among them) in each run's log, so a next
occurrence tells a GPU-process restart (its watchdog, under CPU starvation) from anything else.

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

## Completion

The cause found and fixed, or shown to be the browser's own under CPU starvation beyond what the
tests ask for (then said so where the tests' load is set).
