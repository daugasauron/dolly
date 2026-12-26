# Small doubles in the engine, amy and the scripts

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: audit,cleanup,amy,dollyfile,build,small,parked

## State
Found by reading, 24 December 2026, at main e65e5edec. The round branch touches none of these places. None is worth a round of
its own; each goes along when its file is opened.

## The finding
**Engine and amy**
- `kept` (`programs/dollyfile.c:1881`) and `path_kept` (line 1948) are one function with two names.
- A recipe's image name comes out of its path in two ways: `image_file_name` in the engine (line 304: `Dollyfile` is `default`, any
  other name without `Dollyfile-` is empty, so refused) and `package_name` in `amy.c:172` (every other name is `default`). A damaged
  row of `/etc/dolly/installed` is thus the package `default` for `amy remove` and an error for the engine.
- The snapshot's records are read by the engine (line 1105) and by `amy.c:282`. The engine checks `DOLLY_SNAPSHOT_VERSION`, amy
  only the word `DOLLYSNP`. The next format reads as garbage or as "no such file" in an old amy, instead of as "a newer
  package". The receipt (`DOLLYART 5`) is read twice as well; there amy does check.
  `kernel/fs-record.h` is where one reader for both could live.
- `amy remove` skips a file it could not delete (`if (unlink(path) != 0) continue;`) and then drops the package's record and says
  "removed": the file stays, and no record knows it.

**Scripts**
- `fetch-uucode.sh` and `fetch-zig.sh` do what `fetch-pinned-source.sh NAME` does for any pinned archive (fetch, check, unpack once into
  `.cache`), and `fetch-stb.sh` what `fetch-pinned-archive.sh` does. Three scripts and 75 lines for keys that could be in
  `config/source-pins.sh` in the common form.
- `scripts/sha256.mjs` is there, and 19 files outside the tests still write `createHash("sha256")` out by hand. Those that hash a
  whole buffer (`pin-seed-kernel.mjs`, `serve-checkout.mjs`, `update-recipe-pins.mjs`, `dolly-build.mjs`, `generate-routes.mjs`) can
  use it; it is also the one that takes more than 2 GiB.
- A round pins the sources twice: `prepare-image-sources.sh` ends with `update-recipe-pins.mjs --sources`, and `round.sh:58` runs the
  same command right after it. Seconds, not hours.
- `fetch-iosevka.sh` runs the font subsetter twice each time it is called, with nothing changed, though its results are named by
  their pins and could be kept; `build.sh` and `prepare-image-sources.sh` both call it.

- Which modules a page or a package needs is asked by two readers of import lines: `moduleGraph` in `generate-routes.mjs:37` (static ones
  only, for preloading) and `closure` in `package-npm.mjs:58` (dynamic imports and Workers too), whose patterns `test/host-modules.test.mjs:111` repeats.
- `dolly-abi.mjs emit-emscripten-exports` writes a JSON file with an underscore before each name, which Emscripten wanted; `build.sh:141` then
  takes the underscores off for wasm-ld. Emscripten is gone from the kernel since 18 December: the command can write the list itself.
- `published-version.mjs mirror` copies a whole published version from the site, 18 GB today. Only its test calls it, no document names it, and the
  same file says that such a download crashed the PC twice. It can go, with its half of `test/cloudflare-pages.test.mjs`.

**Looked at and left**: the engine's list of kept paths is searched from the start for each new path. The largest image keeps 53,688, and a
small C program with 40,000 paths of that kind took 5.4 s natively, but only four images keep more than 23,000. It is no cause of long
builds. The many readers of `dist/` and the four small HTTP servers (`serve.mjs`, `serve-checkout.mjs`, `accept-release.mjs`,
`dolly-build.mjs`) serve different things under different rules.

## Ways to reconcile
As each line says. The engine is the seed (every image), amy its package, the scripts nothing.

## Done when
The lines above are gone from the code, or this file says why one stays.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
