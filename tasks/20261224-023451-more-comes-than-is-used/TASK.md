# To use pandas, 244 MB come into memory and 56 are read

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: packages,phone,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Every file of every package lies unpacked in the kernel's memory from the first moment, used or not. A phone pays for all of it.

**Measured** (Chrome, `node demos/compose/test/cost-browser.mjs`; sizes from the built packages)

- After `import pandas` Python has opened 994 module files, source and compiled together: 55.9 MB. Installed for it: 244 MB. The standard library's data and `python` itself (14 MB) come on top, not counted.
- `amy remove cc` gives back 121 MB and pandas goes on working: shown in the same run.
- Files that only a build can use, headers and static libraries, are 563 MB of the 6.6 GB of the composer's 81 packages. ffmpeg: 36 of 80 MB, and `ffmpeg` and `ffprobe` each hold the whole library once more, 22 MB each. Rust 88 of 242. Python 16 of 52, 13 of them `libpython3.14.a`.

**Where.** A package is one set of files (`Dollyfile-ffmpeg`, `Dollyfile-python`), there is no second one for who builds against it. An image and a package are restored whole (`page/packaged-snapshot.mjs`), the files live in the kernel's memory.

**What it would unlock.** Sandboxes of half the size without giving up a tool; more than one large tool on a phone.

**Ways to do it**
1. Split what builds need from what runs (`ffmpeg-dev`), as Debian does, starting with the five largest. Recipes only; whoever builds against one names the other. No contract. Also link `ffmpeg` and `ffprobe` against one shared module.
2. A file's bytes come when it is first opened: the image brings names, sizes and digests, the packs follow. This is the large one: open or the first read then waits for the page, a program can meet a failing network in the middle, and the kernel, the packages interface and the snapshot format change. It would make every image start sooner too. Not tried; whether a gzip pack per file group stays small enough is open.

**How to know it's done.** For 1: `amy install ffmpeg` adds under 45 MB. For 2: a session that only ran `import pandas` holds under 90 MB more than before.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
