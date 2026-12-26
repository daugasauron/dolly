# amy stops working for every package once the index passes 64 KiB, and it is at 51

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: audit,amy,packages,catalog,bug,parked

## State
Found by reading and by building the index's text from the recipes (no build), 24 December 2026, at main
e65e5edec. The limit is the same on round/0.1.12.

## The finding
`programs/commands/amy.c:37` sets `MAX_INDEX_BYTES = 64 * 1024`. `channel_text` (line 113) turns a longer index
into `-EIO`. The index holds every package of the site, so at that size `amy list`, `amy install`, `amy which`,
`amy info` and the rest fail together, for old packages as well as new ones, with "Input/output error".

The index of main's 309 packages is 51,095 bytes by `amyIndex` (`scripts/image-directory.mjs:90`), without the names of the
desktop entries that `scripts/generate-routes.mjs:108` adds. That is about 165 bytes a package, so near 85 more
packages, or somewhat longer descriptions, reach it. The round branch and the demo branches add packages
now. Nothing warns: neither the lint nor the site's generation measures the index.

A session keeps the `amy` it was built with, and an image's `amy` reads the index of the site it is served
from, or of the server `amy server URL` names. So raising the limit helps only images built after it. The time to
raise it is before the index is there.

The same number bounds other things: the record of what is installed, `/etc/dolly/installed` (`append_text`,
line 67, and `snapshot_rows`, line 310), while the engine that writes that file allows a recipe of 128 KiB. No
part of the module's contract asks for a limit: `host/packages/dolly-packages-0.wat` and the module's worker
name none for the index.

## Ways to reconcile
Recommended: no limit of amy's own; read the file at the size it has, as `read_file` does with its 16 MiB bound.
The owner's rule of 3 December (no hard limits without a reason) says the same. `append_text` then falls away for
`read_file`. `Dollyfile-amy` and the images that install it rebuild, not the seed.

Beside it: `lint-dollyfiles.mjs` fails when the index nears what released images can read, since those keep
their old amy.

## Done when
`amy list` prints an index of 200 KiB, and a test holds it to that.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
