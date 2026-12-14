# desktop-xonotic: a replay under load ran past its stage's fixed 600 s

- STATUS: CLOSED
- PRIORITY: 380
- TAGS: tests,gpu,bug,0.1.11

## Closed, 15 December 2026

Done: fix/xonotic-stall merged (c8f1cdc85), desktop-xonotic 40 of 40 quiet and beside 16 busy loops,
and round 11n's GPU stage passed it (c9fb364ae).

## State (13 December 2026, 16:47)

Ready to merge: the series and the once-per-browser runs passed (below). Done on fix/xonotic-stall
(work/laneb-stall); verified on fix/xonotic-stall-run (work/laneb-stall-run: round 11i's pins and
images with this branch's test commits), not to be merged.

## Seen

fix/x-text-input's gate (tasks/20261210-164905-x-text-input), desktop-xonotic on :154 beside round
11i's images stage, load average 20 to 25 (work/evidence-2026-12-12/xonotic-gate/):

- Chromium run 1 passed in 922 s; it replayed the window at 14.8 fps (25 to 35 at load 2 to 15 the
  night before), gpu@0 16.4 frames a second at the stage's end.
- Chromium run 2 failed at 14:24 after 895 s: `replay-window: it did not end`, the stage's fixed
  600 s. Its screenshot shows the replay still drawing the match, the match's clock at 13:50. The
  message said nothing more: not whether gpu@0's frames kept coming.

- Chromium run 5 failed the same way at 15:11 after 903 s, with the rates message (the gate's runs
  from 4 on): gpu@0 drew through all of replay-window's 600 s, 182 looks, 8.4 frames a second on
  average (1.4 to 20.4), none without a frame but the first 3 s from its command. The replay was
  slow, not stalled. Runs 3 and 4 passed (replays at 15.9 and 22.3 fps).
- Chromium ended 8 of 10, both failures this one. Firefox run 2 failed it too at 18:39, beside
  dolly-fixes-11k-ten's 12 busy loops on every CPU (load 20 at its start): gpu@0 drew through all
  600 s, 211 looks, 11.0 frames a second on average (1.0 to 16.7), none without a frame but the first
  3 s. Firefox run 1, quiet, had replayed the window at 35.9 fps.

A replay is the engine's benchmark (`-benchmark`): it draws the recording's frames as fast as the
machine lets it, so its length follows the load; the match stages are the game's own clock (defers
of 120 s and 60 s). The fixed limits (300 s, 300 s, 600 s, 900 s) were each a guess at how slow a
machine would be.

## Change (demos/desktop/test/desktop-xonotic-browser.mjs)

- A stage fails when gpu@0 has drawn no frame for 120 s, not after a fixed time. Measured quiet
  (work/evidence-2026-12-11/xonotic-hunt/end-3, Chromium): a replay's first frame came 2.4 s after
  its command, and no later wait for a frame was over 1 s. The page's overall deadline (gpu-desktop.mjs,
  the desktop's browser closed after 30 minutes) stays.
- Any stage failure, that deadline's included, names the stage, gpu@0's frames a second between
  looks and the looks.
- Each stage's line prints its longest wait for a frame, which the series below measure.

Checked against a stand-in page (gpu-desktop.mjs replaced, scratch only): frames stopping after the
third look failed match-window with the stall message, rates and looks; frames flowing ran all four
stages to their ends, longest wait 0 s.

## The desktop's start (gpu-desktop.mjs desktop())

The gate's Firefox run 3 failed at 18:43 before Xonotic: the page's boot did not reach ready or
failed in desktop()'s fixed 240 s (load 26.6, dolly-fixes-11k-ten's 12 busy loops on every CPU and
lane A). It left no screenshot and no page text, so slow and stuck could not be told apart.

