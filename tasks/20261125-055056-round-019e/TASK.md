# Round 019e on integrate/0.1.9b: Ladybird, its desktop, the time zone in the runtime, libcurl's, Go's and Janis's fixes

- STATUS: OPEN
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

Conflicts were pins, resolved hunk by hunk to one side and repinned (`scripts/update-recipe-pins.mjs`).
Two hand resolutions: `gtk-build` keeps the host clients `port/ladybird` moved there, and the desktop
recipe takes Ladybird's lines and `http@0` without `timezone@0`.

## Done when

`scripts/round.sh verdict` passes and main merges it. The tasks it settles are then closed with the round
as evidence: ladybird-app, ladybird-owner-1125, desktop-names-favorites (its names part), timezone-runtime,
go-blocking-read.
