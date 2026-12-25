# A round packs its npm packages and its site only at the end, so what stops the packers is found last

- STATUS: OPEN
- PRIORITY: 130
- TAGS: build,release,npm

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**Seen:** 26 December, 06:35, near the end of the round: `scripts/package-npm.mjs` stopped with "host/upload imports outside its directory:
page/file-drops.mjs"; `html@0` had the same import. Not one npm package could be made. The imports had come in with the dropped files hours
earlier. The source test let every module import `page/`, while the packager's rule holds a device module to its own files.

**Mended:** b6332e2f5 (`round/own-files`): the modules keep their few lines themselves, and the source test holds the packager's rule.
Cost: 29 browser tests that had passed ran again.

**Need:** a round packs npm and site in its first hour, dry, from whatever images stand, and again after each merge that touches `host/`,
`page/` or `scripts/package-*`. It belongs in the round's script, not in somebody's memory.
