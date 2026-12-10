# The desktop opens Ladybird at start, at the current release's demos page

- STATUS: OPEN
- PRIORITY: 270
- TAGS: desktop,ladybird,0.1.11

## State (10 December 2026)

Done on feature/desktop-ladybird (from 92d244444, built in work/lane-b): the headless tests of the
desktop pass 10 of 10 alone per browser (below). Left: the ten-run series of the nine tests on a
GPU window (gpu-desktop.mjs's `desktop()` closes the start window for them), which goes on in user
unit laneb-desktop-gpu-ten on :148 under work/gpu.lock, slowed by the local-models measurements
holding the lock: by 11:34, 21 of 22 runs passed, every test once in each browser; the failure is
desktop-gpu-window's in Firefox, round 2 ("the bar at the top edge left gpu-window shown": its
fullscreen part, long after the start window closed; 20 of 20 in tests-audit's series of 9
December), not explained yet. Close once gpu-ten/summary.log has ten passes of each test in each
browser, or the failure is understood.

The owner, 9 December: "when opening the desktop I want ladybird to be launched by default and
I want the demo video page of the current release to be the homepage." Decided by the owner the
same day: the demos page of the version the image is built for, `https://slopshare.dev/vX.Y.Z/agents/`
(a desktop of v0.1.11 opens v0.1.11's demos, also when a later release exists).

## Decided and changed (10 December)

- Where the version comes from: page/version.mjs, the one line that names it. The desktop's
  staging (demos/desktop/prepare-sources.sh) writes it to dist/static/desktop/release, which the
  recipe takes as a pinned SOURCE row and prints into Ladybird's Settings.json (`newTabPageURL`).
  So the desktop is the one image a version bump rebuilds (page/version.mjs says so); the
  recipe's text names no version. Until v0.1.11 is published, its demos page is the site's
  "Not found".
- How it starts: init.slop, beside PCManFM's desktop and IceWM (no icewm-session in Dolly), a
  second after IceWM has the screen (`icesh check` names it). The first frame (IceWM's taskbar
  and the wallpaper), ten openings per browser, each variant built in turn (first-frame.mjs,
  first-frame-*.log), Chromium and Firefox medians:
  - no Ladybird: 2.10 s, 2.91 s (A2; A, under more load: 2.07 s, 3.0 s);
  - Ladybird started with IceWM: 2.34 s, 3.25 s (B);
  - Ladybird once IceWM has the screen: 2.27 s, 2.97 s (C);
  - a second after that, as built: 2.07 s, 2.91 s (D): the first frame is where it was.
- It runs under `slop -c` of its own, which waits for it. Started straight from init.slop,
  whose shell waits for the X server alone, a Ladybird that ended stayed unreaped; its pid file
  (/tmp/runtime_0/Ladybird.pid, which it leaves) named a pid that `kill -0` still found, so the
  next ladybird (Ctrl+Alt+B, the taskbar, the icon) took it for one running, asked it for a
  window and ended ("connect: Connection refused"). A Slop subshell is no process of its own
  (programs/slop.c), so `( … & )` did not help either (probe-close.mjs, probe-*.png).
- The tests: every test of the desktop closes the start window by its title bar's close button
  once IceWM has framed and focused it (`closeStartBrowser` in gpu-desktop.mjs, a tap on the
  phone), then goes on as before. desktop-browser.mjs serves the demos page as one colour from
  when it lets it through (`serveDemosPage`): Ladybird's window comes at the start, framed and
  focused, asks for exactly `https://slopshare.dev/v0.1.11/agents/`, IceWM's menu answers while
  the page is held back, the page then fills the window, the close button leaves the taskbar
  without a window's button and the wallpaper as it was, and later Ctrl+Alt+B, the taskbar's
  button, the desktop's icon and the menu each open Ladybird again at that page.
  desktop-fullscreen-browser.mjs uses the start window itself. The menu, not the workspaces,
  is what answers while Ladybird waits: a workspace switched to before its window maps gets it.

## Measured (work/evidence-2026-12-10/desktop-opens-ladybird/)

- Before (92d244444's images, 05:00-05:26, load 0.5 to 3.6; before/, before-desktop/):
  desktop-browser's first frame 2.1, 2.2, 2.2 s (Chromium) and 2.8, 2.8, 2.8 s (Firefox); test
  times: desktop 120-125 s, window 38, fullscreen 37-39, packages 32-38, system-monitor 39-40,
  phone 13-14, pi-desktop 79-94, category-apps 182-183.
- After (ten/, ten-topup/, 07:50-11:34, load 1.5 to 8.8): every headless test 10 of 10 alone
  per browser (desktop-browser counted from round 5 of ten/ and 4 of ten-topup/: rounds 1-4 typed
  as fast as Playwright sends keys, and round 4 lost the end of a command typed into Ghostty, so
  it types a key every 20 ms and fails on a dropped input record, as gpu-desktop.mjs does).
  Seconds (median): desktop 157-160 (typing paced: +30), window 42-44, fullscreen 39-41,
  packages 37-39, system-monitor 43-44, phone 17-18, pi-desktop 84-90, category-apps 182-187:
  the start window and its close add 2 to 6 s to each. desktop-browser's own first frame,
  read every half second under that load: 2.2-2.7 s (median 2.4, Chromium) and 3.0-5.4 s
  (median 3.3, Firefox); the controlled comparison above (first-frame.mjs, ten openings a
  variant, built and measured back to back) is the measure of the start's cost: none.

## Done when

- Opening the desktop shows Ladybird's window at the current release's demos page, with the desktop
  usable while it loads; closing it leaves the desktop as before, and its icon opens it again.
- The desktop's first frame and its tests' times measured before and after, recorded here.
- The desktop's tests cover it, 10 of 10 alone per browser.
