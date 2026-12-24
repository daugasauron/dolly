# One program with the page to itself: 9.6 MB instead of 195

- STATUS: OPEN
- PRIORITY: 240
- TAGS: cher,performance,images,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Nothing stopped: a way of packing a demo that is one program. (An earlier form of this note said it opens in a third of the time. That compared a desk whose test makes the page compose another image with a toy opened as it is. Withdrawn; times are being measured.)

**Where: how "alone" is made.** `demos/paper-cinema/Dollyfile-paper-cinema-alone` on `swarm/paper-alone`: core, posix, transfer, cher-build, bench and the program, nothing else. `ENTRY /bin/foreground /usr/bin/alone PROGRAM FILE`; `alone` (`demos/bench/Dollyfile-bench`) is four lines: `export DOLLY_WINDOWS=/dev/win`, make `/workspace`, start `solo &` (cher's window manager for a screen with one window), `exec` the program. It works for any program with one aretha window, and `solo` shows a card's own buffer (`surface HANDLE`) without a copy.

**What it would unlock.** A first address for every demo that is one program, the desk with the agent as the second.

**Ways to do it.** Take the recipe as it is. For Dolly itself: open the program first and bring the agent's packages afterwards (amy), so that the desk opens as fast.

**How to know it's done.** Times to the program's picture, both opened as a visitor does, alternating, on a quiet machine.
