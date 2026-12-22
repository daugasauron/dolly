# Area cher: cher, whitney, adele, enya, mojo, mojo-terminal, ladybird, landing, deep-hedger

Nothing below has been run: `node --check` only. "After" times are estimates from the last round's
lines (a session with cher-build installed boots in some 6 s; building the managers from Mojo in the
session took 25 to 40 s of each test). "Before" for the landing: its own logs of 22 December.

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
| mojo/mojo-browser | 364 gpu | DeviceContext's kernels on WebGPU in both browsers | FASTER, split | no software adapter run; six GPU programs; saxpy, mandelbrot and hello_writing removed (kernels, tiles and gpu_hello prove them) | 90 gpu |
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

## Totals (test time)
- All: about 3,625 s before, about 950 s after.
- GPU stage: about 2,085 s before, about 205 s after (deep-hedger 25, mojo 90, cher-gpu 50, landing-gpu 40).
- Some 1,650 lines fewer in all (five files new, one of them the 2 kB video).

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

## To run (a tree with the catalog's images; DISPLAY a private one, under the lock)
```
node --test demos/gpu-window-list.test.mjs
for t in cher/test/cher cher/test/sdl-cher cher/test/cher-touch cher/test/phone-shell whitney/test/whitney \
  adele/test/adele enya/test/enya mojo/test/mojo-build mojo-terminal/test/terminal ladybird/test/ladybird-app \
  ladybird/test/ladybird ladybird/test/ladybird-whitney; do env -u DISPLAY node demos/$t-browser.mjs; done
node demos/landing/test/windows-browser.mjs
for t in cher/test/cher-gpu mojo/test/mojo deep-hedger/test/deep-hedger; do DISPLAY=:N node demos/$t-browser.mjs; done
```
Then each ten times alone, as every changed test.

## Unsure, most likely to need a fix at the first run
- cher-browser's paste waits for window two's fifth key mark: it counts on Control being a key of the window's.
- Taps and swipes of cher-touch follow each other as soon as the tiles are seen; the old 600 ms may have hidden a need.
- cher-gpu: ImGui's demo window covers (900, 400) and not (30, 600) of its window, by imgui_demo.cpp's
  defaults as I remember them; Ladybird's window closing at cher's close is assumed.
- ladybird-app: the redirected home page (fetch sent to this test's server) and the video's symbol at
  (300, 265) are new. The 30 s render-blocking timeout of ladybird-dolly.patch has no test now.
- deep-hedger no longer proves that a fit converges, that Pause holds it, or that it works in Firefox.
- A changed manager is now tested after `npm run image -- cher-build`, no longer from its source in the session.
- Left alone, in no suite: cher's feel-measure, feel-control, feel-pointer (some 330 lines) and the
  landing's apps-measure (179): the owner's call whether the measurements earn their place.
- tasks/20261217-003901-whitney-package/threaded-run.mjs names files that are gone (a closed one-off).
