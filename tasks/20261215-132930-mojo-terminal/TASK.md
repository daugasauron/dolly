# The terminal in Mojo on aretha: full page or a /dev/win window, CPU+SIMD and GPU

- STATUS: OPEN
- PRIORITY: 550
- TAGS: mojo,aretha,terminal,window-system

The owner, 15 December: "I'd like to just rewrite display.c completely into mojo with both CPU/GPU
paths and make it possible to run without window manager or with aretha."

Today programs/ghostty/display.c (1,277 lines of C) is the kernel's one resident plugin: libghostty-vt
plus stb_truetype rendering into display@0's frames.

Plan:
1. A terminal program in Mojo: libghostty-vt for the grid, a glyph atlas of masks (resident on the
   GPU), aretha draw lists for the dirty rows; full page through the display lease (or gpu@0's present)
   without a manager, a /dev/win window with one. A package, outside the core. Measured against today's
   terminal: input-to-shown latency, frame time, size, start time.

## State (17 December 2026, 06:00)

Built, in round/seed-10 (round 16's third run): the mojo-terminal package and the terminal image,
with synchronized output (mode 2026) and Slop's one-write prompt (the owner: "the kind of snappiness
all apps should have", 16 December). terminal-browser passes in Chrome and Firefox on aretha@0's
kernel (17 December 01:51). Left from the plan: the measurements against today's terminal
(input-to-shown latency, frame time, size, start time) on round 16's images.

## The owner, later on 15 December

"Actually.. keep display.c but I want to create this new way to render things in parallel so both can
coexist." So stage 2 is dropped: display.c stays the kernel's resident terminal and the core does not
depend on Mojo. The Mojo terminal is a second, coexisting way to render: an ordinary program (a
package), full page through the display lease or gpu@0's present, or a /dev/win window under a
manager, on aretha's CPU+SIMD and GPU paths.

## The owner on the terminal's feel (15-17 December)

- 15 Dec 08:04: "I'd like to see ghostty next with a true port to mojo through whitney."
- 15 Dec 12:37: "The terminal app you sent me is a bit laggy/slow when I spam stuff. Fixing that is
  highest priority. The terminal should be EXTREMELY snappy."
- 15 Dec 22:16: "If I jsut spam asdf + enter it is snappy but sometimes it flickers a bit, I think
  just spamming enter is enough to trigger the flicker. This is prio one." Fixed by synchronized
  output (mode 2026) and Slop's one-write prompt (fix/terminal-sync-output, in feature/cher-day
  8c4f1a7fa and round/seed-10); the owner, 16 Dec: "the kind of snappiness all apps should have".
- 17 Dec 09:20: in cher it is workspace 1 ("workspace 1 is terminal").

## It begins in aretha (lane B, approved 15 December)

- **Draws binned by tile, on both paths.** The managers' few dozen draws hide two costs that a
  terminal's do not:
  - the GPU kernel scans every draw for every pixel;
  - the CPU path checks each draw against every draw above it, in each damaged rectangle.
  A 200x60 redraw is about 12,000 glyph draws. So the host bins the draws by the 16x16 tiles they
  reach, once a frame, and both paths walk a tile's bin.
- **A mask draw names a sub-rectangle of its mask.** Then one glyph atlas, resident on the GPU,
  serves every glyph.
- Measured on both paths: a full 200x60 redraw and a one-line change.
- The seam for shared GPU surfaces (tasks/20261215-132928-shared-gpu-surfaces) stays open. A
  window's image that is a surface handle takes the place of its frame file, so the GPU path makes
  no copy.

