# A hostile GPU conversation ends Chrome's tab

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: gpu,security,page,0.1.12

Found by the core tests' agent (22 December): hostile-kernel's `records:gpu` with seed 9 ends Chrome's renderer
every time, on the hardware adapter and on SwiftShader, at about 280 MB. Seeds 1, 3, 5, 7, 11 and 43 pass; the test uses
43 alone, so it does not show this. A program can so end its own tab, and what was not saved with it; nothing seen
leaves the tab. Whether the fault is gpu@0's or Chrome's is not known, and that is the first question: a trusted
script that a guest can crash is the perimeter's business, a renderer's own crash is Chrome's.

Repeat, in a tree with the images (gpu-crash-seed9.mjs is here):
`SEED=9 N=1 HK='["records:gpu"]' node gpu-crash-seed9.mjs chromium`
Done when the records that do it are known and gpu@0 refuses them, or Chrome's fault is shown, and the test runs seed 9.
Also seen: a hostile answer to `exports:console` ends the session with a raw TypeError; contained, a poor message.

## Found and fixed, 22 December 18:05 (be49e0cc8 on fix/gpu-seed-9; not merged yet)

Both. Chrome's renderer aborts (exit 134) on a sequence that WebGPU allows: a frame is presented, the device is lost, a new
device is configured on the same canvas, and a texture of the lost device is copied into it. A plain page without Dolly
does it 7 times of 7 on SwiftShader (plain/plain.mjs). gpu@0 made that sequence by mistake: a lost device's surfaces
stayed in `surfaces` (host/gpu/worker.mjs), so when the one on top closed, a dead one was shown again. The list is now
emptied when the device is lost. A lost scope cannot come back into it: execute() refuses its SHOW, open() checks it.

The test runs seed 7, which crashed Chrome 2 of 2 without the line and passed 3 of 3 with it, Firefox 1 of 1. The
fixture's CLOSE, WAIT and CAPABILITIES had been malformed and always refused; with them mended seed 9 no longer
gets there. To do before the merge: gpu-render on a real adapter and the whole hostile-kernel, ten times each.

Merged into round/22 (be49e0cc8). Ten of ten in Chrome and in Firefox: gpu-render on the real adapter (an RTX 5070 by Chrome's
name; Firefox gives none), each run with a lost device, and the whole hostile-kernel at seed 7. gpu-starved 3 of 3 in
Firefox; in Chrome it runs nothing. The plain page does not crash Chrome on the card: there the first present works and
no device is lost. A real loss, such as a driver's reset, followed by the same copy was not tried. Close when the round
passes.

Closed, 27 December 2026. In the release: be49e0cc8.
