# No program can tell which process a window belongs to

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: kernel,aretha,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** To hang the stream of a pipe between the two windows it connects, and to show in the house of windows what
goes on beneath each one. `/proc/processes` tells who runs; nothing tells which process holds a window.

**Where** (read). `host/aretha/kernel.c` knows which process holds a window's surface and does not pass it on.

**A way.** `/proc/windows`, a line `ID PID` each. It changes the kernel and aretha, so it goes with a round that is run anyway.

**How to know it's done.** Two terminals open: the file names both windows with the numbers `/proc/processes` gives.

Taken out of 20261224-020039-seeing-pipes, which is closed into 20261225-005614-a-pipe-from-outside.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
