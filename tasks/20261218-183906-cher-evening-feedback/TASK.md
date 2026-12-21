# cher, the owner's evening round: halves within a quarter, adele's bar readable, Ladybird's video fullscreen, enya a launcher

- STATUS: CLOSED
- PRIORITY: 970
- TAGS: cher,adele,enya,ladybird,owner,0.1.11

## The owner, 18 December 2026, about 18:35

"You're so stupid..... thats a whole day lost?.......... Feedback on cher: 1. regarding the arrow
hjlk stuff, after the first move to a "quarter" I want to be able to continue in that quarter, so
the next "up" should cover the top half of the quarter, and if I after that do left, it would be the
top left of that quarter. 2: The buttons/icons in adele are too small, can't even see the checkbox.
3: The fullscreen on the videos in ladybird doesn't work. 4: I want enya to be a "one off program"
not a window that "lingers" in the background, and it should be in the middle of the screen and feel
more like a launcher. Also, it should ONLY contain programs that actually opens in a window. It
seems the system can only run one of each program? I can't launch a new ladybird until I close the
previous one. ~~ In general I like this, I want you to close out the remaining tatr tasks and aim to
get everything merged into a stable version on main."

(The lost day: a question asked at 11:20 blocked the session until about 18:10; memory
ask-blocks-the-session.)

## The owner, about 18:45

"Also, amy in cher is not nice. I want to have the GUI things with scroll and icons etc similar to
the desktop. But the other stuff in cher are cooler and more minimalistic so I want that, I guess
something with icons still but smaller and like a native search/category thing. Also I tried xonotic
in cher and it seems programs can't capture the mouse? The aiming didn't work. Add this and continue
working on tatr tasks until tomorrow morning 8am. DO NOT ASK ME ANY QUESTIONS THAT WOULD INTERRUPT
SHIT."

## Plan

1. align: each arrow halves the window's own frame toward its side, from the whole screen where the
   window is not one align made (m, then left, up, up, left: halves within halves).
2. adele: the bar's text and buttons larger, the checkbox drawn as a box, not a glyph.
3. Ladybird: a page's fullscreen (a video's) takes the window full, without its chrome, and back.
4. enya: a launcher, centred over the screen without a frame, gone once it loses the focus or runs
   something; it lists the applications (programs that open windows, as their packages say), not
   every program on the PATH. Ladybird a second time: find why it does not open.
5. Then the tasks closed out and everything merged into a stable main (a core round with the
   waiting branches and gpu-newest-frame).
6. amy-gui in cher: the desktop's amy GUI's parts (a scrolled list with icons, categories, search) in
   cher's minimal style: small icons, a native search and category strip.
7. Pointer capture under cher: a program's pointer lock (Xonotic's aiming) reaches it through cher.
8. Work until 08:00 on 19 December; no questions.


## Progress (18 December, 19:30), on feature/cher-evening (work/night-1201)

1. align halves within halves: workspaces-browser.mjs passes (dfeb34a8e).
2. adele: an 18-pixel bar, the checkbox an outlined box (filled when on); adele-browser.mjs passes in
   Chrome and Firefox.
3. Ladybird: a page's fullscreen takes the window, Escape gives the chrome back (the page measured
   1280x700, 1280x800 fullscreen, 1280x700 back). A second `ladybird` died on "database is locked":
   upstream opens the profile's database before BrowserProcess::connect, and Dolly's SQLite finds it
   held. Now a second opens none when a live one holds the PID file (as --force-new-process does) and
   hands its URLs over; the first opens them in a window. Test: ladybird-whitney-windows-browser.mjs.
4. enya: centred, frameless (cher's `popup enya`), gone on losing the focus or running something;
   lists /usr/share/applications' desktop entries (Name, Exec without field codes), so only programs
   that open windows (adele, ImGui demo, Ladybird, amy-gui, the terminal declare theirs).
   enya-browser.mjs rewritten for entries (a program without one is not offered): passes in both.
6. amy-gui: a search field, a strip of chips (all, installed, apps, the categories), a scrolled table
   of 22-pixel icons, names, descriptions and buttons; keys c, a, i, /, q. In cher it aborted on
   ImGui's check of a cursor moved back without an item (the icons): drawn through the draw list now,
   and amy-gui-alone-browser.mjs installs the categories, which reproduced it; passes in both.
7. Capture: a window whose cursor is `captured` (tina's CAPTURED; SDL's relative mode writes it) is
   given the held pointer by cher and solo (input@0's relative mode) and its moves as MOTION
   records. aretha.h names MOTION (8) and CAPTURE (9), input@0's numbers (tina.test.mjs pins tina's
   two sides): a header change for tonight's core round. Test: capture-browser.mjs (window.c's
   `captured`). Xonotic under cher waits for its rebuild against the new SDL.

## Merged (20:05)

