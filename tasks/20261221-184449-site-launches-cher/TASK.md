# slopshare.dev launches straight into cher, Ladybird showing what Dolly is, on phone and PC

- STATUS: CLOSED
- PRIORITY: 900
- TAGS: site,cher,ladybird,design,owner,parked

## The owner (21 December 2026, about 18:45)

"I'm kind of thinking I want to reword the website completely to have more impact. Would be bool if
slopshare.dev launched directly into the cher environment with ladybird in a window that shows a
demo of what dolly actually is and how it works. Ideally it can be launched both on phone and PC.
I'm thinking it might be worth it to add a "href" as a separate host module that will open a link
from within dolly in a new tab. Have fable scetch this out thoroughly, I want it to be impressive
and showcase the system live at launch instead of the frontpage being a static html page. It's
important that its small in size so it launches quickly and it should work on phone and PC."

## Plan

1. A Fable sketch (SKETCH.md beside this file): what the front page loads and in what order, the
   bytes before the first frame on a phone and a PC (measured from the catalog), cher and Ladybird
   on whitney as they are, the demo document Ladybird shows, phone and PC input, and href.
2. href and AGENTS.md's hard constraint ("No value of the userspace reaches a browser sink that
   loads or runs code, markup or a URL"): the sketch designs it within the rule (the page owns the
   links; Dolly names one) or states the exact change the rule would need, for the owner.
3. The owner reads the sketch; then implementation tasks. Not for 0.1.11 (its candidate is in its
   round); the site's next version.

## The owner (about 18:50)

"I want to keep the demo videos page and the licence/source/tribute list as static HTML I just want
the landing page to be more eye catching."

So only the landing page becomes the live launch; the showcase (demo videos) and the licence,
source and tribute lists stay static HTML. Passed to the Fable sketch while it runs.

## The owner (about 19:00): implement it, further

"The result of the fable agent is a good start. I want fable to implement it but take it further.
The key I think is nena/amy, to keep the base image small but able to add stuff depending on what
the user is doing. Don't assume that the user knows anything about dolly. The cool thing here is
that its static files that runs in the phone at good speed, and familiar stuff works (python,
photoshop, word, excel.. whatever). Everything should be SNAPPY. Also, we have a good catalog of
showcases that it can link to."

The Fable agent continues as implementer: worktree work/landing, branch feature/landing from main;
quiet machine (edits only) until round21f and rc0111-chain11 end (about 21:00); no core changes;
tests 10x alone; never DISPLAY :1. Checkpoint: the first version booting from static files in
Chromium and Firefox, PC and phone, with measured bytes and seconds.

## The owner (21 December, about 22:00): max it overnight, three Fable agents

"I like the draft of the landing page. I want to max this concept until tomorrow morning. What is the
status of whitney ports of programs? Everything should run okay ish on cher? When I try sheets/decks
etc it becomes fullscreen, ideally all apps have a close bar on the top with like mininize, window
and fullscreen like windows/mac just to highlight that multiple apps can run side by side in the same
system. It hsould be very minimalistic though. Nothing works on the iphone, I can load the page and I
like the style, but the apps don't work.. Also, for phone: 1. The scroll is not smooth/snappy. Making
the scroll feel nice is EXTREMELY IMPORTANT. 2: I like that apps launch in a new workspace if you
press them. I want a swipe from left to right etc to move apps gradually such that half way you can
see half of each app. ~~ Also, I want the app list here to be the same as in the X11 demo, but
running on cher. This is both for PC and phone. The MOST IMPORTANT THING is that it's snappy and
smooth. I want you to use fable and subagents and focus on the landing page, work on this
overnight. I will check in at 7am tomorrow morning. Use up to 3 subagents."

Three Fable agents (22:05), each in its own worktree and branch from feature/landing, notes in its
own file here; I merge verified branches into feature/landing:
- lead (work/landing, feature/landing; TASK.md): the X11 demo's app list (amy-categories, about 30
  apps) running on cher with a per-app table, the iPhone (apps fail; the WebKit iPhone mode), and
  integration; GPU display :148.
- cher windows (work/landing-cher, feature/landing-cher; notes-cher.md): a minimal title bar
  (minimize, window, fullscreen, close) on every app window, apps windowed side by side; the phone's
  finger-following workspace swipe; :149.
- smooth (work/landing-smooth, feature/landing-smooth; notes-smooth.md): phone scrolling with
  momentum at the display's rate, input latency, frame pacing; :150.
