# Everything since 0.1.11, gone through and brought to a release

- STATUS: OPEN
- PRIORITY: 400
- TAGS: release,0.1.12

The owner, 26 December 2026, 23:02: "I want you to stop all subagents (after they finish their current work) and do the rest of the work
in this session only. Work methodically and organize the tasks in tatr. The current goal is to reconcile towards a release. I want you to
go through everything that's happened since the last release and review if it makes sense and if anything was missed."

This task leads. What the owner said of the preview stays in 20261226-181200-owner-review-of-the-preview, word for word.

## State (26 December, 23:03)

Six agents (R4, 01, 02, 03, 05, 10) finish what they had in hand, write `work/swarm/handover/NN-last.md`, and end. No new ones.

## The review, in this order

1. **The owner's words.** Every message since 0.1.11 (22 December) against what was done: done, open, or dropped by the owner. What was missed gets a line here.
2. **Branches.** 489 branches with a commit since 20 December are not in `round/unlock`: each is merged under another name, dropped for a reason, for the next
   version, or missed.
3. **The code that goes in.** 1,629 commits and 2,434 files since v0.1.11, by area: core and contracts, host modules and the browser's perimeter, libraries, packages, demos, the
   site, npm, docs, tests. Does it make sense, is it needed, is it tested?
4. **Packages.** The catalog against 0.1.11's: nothing may be missing but what the owner dropped.
5. **Tasks.** 379 open: closed with evidence, moved to the next version, or in this release.

## Then the release

Merge the handed-over branches, one frozen tree, the images, the tests in Chrome and Firefox, the site and the npm packages, the candidate for the owner. Merging to
main: told to the owner first. Tag, push, publish and deploy only on the owner's word.

## 1. The owner's words since 0.1.11, against the release branch (23:05; 106 messages read)

Commits are of `round/unlock`. "Shown" means that it has been seen working on a built image.

| Asked | State |
|---|---|
| Company sandboxes from npm, one README an agent can follow (22, 25 Dec) | in: `docs/company.md`, README's "A sandbox of your own", `dolly-build init`. Open: the README followed by a stranger on the final packages |
| Unlock the hardware; all processors, not 4 (25 Dec) | in: 56 programs on the card, `nproc` from the browser |
| A host module for how the phone is held (24 Dec) | in: `motion@0`, with a test. No released demo uses it |
| Our old demos out of the code (25 Dec) | in: Slopyard, Airtime, Truck Town, personas, Studio and the others. **Missed:** the demos dropped on 26 Dec still have their folders and recipes in the branch, below |
| Shorter build cycles (25 Dec) | part: 20261225-080100-short-cycles |
| Landing: smooth, everything reachable, opens in a window (25 Dec) | in; judged by the owner on 9600 |
| A dropped file opens the upload (25 Dec) | in, c357095fc |
| Pi GPUI's "+ project" (25 Dec) | in, f27f42b9b |
| Save-session screen in Dolly's colours (25 Dec) | in |
| Text editor in the workspace (25, 26 Dec) | Geany; Zed is 20261226-214500-port-zed, next version |
| Libraries and command-line tools shown, not only applications (25 Dec) | in: enya's guide |
| cyndi reworked (25 Dec) | in; "New cyndi is perfect" |
| Demo videos that were missed (25 Dec) | **open**: which films, the owner picks; no upload before that |
| Links in Pi GPUI open a tab, the agent writes them so (26 Dec) | in, `href@0`; to be pressed once on the final images |
| cher's bar has its own ground (26 Dec) | in, fd517c821 |
| X11 desktop under Start, once (26 Dec) | in |
| Lean and every package stay (26 Dec) | in: against 0.1.11's list only the demos the owner dropped are missing. **Open:** no page has checked a proof on tonight's images |
| Neovim slow in cher (26 Dec) | measured three ways, not reproduced; the final comparison is open |
| House: "did not come" (26 Dec) | was the preview's stale packages; every picture opened in both browsers. To repeat on the final images |
| House: no Christmas, no sweep (26 Dec, 22:59) | **open**, mine: `swarm/house-demos`; code city and twenty lines need a window mode |
| Dominoes, six worlds, twenty lines made simple (26 Dec) | in; six worlds starts in Tokyo: with 05 |
| Code city: no captured mouse, the cannon, simpler (26 Dec) | with 10, `swarm/city-cannon` |
| Rising city: scrollbar, window, "Try it", real rebuilds, more projects (26 Dec) | with 02; more projects are in |
| Every byte: zoom to a byte, terminal (26 Dec) | in |
| Pi in a terminal with local models, newest llama (26 Dec) | `swarm/local-pi` 4c1ba6351: works in Chrome, not ready to merge, `work/swarm/handover/03-last.md` |
| Pi alone, without a window manager; programs without cher (26 Dec) | in, 9db26c584; its images not yet played |
| Pi Desktop off the landing (26 Dec) | in |
| Donna's logo (25, 26 Dec) | a plain one since 26 Dec; the owner has not said whether it will do |
| Ladybird begins at ladybird.org, no slopshare.dev (26 Dec) | in, shown |
| NetSurf the same, low priority | cher's part in; the built-in page open |
| cher: hjkl, names in the bar, no ImGui, Ladybird from the start (26 Dec) | in, f8fbf5a6c, shown in Chrome 23:04: Ladybird's window within 2.8 s |
| w-winter's pi-roam out; Pi Durable explains itself (26 Dec) | extension out; Pi Durable has no tile; the real one is 20261226-225500-port-pi-roam |
| Five npm tools; the name `dolly-build` (26 Dec) | tools in the packer; the name waits for the owner's login |
| Paper desk on a real model, at most $1 (26 Dec) | **open**, not begun |
| Security findings on branches with tasks (24 Dec) | in the changelog, both |

