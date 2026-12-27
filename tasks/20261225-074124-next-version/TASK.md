# The next version: five things

- STATUS: OPEN
- PRIORITY: 300
- TAGS: release,demos,cher,landing,npm,docs

## The owner's words, 25 December 2026, about 07:41

> Continue working like this. I want to reconcile towards a new version. The main things should be: 1. the new demos, 5~10 different ones. 2. Improve
> cher, amy in cher etc. 3. Improve the landing page, its not smooth. Scrolling was off and had trouble with it on the phone, it should be PRISTINE.
> 4. Reconcile the different pages of what gets deployed, it's a bit weird to keep the terminal/X11/windows page now. I want everything to be reachable
> from the landing page. Also, on the landing page I want things to start in a window, never fullscreen. 5. The npm packaging for agentic sandboxes,
> documentation etc. It should be enough to point at ONE readme file on github to be able to spin up a customized sandbox quickly. ~~ Keep the 15 total
> agents, and start working towards this target.

A minute later:

> Also, feel free to redesign/refactor the whole build/release workflow. It's very slow and timeconsuming as it is right now. I want shorter cycles.

## State

No release, tag, npm publish, deploy or push without the owner's word. The base is `round/unlock` once its waves are green
(`tasks/20261225-052317-unlock-round`); everything below is a branch until then.

| | What | Who | Done when |
| --- | --- | --- | --- |
| 1 | 5 to 10 demos, on the round's images | the demo agents | each plays on a PC and on a phone's size, starts in seconds, has a test; the owner has picked them |
| 2 | cher, and amy in it | 01, R5, R2 | what is good in the house of windows (programs started through amy, one leader key, tiles) is cher's own; first tap and second finger right |
| 3 | The landing page | R1 | scrolling native and without a dropped frame on an emulated phone and a PC, in Chrome, Firefox and WebKit where it can be tested |
| 4 | One site: everything reached from the landing page, each thing starts in a window | 08 | no page of its own for terminal, X11 or windows that a visitor has to know; old addresses still lead somewhere |
| 5 | npm sandboxes from ONE readme on GitHub | 03 | somebody (and an agent) with only that file makes a sandbox of their own that runs |
| 6 | The build and release workflow, redesigned for short cycles | R4 | measured before and after: a change of the kernel, of libc, of one demo and of the page, each from commit to a tested candidate |

## Decided on the way

- 25 Dec 20:55, the owner on what was wrong with the scrolling: "The thing that was wrong with the scrolling was that it didn't feel nice, wasnt smooth. Things should be smooth and feel native, the smallest lags are problematib"
  So a dropped frame is a fault, on the page and in everything drawn by Dolly: scrolling, dragging a window, typing. Measured as frames later than
  the screen's own rate and as input-to-picture time, on a quiet PC and an emulated phone; an average hides what the owner feels, so the worst frames count.
- 25 Dec 07:44, the landing page: today Dolly draws it on a canvas and computes the scrolling itself (`demos/landing/scroll.c`, `touch-action: none`), so the
  browser's own scrolling has no part in it and nothing can be read before a program runs. It becomes an ordinary HTML page that the browser scrolls, in the same look.
- 25 Dec 07:45, one site: an entry of the landing page opens in a window on that page, a frame of the image's existing page; large only by the visitor's choice; on
  a phone one sheet at a time. Every `/IMAGE/` address stays, `/images/` becomes a plain list without its three cards, `/docs/` gets an index. No change to the
  core. Open: shared memory inside a frame in every browser, ending a Dolly on close, several at once.
- The demos on it, until the owner picks: dominoes, rise, gravity, every-byte-land, shakira, world, six worlds, bell, hedger, machine-page.
- 25 Dec 08:53, sandboxes: five more command-line tools become npm packages if the owner agrees at the release: poppler, duckdb, typst, imagemagick, zip
  (with what they need). Agent 03 first packs them and runs one real command with each in a sandbox made from the README. Nothing is published before.
- 25 Dec 08:53, cher: enya is the one line that finds windows, programs, files and packages. Ladybird stays on workspace 2, the owner's words of 17 December;
  it is fetched as a package and opened at the first visit, since unpacking it (194 of 272 MB) is most of cher's start. The ImGui example likewise.
