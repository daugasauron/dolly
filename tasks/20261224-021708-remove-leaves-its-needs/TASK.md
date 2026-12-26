# Taking a tool out gives back only part of what it took

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: amy,packages,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** In the composer one throws a block out of the box and expects it to be gone. `amy remove NAME` takes away NAME alone. What came only because NAME needed it stays in memory, and nothing says so.

**Measured** (Chrome and Firefox alike, `node demos/compose/test/cost-browser.mjs` on `swarm/compose`; the kernel's memory in MB, each package installed and removed in turn in one session)

| Package | before | installed | removed |
| --- | --- | --- | --- |
| ffmpeg | 354 | 431 | 350 |
| python | 350 | 525 | 473 |
| pandas | 473 | 594 | 551 |
| blender | 551 | 790 | 551 |

Python and pandas came and went, and the session is 201 MB larger. ffmpeg, which needs nothing large, gave everything back: the memory itself does return.

**Where.** `programs/commands/amy.c` line 564 says it: "Nothing knows which packages need NAME". The list of installed packages has recipe and digest, but not whether a person asked for it or a package brought it.

**What it would unlock.** Trying out tools without starting afresh, above all on a phone; an agent that cleans up behind itself.

**Ways to do it**
1. `amy install` notes in the installed list which packages were asked for by name. `amy remove` then also takes those that no asked one still needs, and lists them. What needs what is in the recipes kept in `/etc/dolly/recipes`. One program, no contract; amy is in the seed's images, so it waits for a round.
2. Only say it: `amy remove` ends with "cc, numpy and python stay, 201 MB: amy remove ...". Half the work, and the person decides.

**How to know it's done.** The table above with "removed" within 5 MB of "before" in every row, and a package that something else still needs survives.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
