# The desktop opens Ladybird at start, at the current release's demos page

- STATUS: CLOSED
- PRIORITY: 270
- TAGS: desktop,ladybird,0.1.11

## State (10 December 2026)

Closed 10 December 2026: opening the desktop shows Ladybird's window at the demos page of the
release it is built for, the desktop answers meanwhile, its close button leaves the desktop as it
was and every launcher opens Ladybird again; the first frame is where it was (measured by variant,
below); and every test of the desktop passes 10 of 10 alone per browser: the eight headless ones
(ten/, ten-topup/) and the nine on a GPU window (gpu-desktop.mjs's `desktop()` closes the start
window for them) on the build with fullscreen-bar's fix (below), one at a time on each of :148,
:149 and :150 (gpu-ten/'s passes before the fix but desktop-gpu-window's, gpu-fixed/,
gpu-rerun/). Branch feature/desktop-ladybird (from 92d244444, built in work/lane-b), merged with
main; its merge rebuilds fullscreen-bar and desktop.

## The tests on a GPU window (work/evidence-2026-12-10/desktop-opens-ladybird/)

- desktop-gpu-window: 10 of 10 in each browser on the fixed build (gpu-fixed/).
- desktop-clipboard, -games, -donna, -airtime, -blender, -donna-wine, -zero-ad: 10 in each browser,
  gpu-ten/'s 1 or 2 and gpu-fixed/'s. Clipboard in Chromium failed once in gpu-fixed/ (run 10, load
  9 to 20 from other work on the machine): Pi's xdotool command typed into Ghostty arrived as
  "clickkkk", a key repeated, and the rest went astray: most likely a key's release came late
  under that load and X repeated the key as held (not proven). It then passed 10 of 10 in each
  browser (gpu-rerun/, load up to 32).
- desktop-xonotic: failed once in Firefox (gpu-fixed/, run 3): "Ghostty's window". Ghostty opened
  beside amy-gui's window, which was still open: the test's Ctrl+Alt+W for amy-gui, pressed as soon
  as Xonotic's window had gone, closed nothing, most likely before IceWM had given amy-gui the
  focus back (xonotic-fix.md). The test now waits for amy-gui's frame to be focused before the
  chord and for it to close (d22d12f08): 10 of 10 in each browser (gpu-rerun/).

## fullscreen-bar ended at a BadWindow (10 December)

The series before the fix (gpu-ten/, :148 alone, stopped at 13:37 with 32 passes) failed once:
desktop-gpu-window in Firefox, round 2, "the bar at the top edge left gpu-window shown". The bar
never came because fullscreen-bar was gone. It watches the active window, another client's, and
when the active window changes it stops watching the one before with XSelectInput; when that one
was destroyed first (a window closed while active, here the start Ladybird closed by the tests),
the request fails with BadWindow, and Xlib's default handler ends the program. probe-bar.mjs (the
desktop opened, its start window closed by its close button, Ghostty, `ps`, the HTTP policy
refusing all as the GPU tests'): fullscreen-bar gone in 5 of 32 Firefox openings and 0 of 8
Chromium ones, init.slop's standard error each time "X Error: BadWindow, Request Major code 2
(ChangeWindowAttributes, XSelectInput's), Error Serial #23" (probe-bar-*.log). Older than this
change: closing any active window could end it, leaving fullscreen without its bar; no test used
the bar after a window had closed until every test closed the start window. Fixed in
fullscreen-bar.c (c97be24fa): a handler that leaves a BadWindow be and hands every other error to
Xlib's. With it, probe-bar's 20 openings per browser: fullscreen-bar ran on after each
(probe-bar-fixed.log).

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