### Missed until now

1. `bell`, `creature`, `draw-me`, `windfield`, `lantern`, `sleepers`, `furor`, `babel`, `gong` and `bench` are off the site's list and the landing but still in the branch. The
   owner, 26 Dec: "Drop the other ones from the landing page and this release"; 25 Dec: old demos out "to save space and iteration time". Each stays on a branch
   and leaves `round/unlock`, once nothing else uses its files. The deep hedger stays local: on its branch, not in the release.
2. `jumping-jack-build`, `snow-globe-build` and `sweep-build` are still published packages of dropped demos. They go when the house no longer needs them; `agents-repo` stays, Neovim in the house shows it.

## 2. The branches (23:08)

3,622 commits of 489 branches since 22 December are not in `round/unlock`. By patch or subject 489 of them are in all the same. The others' added lines were looked up in the
release's files (`work/swarm/scratch-00/content-in.py`, `left-content.txt`): most belong to demos the owner left out or dropped, are trials, or came in rewritten. What
belongs to shared programs and the core, and is not in:

| Branch | What | Decision |
|---|---|---|
| `fix/ladybird-dialogs` | two tabs' questions no longer take each other's place, a prompt keeps its first key, no crash on a cut default; the change log lists the first as known | **missed; in this release.** Merged on `release/missed`; rebuilds ladybird-whitney (5 min) and what installs it |
| `swarm/company-craft-question-size` | GridCraft, WordCraft and DeckCraft ask before a save that would lose something; GridCraft keeps more | **missed; in this release.** Merged on `release/missed`; about 2 hours of building, four programs side by side |
| `swarm/company-licences` | the licence texts of linked libraries, in 35 images | planned for the core round of 24 December (package-round.md, n) and **forgotten in it**; 30 recipes conflict, GTK's and Ladybird's among them. Next version, first in its package round, unless the owner wants it now |
| `swarm/company-retry-line`, `next/pi-gpui-panel` | Pi GPUI: a lost connection as one line, a side panel over the chat in a narrow window | next version: both conflict in the patch that was reworked on 26 December |
| `swarm/company-janis-web`, `company-clients` | Janis: http, FormData, Request, Node's streams | next version. The release's texts do not promise it |
| `swarm/company-mcp`, `workspace-next-mcp` | MCP in a company's workspace | not wanted: "I don't care about MCP" (the owner, 24 December) |
| `swarm/agent-toolbelt`, `tool-*` | more commands for agents, one package of them | next version; the owner asked for tools that compile well (24 December), about 20 are ready |
| `swarm/sdl-scale`, `cher-keys-scale`, `imgui-scale`, `without-x` | programs at a dense screen's scale; programs without X | next version |
| `next/stalled-file-on-unlock` | a download that stops says so and is asked for again, on every page | next version; conflicts in the page's start |
| `round/next-core`, `next/records-stand`, `round/process-groups` and the other `next/*` | the next core round | next version, as planned |
| `swarm/web-ladybird-next-safe`, `web-reader` | Ladybird's reading view and an assistant | next version |

