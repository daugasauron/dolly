# Round 019e on integrate/0.1.9b: Ladybird, its desktop, the time zone in the runtime, libcurl's, Go's and Janis's fixes

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: checkpoint,0.1.9

Started 2026-11-25 14:50 in `work/integrate-018` (unit `dolly-round-019e`, log `build/round-019e.log`)
on `integrate/0.1.9b` `d7f825cfd`, from main `1d7156dc6`. Source suite 477/0 before the start.

| Work | Branch, commit |
|---|---|
| Ladybird: the browser, its helpers as threads, GTK 4's `dolly` backend, `threads@0` one limit of 64, today's fixes (redirects, zoom, idle, crashes, htmx.org, the second start) | `port/ladybird` `bc741e51b` |
| Ladybird as an application image (`ladybird-browser`), on X, beside Ghostty on the desktop; the desktop's app names (Ghostty, Ladybird, PCManFM, Mousepad, amy); the CORS bookmarks seeded | `feature/ladybird-desktop` `5ce18da89` |
| The time zone in `runtime@0`, `timezone@0` gone, `tzdata` in `core` | `feature/timezone-runtime` `7d86fc3ef` |
| libcurl: the effective URL during a transfer; `CURLM_OK` for a handle in no multi | `fix/libcurl-effective-url` `4e1dbca8f` |
| Go: a blocked read leaves other goroutines running | cherry-picked from `port/chromium` `77d81effc` |
| Janis: `import.meta.filename` and `dirname` | cherry-picked from `port/chromium` `da0a8d516` (its Chromium recipes left out) |

Restarted at 15:39 on `cc766b7e9` after these were added (the first start, 14:50 on `d7f825cfd`, was
stopped in its image stage to fold them in rather than need another round):
- `e8ee6c423` kernel: 512 pipes and 512 sockets (from 64 and 128), since Ladybird's helpers are threads of
  one process and a browser with tabs needs about 150 pipes. Each allocates its 64 KiB on open.
- `7d483ccc2` cmake built with threads (its autogen starts one: Qt's moc); yacc's backtracking mode
  (libxkbcommon's grammar), from `feature/qt`.

Conflicts were pins, resolved hunk by hunk to one side and repinned (`scripts/update-recipe-pins.mjs`).
Two hand resolutions: `gtk-build` keeps the host clients `port/ladybird` moved there, and the desktop
recipe takes Ladybird's lines and `http@0` without `timezone@0`.

## Done when

`scripts/round.sh verdict` passes and main merges it. The tasks it settles are then closed with the round
as evidence: ladybird-app, ladybird-owner-1125, desktop-names-favorites (its names part), timezone-runtime,
go-blocking-read.

## 26 November, 03:30: 019e folded into 019f

The restart on the new Rust and Go seeds (`ba3714a38`, unit `dolly-round-019e2`) reached the fixed
point at 00:38 (images 120 min, compiler and lint passed). Its suites (152 min, to 03:11) failed:
`default-browser` (core now installs tzdata, which the installed order shows first),
`network-browser` (the libcurl redirect step called `run` where the session has `submit`),
`npm-browser` (`config/npm-images.txt` lacked tzdata), `python-browser` (every process holds the
zone file's descriptor: `process/mmap.c` keeps a dup for each shared mapping; the fix changes the
seed, `fix/core-0.1.9-mmap`, task `20261125-165033-mapping-descriptor`), and the crawl of outside
sites, which is a tool and left the round's tests (`ladybird-crawl.mjs`). The GPU stage was stopped.
The fixes and the agents' branches are round 019f, on `integrate/0.1.9c` (`210074d48`), started
03:29: port/ladybird `7966914ff` (Ladybird on Qt), feature/ladybird-desktop `38836ad3a` (the
package manager by category, fullscreen, the games on X), fix/core-0.1.9 `2a0314ac4`, feature/qt.
Its python-browser fails until the seed round.

## 26 November, 12:20: a second known failure in 019f

019f (`9880c864b`, unit `dolly-round-019f5`) installs Qt's Ladybird in the desktop, while its
`desktop-browser.mjs` still clicks GTK's address bar (y 53): that file fails at "Ladybird did not
open the typed address" in both browsers on a Qt desktop (Ladybird agent, run by hand). The test's
Qt positions are in port/ladybird `f7369734a` and come with the seed round. So 019f merges with
`python-browser` and `desktop-browser` failing ("Just merge, and fix later", the owner).

A third, 12:20: `demos/rts/test/rts-browser.mjs` compiles its layout and input probes in rts-build
with `-I/usr/include/SDL2`, but rts-build now installs sdl2-x11 (`bc0c17eeb`), whose headers are
under `/usr/include/sdl2-x11`: "'SDL.h' file not found". The test is to take sdl2-x11's paths (its
`sdl2-config` under `/usr/lib/sdl2-x11/bin`); fixed on main after the merge, checked against
019f's catalog in both browsers.

A fourth, 13:40: `desktop-donna-browser` in both browsers, "the nested shell answers". The screenshot
at "the nested prompt" (`work/integrate-018/build/desktop-evidence/chromium-donna-prompt.png`) shows
no Donna window on the screen at all, only the package manager with Donna installed. Likely the
window class amy-gui passed to what it opens, which placed windows off the screen; that is fixed in
feature/ladybird-desktop `db0411224`, in the seed round. The seed round's run decides; the same
screenshot shows Lean's tile icon as noise.

Corrected by the desktop agent (read-only on 019f's evidence): not the window class (Donna is GTK 4,
whose class GDK sets itself). The test took the wallpaper's stars and labels in its box for the
nested prompt 6 s after the press (screenshots 12:39:30 and 12:39:36; Donna's window takes 9–10 s),
then typed into whatever had focus. Its fix (wait for Donna's focused window, read lines inside its
frame) goes in with feature/ladybird-desktop's next commit and runs in the seed round. Lean's tile is
lean4's wordmark (thin black lines on transparency), replaced by vscode-lean4's logo there.

In the GPU stage, 14:41: `godot-projects-browser` passed Airtime and Lantern Drift in Chromium and
Airtime in Firefox, then Lantern Drift in Firefox selected `HUD` where its node click expected
`Camera` (the clipboard step, line 123). Chromium passed the same scene, so likely a Firefox timing of
the scene tree; rerun alone in Firefox once the round ends to tell a flake from a defect.

The two GPU failures, rerun alone on 019f's catalog (15:30, :148): all 9 GPU tests of Godot and
PhotoCraft passed in both browsers, `godot-projects` and `photocraft-gpu` included. So the Firefox
node click was timing. PhotoCraft's "Destroyed texture [1600x900] used in a submit" in Chrome is
intermittent; it points at a race between a surface's resize and a frame's submit in gpu@0's
worker, to watch in the seed round's GPU stage (gpu@0 changed again there with SHOW).

## Closed (1 December 2026)

Moot: 019e was folded into round 019f, merged into main in `2f2e563da`; v0.1.9 is released.