Rules: quiet (edits only) until round21g and rc0111-chain12 end (about 00:30); no core changes;
tests 10x alone; /home above 25 GB; never DISPLAY :1. Reports at their checkpoints and at 06:00; the
owner's check-in at 07:00.

## The owner (about 22:40): Fable plans, Opus executes, three agents; the target is the release

"Don't use 3 fable agents continuously over night. Plan everything with fabe and use opus55 for
execution, but use 3 agents in total. Remember, the target here is a new release. I just want to
redesign the landing page to use the app. I do want to be able to use the home planner and cher and
whatever else got developed in this release as well somehow, so it should get deployed somehow
without cluttering the landing page. I think it would make sense to keep the old list of demo images
that used to be the landing page, but have the new landing page just link to it."

The two newer Fable agents stop and commit their notes; the Fable lead writes PLAN-RELEASE.md (three
Opus workstreams, files, steps, tests, done-when) and stops; three Opus 5.5 agents then execute it.
The new front page is the live landing; the old demo list stays as a static page it links to; every
image of the release keeps its address. Verified by about 06:00 to join the release's final round.
## Written, not yet built (21 December, 19:20; feature/landing, work/landing)

The machine is quiet until the release round ends, so this is source only: nothing is built or run.

- `landing` (demos/landing): cher, a bar of tabs and `home`, a screen of tiles in C on tina. A tile
  whose package the session lacks runs `amy install --progress` first (nena enables the modules the
  package needs) and shows the megabytes as they come, then runs its command: the terminal, Python
  and adele as windows of cher's on a workspace of their own; GridCraft, WordCraft, DeckCraft and
  PhotoCraft take the page (their winit platform holds the display's lease) until they quit.
  The base installs core, posix, amy, nena, cher-build, mojo-terminal and landing-home: 4.3 MiB of
  packs by the sketch's count, before home's own.
- What a tile fetches, by its INSTALL rows (round 21's catalog): Python 44.7 MiB (15.4 its own, 29
  the compiler pip builds with), GridCraft 25.7, WordCraft 42.8, DeckCraft 29.0, PhotoCraft 54.5
  (zenity's 3.7 in each), adele 0.2.
- `href@0` (host/href): page-only, a reserved origin of the HTTP broker as build@0's; the embedding
  lists the links (`boot()`'s `links`; the site's are site/links.json, the demo videos added by
  package-domain.mjs where the site has them). The image build ID's inputs are the seed and the
  process contracts (scripts/write-build-id.mjs): a manifest without either leaves it alone; to
  confirm with build:runtime once builds may run.
- whitney: its regular face falls back to the terminal's Iosevka Term (0.95 MiB, in every session
  with a display); the other faces were already read only when a glyph asked. The Nerd Font package
  (19.1 MiB) is no longer needed to start a whitney program.
- cher: `windows full` in its keys file opens each window as the screen under the bar, as a narrow
  screen already does.

Known before the first run: a Craft app on a phone has no way to quit (its close is Ctrl+Alt+W or
its menu); Ladybird's chrome names the Nerd Font for its icons; the site's root is still the menu
(the landing is /landing/).

## Read before the first run (21 December, 19:55; still unbuilt)

Found by reading the kernel and cher while the machine is quiet; each changes the first version:

- A lease passes only to a living descendant of its holder (host/display/kernel.c, host/input/kernel.c;
  a child whose shell ended has no parent). An application that draws the page itself must therefore
  descend from cher: `cher COMMAND` starts its command as its own child (text.c's manager_start), and
  the landing's ENTRY is `cher tabs & home`, with no shell or init script before it.
- touch@0's lease does not nest as the display's and input's do: while cher holds it, an
  application over cher gets no finger. A gap of the core's contract, written here and not
  changed. The landing's cher takes no fingers (`fingers off` in its keys): a finger is then input@0's
  pointer (a tap a click) for home and for the application alike. cher's finger panel is not there
  on the landing's phone; the bar's tabs, the tiles and the browser's Back are.
- cher on the GPU presents on gpu@0's one canvas, which a Craft app also presents on: the landing's
  cher draws on the CPU (~/.config/tina/device), through the display, whose lease the kernel covers.
  The start then waits for no adapter either.
- A Craft app had no way to quit on a phone: its winit platform now takes the browser's Back as its
  close (Ctrl+Alt+W's other spelling). The four apps and zenity rebuild for it (about 30 minutes
  each); until they do, the phone's GridCraft closes only by its menu.
- A covered cher that has something to show polls every millisecond (pace.mojo's flying present,
  never shown): home draws nothing while an application has the page, but the bar's clock does once
  a minute. To measure; the fix is cher's (the display's EAGAIN told apart from a busy frame).
- Ladybird's chrome and adele draw the Nerd Font's icons where the image has them, plain characters
  else; the landing has a Browser tile at a page about the system (demos/landing/tour.html).
- The domain's packaging (scripts/package-domain.mjs) makes the landing slopshare.dev's front page,
  with a line of ordinary links under it (videos, images, licences, changelog, the tribute), and
  moves the menu to images/. A checkout's root stays the menu: builds and tests load it.

## First version runs (21 December, 21:20; feature/landing 056e04562 and after, work/landing)

Built in work/landing on round 21's images (`DOLLY_BUILD_IMAGES=landing,adele npm run image`, 79 s:
cher-build, mojo-terminal, adele, landing-home, landing). The image: 4 packs, 3.79 MiB to fetch,
10.5 MiB in memory, 892 files. With display@0's terminal package (3.24 MiB) and the page's and
Workers' code and kernel (1.3 MiB as files; 0.43 gzipped by the sketch's count), a first visit
fetches 8.4 MiB of files before the first frame, counted at the test's server.

