# A package's files that no EXPORTS line names are left out of the image, and nothing says so

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: dollyfile,errors,agents,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** Three demos of the swarm put their data beside their program, in `/usr/share/NAME`, and an application image installs the package.

**What stopped it.** The images built without a word and ended at their start: `creature` (its world and clay), `strata-steps` (`cp: /usr/share/strata/triangle.c: No such file or directory`) and `time-block-films` (`/usr/share/time-block/three-bodies.mp4: No such file or directory`), the last two seen in Chrome on 24 December, 10:42. Each recipe has `SOURCE ... /usr/share/NAME/FILE` and `EXPORTS TOOL NAME`, but no `EXPORTS FILE` for the data. The creature's was mended by exporting them (d99cc8c6c on `swarm/creature`).

**Why it costs so much.** The package's own tests pass, since the files are there while it is built. The fault shows only when the application's page is opened, after a build of the package and one of the image. Two agents fell for it on one day, three times.

**Ways to do it.**
- `dolly-build` says at the end of a package: files under `/usr`, `/etc` or `/bin` that this recipe made and does not export, by name. A warning, no error: some are left on purpose. It touches the Dollyfile engine, so it waits for a batch of core changes.
- Outside the core: a check in the recipe tests that reads each `SOURCE` and `FILE` target of a package and asks for an `EXPORTS` or a later `rm`. Rebuilds nothing.
- `docs/dollyfile.md` says it in the row on EXPORTS: only what is exported reaches an image that installs the package.

Not measured: how many recipes on main leave out a file they need. How the engine treats `/usr/share/man` pages, which are not exported by name either, I have not looked into.

**Done when** a package that writes `/usr/share/x/data` without exporting it is named by a build or a test.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
