# The build's warning about files no row keeps has never been printed, so a recipe that forgets a file gives an image without it, and silence

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,dollyfile,build,bug,recipes,parked

## State
Proven in Dolly, 24 December 2026 (`work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`), with the engine of `work/night-1201`, which equals main's and
round/0.1.12's. Nothing is changed.

## The finding
A recipe `FROM` system that says `SLOP cc /tmp/h.c -o /usr/bin/hello` and has no row for the program was built twice, as `TOOLCHAIN` and as `PACKAGE`. Both end with
"image ... complete", and `/usr/bin/hello` is not in the image. Nothing says so.

For a toolchain or application something should. Commit 421964570 (12 November) added `report_unkept` for this very case, after a `pip install` that kept nothing:
"N files under DIR are not kept: FOLDER DIR keeps them". It cannot work. `walk_unkept` (`programs/dollyfile.c:1969`) starts at `/` and goes into a directory only when the
directory itself is in the list of kept paths. That list holds files; `/usr` and `/bin` are not in it (of the 3,290 paths of `system` none is a top directory). So everything
is counted under `/`, and the function returns without a word for `/`. The 411 build logs in `work/night-1201/build/image-logs` hold the line 0 times. No test covers it.

A package is left out on purpose ("a package keeps its exports by design"), though most new recipes are packages. There the first to notice is whoever installs it.

What does stop a build, clearly: `EXPORTS TOOL helo` ("missing exported TOOL helo"), a `FILE` row for a file that is not there.

## Ways to reconcile
Recommended:
1. Go into a directory when any kept path lies below it (the list is sorted: one search for the first path not before `DIR/`), and report the lowest directory that holds
   lost files. About five lines.
2. For a package, compare with what its `FROM`, `USE` and `INSTALL` rows brought instead of with everything: name only the files its own steps made. The engine knows both lists.
3. A case for it beside the engine's other tests: a step that writes one file, the line expected.

First measure on a round's logs how many lines the catalog gives; many recipes leave files behind on purpose, and a warning nobody reads is worth nothing. If so, say one line
with the count, or only name files in `/bin`, `/usr/bin` and `/usr/lib`.

Other: take `report_unkept` out, 60 lines that do nothing.

The engine is a package of the seed's chain, so this waits for the next core round.

## Done when
The recipe above says that `/usr/bin/hello` is not kept, or the code is gone.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
