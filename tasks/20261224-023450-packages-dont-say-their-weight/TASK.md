# No package says how large it is or what it brings

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: amy,packages,phone,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Choosing tools means weighing them: what does this one cost in download and memory, and what comes with it that I already have? The composer shows it in blocks. It had to bring its own table for that, measured outside Dolly from the built files, 39 tools and 81 packages; for any other package it knows nothing, and at the next release the table is wrong.

**Measured.** `amy info pandas` in a session: its description, its INSTALL row, "installed". No size, no needs. `amy install pandas` then brings five more packages and 244 MB. In the whole index (349 packages) there is no size.

**Where.** The index amy reads (`programs/commands/amy.c` line 710, `DOLLY_PACKAGES_KIND_INDEX`) has names, descriptions and pins. The sizes exist: `byteLength` and each pack's `encodedByteLength` in every `dolly-NAME-system-snapshot.json`; the needs are the recipe's INSTALL rows.

**What it would unlock.** `amy info`, amy's window, an agent and a composer that can all say "+39 MB, 13 to download" before anything is fetched; a warning on a phone before 800 MB come; a composer that knows all packages.

**Ways to do it**
1. Two numbers and the names of its needs for each package in the index, written when a release is packaged. Under 20 KB more for 349 packages (a guess). The index changes, so amy and the page side change with it; no kernel contract.
2. `amy info` reads the one package's description over `packages@0`. Needs a new kind of request there and gives nothing for a list.

**How to know it's done.** `amy info pandas` says what it adds to this very session, and the composer throws away `catalog.txt`'s measured lines.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
