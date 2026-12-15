# The terminal in Mojo on aretha: full page or a /dev/win window, CPU+SIMD and GPU

- STATUS: OPEN
- PRIORITY: 550
- TAGS: mojo,aretha,terminal,window-system

The owner, 15 December: "I'd like to just rewrite display.c completely into mojo with both CPU/GPU
paths and make it possible to run without window manager or with aretha."

Today programs/ghostty/display.c (1,277 lines of C) is the kernel's one resident plugin: libghostty-vt
plus stb_truetype rendering into display@0's frames.

Plan (stages, so the core does not depend on Mojo before it proves itself):
1. A terminal program in Mojo: libghostty-vt for the grid, a glyph atlas of masks (resident on the
   GPU), aretha draw lists for the dirty rows; full page through the display lease (or gpu@0's present)
   without a manager, a /dev/win window with one. A package, outside the core. Measured against today's
   terminal: input-to-shown latency, frame time, size, start time.
2. If it wins: it becomes the default terminal, display.c and the resident-plugin contract retire, a
   small supervisor starts and restarts it (today the in-kernel terminal survives any crash), and the
   seed carries the Mojo compiler as it carries Clang (a second bootstrap exception, AGENTS.md). One
   deliberate core round, the owner's decision.