## 3. The code since 0.1.11 (26 December, 23:45)

Read: `kernel/`, `libc/`, `abi/`, `page/`, the host modules but `snapshot` and `touch`, README, `site/windows.mjs`, `dolly-build`'s templates. No fault found that
came in since 0.1.11. One old one, in no plan and not mended by the 24th's audit, is mended now: `boot()` passed over a misspelt key of its network rules and so left the
network open (`fix/http-policy-keys`; network, own page, memory and saved-session tests pass in Chrome and Firefox, 578 source tests). `docs/http.md` does not
list the keys yet: it is in the images, so the table waits for the next round that rebuilds Pi's.
Still to read: `host/snapshot`, `host/touch`, `programs/`, `config/`'s patches, the release scripts' rest, the demos' own sources.

## 4. The open tasks (26 December, 23:45)

384 were open. 12 were done and released in 0.1.11: closed. 252 are findings nobody works on: closed as not done, tag `parked`, by the owner's rule of
9 December. They were not compared with the release one by one. 120 stay open:

- 41 tagged security, data loss, release or 0.1.12: each to be settled before the candidate.
- 26 the owner's, or next in line.
- 9 whose text differs on `round/unlock`: settled there, or when it is merged.
- 44 mended on `round/unlock`, closed when the release's final run has passed:

| Task | Mended by |
|---|---|
| `20261222-001023-rename-loses-old-file` | 93c7356a7 |
| `20261222-233803-sort-options-after-key` | swarm/core-batch |
| `20261223-002805-policy-path-escape` | 73d606018 |
| `20261223-011800-full-disk-locks-out` | 01d4227dc |
| `20261223-133500-private-window-notice` | 16964ae20 |
| `20261223-153000-no-gpu-note-takes-touches` | b47952040 |
| `20261223-161000-spawn-its-own-session` | c123804a9 |
| `20261223-162500-gateway-list-pages` | the guide |
| `20261223-211626-cher-touch-lost-tap` | edf841846 |
| `20261224-020031-processors` | f33d694be |
| `20261224-020040-phone-tilt` | caef8f016 |
| `20261224-021706-the-start-is-a-third-fonts` | 5fb701062 |
| `20261224-021838-blocked-socket-calls-ignore-signals` | cbf55fc52 |
| `20261224-021839-pipe-poll-says-writable` | 35452cff9 |
| `20261224-021840-removed-directory` | c02d86742 |
| `20261224-021854-find-exec-braces-in-a-word` | 51692f032 |
| `20261224-021905-spawn-new-session-promised` | c123804a9 |
| `20261224-021908-cher-scroll-moved-by-window` | desk.mojo, SCROLL |
| `20261224-022519-http-option-misspelt-admits-everything` | fix/http-policy-keys |
| `20261224-022536-gpu-one-at-a-time` | 7c4c306ee |
| `20261224-022947-xargs-children-eat-the-list` | 51692f032 |
| `20261224-023528-threads-that-wait-by-spinning` | 7e020e7d2 |
| `20261224-031545-save-dialog-black-on-dark` | 09bf08443 |
| `20261224-031606-long-text-is-cut` | da4b74330 |
| `20261224-101135-wgsl-loop-of-blocks` | round/mojo |
| `20261224-111837-sound-queue` | c789a05c9 |
| `20261224-142706-one-finger-in-a-window` | 00e0813c4 |
| `20261224-145527-gpu-note-over-buttons-on-a-phone` | e5759a875 |
| `20261225-022602-a-compile-holds-every-program` | 7c4c306ee |
| `20261225-045933-eight-programs-on-the-card` | 91f031dbe |
| `20261225-075634-sixteen-compilers` | 5563ece88 |
| `20261225-130044-cher-orphans-its-programs` | efe92a792 |
| `20261225-141702-closing-loses-unsaved-work` | 260a4611a |
| `20261225-152644-two-fingers-in-whitney` | 2b0a2df46 |
| `20261225-164047-first-frame-is-only-the-bar` | 21ecb3289 |
| `20261225-164223-solo-drops-early-keys` | ea1f717d8 |
| `20261225-194117-keys-lost-when-the-ring-is-full` | da4b74330 |
| `20261225-203946-a-phone-cannot-save-the-session` | 12018bad2 |
| `20261225-204544-a-start-waits-for-the-browsers-file-store` | cc6dd5c18 |
| `20261225-205527-cher-scrolls-by-whole-rows` | 2aa9a447a |
| `20261225-222636-the-terminal-scrolls-by-pixels` | f464c4f5e |
| `20261226-021031-pi-tools-test-trusts-300-ms` | f5978cfe2 |
| `20261226-030435-a-sideways-pull-is-taken-for-a-swipe` | a6e5c8b9c |
| `20261226-062136-drawing-waits-for-three-frames` | 34e41eb70 |

