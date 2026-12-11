# Round 11d's three failures: Firefox speech lost sound, Chromium flyover frames uneven, 0 A.D.'s test read a null message

- STATUS: OPEN
- PRIORITY: 400
- TAGS: bug,test,round,0.1.11

Round 11d (night-1201, round/seed-10 at eb5bd498e, 13:13 to 14:52 on 11 December 2026) failed
three tests. It is the first round with fix/firefox-boot-stall (f5c7e1c7c): the page, not the
runtime Worker, makes the memory grower and the GPU Worker. Evidence of the runs alone:
work/evidence-2026-12-11/triage-11d/ (summary.txt, one log a run).

## 0 A.D. graphics: found and fixed

`demos/zero-ad/test/0ad-graphics-browser.mjs` failed on the page error "Cannot read properties
of null (reading 'type')", 3 of 3 runs alone. The stack (a preloaded pageerror hook) is the test's
own init script: it wraps the page's Worker and read `data.type` of every message. The memory
grower, now the page's, posts `null` once it has loaded. Dolly is right; the wrapper assumed every
message an object. Fixed in the wrapper (`data?.type`), and in the two others like it:
0ad-large-match-browser (on demand) and test/snapshot-stream-browser (core suite; its listener
threw too, but the test counts no page errors).

## Godot flyover (Chromium): frames uneven in the round, even alone

In the round: 1648 frames, median 13.5 ms, p95 33.0, 419 over twice the median, while
local-llm's WebGPU inference ran on the next display. Earlier rounds: at most 19. Alone: 3 of 3
passed, 4 to 6 over twice the median.

## Speech (Firefox): sound lost in the round, none alone

In the round the sentence was transcribed whole, then speech-to-text said "(0.8 s of sound were
lost: the model fell behind)": microphone@0's ring overflowed before the program read it. It
passed in the seven rounds before (18.6 to 21.8 s). Alone: 3 of 3 passed.

## Next

0ad-graphics and snapshot-stream ten runs alone on 11d's images with the fix; flyover and speech
seven more each, for ten. Then round 11e on main merged into round/seed-10 (no image rebuilds).
