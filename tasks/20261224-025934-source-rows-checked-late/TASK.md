# A SOURCE row with another row's checksum silently gets the other row's file, and a missing source stops the build only when its turn comes

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: audit,dollyfile,build,recipes,bug,parked

## State
Proven in Dolly, 24 December 2026 (`work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`), with files the site publishes. `site/build-worker.mjs` is the
same on round/0.1.12. Nothing is changed.

## The finding
**1. A wrong file, no message.** Two rows, the second made by copying the first and changing only the address:

    SOURCE /dist/static/default/commands/echo.c   4d8313... /usr/src/a.c
    SOURCE /dist/static/default/commands/printf.c 4d8313... /usr/src/b.c

The build ends well and prints "SOURCE .../printf.c -> /usr/src/b.c". `b.c` holds `echo.c`: 2,132 bytes, where `printf.c` has 8,119. `site/build-worker.mjs:195-198` collects
the sources by checksum and skips a row whose checksum it has (`if (sources.has(row.sha256)) continue`), so `printf.c` is never fetched. The engine then reads
`/etc/dolly/sources/4d8313...` and finds its checksum right.

For a file of the site in the catalog, `npm run image` writes the pins itself and so mends this. For an address outside, and for every recipe given to `/custom/` or
Studio, nothing does. The catalog has no such pair today (searched: the five repeated checksums are the same file twice, or a copy meant so).

**2. The stop comes late.** A source that is not there, or has another checksum, is known before the first step runs. The page says so in one line and goes on
(`sourceFile` returns null). The engine runs every step before that row and then stops. Both were run with a step before the row, and the step ran. In a recipe that compiles for
an hour, the hour is lost. The messages are good: they give the line, the address, and the expected and actual checksum.

**3. On the PC the same mistake is told worse.** For a file under `/dist/static/` that no staging script makes, `npm run image` stops in `update-recipe-pins.mjs` with
"ENOENT: no such file or directory, open '.../dist/static/x/tol.tar.gz'". It names neither the recipe nor the line. `INSTALL` of a recipe that does not exist gives
"/Dollyfile-b: no such recipe" without the recipe that asks. (Both run on a two-line project.)

## Ways to reconcile
Recommended, all outside the core (page and script, no image rebuilds):
- In `prepare`, check every row's file before anything starts: fetch it once for each address, take its checksum, stop with today's messages if it is missing or wrong. Two
  rows with one checksum and two addresses are then two files that are both checked, and the second fails by name.
- In `updateRecipePins`, catch the missing file and say `RECIPE:LINE: ... is not staged: does its prepare-sources.sh make it?`.

The checksum is then taken twice, in the page and in the engine. The engine's must stay. For sources of hundreds of MB that is about a second; measure it.

Others: refuse in the parser two `SOURCE` rows with one checksum and different addresses. One line, but `Dollyfile-wasm-sse` does it on purpose.

## Done when
The two rows above stop the build with a checksum message for `printf.c` before the first step, and a missing file does so too.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
