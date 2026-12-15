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

## The owner, later on 15 December

"Actually.. keep display.c but I want to create this new way to render things in parallel so both can
coexist." So stage 2 is dropped: display.c stays the kernel's resident terminal and the core does not
depend on Mojo. The Mojo terminal is a second, coexisting way to render: an ordinary program (a
package), full page through the display lease or gpu@0's present, or a /dev/win window under a
manager, on aretha's CPU+SIMD and GPU paths.