First step (this branch): the three waits of the desktop's start (the page's boot, 240 s; its
display, 120 s; its taskbar, 120 s) look once a second at the page's status and boot log
(#bootstrap-log). Past its limit a wait takes a screenshot and says how long the status and log had
stood still and what they showed; each start prints how long its steps took and the longest the
status and log stood still in each. Checked against a stand-in page (scratch only).

Measured (13 December, work/evidence-2026-12-12/xonotic-stall/boot.txt, the start alone, five per
browser each way, pinned to CPUs 0-7): ready in 2 to 9 s quiet and 4 to 13 s beside 16 busy loops
on CPUs 0-7 (load up to 28), the status and boot log never still for more than 3 s, the display
within 1 s, the taskbar within 12 s. A start barely slows with the load, unlike a replay: the three
waits stay fixed, as hang detectors at 18 times the slowest start or more (coordinator). Run 3's
240 s was a hang: tasks/20261212-172244-firefox-boot-hang.

Tests that call desktop() (all once per browser on this branch before the merge, desktop-xonotic
ten quiet and ten loaded per browser): desktop-airtime, desktop-blender, desktop-clipboard,
desktop-donna-wine, desktop-gpu-window, desktop-xonotic, desktop-zero-ad. Tests that import other
helpers of gpu-desktop.mjs, unchanged here, once per browser too: desktop-browser,
desktop-category-apps (Chrome only in the suite), desktop-donna, desktop-fullscreen, desktop-games,
desktop-latency (prints, judges nothing), desktop-packages, desktop-phone, desktop-window,
system-monitor, pi-desktop.

## The series (13 December, work/evidence-2026-12-12/xonotic-stall/summary.txt, notes.txt)

desktop-xonotic on fix/xonotic-stall-run (round 11i's images and pins with this branch's test),
alone on :154, pinned to CPUs 0-7 (Playwright's browser log from loaded Chromium run 4 on):

| | runs | each run | window replay | load | longest wait for a frame per stage (match-window, match-fullscreen, replay-window, replay-fullscreen) |
|---|---|---|---|---|---|
| quiet Chromium | 10 of 10 | 730 to 841 s | 24.5 to 33.7 fps | 2 to 23 | 0, 1, 0, 0 s |
| quiet Firefox | 10 of 10 | 673 to 725 s | 52.4 to 60.5 fps | 2 to 4 | 0, 0, 10, 0 s |
| Chromium, 16 busy loops | 10 of 10 | 990 to 1081 s | 9.6 to 11.6 fps | 9 to 35 | 3, 2, 4, 3 s |
| Firefox, 16 busy loops | 10 of 10 | 989 to 1122 s | 11.1 to 13.1 fps | 21 to 26 | 2, 0, 13, 3 s |

Every loaded replay at or below the gate's 14.8 fps (8 loops gave 16.1, a probe, not counted). No
run reached 25 of its 30 minutes, so the page's deadline stays. Not results, and redone: quiet
Chromium run 3 (stopped for round 11m's window), loaded Chromium runs 4 to 7 the first time (beside
lane A's loaded series as well, load 30 to 50: run 6 lost its WebGPU device,
tasks/20261213-005832-chromium-device-lost-load; run 7 failed to take a screenshot in Chrome).
Firefox's 10 to 13 s waits are its pause after Xonotic starts.

## Once per browser (13 December, work/evidence-2026-12-12/xonotic-stall/once.txt)

Every test that imports gpu-desktop.mjs, once in each browser on :154 after the series, quiet (load
2 to 7): all passed, desktop-category-apps in Firefox skipped by its own design (exit 77, "needs
Chrome on the GPU"; the suite runs it in Chrome only). Those calling desktop() started ready in 2 to
3 s: desktop-airtime, desktop-blender, desktop-clipboard, desktop-donna-wine, desktop-gpu-window,
desktop-zero-ad (and desktop-xonotic, the series). The others: desktop-browser, desktop-category-apps
(Chromium), desktop-donna, desktop-fullscreen, desktop-games, desktop-latency, desktop-packages,
desktop-phone, desktop-window, system-monitor, pi-desktop.

## Completion

- Gate runs 4 and later: whether a stage that did not end was still drawing (run 5: drawing).
- desktop-xonotic ten of ten per browser alone on :154, quiet and beside the busy loops, with each
  run's length, its window replay's fps and each stage's longest wait recorded here.
- If any run gets past 25 of its 30 minutes, the page's 30-minute deadline is the next fixed limit:
  replaced on this branch by a stall rule for the whole run (not a larger number), then the series
  again.