## Night, to 00:17 on 27 December

- Catalog against 0.1.11: 385 images then, 392 now. The 29 names that are gone are demos the owner dropped and their building parts; `gamedev-sdk` was
  slopyard's. No program, toolchain or package is missing.
- Read: host/snapshot, host/touch, programs/, the sbase patches, the core recipes. No fault.
- Missed until now, in `round/unlock` c6b14ab4a: six test files that were ready since 24 December (supervisor, image start, program stamps and three more);
  the hostile kernel's microphone, whose requests never reached the page; the bound of 56 processes held against a kernel that announces more. The hostile
  test passes in Chrome and Firefox. Two servers in two boxes no longer write one temporary file.
- 52c5ed3cd: the city's code opens at a click, Space shoots (test passes in Chrome, Firefox, an emulated phone); a local model's changed context reached
  the file and not Pi's session. d68a83596: the cards' pictures, and sizes counted on the wire.
- The house's own test passes in Chrome; pi-local's in Firefox. Its Chrome run stopped at the context; the run with the mend is under way.
- 9600 shows the release's own front page.

## 27 December, to 00:51

- The release copy (`work/swarm/round`) holds everything but WordCraft and its handbook, which are building. Frozen for the core tests at 4706e9de5
  (`round/unlock`), test trees `tree-pass` and `tree-record`; the core pass runs since 00:51 (`scratch-R4/pass-core-3.txt`).
- Measured, Qwen3.5-2B, "list every command and describe each one", 3,000 tokens at most, 8 answers each: a penalty over upstream's 64 tokens lost 1 to a
  loop, over the whole answer 3, over 256 none. `dolly-llama` takes `repeat_last_n` now (a76e4d9c6). A second run of 12 each decides the models' files.
- NetSurf opens on its own page, on the X desktop's as well; Wine's NetSurf, SQLite's and libxml2's locks wait on `round/next-core`.
- `npm` is on the list of published packages. That is one more new name on npm for the owner to approve with the others.
- The changelog says what was missing: SciPy's wrong numbers with threads, a full filesystem, the city's keys.
- Five measuring browsers at once left 6 GB of memory. Two at most beside the tests.

## 27 December, to 01:12

- The release copy is complete: 388 images, nothing left to build (`round/unlock` da21749e2, pins 8c80bb5dd). Frozen as `work/swarm/serve-N2`, served on 9740.
  Opened from it in Chrome without an error: the eight demos, cher, the workspace, the X desktop, the plain terminal, the home planner, Pi.
