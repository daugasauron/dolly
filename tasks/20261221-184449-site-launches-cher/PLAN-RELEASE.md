# The landing for the release: tonight's execution plan

Written 21 December 2026, 22:20, by the planner (Fable), for three executors (Opus 5.5) working in
parallel until 06:00. Read this file whole, then `TASK.md` beside it (what was built and measured),
then your stream's notes file. AGENTS.md at the repository's root is the charter.

## The target

- The site's front page is the live landing: the `landing` image, cher with a screen of tiles.
- The old front page (the menu of images) stays, as its own static page at `images/`, and the
  landing links to it. Every image of the release keeps its own address (`home-planner/`,
  `cher/`, `cher-phone/`, `desktop/`, and the rest): nothing is added to the landing for them.
- The landing joins the release's final core round tomorrow only if it is verified by 06:00:
  built from a clean tree, its tests passing 10 times each, its numbers in TASK.md.
- The owner's words to hold on to: snappy and smooth is the most important thing; nothing worked
  on his iPhone; scrolling on the phone must feel right; apps should show side by side with a
  minimal title bar (minimize, window, fullscreen); the app list is the X desktop's
  (amy-categories), on PC and phone; a swipe moves between open apps and follows the finger.

## Where things stand (feature/landing at 316f711ee, work/landing)

