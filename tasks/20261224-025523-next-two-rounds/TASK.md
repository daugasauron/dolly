# What the next core round and the next package round hold, in what order, and what stays out

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: core,packages,unlock,parked

## State

Planned on 24 December 2026 by two auditors from all open tasks; nothing is built, merged or decided. The owner decides whether and when.

- `core-round.md`: which tasks belong in one core round, what proves each before it, the order, what is not worth doing now, and the owner's decisions.
- `package-round.md`: what recipes alone can mend (24 images, about 45 minutes), and what goes with the core round, because a change to Python rebuilds 195 of 380 images.

Paths under `scratch-A1` and `scratch-A4` in them are in `work/swarm/audit/`, which is not in git. Times are estimates from each image's last build log.

## First of all, and by itself

`20261224-022837-libraries-without-locks`: seen in Dolly on 24 December, OpenBLAS gives wrong numbers without an error when several threads call it (570 of 362,674 calls in C, 2 of 358,400 through SciPy; none with a lock). Its switch, `USE_LOCKING=1`, rebuilds two images, `openblas` and `scipy`, about 18 minutes, and needs no core round. SQLite's locks reach Python only with the large round.

## For the owner to decide

1. `round/0.1.12` (213 commits): `swarm/core-batch` starts from it. Its 23 own commits also go onto main alone, with a small conflict in a README and a task.
2. Whether programs learn the machine's true number of processors.
3. What `/proc/pipes` shows: advised are counts only, not contents.
4. How a program watches files, and whether a session saves `/tmp`.
5. Whether X11 leaves in the same round.

## Done when

Both rounds have passed or been turned down, and each task they name says which.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