feature/cher-evening is in main (033a15ef1), with feature/gpu-newest (SHOW_NEWEST and IMPORT in
gpu@0's contract) and two fixes main needed for tonight's round: `npm run test:source` failed on
main (ladybird-libs' ENTRY without display@0 and input@0; the published list naming windows-build
and lacking cher's six packages). Now 489 of 490 pass; the last, dist/dolly-abi.json, is the seed
stage's to regenerate. fix/cmake-pthread waits (its task says why). Next: Xonotic under cher (the
owner's flow, amy install xonotic-game), the 10x runs (work/night-2026-12-09/evening-10x.sh), then
the core round (round19.sh) on night-1201's round/19 = main.

## Xonotic under cher (20:11)

Your flow on 9157 (cher with Xonotic rebuilt over the new SDL): `amy install xonotic-game`, then
`xonotic +map stormkeep` in cher's terminal. The match asks for the pointer under cher (input@0's
relative mode within 30 s); a click takes the page's pointer lock; mouse moves turn the view and the
lock stays (work/evidence-2026-12-18/xonotic-cher: the probe and its screenshots). The first click
as an observer opens Xonotic's join menu, which lets the pointer go, as the game does anywhere;
Escape and a click take it again. (The package is `xonotic-game`: `amy install xonotic` names the
application image, which the site does not publish as a package.)

## The core round (21:16)

Before it, each changed test 10 times alone (work/night-1201/build/10x-evening): gpu-render-browser
in Chrome and Firefox, workspaces, cher-browser, enya, amy-gui-alone, capture, adele and
ladybird-whitney-windows (the last with the recipes its images were built from: 1e15432fe changed
ladybird-libs' after its build), all 10 of 10; ladybird-whitney and surface once each. Started:
work/night-2026-12-09/round19.sh on night-1201's round/19 (9bef234fa: main 033a15ef1 and
docs/gpu.md), seed to gpu; every image is built (gpu-abi.h and aretha.h changed).

## The round's suites (19 December, 04:26)

Seed, images (387 min, every image), compiler and lint passed by 03:45; the suites stage runs. Its
failures so far, and what each needs:
- ladybird-whitney-browser.mjs: run without a display ("no DISPLAY environment variable"): its
  adapter run needs a window, and demos/run-browser-tests.mjs's display list lacked it. Fixed on
  fix/round19-suites (491bfabac, work/round19-fixes) with a source test that every demo test asking
  for a GPU window is in that list (fails without the fix).
- desktop-browser, desktop-packages-browser, desktop-category-apps-browser (and desktop-blender in
  the GPU stage): "amy-gui shows no categories". The X desktop runs the same amy-gui, whose tabs
  and tiles the evening round replaced with a list, a search and a strip; these tests click the old
  layout's places. Not in the 10x set: a miss, since they test amy-gui too. To rewrite on the new
  layout from screenshots once the suites stage has ended.
- threads-browser.mjs: Chrome past its 120 s deadline (55 to 84 s in round 16's suites, beside the
  other tests); nothing tonight touched threads. 10 runs alone after the round.
- interview-browser.mjs: 77, skipped (its site is built apart), as before.

## The suites' verdict and the fixes (19 December, 04:33)

The suites stage failed at 04:29 (43 min) on the four causes above; the round goes on with its GPU
stage (the core GPU tests passed in 171 s). On fix/round19-suites (work/round19-fixes), unbuilt:
- 491bfabac: ladybird-whitney-browser.mjs in the GPU stage's list, and the source test that keeps
  every demo test asking for a GPU window there.
- 5835a7d53: amy-gui's search takes Enter (the package named so, else the first shown: installed
  and opened, or opened once installed) and w toggles the apps switch, every command with a key.
  The eight desktop tests that clicked the old tiles (desktop, -packages, -category-apps, -blender,
  -xonotic, -zero-ad, -games, -donna) use gpu-desktop.mjs's amyShown and amyEnter; desktop-browser
  counts three galculators (the install opens it). Its field, first row and remove button come
  from amy-gui's metrics, to calibrate from a screenshot.
Next, once the GPU stage ends: the fixes onto round/19; amy-gui, desktop and cher rebuilt; the
calibration; each changed test 10 times alone (spread over :148-:150), threads 10 times; then the
round again from seed (its images from cache).

## The fixes' runs (19 December, 06:50)

On round/19 after the round (fixes merged c6812f48e; amy-gui 0817d63e2: the package the search names
exactly comes first, / selects the search's text; the tests name a package and click its row's
button, amyPick, as a person does: a typed Enter left IceWM's focus on amy-gui when the program's
window mapped). Each 10 times alone in five lanes (build/10x-fixes, -2, -3):
- passed: threads 10/10 (so round 19's timeout was the suites' load), desktop-packages 10/10,
  desktop-category-apps on the GPU 10/10, desktop-donna 10/10, ladybird-whitney 3/3, desktop-blender
  10/10 with Enter (then once failed in Firefox under five lanes; again 10 alone now).