demos/landing/test/landing-browser.mjs passes in headless Chrome and Firefox, on a desktop's page
and a phone's (Pixel 7's; Firefox a touch context of its size), cher on the CPU there. From a local
server, so the times hold no network:

| | Chrome desktop | Chrome phone | Firefox desktop | Firefox phone |
| --- | --- | --- | --- | --- |
| first frame | 0.3 s | 0.3 s | 0.8 s | 0.8 s |
| home shown, keys and taps taken | 0.4 s | 0.5 s | 0.9 s | 0.9 s |
| Terminal tile to its window | 0.1 s | 0.1 s | 0.1 s | 0.1 s |
| Python tile to its prompt, fetched (51.8 MiB of files: 44.7 of packs, the catalog and 28 images' metadata) | 3.0 s | 3.1 s | 3.5 s | 3.6 s |
| Python again | at once, no pack | | | |

demos/landing/test/landing-gpu-browser.mjs, on a hardware adapter (DISPLAY :148, the lock held):
the Sheets tile fetches GridCraft and zenity (35.4 MiB of files, 25.7 of packs) and its sales
workbook is on the page 2.8 s later in Chrome (2.9 s on the phone's page, by a tap), 22.9 s in the
installed Firefox (12.7 s on its phone page; where those seconds go is not yet split); opened again
it is there in 0.3 s; Ctrl+Alt+W gives the page back to home in 0.2 s. The phone's case stops at
the close: the browser's Back needs the Craft apps rebuilt.

By arithmetic alone, the 8.4 MiB (about 7.5 on the site, its text files compressed) take 1.2 s at
50 Mbit/s and 6 s at 10 Mbit/s; Python's 44.7 MiB 7 s and 36 s.

Seen on the way:
- The page has a module's side a moment before the Worker has its own when nena enables it: a
  console asked for in between is never answered (the test asks again). Page-side, host/modules.mjs.
- An install fetches the catalog and the metadata of every image the package was built from, once
  a package (zenity's and gridcraft's each): 9.7 of GridCraft's 35.4 MiB of files, about 1 MiB
  compressed. The packages Worker could keep them for the page's life.
- Python's 44.7 MiB are 15.4 of Python and 29.2 of cc and make, which its recipe installs for pip.
- A window a tile opens goes to its workspace by cher's `place` as a command, so a visitor who went
  elsewhere while it started still finds it there (the test goes home at once to show it).

Not yet: the Craft apps and the other whitney programs rebuilt (enya, imgui-whitney, Ladybird's
frontend, cher's images; their pins are stale in this tree), Ladybird's tile and the page about the
system tried, WebKit as an iPhone, each test ten times, the domain's front page in a packaged site.

## Firefox's ten seconds (21 December, 21:45; the machine quiet again for round 21g, so untried since)

GridCraft's first open in the installed Firefox (162, a window on :148) was 22.9 s and 12.7 s
against Chrome's 2.8 s. Split:
- Not ours to fetch, unpack or check: a 16.5 MiB pack (60 MiB unpacked) in a Worker of that Firefox
  is fetched in 50 ms, gunzipped in 85 ms (in 16 KiB pieces too), hashed in 35 ms (WebCrypto) or
  165 ms (page/sha256.mjs), written to and read from origin-private storage in 15 and 7 ms: as in
  headless Firefox 155 and Chrome 156.
- Not the hand-over: packages@0 gave gridcraft's 89 MiB snapshot in 87 chunks in 0.63 s, zenity's
  17 MiB in 0.11 s, in slow runs and fast ones alike.
- Not GridCraft's start or the GPU: from its tile's "open" to its first frames 0.35 s.
- Of 20 runs, 12 took 2.8 to 2.9 s and 8 took 12.8 to 23 s: each slow one had one or two gaps of
  10.0 s in which no timer fired on the page's main thread nor in the runtime Worker (a 100 ms
  interval on each), and nothing of the session moved. Firefox's timer prefs
  (dom.timeout.defer_during_load, budget and background throttling) changed nothing.
- The gaps came only where the test waited by taking a Playwright screenshot every 50 ms (the
  sheet "light"); the Python flow, which waits by reading files, had none after its start, and the
  round's own GridCraft test in that Firefox shows it in 1.7 to 1.8 s every time. So the likely
  cause is the test's: Playwright's screenshot holding that Firefox's page still for ten seconds
  now and then. The tests now wait on the display's own frame (`__dolly.frame()`) and gpu@0's
  status, and take one screenshot once the application draws. To confirm when browsers may run.
- Tried and taken back, as it did not move the number: host services run when a call is deferred,
  and packages@0 waking deferred calls after each chunk (the supervisor's 16 ms tick is what a
  package's request and each chunk wait for; where timers stop, so does an install).

For the merge: docs/host-modules.md and docs/browser-boundary.md are SOURCE files of the dolly-docs
image (Dollyfile-dolly-docs), so their rows for href@0 rebuild that image.

href's manifest and the image build ID (21:50): everything scripts/build.sh takes from the manifests
(scripts/host-modules.mjs: contracts, process, headers, kernel, client, fixtures, packaged,
kernel-modules, the two export lists) is byte for byte the same in this tree and on main
(sha256 0a527634… of the ten listings), and generate-abi-constants writes no abi.mjs for a module
without constants. Only dist/dolly-abi.json names the module, and it is no input of the image
build ID (scripts/write-build-id.mjs). build:runtime itself is to run once the machine is free.

## Planner from here (21 December, 22:25)

The owner, about 22:00 and 22:40: he likes the draft; wants it maxed by morning for the release;
all apps with a minimal title bar side by side; nothing worked on his iPhone; the phone's scroll
must feel right; a swipe between apps that follows the finger; the app list the X desktop's; the
old list of images kept as its own page the landing links to; Fable plans, three Opus agents
execute. The plan is PLAN-RELEASE.md beside this file. Source written for it and not built:
home's app list with icons, the page that scrolls by rows, cherctl.c and scroll.c (the other two
streams' files), the landing's keys in a file, cher idle while covered, the tests on page state.
The helper scripts of this session are in work/landing-tools (not in the repository).

## Stream A: the app list, the iPhone, the site (21 to 22 December, night)

Written while the machine was quiet (22:20 to 00:30), checked with `gcc -fsyntax-only` only:
- A tile that fails says why on its status line and in `/tmp/landing/home` (after a tab): amy's
  last line where an install fails, else the program's own last line (`/tmp/landing/log/PACKAGE`,
  its output) where it ends with an error; a kill or a visitor's close is no failure.
- A window tile's program gets `DOLLY_WINDOWS=/dev/win`: SDL's driver (Xsdl, ClassiCube, Seven
  Kingdoms) opens a window of cher's only where that is set, and the landing starts cher with no
  shell that sets it. A page tile's program gets none.
- home reads `/proc/memory` once a second, not every turn of its loop (a scroll's turns waited on it).
- `run x`: the server's start is bounded, xdotool sizes the client in the background, and a window
  closed (the server gone) is no error of the client's.
- `landing` in `config/domain-pages-images.txt`; every package a tile installs is already in that
  list's closure (computed from the round's `dolly-images.json`).
- `demos/landing/test/apps-measure.mjs`: the per-app table (step 4).

Found by reading: a Godot game that takes the page has no way back to home, on a phone or a PC:
Godot's Dolly platform asks to close only for an X window's close
(`demos/godot/platform/display_server_dolly.cpp`), only the Craft apps take Ctrl+Alt+W and the
browser's Back (winit), and while a program holds the input lease cher hears nothing. Fixing it is
Godot's platform's (Ctrl+Alt+W and BrowserBack as a close request, as winit's; every Godot image
rebuilds) or a lease the page can take back (core): not tonight.

### Built (22 December, 00:00 to 01:20; the host under the catalog's rebuild, load 3 to 6)

`DOLLY_BUILD_IMAGES=landing,adele npm run image` in work/landing: 102 s, home.c and ui.c compiled
as written; the `COPY` row of the keys works. Fixed on the way: every tile of amy's list was dropped
(a list read as if each name were already there); a failed install showed amy's last line, a
package it did install (its output comes as it exits, after its errors): it now shows amy's first
error. The landing's build now installs cher-build with cher's "covered" change: the build reused
the artifact another tree built from the same sources and re-pinned it (and cher's other recipes,
B's files, left uncommitted here).

Tests: `landing-browser.mjs` passes in Chrome and Firefox, desktop and phone (Python fetched and
open 3.9 to 5.0 s, 51.8 MiB; first frame 0.4 s Chrome, 0.9 s Firefox; load about 3.5). It had
tapped beside the tiles on a phone: /tmp/landing/home gives a tile's place in home's window, which
is under cher's bar (44 CSS pixels on a phone, 30 on a desktop); the test now adds the bar, and
reads the frame's box again before each tap (the page's bar of keys comes with the first finger).

### The iPhone (22 December, 00:00 to 01:10)

WebKit as an iPhone (test/browser.mjs's `webkit`: iPhone 13's context, the 16 GiB room for shared
memory of `test/fixtures/ios-cage.js`), on the image as built at 056e04562 and on today's:
- Taps reach home (a trusted touchscreen tap); Python opened in 11.9 s in the first runs, and the
  memory then: kernel 338 MB used of 4 GiB, 4.8 GB of the 16.9 GB room reserved, Python 286 MB of
  its 512 MiB. A smaller JIT pool (`JSC_jitMemoryReservationSize`, 128 and 512 MiB, iOS has 512) is
  not the cause: one run of each passed.
- But it fails often, only with the iPhone's room: of 19 runs with it, 4 stopped at boot
  ("FATAL The object is in an invalid state."), 7 installs ended with `amy: python: I/O error` or
  `amy: cc: I/O error`, 1 hung with Python never open; 7 passed. Without the room (WebKit's own 64
  GiB) 2 of 2 passed, and Chrome and Firefox never failed so. A 2 GiB kernel in place of 4
  (`scarceMemory`, tried and put back) changed nothing: 3 of 3 failed.
- The I/O error is packages@0's for any error of its Worker: logged there, it was thrown in a
  native TransformStream's transform (`transformStreamDefaultControllerPerformTransform`), which in
  `page/packaged-snapshot.mjs`'s chain is the browser's DecompressionStream or the pack store's
  pass-through: an allocation refused under the room, by the likeliest reading. Not the landing's;
  the page's and packages@0's (perimeter code), so written here, not changed tonight. What would
  tell: the error's own message (`host/packages/worker.mjs` posts only `error.message`, which was
  empty here), and the same with `test/fixtures/ios-cage.js` on a page of the default image.
- This matches the owner's "I can load the page ... but the apps don't work": the landing's own
  packs come at boot; every tile's install goes through the path that fails.
- Passed to stream C (branch fix/ios-install) by the coordinator, 01:15.

### Every tile, opened (22 December, 00:30 to 01:45)

`demos/landing/test/apps-measure.mjs` in Chrome with the GPU's adapter (DISPLAY :148): a page of
its own for each tile, a click on a 1600x900 page and a finger's tap on Pixel 7's; the seconds from
the press until the tile shows (a new window of cher's, gpu@0's first frame, or the display's frames
where a program draws the page on the CPU) with what came from the server meanwhile, its programs
ended, pressed again. In brackets the host's 1-minute load (16 cores), high all night under the
catalog's rebuild: every time here is a bound, not the rule (Python opened in 3.3 to 4.5 s at load 5,
7.8 s at 25). Phone rows of the X tiles are from before their screen was put in the window's pixels.

