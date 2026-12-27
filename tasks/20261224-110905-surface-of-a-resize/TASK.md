# A window that grows makes cher ask for a buffer that has gone

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: cher,gpu,errors,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Nothing stopped. A program that shows the graphics card's own buffer (ctl line `surface HANDLE`) and is resized puts one line on the page's console.

**Measured.** Seen on 24 December in two of my plays (once `Dolly GPU: record 0 (opcode 55): Invalid GPU resource handle`, once `...: GPU surface size`), once by the coordinator in the paper cinema and once in agent 01's room. How often it comes was not counted: my later tests let it pass. No picture was wrong.

**Where.** `demos/cher/cher.mojo` line 373: cher imports the handle it read before the program's resize was done. By then the program (here `demos/bench/compute.hpp`, `room`) has let the old buffer go, or the image has its new size and the buffer still its old. cher catches the error (read in the code, not traced); `host/gpu/worker.mjs` (IMPORT) has said it aloud by then.

**What it would unlock.** A console without a false alarm: tests that fail on any GPU error need an exception for this one now.

**Ways to do it**
1. In the program: keep the old buffer until the first frame event after the new handle. Mends one of the two forms.
2. In cher: import only when the window's size and the surface's arrive together.

**How to know it's done.** The tests of the paper demos pass without the exception for `opcode 55`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