- fixed and again: desktop-browser (amy-gui read from the display's pixels: its page shows the frame
  at 0.8; galculator's window, which the install opens, up before the copy).
- running: desktop-category-apps without a display, desktop-xonotic and -zero-ad 3 each.
- not understood: desktop-games' turn. A 40-pixel move turns ClassiCube's view 5 to 10 pixels in
  Chrome and Firefox (26 to 34 in every round before, 11 of them), alone at load 1, whether
  ClassiCube opens from amy-gui or from the desktop's launcher. Since round 16 the X desktop's code
  is unchanged (demos/x11, kernel, libc, programs, page, host/input and host/display untouched;
  aretha.h's two constants; gpu@0's Worker changed only for SHOW_NEWEST surfaces, which only MAX's
  runtime asks for; SDL's change is its window path, which the X server does not take, DOLLY_WINDOWS
  unset there); the displays (Xvfb since 5 and 10 December), Chrome (156.0.8078.47) and the GPU
  driver (580.196.07) are the same. What differs is the images, every one rebuilt on the new seed.
  06:53: round 11q's images (work/serve-11q, its own test) turn 31 pixels on this machine now: the
  environment is not it. Round 16's gpu@0 Worker on tonight's images: 10. SDL's X11 build options
  (SDL_config.h: XInput2, XFixes, Xcursor, XRandR) are the same in both packages. So it is in
  tonight's images; which one (the X server, SDL, ClassiCube, the seed under them) is next, by
  swapping one package of 11q's into a session (copying 11q's classicube-game into dist is refused
  at its install: the index's digest; restored).
  07:01: not late frames: looked at each second for four, the 40-pixel move's shift is 9, 9, 9, 9.
  Less motion reaches ClassiCube. libXi is linked into SDL in both (no dynamic XInput2), and the
  desktop's and X recipes changed only in pins since round 16. The X server is 21.1.26 in both;
  zlib went 1.3.2 to 1.4. A package of 11q's cannot be swapped in: each records its runtime
  (runtimeBuildId), and 11q's is another. 07:33: with amy-gui never opened (ClassiCube installed
  in Ghostty's shell, opened by the launcher) the move turns it 1 pixel: amy-gui is out. Next: build
  the X server, SDL and ClassiCube at round 16's commit (8167f3756) in a scratch tree on tonight's
  seed, and swap them one at a time.

## Main (19 December, 07:30)

round/19 merged into main (5df773bf0): main has the evening round, gpu@0's SHOW_NEWEST and IMPORT,
and the fixes for round 19's failures, each changed test 10 of 10 alone (threads, desktop-packages,
desktop-category-apps on the GPU and the CPU, desktop-donna, desktop-blender; ladybird-whitney 3 of
3; desktop-browser 10 of 10 at 07:45; -xonotic and -zero-ad 3 each running). The round's verdict is not yet a pass: its rerun
waits for desktop-games' turn (above), which fails on tonight's images alone. 9157 serves
night-1201's dist: every image of the round, with amy-gui's last change.

## desktop-games' turn: the cause (19 December, 08:10)

Not tonight's images: a bug in the X desktop that the test passed by timing. Xsdl's pointer
(demos/x11/xsdl/sdl.c) keeps KDrive's Absolute axes (InitPointerDeviceStruct), while a captured
pointer's motion is posted as deltas (KD_MOUSE_DELTA). SDL's XInput2 raw motion (upstream
SDL_x11xinput2.c) takes an absolute axis's value as a position and moves by `prev - coords`, so over
a run of deltas a game moves by the delta before the run less the run's last: steady motion cancels
to nothing, and the test's 40-pixel move (four steps of 10) scores ~31 only when Xsdl reads the four
together as one delta (prev 6 - 40), 1-10 when it reads them apart. Every SDL2 game on the X desktop
(ClassiCube, Xonotic, Airtime) aims so. The two probes that pointed at tonight's images were wrong:
the launcher-path probe fails on 11q's images too (0 pixels), so it measured nothing.

Fix: fix/xsdl-relative-pointer (night-1201): sdlMouseEnable sets the pointer's axes Relative
(valuator_set_mode), so raw motion carries the deltas as they are. A demo change (xorg-server and
the images on it), no core. Next: its images (building), desktop-games, -airtime, -xonotic 10x,
then the round's rerun with it.

## desktop-games' turn: the cause measured (19 December, 08:23)