| Tile | Runs as | PC | Phone | 1st open PC s, MiB (load) | 2nd PC | 1st open phone | 2nd phone | Shown as |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Terminal | terminal | yes | yes | 0.4, 0.0 MiB (20.1) | 0.4 (21.6) | 0.3, 0.0 MiB (5.7) | 0.3 (5.7) | window "terminal" |
| Files | native | yes | yes | 0.8, 5.2 MiB (21.4) | 0.3 (21.4) | 0.5, 5.2 MiB (5.5) | 0.2 (5.5) | window "adele" |
| Pi | terminal | yes | yes | 8.8, 57.8 MiB (22.2) | 0.4 (22.2) | 5.1, 57.8 MiB (5.5) | 0.3 (5.5) | window "terminal" |
| Codex | terminal | yes | yes | 8.5, 58.3 MiB (24.3) | 0.3 (24.3) | 4.8, 58.3 MiB (5.6) | 0.3 (5.8) | window "terminal" |
| Pi Desktop | terminal | yes | yes | 9.4, 68.1 MiB (25.3) | 0.4 (25.1) | 5.4, 68.1 MiB (6.2) | 0.3 (6.2) | window "terminal" |
| ClassiCube | native | yes | yes | 1.0, 4.3 MiB (25.6) | 0.4 (25.6) | 0.5, 4.3 MiB (6.2) | 0.3 (6.0) | window "ClassiCube 1.4.0 (Singleplayer)" |
| Seven Kingdoms | native | yes | yes | 5.0, 49.9 MiB (25.7) | 0.4 (25.7) | 2.6, 49.9 MiB (5.9) | 0.3 (5.9) | window "Seven Kingdoms" |
| Lantern Drift | page | yes | yes | 8.4, 22.6 MiB (25.1) | 1.4 (23.8) | 10.6, 22.6 MiB (6.3) | 4.6 (6.7) | gpu@0 |
| Xonotic | page | not measured | not measured |  |  |  |  |  |
| 0 A.D. | page | not measured | not measured |  |  |  |  |  |
| Voxel Flyover | page | yes | yes | 11.3, 24.5 MiB (24.2) | 1.5 (25.0) | 16.6, 24.5 MiB (8.1) | 7.7 (9.8) | gpu@0 |
| Truck Town | page | yes | yes | 11.7, 30.4 MiB (26.2) | 1.2 (27.1) | 9.8, 30.4 MiB (9.5) | 4.6 (8.7) | gpu@0 |
| Dodge the Creeps | page | yes | yes | 7.6, 24.1 MiB (26.6) | 3.3 (26.2) | 6.5, 24.1 MiB (18.6) | 4.1 (18.5) | display@0 |
| Airtime: Foundry | page | yes | yes | 12.1, 22.6 MiB (28.1) | 1.7 (28.0) | 11.9, 22.6 MiB (16.8) | 3.2 (16.3) | gpu@0 |
| Ladybird | native | yes | yes | 8.5, 78.8 MiB (27.8) | 0.6 (27.8) | 6.3, 78.8 MiB (15.5) | 0.4 (15.5) | window "Ladybird" |
| NetSurf | X | yes | yes | 6.2, 45.8 MiB (27.0) | 0.7 (27.0) | 7.4, 45.8 MiB (18.4) | 0.7 (19.0) | window "Xsdl" |
| Neovim | terminal | yes | yes | 2.5, 11.0 MiB (25.5) | 0.4 (25.5) | 2.9, 11.0 MiB (16.0) | 0.4 (16.4) | window "terminal" |
| Emacs | X | yes | yes | 11.4, 113.3 MiB (24.8) | 1.0 (24.8) | 13.9, 113.3 MiB (20.8) | 1.2 (20.8) | window "Xsdl" |
| Mousepad | X | yes | yes | 5.7, 45.5 MiB (24.4) | 1.0 (25.1) | 8.0, 45.5 MiB (20.5) | 0.9 (20.5) | window "Xsdl" |
| Geany | X | yes | yes | 7.0, 46.3 MiB (25.9) | 1.1 (25.2) | 7.9, 46.3 MiB (23.8) | 1.2 (23.8) | window "Xsdl" |
| tmux | terminal | yes | yes | 0.9, 3.2 MiB (25.2) | 0.4 (25.0) | 2.7, 3.2 MiB (23.4) | 0.5 (23.3) | window "terminal" |
| Python | terminal | yes | yes | 7.8, 51.8 MiB (24.9) | 0.4 (24.9) | 7.8, 51.8 MiB (24.6) | 0.5 (24.7) | window "terminal" |
| Cyndi | native | yes | yes | 17.8, 145.7 MiB (25.8) | 0.3 (25.8) | 16.5, 145.7 MiB (24.7) | 0.4 (24.7) | window "Cyndi" |
| Go | terminal | yes | yes | 14.3, 75.0 MiB (26.3) | 0.4 (26.2) | 12.8, 75.0 MiB (24.0) | 0.4 (24.0) | window "terminal" |
| Mojo | terminal | yes | yes | 7.4, 57.6 MiB (25.9) | 0.4 (25.9) | 7.6, 57.6 MiB (23.9) | 0.3 (24.3) | window "terminal" |
| Rust | terminal | yes | yes | 11.5, 96.2 MiB (27.4) | 0.4 (26.8) | 10.3, 96.2 MiB (22.4) | 0.3 (21.4) | window "terminal" |
| Zig | terminal | yes | yes | 29.4, 120.9 MiB (27.4) | 0.4 (27.4) | 26.6, 120.9 MiB (19.3) | 0.4 (18.6) | window "terminal" |
| Lean | terminal | not measured |  |  |  |  |  |  |
| OCaml | terminal | yes | yes | 7.8, 66.1 MiB (25.4) | 0.4 (24.9) | 7.7, 66.1 MiB (18.8) | 0.3 (18.8) | window "terminal" |
| Godot | page | yes | yes | 15.2, 61.7 MiB (25.1) | 2.6 (25.1) | 16.6, 61.7 MiB (27.7) | 2.6 (27.6) | gpu@0 |
| Blender | page | yes | yes | 17.2, 134.7 MiB (24.7) | 1.3 (25.6) | 26.1, 134.7 MiB (16.5) | 5.8 (16.0) | gpu@0 |
| PhotoCraft | page | yes | yes | 9.0, 64.2 MiB (25.1) | 0.6 (25.1) | 9.8, 64.2 MiB (16.7) | 1.7 (16.9) | gpu@0 |
| mtPaint | X | yes | yes | 6.3, 45.3 MiB (24.1) | 0.8 (23.1) | 7.3, 45.3 MiB (18.8) | 0.8 (18.8) | window "Xsdl" |
| GPicView | X | yes | yes | 6.3, 44.9 MiB (22.6) | 0.6 (22.6) | 8.2, 44.9 MiB (18.2) | 0.6 (18.2) | window "Xsdl" |
| GridCraft | page | yes | yes | 7.5, 35.4 MiB (22.5) | 0.5 (22.5) | 8.1, 35.4 MiB (18.8) | 0.5 (17.9) | gpu@0 |
| WordCraft | page | yes | yes | 8.7, 52.4 MiB (23.0) | 0.4 (23.2) | 9.4, 52.4 MiB (17.1) | 0.4 (16.3) | gpu@0 |
| DeckCraft | page | yes | yes | 7.5, 38.6 MiB (24.3) | 0.5 (24.3) | 8.3, 38.6 MiB (15.3) | 0.5 (15.3) | gpu@0 |
| Evince | X | yes | yes | 8.8, 52.9 MiB (23.6) | 1.0 (23.4) | 8.6, 52.9 MiB (14.8) | 0.9 (14.3) | window "Xsdl" |
| Galculator | X | yes | yes | 8.3, 45.0 MiB (25.3) | 0.8 (25.6) | 8.7, 45.0 MiB (15.0) | 0.7 (15.0) | window "Xsdl" |
| System Monitor | native | yes | yes | 3.0, 8.1 MiB (25.4) | 0.3 (25.4) | 5.5, 8.1 MiB (14.4) | 0.4 (14.4) | window "System Monitor" |
| Donna | X | yes, seen (no name or class for xdotool) | yes, seen | 3.8, 50.8 MiB (about 6; first pass) | 0.1 | not timed | not timed | window "Xsdl" |
| PCManFM | X | yes | yes | 7.1, 45.2 MiB (21.7) | 0.8 (21.7) | 10.5, 45.2 MiB (17.1) | 0.9 (17.1) | window "Xsdl" |

