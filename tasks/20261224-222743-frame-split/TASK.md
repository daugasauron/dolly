# A frame waits 6 to 19 ms at submit while the card needs 3 to 8

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: gpu,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A world drawn at 60 frames a second. The card is done in 2.5 to 5 ms at 1280x720, yet the program stands in `submit` for most of the frame, so a frame can be missed with the card half idle.

**Measured** (RTX 5070, Chrome, `tree-05p`, 24 December 21:54, load 8 to 10, other plays beside it, 1280x720 shown; the bare page beside it showed 48 pictures a second, so 60 wasn't always to be had)

| world | drawn at | frames a second | the card | `submit` | the rest of the program |
| --- | --- | --- | --- | --- | --- |
| reef | 1280x720 | 60.8 | 3.02 ms | 5.91 ms | 0.07 ms |
| canyon | 1280x720 | 57.3 | 2.77 | 8.64 | 0.08 |
| snow | 1280x720 | 57.9 | 3.62 | 11.59 | 0.09 |
| cave | 1280x720 | 60.6 | 2.51 | 5.88 | 0.07 |
| minster | 960x540 | 53.2 | 5.17 | 12.56 | 0.06 |
| street | 640x360 | 44.1 | 8.15 | 18.58 | 0.12 |

**Not known.** How `submit` divides into waiting for the page's next picture (which is right and costs nothing) and waiting for the answer of `gpu@0`. `needs/09-gpu-submissions.md` and `09-gpu-round-trip.md` measured the second alone.

**Where it bites.** A program that lowers its resolution by the time between frames goes far too low (422x237 here), as it can't tell the two waits apart. The engine now goes by the card's own timestamps.

**What would help.** `submit` that returns once the commands are handed over, with the wait for the picture in `present`.

Again: `scratch-05/times-job.sh`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
