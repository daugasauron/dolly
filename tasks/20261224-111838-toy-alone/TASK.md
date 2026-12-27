# One program with the page to itself: 9.6 MB instead of 195

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: cher,performance,images,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Nothing stopped: a way of packing a demo that is one program, so that it is there sooner.

**Measured** (24 December, paper cinema; Chrome on the real card in a virtual screen, empty profile, server on this machine, opened as a visitor does; five runs each, alternating, load 43 to 54, other plays beside it)

| | desk: cher, agent, toy | the toy alone |
| --- | --- | --- |
| in memory | 195 MB, 64 files | 9.6 MB, 12 files |
| first frame, ms | 11644, 12004, 11473, 3494, 2766 | 1509, 1331, 7944, 1804, 1299 |
| the toy's picture there, ms | 13535, 12968, 13742, 5393, 4061 (middle 12968) | 2366, 2614, 9214, 2934, 1867 (middle 2614) |

The times scatter by a factor of three to five in both, with the machine's load; in every pair but the third the toy alone was there first. In six runs before these the first frame came 0.3 to 0.8 s after the last file: the wait is mostly the files arriving, not cher and not the agent. Again: `bash work/swarm/scratch-03/split.sh` in playcard. Not measured: a quiet machine, a real network, a second visit.

(An earlier form of this note said 2.9 s instead of 21.7 to 23.7 s. Those desks were opened by tests that add a console and a model, for which the page composes another image first. Withdrawn.)

**Where: how "alone" is made.** `demos/paper-cinema/Dollyfile-paper-cinema-alone` on `swarm/paper-alone`: core, posix, transfer, cher-build, bench and the program, nothing else. `ENTRY /bin/foreground /usr/bin/alone PROGRAM FILE`; `alone` (`demos/bench/Dollyfile-bench`) is four lines: `export DOLLY_WINDOWS=/dev/win`, make `/workspace`, start `solo &` (cher's window manager for a screen with one window), `exec` the program. It works for any program with one aretha window, and `solo` shows a card's own buffer (`surface HANDLE`) without a copy.

**What it would unlock.** A first address for every demo that is one program, the desk with the agent as the second.

**Ways to do it.** Take the recipe as it is. For Dolly itself: open the program first and bring the agent's packages afterwards (amy), so that the desk opens as fast.

**How to know it's done.** The same table on a quiet machine, with the desk as near to the toy alone as its own first frame allows.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
