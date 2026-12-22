# Apps area: home-planner, pi, cyndi, local-llm, personas, codex, closed-source-agent, the Craft apps, photocraft, tools, studio, speech, sendmail, chromium, imagemagick, tesseract, typst, duckdb, ffmpeg, rclone

"Before" and "expected" are the round's seconds and the estimate made without a browser. "Measured" is 22 December, each run alone (two to
three files at once beside image builds, load 20 to 44); no run failed. Rows with "-" were removed, merged or not changed. PhotoCraft:
the last ten runs are with the tightened check below.

"Chrome alone" means `browser: process.env.DOLLY_BROWSER` (demoTest's default is Chrome), so
`DOLLY_BROWSER=firefox node FILE` still runs these in Firefox. The GPU ones of home-planner,
gridcraft, deckcraft and photocraft, plus speech and local-source, are Chrome only, with no switch.

| file | s before | the claim it alone proves | verdict | what changed | s expected | measured s (mean, max; passes) |
|---|---|---|---|---|---|---|
| home-planner/home-planner (gpu) | 624 | Pi, plan and 3D view work together: login, upload, drag, pen, the agent's edits, a catalog model, a Blender render, the plan saved | FASTER | 1066 lines to about 525; Chrome alone; one Blender render, not four and a cancel. Gone: Firefox, sliding leaves, doors clicked in 3D, cut walls, eye level, eraser, Tiles, Objects tiles and card, pick and notch, pen on a picture, render cancel, made-to-measure models, the person's own GLB, JPEG preview. New: the saved file's contents are read, the door clicked in the plan shut in them; undo gives `plan`'s listing back as it was before an edit | 125 | 140, 164; 11 of 11 |
| local-llm/local-llm (gpu) | 400 | the engine computes on each browser's WebGPU; Pi does a task on it; /local installs, switches and reloads | FASTER | engine proof in both browsers; Pi's path in Chrome alone. Gone: hint-only start screen, 1.6 GB session save and restore, second engine proof, first.txt task, temperature, the refused 1M context | 190 | 178, 214; 11 of 11 |
| local-llm/local-source (gpu) | 73 | the same as the next row | REMOVE from the gpu stage | it ran Chrome headless there a second time | 0 | - |
| local-llm/local-source (suites) | 40 | /local downloads from a URL: broken off, continued, wrong hash refused | FASTER | Chrome alone, headless software adapter | 20 | 50, 56; 10 of 10 |
| local-llm/amy | 15 | llama and pi-llm install alone | KEEP | - | 15 | - |
| cyndi/cyndi | 350 | kernel, cells, pip line, upload, vim keys, tables, save and reload | FASTER | Chrome alone; humanize from the real PyPI gone (it needed the internet) | 150 | 188, 225; 10 of 10 |
| cyndi/cyndi-console | 134 | the console's cursor, Pi installed in it, copy, a 16 KB paste | FASTER | Chrome alone; Pi's /login gone (a pasted key is home-planner's and pi's) | 48 | 61, 76; 10 of 10 |
| pi/pi | 274 | Pi's tools, logins, streaming TUI, Claude on OpenRouter; now a saved conversation too | FASTER | Chrome alone; takes in pi-session; the skill's amy/make/cc/gpu section and the 12 made sessions gone; the first and last Claude model, not each | 80 | 97, 121; 10 of 10 |
| pi/pi-session | 38 | a conversation survives a save; AGENTS.md is sent | MERGE into pi | deleted, with fixtures/pi-sessions.mjs | 0 | - |
| pi/pi-desktop | 144 | Pi's desktop tools act on the screen and see it | FASTER | Chrome alone; the first message is Pi's argument, so a fixed 15 s wait is gone | 50 | 59, 64; 10 of 10 |
| pi/ask-user | 62 | ask_user, show_html and upload through the page | KEEP, both browsers | the one test left that runs Pi in Firefox | 62 | - |
| pi/frontend | 44 | docs/npm.md's recipe: only declared requests, no secret shown | FASTER | Chrome alone | 21 | 20, 22; 10 of 10 |
| pi/amy | 19 | pi-dolly installs alone | KEEP | - | 19 | - |
| photocraft/photocraft-gpu (gpu) | 212 | draws a photo on the GPU, inverts it, opens and saves a file | FASTER | Chrome alone; waits on pixels, not 30 s and 15 s sleeps; asserts the wave shows and is inverted. Gone: clipboard, save on quit as JPEG | 30 | 15, 16; 21 of 21 |
| photocraft/photocraft-touch (gpu) | 35 | a tap lands on the pixel under it | REMOVE | test/phone-browser.mjs has the tap and the bar's keys, test/pointer-browser.mjs the point in a gpu@0 frame; the two together on one program are proved nowhere now | 0 | - |
| wordcraft/wordcraft-gpu (gpu) | 49 | the Craft platform in both browsers: clipboard both ways, AltGr, save | KEEP, both browsers | unchanged; it stands for the other three in Firefox and for the clipboard | 49 | 60, 60; 1 of 1 |
| gridcraft/gridcraft-gpu (gpu) | 90 | a cell edited, the formula computed, saved | FASTER | Chrome alone; copy and paste gone | 20 | 19, 22; 11 of 11 |
| deckcraft/deckcraft-gpu (gpu) | 43 | a slide's text typed, saved | FASTER | Chrome alone; copy and paste gone | 15 | 14, 14; 11 of 11 |
| tools/amy | 168 | each package works installed alone | KEEP | takes in draco's case; see "for the coordinator" | 172 | 84, 92; 10 of 10 |
| tools/draco | 6 | gltf-undraco makes a glTF plain | MERGE into tools/amy | deleted, with draco-cases.json | 0 | - |
| tools/cast-emulation | 26 | cc --dolly-cast-emulation with dlopen and libffi | FASTER | Chrome alone | 13 | 14, 17; 10 of 10 |
| studio/studio | 91 | lint, Neovim, dollyfile-build and its result tab | FASTER | Chrome alone; literal file names are literal-filenames.test.mjs's | 37 | 36, 38; 10 of 10 |
| closed-source-agent/closed-source-agent | 95 | nothing sent before a key; the typed key; a tool turn | FASTER | Chrome alone; the `p` start gone (it showed upstream's check failing) | 33 | 35, 39; 10 of 10 |
| codex/codex | 57 | the TUI, device login, refresh | FASTER | Chrome alone | 28 | 30, 32; 10 of 10 |
| codex/amy | 17 | codex installs alone | KEEP | - | 17 | - |
| speech/speech | 58 | text while it is spoken; a refused microphone | FASTER | Chrome alone (the device in both browsers is test/microphone-browser.mjs's) | 26 | 26, 26; 10 of 10 |
| sendmail/sendmail | 45 | JMAP: envelope, Bcc removed, wrong token | FASTER | Chrome alone; the boot without the credential gone (test/http-policy.test.mjs) | 10 | 10, 13; 10 of 10 |
| tesseract/tesseract | 20 | reads English and Japanese scans | FASTER | Chrome alone | 9 | 9, 11; 10 of 10 |
| ffmpeg/ffmpeg | 18 | encodes, decodes, links | FASTER | Chrome alone | 8 | 11, 16; 10 of 10 |
| typst/typst | 16 | a document to PDF and PNG | FASTER | Chrome alone | 7 | 7, 8; 10 of 10 |
| chromium/amy | 16 | gn builds a program | KEEP | - | 16 | - |
| rclone/rclone | 11 | bisync both ways over WebDAV | FASTER | Chrome alone | 5 | 6, 7; 10 of 10 |
| duckdb/duckdb | 10 | SQL over CSV, JSON, Parquet, SQLite, xlsx | FASTER | Chrome alone | 4 | 5, 6; 10 of 10 |
| imagemagick/imagemagick | 8 | formats, resize, compose | FASTER | Chrome alone | 4 | 4, 5; 10 of 10 |
| personas/interview | 1 (skipped) | an interview from setup to report | KEEP | Chrome alone; it skips unless the persona's site is built, so rounds never run it | 1 | - |

READMEs touched: photocraft (the deleted test's link, what the GPU test does), cyndi (no longer "in
Chrome and Firefox"). demos/studio/test/studio.test.mjs also shows as changed: another agent's.

## Totals (seconds of test time)

- GPU stage: 1526 before, 429 expected, 426 measured.
- Suites: 1783 before, 855 expected, 882 measured.
- Together: 3309 before, 1284 expected, 1308 measured (unmeasured KEEP files counted as expected).

## For the coordinator: lines in files I may not edit

demos/run-browser-tests.mjs
- `display`: delete photocraft-touch and local-source. home-planner, deckcraft-gpu, gridcraft-gpu and
  photocraft-gpu: `both` becomes "a GPU window on a hardware adapter, in Chrome".
- `withoutDisplayToo`: delete local-source (off `display`, it runs in the suites by itself).
- `longestDisplay`: delete photocraft-gpu; put local-llm and home-planner by their new times.
- `longest`: delete studio and ask-user (each about a minute or less); cyndi and tools/amy stay.
- `busy`: local-llm stays.

test/amy-sessions.mjs: `amyCases` now runs in Chrome only (the coordinator's change), about 120 s off
this area's five amy files, not counted in the totals above.

## Margins measured
- home-planner: while Blender renders, the longest time without a new frame is 0 to 715 ms (5000 allowed). In its picture blue is 0.000 of
  the wall (below 0.1) and 0.413 of the window (above 0.3), the cube 1675 pixels (above 300). Back in 3D 0.017 of the picture differs (below 0.15),
  turned 0.133 to 0.140 (above 0.05).
- photocraft-gpu: the photo's light share is 0.55 to 0.59 (0.3 to 0.9 allowed), inverted its dark share 0.67 (0.4 to 0.9) and light 0 (below
  0.15). The first check, light above 0.15, passed on a blank white canvas in 5 of 11 runs, so it was replaced.
- local-llm: the agent's task was done at the first attempt in every run.
- pi-desktop's first message as Pi's argument and local-llm's start from the recovery shell work, ten times of ten.

## Unsure
- Fixed waits remain where no state could be read (Ctrl+S in the Craft apps, 5 s; Pi's /login panes).
- Firefox no longer runs cyndi, codex, studio, closed-source-agent, the planner or three Craft apps.