- 25 Dec 07:42, sandboxes: `npm install` in an empty folder inside another project works on that project (it emptied this checkout's packages). The readme's first line
  has to be safe anywhere.
- 25 Dec 09:10, Seven Kingdoms: out of the round; the game draws, then the shell beside it answers nothing. Green before the release, or it leaves the site by
  name (task seven-kingdoms-shell on round/unlock).
- 25 Dec 10:48, build workflow: one program start a compile job instead of three (cc is the compiler itself) goes into the next core round. 120 small C files, eight
  at once, started as ninja does: 8.3 to 4.3 s in Chrome, 11.6 to 4.4 s in Firefox; a large C++ file gains next to nothing (`tasks/20261225-080500…`, f2bf3bd58 on
  `round/places`). First a whole configure is measured. The kernel's code in the calling program is not taken: a build gains 2.4 % at most, and the program's own stack is a hole.
- 25 Dec 11:28, build workflow, corrected: that helps `make` on many small files, not a configure. libffi's configure in Chrome: 43.6 s with today's cc, 40.3 with
- 25 Dec 19:02, second trial of the README: an agent given only the README and a made-up sailing club's wishes had its own page after 4 minutes and all of it (own C program,
  own look, only its model reachable, saved files, below `/race/`) after 27, in Chrome on the PC and in phone shape; no thinking model tried. Its README gaps are 03's on `next/words`.
- 25 Dec 12:08, one README is enough, as far as shown: an agent on a small local model (Qwen 3.5 4B, no internet), given only the README, made a working sandbox in two of
  its last four runs, in one of them by itself to the end. The whole npm test passed at 12:28 on the exact state to
  publish, `next/npm-tools` e946b7493: Firefox with the five tools' examples, Chromium without them. README and docs/product.md read and left as they are. Publishing waits
  for the owner.
- 25 Dec 12:22, the deep hedger's price is the expected shortfall of the hedge bill, the owner's rule of 17 August. AAPL, 110 quotes of one day: the start of the spreads no
  longer decides them (a quarter to four times ends within some 15 %), and three seeds settle at one level, 0.70 to 0.76 %. Hedging then explains the tight quotes at 2 and 4
  days, and gives 11 to 15c where 7, 9 and 30 days are quoted at 48 to 62c. By the same rule a price inside bid and ask is no error, so no addition closes that gap; what comes
  next is the level each expiry implies by itself, and three more stocks. Gaps in the price and the limit by volume did not help.
  the compiler alone, within the spread; it starts 1,220 programs, of which only 82 fall away. The lever is a cheaper start for every program (about 30 ms at load 49
  to 70); a Worker that runs the next program instead of ending is measured next, and dropped if a configure gains less than a quarter.
- 25 Dec 11:42, corrected 11:52, a cheaper start for every program: a trial that keeps the Worker of a program that ended by itself for the next one starts `sed` in 1.5 ms
  instead of 22 in Chrome, 2.8 instead of 37 in Firefox, at load 69 to 86. On a quiet PC a start took 3.5 and 5.0 ms on 1 December (`tasks/20261201-101705-mod-runtime`), so
  there is little to gain at a prompt; a build on a busy PC may gain. The owner turned a spare Worker down then: "No, I prefer simplicity." The draft
  (`round/kept-workers`) is measured on a configure and on a quiet PC, then the owner is asked; it is in no round before.
  12:24, Chrome at load 47 to 71, three runs each: libffi's configure 10.7 s instead of 44.4, a small CMake configure 5.4 instead of 12.9, `make` no clear gain. Four Workers
  made ahead instead: 36.3 and 12.5, so no substitute. Still open: that both ways write the same, the hostile kernel, a whole recipe's digest, a quiet PC.
- 25 Dec 10:34, start: each pack is hashed once, by the browser (`next/start-once` febbdd53e, read): default image 953 to 833 ms, emulated phone 1805 to 1457.
- 25 Dec 11:32, start: a page names the 23 module descriptions ahead (`next/start-named` 235e256a7, reviewed by R3, read). The kernel and the process files are not named: a
  server that forbids caching, such as a sandbox's own, would send them twice (353 KB). cher's own first picture, released image against the second copy: 7.0 to 4.4 s here,
  14.1 to 7.1 on the emulated phone (medians of 6 and 4, load 59 to 72).
