# An image can hold no more than 100,000 paths

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: core,packages,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `swarm/sweep` shows and searches a folder of 100,560 files of LLVM's source. As a package it fails to build:

    dollyfile: /demos/sweep/Dollyfile-sweep-tree:14: FOLDER failed (-1)
    dollyfile: execution failed: Argument list too long (-1)

It unpacks 100,560 files without trouble; only keeping them fails. The message names neither the limit nor the number. The demo now takes 86,595 files.

**Measured** (24 December, Chrome, `DOLLY_BUILD_IMAGES=default,sweep node scripts/build-image.mjs` on `swarm/sweep` at 03be3eb99): failed after 150 s, 903 MiB at most, with 100,560 files in about 9,000 folders.
Folders count too: of the 95,183 paths that fit now, 8,588 are folders. Natively the same folder is no trouble: laid out in 0.7 s, every file asked for its time in 0.25 s.

**Where.** `DOLLY_SNAPSHOT_MAX_PATHS`, 100,000, in `include/dolly/image-abi.h` line 10 and `abi/dolly-image-0.wat` line 21. It is checked in `programs/dollyfile.c` (lines 640, 998, 1118), `kernel/system-snapshot.c` (line 63) and
`page/snapshot-records.mjs` (line 26). It holds for a package, for an image, and by the same record count for what is read back. Whether saving a session with more paths fails as well was not tried.

**What it would unlock.** Large source trees whole: all of LLVM, Chromium's or Linux's (guess: 90,000 files or more, near or over it), a `node_modules` of a large project, a photo or mail archive with a file each.

**Ways to do it**
1. Say it: `dollyfile` names the limit and the count when it is met. A line in `programs/dollyfile.c`, which is in the seed.
2. Raise the number, or bound by bytes of paths and not by their count. The page's reader is given these records by an attacker, so some bound must stay; it already has one for bytes (`DOLLY_SNAPSHOT_MAX_MEBIBYTES`). Contract, kernel, page and `dollyfile`.
3. Today, without a change: carry the folder as one archive and unpack it as the image starts. What that costs at each start was not measured.

**How to know it's done.** The recipe above, with 100,560 files, builds and opens; a record count over the new bound is still refused by the page.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
