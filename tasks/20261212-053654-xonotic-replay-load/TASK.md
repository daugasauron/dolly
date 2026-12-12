# desktop-xonotic: a replay under load ran past its stage's fixed 600 s

- STATUS: OPEN
- PRIORITY: 380
- TAGS: tests,gpu,bug,0.1.11

## State (12 December 2026, 14:40)

The change is on fix/xonotic-stall (lane B, work/laneb-stall). Next: desktop-xonotic ten runs per
browser alone on :154, quiet and beside a round's load; until then not ready to merge.

## Seen

fix/x-text-input's gate (tasks/20261210-164905-x-text-input), desktop-xonotic on :154 beside round
11i's images stage, load average 20 to 25 (work/evidence-2026-12-12/xonotic-gate/):

- Chromium run 1 passed in 922 s; it replayed the window at 14.8 fps (25 to 35 at load 2 to 15 the
  night before), gpu@0 16.4 frames a second at the stage's end.
- Chromium run 2 failed at 14:24 after 895 s: `replay-window: it did not end`, the stage's fixed
  600 s. Its screenshot shows the replay still drawing the match, the match's clock at 13:50. The
  message said nothing more: not whether gpu@0's frames kept coming.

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

## Completion

- Gate runs 4 and later (an uncommitted copy of the rates message in work/laneb-xonotic): whether a
  stage that did not end was still drawing.
- desktop-xonotic ten of ten per browser alone on :154, part of them beside a round's load, with
  each stage's longest wait recorded here.
