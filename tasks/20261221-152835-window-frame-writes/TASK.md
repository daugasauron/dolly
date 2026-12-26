# window frames cost hundreds of writes

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: core,landing,parked

Found by the landing's stream C (feature/landing-smooth 4d9804602, notes-smooth.md), measured
22 December 00:25 in Chrome's trace, Pixel 7 emulation, host load 4 to 6 of 16 cores:

- libc writes at most 16 KiB per system call, so one Pixel 7 window frame (a program writing its
  pixels to /dev/win) is about 580 calls. Writes of 1 MiB saved 0.5 ms of the runtime Worker per
  frame.
- Per frame: the runtime Worker 5 to 6.5 ms (the presenter's copy 1.7 to 2.1 ms of it), cher 4 ms,
  home 1 to 1.7 ms. This machine holds 60 frames a second; a phone's slower cores reach the
  runtime Worker's limit first.
- A one-pass presenter copy was within noise: not kept.

For a core batch, weighed against AGENTS.md "Changing the core" (prefer outside the core): where
the 16 KiB bound comes from (libc's stdio buffer or the write path) and whether a large write is
the program's choice (cher and the landing writing a frame with one write) rather than a libc
change. Measure on the phone emulation before and after.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