Built and measured at 056e04562 (TASK.md, "First version runs"): the landing boots in headless
Chrome and Firefox, desktop and phone; 8.4 MiB of files before the first frame (packs 3.79,
display@0's terminal 3.24, code 1.3); first frame 0.3 s (Chrome) and 0.8 s (Firefox) from a
local server; Python fetched and at its prompt in 3.0 to 3.6 s; GridCraft on a real GPU in
2.8 s; opened again in 0.3 s.

Written since, NOT built and NOT run (the machine was quiet). Expect compile errors and fix them:
- `demos/landing/home.c` rewritten: the tiles are amy's categories
  (`/usr/share/amy-categories/categories`, after the landing's own `/usr/share/landing/first`),
  with icons (PNG by stb_image, SVG by nanosvg, read one a loop turn after the first frame); how
  each runs on cher is `/usr/share/landing/apps` (in `Dollyfile-landing-home`): the terminal
  running a program (`run term CMD`), a native window, an X server in a cher window (`run x CMD`:
  Xsdl plus xdotool to size the client), or a program that takes the page. A letter key jumps to
  the next tile beginning with it; Enter opens.
- `demos/landing/ui.c`: the page is drawn once at its whole height; a scroll writes other rows.
- `demos/landing/cherctl.c`, `cherctl.h`: everything the landing asks of cher (stream B's).
- `demos/landing/scroll.c`, `scroll.h`: what a held pointer does to the page's top (stream C's);
  today it follows the pointer and stops. home shows one scroll per FRAME of cher's.
- `demos/landing/keys`: cher's keys for the landing, copied into the image by a `COPY` row of
  `Dollyfile-landing` (untried: if the engine refuses `COPY` there, put the keys back inline).
- cher: `cher COMMAND`, `windows full`, `fingers off`, `place` as a command, and no drawing while
  covered (`covered` in cher.mojo; only `cher COMMAND`, `windows full`, `fingers off`, `place` are
  built; the covered change is not).
- Craft apps close on the browser's Back (`demos/craft/platform/winit/event_loop.rs`): not built.
- Ladybird's chrome and adele use plain characters where the Nerd Font is absent: not built.
- The tests wait on `__dolly.frame()` and gpu@0's status, not on screenshots; `landing-browser.mjs`
  runs on `browserTest` (so `webkit` works); `front-browser.mjs` is new. None was run after these
  edits.
- `dist/dolly-runtime-worker.mjs` in work/landing is stale (an experiment, reverted in source):
  the first command of stream A rebundles it.
- Pins are stale for: whitney, enya, imgui-whitney, ladybird-whitney, cher, cher-cpu, cher-phone,
  cher-session, terminal, zenity, gridcraft, wordcraft, deckcraft, photocraft, gridcraft-sales,
  wordcraft-handbook, deckcraft-aurora, photocraft-photos, dolly-docs.

Known facts that cost time to find:
- A lease (display, input) passes only to a living descendant of its holder. home is cher's child
  (`ENTRY /bin/foreground /usr/bin/cher tabs & home`), so what home starts may take the page.
- touch@0's lease does not nest. The landing's cher takes no fingers (`fingers off`): a finger is
  input@0's pointer. The core batch tomorrow fixes the lease; tonight nobody changes it.
- The landing's cher draws on the CPU (`~/.config/tina/device` holds `cpu`): gpu@0's canvas is then
  only an application's.
- Playwright screenshots taken in a loop held the installed Firefox's page still for 10 s at a
  time. Wait on page state; take one screenshot when needed.
- nena enables a module's page side a moment before its Worker side: the first `openConsole`
  after `nena enable console` may never answer. `arrive()` in the tests asks again.
- A window's title and size: `cat /dev/win/*/ctl` prints `ID W H FILL CURSOR SURFACE TITLE`.
- A test gets a shell by typing `nena enable console` in the landing's terminal, then
  `__dolly.openConsole` (`shell()` in `demos/landing/test/landing.mjs`).

## What ships, what waits

Ships, if verified by 06:00:
1. `href@0` (page-only; no kernel side) with `boot()`'s `links`, `site/links.json`, the review-map
   row. It changes nothing the runtime build reads from the manifests (TASK.md has the comparison).
2. The `landing` and `landing-home` images with the app list, and their three tests.
3. The domain's packaging: the landing at the root, the menu at `images/`, a line of static links
   under the landing (`scripts/package-domain.mjs`, tested by `test/site-release.test.mjs` and
   `demos/landing/test/front-browser.mjs`).
4. cher: `cher COMMAND`, `windows full`, `fingers off`, `place`, idle while covered; and from
   stream B the title bar and the swipe, only if their tests pass.
5. whitney's font fallback (no 19 MiB Nerd Font needed), adele's and Ladybird's plain icons.
6. Craft apps closing on Back, with their five rebuilt packages and four applications.
7. Stream C's scroll with momentum, and any page-side frame-path gain that is measured.

Waits for after the release (write in TASK.md, do not start):
- touch@0's lease over cher, and then `fingers off` removed (tomorrow's core batch).
- Craft apps and Godot as true cher windows without an X server (a winit backend on aretha with
  the surface imported): tonight they are page programs, or X clients where that measures well.
- display@0's terminal package fetched lazily (2.2 MiB of fallback fonts in the first 8.4 MiB).
- Python without the compiler (29 of its 45 MiB).
- The packages Worker keeping the catalog between two packages of one install.

## The three streams

No two streams edit the same file. If you need a change in another stream's file, write the exact
change in your notes file and tell the coordinator; do not make it.

| | A: app and site | B: cher's windows | C: smooth |
| --- | --- | --- | --- |
| Tree, branch | work/landing, feature/landing | work/landing-cher, feature/landing-cher | work/landing-smooth, feature/landing-smooth |
| GPU display, lock | :148, work/gpu.lock | :149, work/gpu-149.lock | :150, work/gpu-150.lock |
| Notes | TASK.md | notes-cher.md | notes-smooth.md |
| Files | `demos/landing/home.c`, `ui.c`, `ui.h`, `href.c`, `tour.html`, both `Dollyfile-landing*`, `prepare-sources.sh`, `README.md`, `test/landing*.mjs`, `test/front-browser.mjs`; `host/href/`; `page/browser.mjs`; `site/`; `scripts/`; `terminal.html`; `config/domain-pages-images.txt`; `docs/`; `demos/craft/`, `demos/whitney/`, `demos/adele/`, `demos/ladybird/`, `demos/mojo-terminal/`; every other demo's recipe pins | `demos/cher/**`, `demos/landing/cherctl.c`, `cherctl.h`, `tabs.c`, `keys`, a new `demos/landing/test/windows-browser.mjs` | `demos/landing/scroll.c`, `scroll.h`, `host/display/display.mjs`, `host/input/input.mjs`, a new `demos/landing/test/scroll-browser.mjs` |

B and C start by merging feature/landing (316f711ee or later) into their branch, so that all
three share the scaffolding. `npm run image` rewrites recipe pins in many files: B and C commit
only the pins of the images they rebuilt for their own files' sake and leave the rest to A
(`git checkout -- FILE` for the others before committing); A re-pins everything at the end.

### Stream A: the app list on cher, the iPhone, the site, the rebuilds (lead)

In order:
1. At 00:30 (machine free): `bash work/landing-tools/after-quiet.sh` (rebundles the Worker, links
   the snapshots the rebuilds read). Then, before anything is rebuilt, the iPhone run on the image
   as it is built now, since "nothing works on the iPhone" is the owner's first complaint:
   `PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=1 node demos/landing/test/landing-browser.mjs webkit > build/webkit.log 2>&1`.
   The test at HEAD expects the new tiles; for this one run check out the tests of 056e04562 into
   a scratch directory, or drive it with `work/landing-tools/probe.mjs` adapted to `webkit`.
   Record where it stops: the page's boot log, the tile's status text, `/proc/memory`. Suspects, in
   order: a threaded program's 512 MiB ceiling and the 16 GiB cage (Python and every Craft app are
   threaded); `amy install` under a 4 GiB kernel (the snapshot is held twice while it installs);
   origin-private storage without `createWritable` (pack-store.mjs falls back, check it does);
   a finger as the pointer with no touch lease on WebKit (does a tap reach home at all: the
   selected tile's border must move). Fix what is the landing's or the page's; write what is the
   core's in TASK.md. The owner's real phone reaches work/landing live at
   `https://192.168.1.157:9445/landing/`; you cannot drive it. Make a failure readable on the
   screen: a tile that fails must say why in its status line (it shows amy's last line today).
2. Build: `DOLLY_BUILD_IMAGES=landing,adele npm run image` in a unit (below). Fix compile errors
   in home.c and ui.c. Check with `work/landing-tools/probe.mjs chromium desktop /tmp/x wait:2000 shot`
   and read the PNG: every group, icons, no overlap, phone and desktop.
3. Update and pass `landing-browser.mjs` in chromium and firefox (desktop and phone cases).
4. The per-app table. Write `demos/landing/test/apps-measure.mjs` (not a pass/fail test: a
   measuring script, printed as a Markdown table into TASK.md). For every tile: open it by a click
   (desktop) and a tap (phone) on the GPU display (Craft, Godot and Blender need the adapter), wait
   for its window (`/tmp/cher/state` gains its workspace and `/dev/win/*/ctl` its title) or its
   first gpu@0 frame, time it, close it, open it again, time it. Columns: opens on PC, opens on
   phone, first open (s, MiB), second open (s), how it runs (terminal, native, X, page). For each
   tile that does not open, fix its line in `/usr/share/landing/apps`: the window titles there are
   guesses (`ClassiCube`, `Seven`, `System`, `cyndi`, `Xsdl`); read the real ones from
   `/dev/win/*/ctl`. Skip the first fetch of Xonotic (900 MiB), 0 A.D. (1.8 GiB) and Lean
   (768 MiB): list them as not measured, and keep their tiles.
   Decide by measurement, for GridCraft first: page program, or `run x gridcraft FILE` (an X
   client, so a cher window with B's title bar; its frames are read back, so it may be slow). Use
   the X path for the Craft apps only if a typed character shows within 100 ms and scrolling holds
   30 frames a second in Chrome on the GPU display; otherwise they stay page programs.
5. In a second tree for long builds, so that tests keep running in work/landing: create
   `work/landing-build` on branch `feature/landing-build` from feature/landing
   (`bash /home/daug/dev/dolly/work/setup-from.sh landing-build feature/landing-build feature/landing /home/daug/dev/dolly/work/landing --emcc`; read the script first,
   then copy `work/landing/build` without its logs). There, one unit at a time:
   `DOLLY_IMAGE_JOBS=2 DOLLY_BUILD_IMAGES=gridcraft-sales,wordcraft-handbook,deckcraft-aurora,photocraft-photos npm run image`
   (about 30 minutes an app; needs `build/*-sources`, which staging makes again from `.cache`),
   then `cher,cher-cpu,cher-phone,terminal,enya,imgui-whitney,ladybird-whitney,dolly-docs`. Commit
   the pins there; hard-link the new `dist/*.snapshot`, their JSON and packs into work/landing;
   merge the branch into feature/landing. Start the Craft build first: it is the longest.
6. `config/domain-pages-images.txt`: add `landing`, and every package a tile installs that is not
   already in the list's closure (compute it from `dist/dolly-images.json`: an image's `artifacts`
   are its closure's edges; `work/landing-tools/closure.py` has the functions).
7. `front-browser.mjs` passing; `node --test test/site-release.test.mjs test/browser-apis.test.mjs
   test/host-modules.test.mjs`; `npm run test:source`.
8. When the coordinator says B or C is merged: rebuild `landing`, rerun the tests, measure again.
9. From 05:00: a clean rebuild of `landing,adele` on the merged branch; each of
   `landing-browser.mjs`, `front-browser.mjs` (both browsers) and `landing-gpu-browser.mjs` (both,
   on :148 under the lock) 10 times alone; the first-frame, Python and GridCraft numbers into
   TASK.md; `npm run build:runtime` once to print the image inputs and compare with main's
   (`dist/dolly-build-id.json` before and after must be equal).
10. At 06:00 report to the coordinator (25 lines at most): the per-app table, the iPhone status,
    the numbers, what is left.

Done when: steps 2 to 7 and 9 are green and written in TASK.md.

### Stream B: cher's title bar, windowed apps, the phone's swipe

Your design is in notes-cher.md ("Title bar: decided", "Swipe: decided"). Changes to it:
- You own `demos/landing/cherctl.c`, `cherctl.h`, `tabs.c` and `keys`. home.c calls only
  `cher_window_open(title, name)`, `cher_window_show(window)`, `cher_window_closed(window)`
  (cherctl.h): keep those three signatures, change what they do. On a wide screen a tile's window
  opens framed over home on home's workspace and the handle is cher's window ID; on a narrow
  screen it is a workspace each, full, as now. tabs.c becomes a tab a window from the state lines
  you add (`window ID WORKSPACE FLAGS TITLE`). Do not edit home.c, ui.c or the landing's tests.
- Decorations in CSS pixels by the screen's scale; the three controls and close; flat, square,
  the terminal's palette; nothing on Escape, F11, Ctrl+Alt+Fn or Super.
- A page program (a Craft app today) covers cher and shows no title bar: that is known and stays.

In order:
1. Until 00:30, write code only. Use `demos/cher/test/cher-desk.mojo` natively where a native
   Mojo is at hand for compile errors (see notes-cher.md); do not build images.
2. Title bar and controls in desk.mojo with the scale; `windows framed`, `desktop TITLE`; state
   lines; commands `window ID`, `desktop`, `minimize`, `maximize`. Extend `cher-desk.mojo`.
3. The swipe on a narrow screen, as decided, in the desk so that cher-desk.mojo tests it with a
   clock the test sets: takeover, following 1:1, settle by velocity, a press during the settle.
4. cherctl.c, tabs.c, keys for the windowed mode.
5. Build `DOLLY_BUILD_IMAGES=landing npm run image` in your tree; new test
   `demos/landing/test/windows-browser.mjs` (on `browserTest`, chromium and firefox): on a desktop
   two tiles' windows are both visible with title bars, a press on each control does what it says,
   minimize and the tab bring it back; on a phone a finger's sideways drag shows half of each
   workspace at its midpoint (read two regions of `__dolly.frame()`), and a lift past half, and a
   fast flick, land on the neighbour. Print frames shown per display frame during the swipe.
6. Existing cher tests still pass: `cher-browser.mjs`, `workspaces-browser.mjs`,
   `cher-touch-browser.mjs`, `phone-shell-browser.mjs`, `spaces-browser.mjs`, `nest-browser.mjs`
   (those on a GPU window on :149 under its lock), each 10 times if you changed what it exercises.

Checkpoints for merging (tell the coordinator): the title bar alone at about 02:30 if green; the
swipe at about 04:30. After 04:30 nothing new: fix or take out.
Done when: windows-browser.mjs passes 10 times in each browser, the cher tests pass, the numbers
are in notes-cher.md. If the swipe cannot hold the display's rate on the CPU path, say so with the
numbers and ship the title bar without it.

### Stream C: scrolling that feels right, and the frame path

Your reading is in notes-smooth.md. Part of your step 1 is already written (unbuilt): the page is
one buffer and a scroll is one write of rows (ui.c), and home shows one scroll per FRAME of
cher's. Yours:
1. Until 00:30, write `scroll.c`: velocity from the last 100 ms of moves, momentum after the lift
   (decay 0.998 a millisecond, stop under 8 CSS pixels a second), a rubber band of at most a third
   of the over-pull at the ends that springs back, a press during momentum stops it and that
   press's release is not a tap. `scroll_step` returns 1 while it moves and sets `*wait`
   (milliseconds to its next step; ask for the display's rate). Keep the four signatures of
   scroll.h; the struct's fields are yours. `slack` is in the window's pixels: the page already
   withholds 10 CSS pixels before the first move, so use the smallest slack that never turns a
   tap into a scroll and measure it.
2. At 00:30 fill your tree (`work/setup-from.sh` cannot be used on an existing tree: do its dist
   and cache part by hand from work/landing, or ask stream A's `landing-tools/setup-landing-tree.sh`
   as a model), build `DOLLY_BUILD_IMAGES=landing npm run image`.
3. `demos/landing/test/scroll-browser.mjs` (on `browserTest`, phone context, chromium and
   firefox): a finger dragged by dispatched touch events each animation frame; assert the page
   follows 1:1 (a tile's `y` in `/tmp/landing/home` moves by the finger's distance), that after a
   flick it keeps moving and stops, that a tap opens a tile and a drag does not. Print: the delay
   from the move that crosses the slack to the first new frame, frames shown per display frame
   while dragging, the longest gap, the distance travelled after the lift. Chrome's
   `Input.synthesizeScrollGesture` for one real gesture.
4. Measure before changing the page: a trace with CPU time per thread per frame on the phone
   context. If the runtime Worker's copy in `host/display/display.mjs` (`FramebufferPresenter.paint`:
   the copy out of shared memory, the alpha pass, `putImageData`) is a large share, make it one
   pass over 32-bit words; keep the change small and run `test/display-browser.mjs` and the
   display tests after it. A WebGL presenter is not for tonight. `host/input/input.mjs`: only
   what the measurement shows (the 10 pixel withhold, motion coalescing).
5. Report the numbers that say "smooth": frames per display frame while dragging at least 0.9
   in Chrome on the phone context on this machine, no gap above 50 ms, the first frame within two
   display frames of the move. Where the CPU path cannot reach them, say which copy costs what.

Checkpoint for merging: scroll.c with its test at about 02:30; the page-side change, if any, at
about 04:30. Done when scroll-browser.mjs passes 10 times in each browser and the numbers are in
notes-smooth.md.

## Machine rules, for all three

- Quiet until `systemctl --user is-active round21g rc0111-chain12` prints `inactive` twice (about
  00:30): edit and commit only; no build, npm, cargo, browser or Playwright. Reading and
  `gcc -fsyntax-only` or `node --check` on one file are fine.
- Never `DISPLAY=:1` (the owner's screen): `unset DISPLAY` for headless runs; GPU runs only on
  your display under your lock: `DISPLAY=:148 flock work/gpu.lock node TEST`.
- `/home` stays above 25 GB free (`df -h /home`; 35 GB at 22:15). Before a build check it; remove
  your own `build/image-logs`, old `dist/.image-sources.*` and scratch files when done.
- No core change: not the seed, the kernel, libc, a host module's kernel side or a contract
  (`*.wat`, `*.h` under host/, `abi/`). Page code under `host/*/` and `page/` rebuilds nothing but
  is the perimeter: keep such a change small, say why in your notes, run the tests that drive it.
- One image build at a time per stream, `DOLLY_IMAGE_JOBS=2` at most, always as a unit with a
  waiter: `systemd-run --user --unit=NAME --working-directory=TREE --setenv=PATH="$PATH"
  --setenv=HOME="$HOME" --setenv=DOLLY_BUILD_IMAGES=LIST bash -c 'exec env -u DISPLAY npm run image
  > build/NAME.log 2>&1 < /dev/null'`, then `until ! systemctl --user is-active -q NAME; do sleep 5; done`.
  Never run `npm run image` in a tree whose tests are running: it rewrites the catalog.
- A build that fails on "no such file" under `dist/static` or a missing snapshot: link it from
  work/landing or work/night-1201 (`ln`, never copy; never write into those trees' `dist`).
- Run a test with its output in a file and its PID kept: `(setsid node TEST > LOG 2>&1 < /dev/null &
  echo $! > PIDFILE)`; stop it by that PID. Never `pkill -f` or `pgrep -f` a pattern that appears
  in your own command line: it kills your shell.
- Importing a test file runs it. To read one, read it.
- A new or changed test passes 10 times alone, one run at a time, before it counts.
- Commit on your branch only, with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` as the
  last line. No push, no merge into main, no deploy. Do not touch work/night-1201, work/rc0111,
  round/21 or main.
- work/landing is served live to the owner (units landing-serve on 127.0.0.1:9050, landing-lan on
  9445): stream A keeps it bootable; a broken build is fixed or reverted before moving on.
- Write as you go, dated, in your notes file: what was built, what was measured (with the command),
  what failed and why. Public text is plain and factual.

## Timeline

| When | A | B | C |
| --- | --- | --- | --- |
| now to 00:30 | read; fix what `gcc -fsyntax-only` shows; write apps-measure.mjs | title bar and swipe in the desk, cherctl, tabs | scroll.c, scroll-browser.mjs |
| 00:30 | iPhone run; build; Craft build starts in work/landing-build | build, cher-desk tests | fill tree, build, measure |
| 02:30 | per-app table half done | title bar to merge | scroll to merge |
| 04:30 | table done, iPhone fixed or explained | swipe to merge, or out | page-side gain to merge, or out |
| 05:00 to 06:00 | clean rebuild, 10x, numbers, report | fixes only | fixes only |
