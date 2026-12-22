# Area cher: cher, whitney, adele, enya, mojo, mojo-terminal, ladybird, landing, deep-hedger

The "s expected" column is the estimate made before any run; what was measured is in the next table.

| file | s before | claim | verdict | what changed | s expected |
| --- | --- | --- | --- | --- | --- |
| cher/cher-browser | 182 gpu | two windows: focus, raise, keys, copy and paste, close | FASTER, headless | the cher-build package's binaries, not a build in the session; one boot, on the CPU; pixels from `__dolly.frame()`; the title bar's drag left to landing/windows; takes in the five below | 85 suites |
| cher/workspaces-browser | 177 gpu | the keys file, workspaces, the leader's panel, align | MERGE into cher-browser | every check kept, the GPU variant gone | 0 |
| cher/capture-browser | 146 | a captured pointer held and let go, under cher and solo | MERGE into cher-browser | same checks | 0 |
| cher/nest-browser | 108 gpu | a nested space, a key through it, CLOSE at its end | MERGE into cher-browser | it never needed an adapter | 0 |
| cher/spaces-browser | 15 gpu | /dev/win/space's contract | MERGE into cher-browser | same spaces.c | 0 |
| cher/drain-input-browser | ~15 | lines typed for the windows never run in the recovery shell (0.1.11) | MERGE into cher-browser | runs the image's own drain-input | 0 |
| cher/surface-browser | 157 gpu | a GPU surface imported by cher, presented by solo | MERGE into new cher/cher-gpu-browser | imgui-whitney's surface instead of a Mojo program built there; a file window beside it; Ladybird's page on the GPU | 50 gpu |
| cher/sdl-cher-browser | 265 gpu | SDL programs and the X server unchanged under cher | FASTER, headless | SDL draws in software: no adapter; one boot, one imgui-demo; its resize by cher's fullscreen, not a third session on phone-shell | 40 suites |
| cher/cher-touch-browser | 134 | cher's own fingers: swipe, tiles, held bar, keys button | FASTER | the package's binaries; waits on states, not 600 ms a tap | 40 |
| cher/phone-shell-browser | 176 gpu | the phone's shell: home, switcher, back, close | FASTER, headless | CPU only (composing on the GPU: cher-gpu); the package's binaries | 44 suites |
| cher/managers.mjs, surface-window.mojo | - | built the managers in a session | REMOVE | windows.mjs replaces them and the copies of at/colour/shows/swipe | - |
| whitney/c-window-browser, whitney/imgui-browser | 107 + 182 | the C ABI from C; ImGui on whitney, a click through it | MERGE into new whitney/whitney-browser | the whitney and imgui-whitney packages; no 40 s wait | 40 |
| adele/adele-browser | 55 | pick by keys, marks, find, clicks, cancel | FASTER | Chrome alone; waits for the row it selects, no sleeps | 18 |
| enya/enya-browser | 44 | entries found, completed, run | FASTER | Chrome alone; no sleeps | 14 |
| mojo/mojo-browser | 364 gpu | DeviceContext's kernels on WebGPU in both browsers | FASTER, split | no software adapter run; four GPU programs; saxpy, mandelbrot, shared and upstream's two hellos removed (kernels, tiles and output prove them, and the hellos needed .cache's Modular checkout) | 90 gpu |
| mojo/mojo-build-browser | (in it) | the compiler: std, coroutines, objects, archives, precompile, refusals, no adapter | new, split off | Chrome alone, headless, once | 55 suites |
| mojo/amy-browser | 28 | the packages alone | KEEP | - | 28 |
| mojo-terminal/terminal-browser | 184 | keys, scroll as painted whole, held updates, cursor, copy and paste | FASTER | the mojo-terminal package; 25 s of sleeps are waits; the holds wait for Enter, not a clock | 60 |
| ladybird/ladybird-app-browser | 170 alone | the image as a person opens it | MERGE target | all its sites this test's own (no internet, no longer alone); tabs, bookmarks, zoom kept; idle, 302 once, pictures, scroll and body removal taken from ladybird-window; the video a 2 kB fixture (H.264) | 90 |
| ladybird/ladybird-window-browser | 242 | the port's drawing and scrolling regressions | MERGE into ladybird-app | dropped: four internet sites, the 400-line page, the 30 s stylesheet timeout | 0 |
| ladybird/ladybird-browser | 53 | installed into default: loads a page, GC at every allocation, gtk-runtime after it | FASTER | the CLI's screenshot (10 s asleep) dropped; the pictures are ladybird-app's | 28 |
| ladybird/ladybird-whitney-browser | 120 gpu | Ladybird on whitney: keys, clicks, wheel, address, upload | FASTER, headless | CPU as on the landing; its GPU image one step of cher-gpu; takes in the next | 80 suites |
| ladybird/ladybird-whitney-windows-browser | 55 | fullscreen and back; one process, two windows | MERGE into ladybird-whitney | same checks | 0 |
| ladybird/ladybird-sites-browser | on demand | 23 internet sites load | REMOVE | no release needs it | 0 |
| ladybird/ladybird-crawl, ladybird-latency | not tests | measuring scripts | REMOVE | in no suite | - |
| ladybird/amy-browser | 5 | ladybird-js alone, with GC | KEEP | - | 5 |
| landing/landing-browser | ~52 | tiles, Python fetched, href, desktop and phone | KEEP | 10 to 16 s a boot, the product | 52 |
| landing/windows-browser | ~27 | title bars, the phone's swipe | KEEP, one step more | the crash above 2304 device pixels: no browser test had it, only tina's native one | 30 |
| landing/scroll-browser | ~33 | the finger's scroll, the glide, the pull past the top | KEEP | - | 33 |
| landing/front-browser | ~9 | the domain's front page and its links | KEEP | - | 9 |
| landing/landing-gpu-browser | ~40 gpu | an application takes the page on the GPU and gives it back | KEEP | - | 40 gpu |
| deep-hedger/deep-hedger-browser | 480 gpu, busy | the image loads a chain, fits it, computes | FASTER | Chrome alone; the first fit drawn, then dh-fit's own check (gradients, ledger); no 200 s of training | 25 gpu |

whitney/test/threaded.cpp is removed too (no test builds it).

## Measured, 22 December 2026, on the round's images
Each file ten times alone (both its browsers in a run), three of these at a time beside another agent's
three, load 9 to 17; logs and results.txt in work/test-audit/x10. No failure in any of the ten.

| file | s, mean | s, worst | passed |
| --- | --- | --- | --- |
| sdl-cher-browser | 27 | 32 | 10 of 10 |
| cher-gpu-browser | 52 | 60 | 10 of 10 |
| deep-hedger-browser | 13 | 15 | 10 of 10 |
| phone-shell-browser | 39 | 42 | 10 of 10 |
| cher-browser | 52 | 58 | 10 of 10 |
| mojo-browser | 122 | 127 | 10 of 10 |
| whitney-browser | 45 | 55 | 10 of 10 |
| cher-touch-browser | 30 | 38 | 10 of 10 |
| ladybird-whitney-browser | 76 | 80 | 10 of 10 |
| ladybird-app-browser | 65 | 68 | 10 of 10 |
| terminal-browser | 40 | 41 | 10 of 10 |
| adele-browser | 13 | 16 | 10 of 10 |
| windows-browser | 25 | 29 | 10 of 10 |
| mojo-build-browser | 54 | 60 | 10 of 10 |
| ladybird-browser | 36 | 40 | 10 of 10 |
| enya-browser | 18 | 19 | 10 of 10 |
## Totals (test time)
- All: about 3,625 s before, about 873 s now (706 s of it measured in the table, 167 s the files left alone:
  the landing's other four and the two amy tests, by their earlier logs).
- GPU stage: about 2,085 s before, about 227 s now (mojo 120, cher-gpu 53, landing-gpu 40, deep-hedger 13).
- Some 1,650 lines fewer in all (five files new, one of them the 2 kB video).

## What the first runs found: the tests' faults, none of cher's
- cher-touch: the page's "No GPU" note lies over the bottom of the frame and took the swipe (the browser
  cancelled the finger's pointer). The old test hid the note and my rewrite had dropped that; it is back.
  For the product: on a phone without WebGPU that note covers the panel's last row of tiles and takes its
  fingers until it is gone. Not changed here: worth a task.
- sdl-cher: ImGui keeps a folded window in imgui.ini, so the second program began folded. Removed first.
- ladybird-app: the address typed was the start of one visited, and Ladybird's bar completed it, as it
  should. The test types an address that starts no other.
- mojo (GPU): upstream's gpu_hello is read from .cache, which this tree lacks. Dropped, and shared.mojo
  with it (tiles has the same shared memory and barriers).

## Regressions of 0.1.11
- cher above 2304 device pixels: landing/windows-browser, a live resize to 1000 by 2600, both browsers.
- drain-input: cher-browser's last step. The scroll past the top: landing/scroll-browser, unchanged.
- The touch lease under a nested program: test/touch-browser.mjs (core, not this area): it must stay.

## Lists to change (demos/run-browser-tests.mjs)
- `display`: remove cher/ sdl-cher, cher-browser, phone-shell, surface, spaces, workspaces, nest, and
  ladybird/ladybird-whitney; add `["cher/test/cher-gpu-browser.mjs", both],`; deep-hedger's need is now
  `"a GPU window on a hardware adapter, in Chrome"`. demos/gpu-window-list.test.mjs fails until cher-gpu is there.
- `longestDisplay` and `busy`: remove deep-hedger.
- `longest`: remove ladybird/ladybird-window.
- `alone`: ladybird-app needs it no more (the list is then empty: drop it, or keep it for one round).
- `onDemand`: remove ladybird-sites.

## Left open
- No test now: the 30 s render-blocking timeout of ladybird-dolly.patch; that a deep-hedger fit converges,
  that Pause holds it, and Firefox there.
- A changed manager is tested after `npm run image -- cher-build`, no longer from its source in the session.
- Left alone, in no suite: cher's feel-measure, feel-control, feel-pointer (some 330 lines) and the
  landing's apps-measure (179): the owner's call whether the measurements earn their place.
- tasks/20261217-003901-whitney-package/threaded-run.mjs names files that are gone (a closed one-off).