The Xsdl fix above left the turn at 9: the axes were not why it failed. Screenshots around the
move show it: before the 40-pixel move ClassiCube looked straight down at the grass, where a turn
rotates the picture and its sideways shift is small. ClassiCube asks for the pointer as it opens,
and until the click captures it the page's moves turn its view (Xsdl, by design); the way from
amy-gui's open button (y 260, the new list) to the click (300 below the window's top) pitched it
down. amy-gui's tile view had its button near the click's height. Fix: the test parks the pointer
where the click will be as soon as it presses open (fix/games-pointer-parked 4a09f63af, from
round/19): both browsers pass, 38 and 50 pixels, on the images with the Xsdl change. Measuring it
on round/19's own X images next; fix/xsdl-relative-pointer stays unmerged unless it measures as
needed.

## "Only one of each program?" (19 December, 08:47)

No: under cher every application of /usr/share/applications started twice gives two windows, in
both browsers on round 19's images (night-1201 build/probe/twice.mjs, /dev/win's titles): 2 New Tab
(Ladybird), 2 Packages (amy-gui), 2 adele, 2 imgui-whitney, 2 terminal. adele needs its HOME to
exist (the probe's first run gave none without it).

desktop-games with the pointer parked: 35 and 36 pixels on round/19's own X images; 10x alone running.

## The round again (19 December, 08:58)

desktop-games with the pointer parked: 10 of 10 alone on :148 (build/10x-fixes-4), turns 35-49
(Chromium) and 34-51 (Firefox) within the test's 12-60. Merged: fix/games-pointer-parked into
round/19 (a57c5a262), round/19 into main (8b43e7e1d). The round's rerun from the seed runs on
a57c5a262 (unit round19b, work/night-2026-12-09/round19b.sh). fix/xsdl-relative-pointer
(2ebd7aeec) stays unmerged: not why the test failed, and with it Firefox's turn read 50 where
round/19's X server reads 36; whether a game's raw motion is right on Xsdl's absolute axes is not
measured.

## Verdict (19 December, 10:40)

The core round passed on a57c5a262 (round/19, in main since 8b43e7e1d): seed, images, compiler and
lint at 08:57-09:00 with no new pins, suites 43 min, GPU 54 min (work/night-2026-12-09/round19b.log;
`scripts/round.sh verdict` in night-1201). desktop-games' turn 51 (Chromium) and 45 (Firefox).
Main is the evening round, gpu@0's SHOW_NEWEST and IMPORT, and aretha.h's MOTION and CAPTURE on a
passing round. Next: cher's pacing for SHOW_NEWEST (feature/cher-newest-pace,
tasks/20261218-110117-gpu-newest-frame) and the phone's (feature/cher-phone-full,
tasks/20261218-073207-cher-phone-sketch) built on round 19's images and tested 10x; then batch/20.

## Reconciled (19 December, 12:53): what main lacks

The owner (about 12:45): "I want to reconcile everything to a stable version I can test. Keep
working on this until it's done." Every local branch since 1 December with code main lacks (git
cherry, task notes aside), and where it goes:

- Into main with round/20 (night-1201, the batch's round, running): batch/20 = fix/seed-module-headers
  (http@0's package), feature/terminal-at-open, feature/tina-library (with feature/aretha-sdl's
  driver), fix/cmake-pthread (round/batch-19 holds the same commit), fix/input-surface-at-lease,
  feature/cher-phone-full; test/cher-after-19 was their scratch test.
- Left out, each with its reason in its task: fix/xsdl-relative-pointer (not why desktop-games failed,
  unmeasured; above), upgrades/step4, upgrades/step5-*, lanea/up4-build, feature/upstream-updates,
  build/upstreams-step1, backup/upstream-updates-before-rebase, wip/rust-1.100 (upstream-updates
  closed not done: each update goes with the change that needs it), fix/wine-load-races (stays
  unmerged), fix/pthread-kill (design B kept in case a port needs it, owner-1204), exp/spare-worker
  (the owner: "No, I prefer simplicity"), proto/kernel-fs and -step2 (no-emscripten), notes/home-
  planner-surroundings (notes, not to be merged), build/interview-persona (a run base),
  hold/seed-module-headers (superseded by fix/seed-module-headers), fix/clipboard-held-evidence
  (diagnostics for a failure since fixed), audit/2026-12-01 (the report), and the rounds' run bases
  (round/seed-8, preflight/*, evidence/preflight5d, prebuild/llvm, trial/round5, scratch/*).

So once round/20 passes and is merged, main holds everything, served on 9157 for the owner to test.

## Closed (21 December 2026, 13:30)

The plan's four items passed their tests on round 19's verdict (a57c5a262), and everything the
reconcile above names for main is in it: batch/20, fix/seed-module-headers,
feature/terminal-at-open, feature/tina-library, feature/aretha-sdl, fix/cmake-pthread,
fix/input-surface-at-lease, feature/cher-phone-full and round/20, all ancestors of main since
round/21 merged (d60369363; 0.1.11's release round, passed on 1dc5e597f).