What the table showed, and what changed for it:
- All 39 measured tiles of the 42 open on both (Xonotic 900 MiB, 0 A.D. 1.8 GiB and Lean 768 MiB
  not fetched for it; their tiles stay). Second opens are 0.2 to 1.7 s for everything but the Godot games
  (2.5 to 8 s: Godot's own start).
- Ladybird failed ("Could not load font file!": the frontend in the catalog has no fallback for the
  Nerd Font yet): its tile now installs whitney-fonts too, 66 MiB in place of 47, until the morning
  round rebuilds ladybird-whitney with Chrome.cpp's fallback.
- X clients stayed at their own size (xdotool searched by an empty name): now by class, every
  window of the client, to the X screen; that screen is two thirds of a wide screen (B's framed
  window) or the whole of a phone's, in the window's pixels, with `GDK_SCALE` the screen's whole
  scale (on a phone the GTK apps had filled a third of the window). Checked after: Mousepad on the
  phone fills the screen under the bar at GTK's scale 3, open in 9.3 s (load 38), again in 1.2 s.
- Godot's editor (its Project Manager, Forward+ on gpu@0) draws only when something changes: 2
  frames, which the measurement first did not count. Dodge the Creeps draws on display@0 (the CPU),
  not gpu@0; its frame rate is not measured.
- Donna (Dolly in Dolly) shows in its X window in about 4 s (seen on a screenshot, desktop); its
  window has neither a name nor a class, so xdotool never finds it: the measurement says "partly",
  and the sizer cannot size it (it fills the screen itself).
- A Godot game that takes the page has no way back to home (above); the Craft apps close by
  Ctrl+Alt+W, and by the browser's Back once rebuilt (the morning round).
- GridCraft as an X client in a cher window (`run x gridcraft`, `work/landing-tools/craft-x.mjs`),
  twice at load 27: GridCraft ran and Xsdl's window was there, but no window of GridCraft's was
  mapped in 60 to 120 s. Not pursued tonight: the Craft apps stay page programs (no title bar; they
  close by Ctrl+Alt+W, and by Back once rebuilt).

### Merged and tested ten times (22 December, 01:00 to 02:10)

Merged into feature/landing: stream C's scroll (f4db07057, its home/ui side 14f61083b, the spring
fix c8383b801) and stream B's windows (5f287e914); the landing rebuilt on them (cher-build and
mojo-terminal from the merged sources), pins in 2f04601b0; dolly-docs rebuilt for href@0's rows
(5571b6dd6). The image the runs below used is 2f04601b0's.

