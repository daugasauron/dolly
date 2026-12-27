# Half of what pandas weighs is a C compiler

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: python,packages,phone,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The composer (`swarm/compose`) fills a box with blocks as large as the tools they stand for. In a box for "reports from our sales files" with pandas, the largest block is neither Python nor pandas but `cc`, the C compiler. Python installs it so that pip can build packages that have no wheel. Nobody who opens a table needs it, and everything built on Python carries it.

**Measured** (built packages of edf841846, `node work/swarm/scratch-03/needs-count.mjs`)

| Pick | In memory | of it `cc` |
| --- | --- | --- |
| python | 174 MB | 122 MB |
| openpyxl | 176 MB | 122 MB |
| matplotlib | 238 MB | 122 MB |
| pandas | 244 MB | 122 MB |
| scipy | 272 MB | 122 MB |

The start every sandbox has (cher, Pi, shell) is 198 MB. Reports with pandas come to 442 MB, without the compiler 320 MB. pandas itself is 43 MB, NumPy 23, Python 52. In a running session `amy remove cc` gives back 121 MB, and `import pandas` and a DataFrame's sum still work (Chrome, `node demos/compose/test/cost-browser.mjs` on `swarm/compose`).

**Where.** `demos/python/Dollyfile-python` line 381, `INSTALL /Dollyfile-cc`, with the reason in lines 379 and 380. A recipe has only one kind of INSTALL: everything it names comes along always.

**What it would unlock.** Every sandbox with tables, charts or documents in Python is 122 MB lighter; on a phone that is the difference between "light" and "heavy" in the composer's own words.

**Ways to do it**
1. Python without the line; pip says `amy install cc` when a build needs a compiler, as Slop does for a command that is missing. A recipe that wants to build extensions names `cc` itself. Rebuilds Python and what is built with it, not the seed.
2. A second kind of row, "goes well with" (`SUGGESTS`), that `amy info` and a composer can show and `amy install` leaves out. A change to the Dollyfile format; also serves Blender (it brings Python and thereby `cc`).

**How to know it's done.** `amy install pandas` in a fresh session adds under 125 MB, `python -c "import pandas"` runs, and `pip install` of a package without a wheel names the one command that is missing.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