- 25 Dec 11:51, start: of cher's 6.7 s on the emulated phone 1.9 pass before the first pack is asked for, in some 200 small requests that find one another (3.0 and 1.2 s on
  the PC, one trace each). One script for the page and one for the runtime Worker, made from the sources when the site is generated, is built to be measured.
- 25 Dec 11:45, deep hedger: a price holds the risk left over, as the owner decided on 17 August: expected shortfall with one confidence level implied by the market, no loss
  inside bid and ask (the earlier "no additions" is of 5 August). The options the hedger trades cost what the model itself quotes, not the day's quoted spreads. Before it, none
  of three ways within the plain average closed the gap in the spreads (AAPL, 110 contracts, three seeds; one spread for all misses by a factor of 1.78).

## Waiting for the owner

- 25 Dec 15:31: may v0.1.10 leave the site when the next version goes up? Cloudflare Pages takes 20,000 files a deployment; v0.1.11 has 7,386, the next version about
  7,400, v0.1.10 6,560: about 21,300 with all three (an estimate until every image stands). An earlier order says no more old versions come off without the owner. Until a yes
  the release checklist stops at its first step, on purpose. Its sealed copy is kept on this PC either way.
  The other way (calculated 15:35 on 0.1.12's sealed site, not built): cut the new version's packs at 16 MiB instead of 4, some 2,000 files fewer, about 19,300 for all three.
  First visits download no more, later versions reuse less of a browser's packs, and the version after this one meets the same limit. My proposal: retire v0.1.10.
- 25 Dec 10:03: publish the five new npm tools with the next version (poppler, duckdb, typst, imagemagick, zip; nine new names with what they need, 61 MB of
  tarballs)? The whole browser test passed once on `next/npm-tools` 13766f437 in Chromium and Firefox, "requests beyond the machine: none"; the tools' examples ran in
  Chromium only. By the clock, on this PC with a stand-in model: empty folder to the first answer in 40 s at most.
- 25 Dec 08:04: steps 1 and 3 of `tasks/20261225-080100-short-cycles` (a new kernel, and a new library below it, no longer make an image stale). Step 2 (a passed test
  isn't run again while everything it read is the same) changes no rule of the owner's and is begun.

- 25 Dec 07:56: may a kernel change with the same contracts leave the images standing? The rule of 22 December (commit ae05d6f53, the owner: "When the kernel changes all
  images should rebuild, there's no way around that.") against the measurement of the same day: 26 hours for 370 images, 306 byte for byte as before; of the other 64 one
  is the kernel, 39 stand on libdolly-touch, which changed in that run, 24 aren't explained. Only `system-build` and `kernel` would be built, 6 minutes. Lost: an
  image is then proven by its tests on the new kernel, not by having been built on it. Prepared on a branch, not used before a yes.
  15:52, read from the last whole build's logs (22 December, 370 images, 6 h 37): 306 images came out unchanged, 1,412 of 1,564 build minutes. For 365 of the 370 the reason to
  build was the kernel's digest, though no image contains the kernel. A better order would save one minute, since the processor is full. The 64 that changed are about an hour.
- 25 Dec 19:01: which 5 to 10 demos? Twelve candidates with pictures, sizes, times and worst flaws: http://127.0.0.1:9100/choose/. Eight are proposed; numbers are enough.
- 25 Dec 07:51: push the README's corrected npm lines (`fix/readme-npx`) to GitHub now? Register the npm name `dolly-build`?
  Not urgent for this round: the process limit, thought to be its first case, is mended on the page's side (`tasks/20261225-075634-sixteen-compilers`).

**25 December, 14:37, what the version is made of (my decision).** `round/unlock`'s kernel and libc, with the front page, cher, the npm tools and the page-only fixes on top. Its wave of today
leaves out 145 of the catalog's 361 images (Emacs, tmux, Codex, Wine, 0 A.D., Xonotic, Godot, Blender ...): they are built tonight. `round/next-core` changes libc and the kernel and would
rebuild all 361 (about 9 hours, and the compilers' fixed point): it is the round after. The npm packages are packed again from these images and their whole test run once more before
anything is published. Disk: 35 to 45 GB must be free for it.
