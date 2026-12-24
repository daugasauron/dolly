# One site: everything is reached from the front page, each thing starts in a window

- STATUS: OPEN
- PRIORITY: 300
- TAGS: site,landing,release

Row 4 of the next version (20261225-074124-next-version); the front page itself is row 3 (branch `next/landing`). Branch `next/site`, from
round/unlock at 5481c0ed4.

## What was deployed (0.1.11, read in the code, not on the live site)

| Address under /vX.Y.Z/ | What it was | Who led there |
| --- | --- | --- |
| `/` | the image `landing`, cher on a canvas, a line of links under it | README, the root's redirect |
| `/images/` | the menu: three cards (command line, X11, Windows programs), then every image | that line, a link inside Dolly |
| `/IMAGE/` | an image's page, the whole tab | the menu, the demo videos page (desktop, wine, default, pi-local, deep-hedger), llms.txt (default) |
| `/agents/`, `/licences/`, `/changelog/`, `/sessions/`, `/custom/`, `/view/IMAGE/` | pages | the menu, the line |
| `/docs/*.md` | files, no index | llms.txt |

The host's root holds redirects, 404 and robots.txt. A published version keeps its folder, so a link with a version in it goes on working.

## What it becomes

- `/` is `sites/slopshare.dev/index.html`, HTML the browser scrolls. A link marked `data-window` opens the page it leads to in a window over
  this one (`site/windows.mjs`): a frame with a bar, moved, sized, large by its button, closed; several at once; on a small screen one covers the
  page. Nothing starts before a click; without JavaScript it is a link. Back closes the newest window, the address stays.
- Every `/IMAGE/` stays. `/images/` is the list without its cards, `/docs/` has an index, and the host's root leads `default`, `landing`, `desktop`,
  `wine`, `images`, `agents` and `docs` to the newest version.
- `./landing/#python`: the name in the address is the file `/tmp/opened-with` in the session; home opens the tile of that name (row 3).
- Only our own origin may frame a page of the site (`frame-ancestors 'self'`). docs/browser-boundary.md has a sentence for each change. That
  file is in the image `dolly-docs`, so its recipe and `pi-dolly`'s are pinned again by the round.

## What the provisional demos weigh

Bytes on the wire of a first visit, from the newest build on this disk, 25 December 07:52; packs shared with another image are fetched once.

| image | MB | unpacked | |
| --- | ---: | ---: | --- |
| dominoes | 3.0 | 8 | |
| world | 33.8 | 131 | |
| gravity | 37.4 | 151 | |
| every-byte-land | 54.1 | 190 | |
| machine-page | 56.8 | 198 | |
| rise | 66.2 | 262 | |
| shakira | 110.0 | 361 | |
| bell | 204.4 | 467 | |
| six worlds, hedger | not found under that name | | |

The eight together are 428 MB, 378 of them beside what default, landing, desktop, wine, workspace and home-planner bring already.

For comparison: default 2.8, landing 4.4, wine 16.3, workspace 56.8, home-planner 69.6, desktop 126.8.

## Open

- Measured: ten times open and close; three at once; Chrome, Firefox, WebKit.
- The npm sandboxes' entry: a live example and the link to the one readme (row 5).
- `scripts/serve.mjs` has not the root's new redirects.
