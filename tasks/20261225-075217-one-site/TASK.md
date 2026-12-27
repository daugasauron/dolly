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

## Where everything is found

| 0.1.11 | From the front page | |
| --- | --- | --- |
| `/`, cher on the whole page | the page itself; cher is `landing/`, "Desktop" under Start, in a window | |
| `default/`, `workspace/`, `home-planner/` | a tile, in a window | |
| `desktop/` (X11), `wine/` | a tile under "Whole systems", in a window | not a first choice any more |
| `images/`, the menu | "Every image" in the foot | its three cards go: they are the tiles above. An image opens in a window, a rebuild in the page |
| any other image, `rebuild/`, `view/IMAGE/`, `amy-index.txt` | in "Every image" | |
| `agents/`, the videos | "Demo videos" in the foot | an image they name opens in a window |
| `custom/` | "Build an image" in the foot | a page: the recipe is written beside what runs |
| `sessions/` | "Saved sessions" in the foot | a save opens in a window |
| `docs/*.md` | "Documentation" in the foot | had no list before |
| `changelog/`, `licences/` | the foot | |

Saved addresses: one with a version in it stays right as long as that version stays deployed. Without a version only `/` and `/llms.txt` led anywhere;
now every page beside the front page does, by a redirect to the newest version (`rootPaths`). `test/site-release.test.mjs` holds the table.

Images of 0.1.11 whose recipe this branch does not have, so that they are only in 0.1.11's folder: see `git diff --stat v0.1.11 HEAD -- '*Dollyfile-*'`
(analyst, coder, classroom, interview, office, blender-flyover, truck-town, slopyard and others, removed on round/unlock).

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

## Measured, 25 December, on the images from before the unlock round, the PC under a load of about 60

- Windows (`test/windows-browser.mjs`): pass in Chrome, Firefox and WebKit. Three windows of the default image in WebKit, ten times: all 30 started
  and answered; of 30 tabs one did not start.
- Every link of the front page (`demos/landing/test/front-browser.mjs`), Chrome: the 14 images that are built opened in a window and closed by one
  Back, in cher after a press in it. The twelve demos were not built there.
- The list of images, the videos page and the saved sessions each opened a window once in Chrome.
- The page's passing notes (`test/indicators-browser.mjs`), Chrome: pass.
- The default image opened and closed ten times, memory of all the browser's processes after closing: Chrome 341 to 371 MB, Firefox 468 to 532.
  The X11 desktop in Chrome, four times: 549, 578, 563, 922 MB; ten times in both browsers and Firefox thirty times are to come.
- Six X11 desktops at once in Chrome: about 6 GB, none refused. No limit is set. On a small screen a window covers the page, so its links are out of
  reach until it is closed: one at a time.
- X11 desktop in Chrome, ten times, MB after closing: 551 572 530 1034 1056 1047 1063 1076 597 603. A closed session waits there for the browser's
  garbage collection: after it 1 document, 1 frame, 551 MB; no Worker 2 s after a closing.
- The same in Firefox: 576 590 609 626 643 1139 1158 1174 1180 1203; from the sixth closing on one Worker stayed. Firefox, default image, thirty
  times: 541 to 652, the last ten (595 to 652, average 620) above the ten before (563 to 634, average 588).
  The desktop again, with the browser's collection forced after each closing, fifteen times: 553 to 589, then 518 to 538: nothing of ours is kept.
  Ten more without: 560 rising to 696, uncollected. The Worker that stayed did not come again in these 25 closings; its name is not known, and a
  plain page without Dolly (100 frames of 8 Workers) left none.
- That Worker, Firefox, 26 December: a window closed while its page is making its first Workers. The page ended every one of them in 40 of 40
  closings, and in 13 the browser still listed one 2 s later. Closed after its Workers had answered once: 40 closings, 320 Workers made and ended,
  none listed, 22 Worker threads before the first and 22 a minute after the last. So `test/windows-browser.mjs` asserts after every closing that the
  page ended its Workers, and that the browser lists none only where the window was closed late. Not measured: the threads after the early ones.
- Sound ends with the window: Chrome lists no audio context 0.5 s after closing gorge, the office or the dominoes.
- Hosted demos in a window, its corner dragged through seven sizes and quickly, Chrome on the card: gorge, forest-alone, gravity, world,
  every-byte-land, rise, shakira, the office and the new dominoes come to each last size; bell's plain page keeps an old one, its
  own page (/play/ of bell2) has the last size within 1.5 s after each of seven quick drags (one run, Chrome). One change while they start: right in eight, not tried with dominoes and the office.