- 9600 serves that copy since 01:08. One difference from the release: its Pi (`serve-pi4`, 9741) takes the models other than Qwen3.5-2B and LFM3 from this
  PC's disk, so that a try downloads nothing; larger ones that are not on the disk fail there. Before: `serve.mjs` with 9544, 9616, 9730.
- `repeat_last_n` is out again (33b3a3bd4). The second run turned the first one over: all answers counted, 256 tokens lost 2 of 18 to a loop, upstream's 64
  lost 1 of 14, the whole answer 3 of 8. A 2B model asked for a very long list can loop; Escape stops it. The message of a324f27da has the first count only.
- The local model's test in Chrome had failed on such an answer and on looking for a question that had scrolled away; it reads the answer's end now.
- Running since 01:09: the eight demos' tests on the graphics card, both browsers (`tree-pass/build/after-card-010951.log`); the core pass goes on.
- Packing the site waits for these: it needs 21 GB free by the last count, 18 are.

## 27 December, to 02:09: the tests on the release state

- Core, 64 files side by side: none red. Twelve quiet ones wait for a quiet PC.
- Demos without a card, 120 files: seven red. Test faults, mended and passed again: cher by touch (the bar writes the windows' names now), the landing's `href`
  (an unquoted address), enya's guide (`clip` says nothing), the workspace's files and Rust (files not staged). Padu's start: the test used cher's store tile,
  which is gone; mended, passes in Chrome, not in Firefox before the change to enya below.
- On the card, the eight demos: 9 of 11 files green; the city's check of a pressed wall was too strict (1 to 3 at a press, 60 at a shot), the local model's test
  took "Working" in an answer for Pi's own line. The city passes twice in each browser; the model's test runs again later.
- **Ladybird, a real fault, also in 0.1.11:** two pages that read their style sheets at the same time end the browser (3 of 5 starts with two pages in Chrome).
  Every tab is a thread; the pass that gives each its own statics (`dolly-thread-local.py`) did not see the tables LibWeb's generators write
  (`property_initial_value`, `RefPtr`s counted without atomics). Mended in 39cb211c6, with the shade under a page's question. Rebuilding since 01:48: both
  Ladybirds and what holds them.
- **enya:** ended where nothing could be listed yet (an index of -1). Not met in the shipped cher. Mended in a5a496991, built after Ladybird.
- Running: the other card tests (`tree-pass/build/after-card-015534.log`); Xonotic, Godot and the home planner are green.

## 27 December, to 03:26: Ladybird mended, the site and the npm packages packed

- **Ladybird:** built anew (48 min). Two pages at once opened 25 times (16 Chrome, 9 Firefox) without an end of the browser; before, 3 of 5 in Chrome ended.
  11 of the 25 ran with the test's last step mended (its status line had scrolled away) and pass whole. enya, cher-session, cher, cher-cpu and desktop follow.
- Card tests: the rest of the list, 18 of 19 green; the local model's test, the nineteenth, and cher's and the desktop's 7 files green afterwards.
  Without the card, for what was rebuilt, with Padu and Lean: 23 passed, 8 skipped, none red.
- **Preview:** 9600 shows `serve-N3` (9742). `serve-N2` is deleted.
- **Site:** packed in 12 minutes, 381 images, all accepted: `scratch-R4/site-2`, served on 9743 (unit site-2). The 27 programs that the front page names open from it
  by address: alone in both browsers, in cher in Chrome. Both tests had faults of their own, mended (the terminal read while a program takes the page; cher's looked for
  addresses that the front page no longer has).
- **npm:** 137 packages in `scratch-R4/npm-4`; the install test passes in Chrome (416 s) and Firefox (417 s).
- Source tests 601 of 601. Running since 03:25: the quiet list, one at a time.
- Since the site was packed only tests and one changelog entry changed on round/unlock.

## 27 December, 04:26: the candidate stands

round/unlock faf5c93e9. To try: http://127.0.0.1:9600 (preview) and http://127.0.0.1:9743 (the packed site, from 807edf2fd; since then one release script changed).

- **Quiet list:** all green, one at a time. Two were red first and were the tests' or the box's: the process fixture lacked `processors`; Chrome's own capture is wrong
  beside the box's sound server, without Dolly too, so the microphone runs in Chrome without it and in Firefox with it. Speech alone: green, nothing lost.
- Artifacts: `href` was missing from the test's list of core programs; the seed check was red only in the test tree (old folder), green in `round`.
- `/local` from a source: Chrome only, by the test's design; not proven in Firefox. Landing: all its tests green in both. Dominoes: three more openings, green.
- **Checklist, by hand, step by step:** the seeds' bytes are there; the compilers' fixed point (f287097df) still holds, nothing a seed is made from changed since;
  no credential in the 1,722 unpushed commits or 421 images; the site verified; npm packed from the final site's commit and installed in both browsers (`scratch-R4/npm-5`);
  the deployment put together: 14,920 files of at most 20,000, 0.6 GB new, and 0.1.11 and 0.1.12 both start from it in both browsers.
  Found there: `published-version.mjs boot` still wanted a 404 for an address without a version, which now leads to the newest. It would have stopped step 7 after the deploy. Mended.
- **Not met:** step 1's `round.sh verdict`. It wants all seven stages of one round on one commit; this version was built image by image with its tests on several commits.
  `scripts/release-checklist.sh` therefore stops there; the release is the owner's decision on the evidence above.
- **After the owner's yes:** merge round/unlock into main; pack the site and npm from that commit (the seal names the commit; about 10 and 2 minutes); npm tests (7 minutes);
  deployment and boot (2 minutes); then the owner's commands: tag and push, GitHub release with the seeds, npm, Pages.
- Deleted, replaced by newer ones: scratch-R4/site-1 (9455), npm-2, npm-4, the trial deployment, tree-record/build/padu-sources, one leftover file of pi-roam.

## The owner, 27 December, about 14:30, after testing the candidate

"I want a more detailed explanation of what was done, what was postponed, and what is still a problem. My feedback after testing a bit is that it's good, Ctrl C in a terminal in the house of windows is a bit weird so fix that (currently cancels the whole GUI?). Also, The landing page should run in dolly, not HTML... How much work is it to rewrite the landing page to run in dolly?"

- **Ctrl+C:** seen on the candidate: it ended the house, which started again. The house shares cher's piece that takes the key from the terminal, but its start script
  left it no terminal (input closed, output to a log). One redirect in `demos/shakira/Dollyfile-shakira`; its test presses Ctrl+C now. cher, the rising city, Every byte and the
  X11 desktop were tried too and pass the key to their terminals.
- **Landing page:** `/landing/` (demos/landing/home.c, 957 lines) is a running Dolly and in the candidate; it was the front page in 0.1.11, and became HTML on 25 December (983784efa).
  It lacks the demos' cards, their pictures and the page's newer list. The estimate went to the owner; not begun.

## The owner, 27 December, about 14:45

"Why is mojo still slow? I thought that was fixed? 1. yes - if the landing page doesn't work nicely in dolly.. then whats the point of the system?... 2. yes. ~~ whats the current status fof the mojo rendering stack?"

- **1, decided:** the front page runs in Dolly, built now, and the release is held for it. HTML stays only as the fallback for a browser that can't run Dolly.
- **2, decided:** 0.1.10 leaves the site with this release.
- Ctrl+C in the house: mended, its test green in both browsers, on 9600 since 14:38 (serve-N4, 9745).

## 27 December, 15:15: a first version of the front page in Dolly, on 9600

Commits b92f2d45a to 8b4b84bf4 and after on `round/unlock`. The image `landing` in a frame over the page (`site/front.mjs`); its program home draws
the page's own words, cards, programs and links, from one list made of the HTML (`demos/landing/page-list.mjs`), which stays beneath for a
browser that does not run it, `?plain`, and a start of more than 4 s. Programs that have a window of cher's open in the page's own Dolly; demos, whole
systems and programs that take the page open in the page's windows: a link of `href@0` with `open`, only right after the visitor's own press or key.
Measured on this PC, from localhost: live after 0.4 to 0.8 s; 59 pictures of 60 a second while a finger drags at 1440x900, 1280x800 at 2x and 412x840 at 2.6x; at
2560x1300 42 (the browser's own scrolling of the HTML there: 22, the virtual screen's limit). Firefox without WebGPU works, on the processor.
Open: the tests of the landing and the front page, the release's checklist and boot check, the documents of `href@0`, the owner's word.

### 15:35: the front page is robust, and in the release's catalog (`round/unlock` 726141a89)

- A graphics card in software, or one lost while the page is up (Chrome's graphics process crashed on purpose), ended the image. Now the page starts it
  once more on the processor, 0.8 s later; programs that were open in it are gone then. If that ends too, the HTML page is shown. `/landing/` and `/cher/` opened alone
  still go black or end when the device is lost: cher does not take a new device. Next version.
- A program opens a link of the page's by itself only within the browser's own moment after a press or key (about 5 s); later the page asks. Tested in both browsers.
- On a phone a swipe no longer brings the row of keys (`input@0`, every image) and lights no card.
- New test `front-live-browser.mjs`; the landing's tests run without a graphics card. All of the landing's pass in Chrome and Firefox.
- Documents, changelog, checklist step 3 and the boot check of a published version follow. The 13 images that hold the documentation are built again; the plan is empty.
- 9600 shows this version (frozen copy `serve-F2`).

## 27 December, 15:57: the owner on the front page in Dolly, and the yes to the release

> It looks good. I'm looking through the links at the bottom. I want you to update the "every image" page so all text is shown, nothing should get hidden. also when I try the "buiold an image" page I get [DOLLY / CUSTOM / REBUILD FROM SOURCE, FATAL, Quota exceeded]. Also, "a sandbox of your own" should link to the correct detailed readme not the top one. Also /docs doesnt work. Apart from that, this is ready for release.

Read as: these four, then the merge to main and everything made ready. Publishing stays the owner's word. Done on `round/unlock`:

- Every image: all text wraps and none is cut, at 1440, 900 and 390 wide; no raw Markdown.
- Build an image: Firefox refused the write once this site was over its storage limit, and nothing caught it (reproduced with small limits). Now a build
  takes its room at once, old built images go where there is too little, else the image is held in memory. New test `test/build-room-browser.mjs`.
- A sandbox of your own: the guide moved out of README.md into `docs/sandbox.md`; the link opens that.
- /docs/: the packed site always had the page, the preview on 9600 did not. Its links are GitHub's at the release's tag, so they work from the push on;
  9600 shows the same documents from the release's files meanwhile.

## 27 December, 16:24: merged; the owner: "Yes merge to main and prepare everything so I can just give a go ahead once you're ready."

- Merged into local main; the release is commit 406ff02a8 (`work/swarm/round` stands on it). Not pushed.
- npm: 137 packages in `scratch-R4/npm-6`, installed and run in Chrome and Firefox. Site: `scratch-R4/site-3`, being accepted. Notes: `work/release-0.1.12/NOTES.md`.
- Left: the deployment put together and booted, then the owner's go for push, tag, GitHub release and Pages; npm needs the owner's sign-in.

## 27 December, 16:33: ready for the owner's go

- Site from 406ff02a8 sealed and accepted (381 images), on http://127.0.0.1:9743. Deployment `round/build/pages-v0.1.12`: 14,922 files; 0.1.11 and 0.1.12 boot from it in
  Chrome and Firefox. No credential in the commits or images; the four seeds have their pinned bytes. Not met, as before: `round.sh verdict` (built in parts, not in one round).
- npm: 137 packages and the short name `dolly-build`, tried by `npx` from a local registry. Nothing is on npm yet.
- The steps are in `work/release-0.1.12/publish.sh`: git, site, check, archive by the agent after the go; npm with the owner's sign-in.
- The Cloudflare token was printed into the session's output by mistake at about 16:25: to be replaced after the deployment (it ends on 29 December anyway).
- The seven new demos have no recording yet; the notes say so.
