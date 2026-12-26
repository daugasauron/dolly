# The image build lock does not hold between two sandboxes

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: build,tests,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

From R5, 2026-12-25. Found by reading; not tried.

`scripts/image-build-lock.mjs` allows one image build at a time in a checkout. The lock file names its
holder by process number, and the next build asks whether that process is alive. `work/swarm/box` and
`heavy` give each run process numbers of its own, counted from 1. So a second build in another box
- finds no such process, takes the holder for dead and removes its lock; or
- has the same number itself, and takes the lock for its own.

Two builds of one tree in two boxes would then run side by side, which the lock is there to refuse.
The same numbers name the temporary files in `scripts/build-system-snapshot.mjs`, which are safe only
while the lock holds.

The Workers' bundles had the same flaw (3 of 20 runs failed across boxes); they have random names since
next/stalled-file-on-unlock.

A way: the system's own lock on an open file (`flock`), held for the build's life. It ends with its
process, whatever its number. Until then: one image build per tree, as R4 does it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