| Test | Runs | Result |
| --- | --- | --- |
| `demos/landing/test/landing-browser.mjs` (and `landing.mjs`, its helpers) | 10 alone, each Chrome and Firefox, desktop and phone | 10 of 10 |
| `demos/landing/test/landing-gpu-browser.mjs`, desktop case | 10 alone, Chrome on :148 and the installed Firefox | 10 of 10 |
| `demos/landing/test/landing-gpu-browser.mjs`, phone case | not run | its close is the browser's Back, which needs the Craft apps rebuilt (the morning round) |
| `demos/landing/test/front-browser.mjs` | 10 alone, Chrome and Firefox | 10 of 10 |
| `scroll-browser.mjs` (C's), `windows-browser.mjs` (B's) | once each after each merge, both browsers | pass (C's Firefox failure at the first merge was a bug of home.c's, fixed in c8383b801); their 10x are B's and C's |
| `test/site-release.test.mjs`, `browser-apis`, `host-modules`, `npm run test:source` | once | 493 of 493 (after dolly-abi.json from `scripts/abi-data.mjs` and the dolly-docs rebuild) |
| `demos/landing/test/apps-measure.mjs` | the table above | a measurement, not a test |

The numbers of those ten runs (min, median, max; the host's load 19 to 38 all along, the catalog's
rebuild beside it, so bounds; at load 3 to 5 at 00:30 the same were first frame 0.4 s in Chrome and
0.9 s in Firefox, Python 3.3 to 4.5 s):