- A press in a program that holds the lease added a history step (host/input/input.mjs), so the first Back did nothing visible: in a frame it adds
  none any more.

A demo's own page (`demos/IMAGE/public/`) stands at its image's address in place of the ordinary one (scripts/package-domain.mjs): bell's.

## Open

- A real phone.
- The npm sandboxes' entry: a live example and the link to the one readme (row 5).

State 2026-12-25 12:00:
- A demo's window says "This demo has ended." with "Start again" and "Close" when its picture is gone and the image's prompt waits
  (site/windows.mjs `demoEnds`). The page learns no exit status, so an end and a fault read the same. Tested with a shell in Chrome, Firefox and
  WebKit (test/windows-browser.mjs); with windfield, whose Worker was made to report an error, on the card in Chrome: said about 6 s later, and
  it starts again.
- A demo's page that is refused or answers with an error is said at once ("Its page did not load."), by the front page's own HEAD request for its
  address; WebKit and, for a cut connection, Firefox tell nothing of such a frame. No answer yet is never said. A page whose scripts have not
  come 15 s after it loaded gets the sentence too, and it goes when they come. Tested: 502 and a cut connection in three browsers, a page after
  20 s, scripts after 20 s and an image after 60 s in Chrome.
- A start that stands before its kernel is said ("Its start stands still.", with "Try again"), once the two files it waits for have
  arrived for the front page as well. Tested with a grower that never answers and a kernel 40 s late, Chrome and Firefox. Where WebKit
  leaves the whole front page without an answer, no script of ours runs and nothing can be said.
- WebKit, 25 December, one browser for as many starts as it took: of 80 windows 75 started, of 40 plain pages 39. Four of the six were refused
  their shared memory (at the 11th to 18th start), one stood, one took the front page with it. So windows are not the cause: task
  webkit-start-stands-still. The windows test in WebKit: open until that task's mend is in, 5 of the first 6 runs passed.
- The programs of the front page open in `cher` (`PROGRAM_IMAGE`). By address with cher4 29 of 30 opened, padu did not; from the finder of
  cher6, on the card: galculator, classicube-game, pi-gpui, gpicview, donna, padu, blender and godot-editor open. At a load of 90 Blender took
  nearly two minutes, 50 s of them dark. Godot's project window has no key back to cher: Ctrl+Q writes a q into its search field.
- bell3 fetches its abbey as the package `bell-abbey` from the page's own origin: a release that has bell must publish that package.

State 2026-12-25 18:30:
- A press or drag of the page's own went into demos while they started: `demoEnds` read the terminal's text, and that reading selects it with the
  mouse. It asks the page's state now (68fd5fb13). The cover stays until the first frame; after 120 s there is "Try again" (3f3f48011).
- Pictures further down are fetched ahead unless the visitor saves data: at 1.6 Mbit/s flicks met 14, 57, 6 and 5 empty frames before and none in
  four runs after; the first screen's weight is unchanged.
- WebKit refuses shared memory after a dozen or more starts in one tab: the window says that the browser has no memory left for this tab.
- An emulated phone, ten runs of the front page and a window on site-8: 10 of 10.
- The recordings (`/agents/`, called "Recordings" since 25 December): 24 of 71 films stay, in the front page's own style, which packaging
  puts in; the others are on 0.1.11's page, to which the page's end leads.
- A demo's own page (`demos/IMAGE/public/`: forest, machine, bell) carries its image's records, which packaging moves in from the
  ordinary page, so that the release's check is one for all. The three pages do not read them: they start from the release's catalog,
  the registry that the check compares with. Opened from a packaged
  site without WebGPU, each once: the forest and the bell in Chrome and Firefox. The bell needed a mend for a browser that has no WebGPU
  names at all (878a0f900 on swarm/bell-package). Open: the machine, once its image stands under that name.
- A window shows the card's picture from the tap until its page has painted a picture of its own or its program has drawn; a frame of one
  dark field, or that and a bar, is none (Workspace's first: 0.8 % of its pixels stand out, of the agent's window 1.8 % and more). A shell
  that starts a program looks like its prompt from outside, so the Terminal's link says `data-prompt`. A prompt or a plain frame that
  stands for 15 s is shown on the other cards too; after 15 s the picture says "Still loading". Whether a page's
  picture has come is asked of an image, not of the list of fetches: Firefox lists none that a closed window's page began.
