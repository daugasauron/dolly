# The recipe lint does not see what a toolchain must declare for the tools it keeps

- STATUS: OPEN
- PRIORITY: 120
- TAGS: build,lint

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**Seen:** 26 December, `universe-build`, made a TOOLCHAIN from a PACKAGE. `scripts/lint-dollyfiles.mjs` and the graph test were green;
the build then refused it twice, each time after everything had compiled:
- 05:50 "/usr/bin/git uses threads@0: add REQUIRES HOST threads@0" (the tools a toolchain keeps need their host modules named);
- 05:57 "snapshot ENTRY does not match the selected recipe" (`system-tools` brings an ENTRY, which a toolchain that keeps it declares).

`windfield-build` on `round/next-core` has the same two gaps and has not been built since it became a toolchain.

**Need:** the lint works both out from the recipes: a TOOLCHAIN's HOST modules hold those of every image it installs from, and its ENTRY is
the one it keeps. A mistake then costs a second, not a place in the build line.

**Done when:** the lint refuses both recipes as they were, accepts the mended ones, and finds nothing else in the catalog that would fail.
