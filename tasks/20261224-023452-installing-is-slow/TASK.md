# Installing unpacks 25 to 35 MB a second

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: packages,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** "Try it" is only quick because the composer fetches while one chooses. Whoever picks a large tool and wants it now waits: the network is not the reason, here the packages come from the same machine.

**Measured** (Chrome, load about 45, `node demos/compose/test/cost-browser.mjs`)

| Package with its needs | unpacked | seconds | MB a second |
| --- | --- | --- | --- |
| duckdb | 82 MB | 4.9 | 17 |
| python | 174 MB | 7.0 | 25 |
| pandas, nothing there before | 244 MB | 9.2 | 27 |
| lean | about 3.4 GB | 95 | 35 |

Native beside it, same machine and hour: `gzip -dc` of the compiler's 27 MB pack, 96 MB unpacked, 0.44 s, 219 MB a second on one processor.

**Where.** The path of a package: `host/packages/worker.mjs` unpacks and merges, `host/packages/transport.mjs` hands the kernel 1 MiB at a time and waits for each to be taken, and lays the next down only then; the engine writes the whole image to a file and reads it again (`dollyfile: INSTALL`). Which of the three costs most I have not measured; that is the first thing to do.

**What it would unlock.** Trying ten tools in a minute. An agent that fetches what it lacks without a pause anybody notices.

**Ways to do it**
1. First a measurement: time in the Worker, waiting for the kernel, in the engine.
2. Two or more pieces in flight (a second mailbox slot): changes `packages@0`'s layout, a versioned contract, but nothing in programs.
3. Several packages at a time, as they don't depend on one another until the engine lays them down.

**How to know it's done.** `amy install duckdb` from the machine's own server in under 1.5 seconds.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