| | first frame | home shown | Python tile to its prompt (fetched, 51.8 MiB) | Python answered |
| --- | --- | --- | --- | --- |
| Chrome, desktop | 0.7, 0.9, 1.0 s | 0.8, 1.0, 1.2 s | 5.3, 6.0, 6.4 s | 1.8 s |
| Chrome, phone | 0.6, 0.8, 0.9 s | 0.8, 1.0, 1.2 s | 5.0, 6.1, 6.7 s | 1.8 s |
| Firefox, desktop | 1.6, 2.0, 2.4 s | 1.8, 2.2, 2.6 s | 8.0, 9.5, 11.3 s | 1.7 s |
| Firefox, phone | 1.8, 2.0, 2.3 s | 1.9, 2.2, 2.4 s | 9.0, 9.3, 17.9 s | 1.6 s |

GridCraft's tile to its sheet on gpu@0 (35.4 MiB fetched), the GPU test's ten runs: 6.1 to 7.9 s in
Chrome, 6.6 to 8.5 s in the installed Firefox; the 10-second stalls of Firefox seen at 21:45 are
gone with the test's waits on page state, which confirms they were the test's screenshots.

The image build ID's inputs (`imageBuildInputs` of scripts/write-build-id.mjs) are the same list in
this tree and in the round's: href@0 adds none. `npm run build:runtime` was not run: the round's
tree was being rebuilt on a new kernel, so its build ID is no comparison tonight.

Left for after the release (besides the plan's list):
- The iPhone's failures in WebKit's 16 GiB room (above; with stream C).
- The Craft apps' Back (built in the morning round) and the GPU test's phone case with it.
- A Godot game has no way back to home (its platform's close request, or a lease the page takes back).
- An X tile's window is titled "Xsdl" (its tab has the tile's name); Donna's X window has no name
  or class, so it is not sized.
- GridCraft as an X client in cher never mapped its window.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
