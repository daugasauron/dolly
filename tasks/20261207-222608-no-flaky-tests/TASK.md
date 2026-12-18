# No flaky tests: the GPU stage and the suites pass every run, and the GPU stage takes far less time

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: tests,gpu,0.1.11

## State (8 December 2026)

Open. The owner, 8 December: "The GPU tests seem horrible tbh. Always flaky and time consuming.
Create a task to fix this. There should be NO flaky tests in the suite."

Branch fix/gpu-tests (work/xonotic-stages, merged into main at 5ee83260f), its first five commits:
- 01f3ffb69: desktop-xonotic types the match and each replay as its own command, each ending by
  filling Ghostty with a colour of its own, and types the next only once that colour shows.
- 76a52c65f, c09118e9e: godot-gpu presses F5 for two minutes at most; then it measures whether the
  editor still draws and fails with that and the tail of /tmp/run.out.
- 94ae8394c: a failure's screenshot names its test, so a later failure keeps it.
- 25c1f6c11: airtime's close button that did not close the window says which half held (the
  focused frame, the pixels changed, the pointer lock).

The hunt (work/rc0110/hunt.sh, from 9 December after the 0.1.10 candidate): round 10o's commit
with these five, each test that failed in round 10 alone, in each browser, on :148 under the lock:
xonotic, airtime and godot 10 times, games, clipboard and local-llm 5, photocraft 3. The browsers'
own logs kept (`DEBUG=pw:browser`), to compare a failure with passes. Results in
work/rc0110/hunt/summary.log, a directory a failure.

Its result (9 December 00:35 to 06:47, fbc49a236): 94 of 96 runs passed. Every run of
airtime, godot, games, clipboard, local-llm and photocraft passed in both browsers; desktop-xonotic
failed 2 of 20:
- Chromium run 3, match-fullscreen: 4 samples of the world, 5 needed. Chromium's fullscreen stage
  had 14 to 25 in the passing runs, Firefox's 31 to 32, and the GPU's load (nvidia-smi each second)
  was that of a pass: the game drew alike, the test's looks missed it. With e9e7e7917 (each look
  logged), the test failed again so after the hunt (work/rc0110/after-hunt/xonotic-chromium-2.log):
  24 looks, each the world (43,000 to 60,000 colours; its kept frame is the whole match, drawn
  right), 21 of them under the 900,000 changed pixels a fullscreen look needed to be sampled. The
  world's dark ceiling and shadows are near the desktop's colours, and a frame changed as few as
  773,000 of 1,440,000 pixels. No flicker: the bound was wrong.
- Firefox run 4, match-window, 58 s into the test: the match's window opened with the taskbar, and
  the next look had none, which the test reads as the match gone fullscreen. Firefox's menu
  screenshot was a uniform grey in round 10o and the hunt's run 3, both passes.
  work/rc0110/xonotic-fullscreen-probe.mjs looked at the menu every 0.5 s for 30 s, 10 times in
  Firefox and 3 in Chromium (after-hunt/probe-*.log): it never went fullscreen, and config.cfg
  always kept vid_fullscreen 0. In every Firefox run, one look in the menu's first 1.5 s took
  10.5 s, and the look after it found the display nearly blank (180,000 pixels changed where the
  menu has 747,000; 9 runs) or the taskbar gone (run 2). Chromium's looks came every 1.2 s with no
  such frame. One look on that frame ends a stage that waits for the taskbar to go: the cause of
  the failure, and likely of the grey menu screenshots. What Firefox does for those 10 s is not
  known; the owner played Xonotic on 9 December and found it fine. c079cd585 keeps the screen when
  a stage is over at its first look.

ff3040695 (fix/gpu-tests) fixes both: a look is sampled at 400,000 changed pixels in fullscreen too,
and the window's stage ends when gpu@0 shows its box, which it does only for a window covering the
screen. work/rc0110/xonotic-10.sh ran it 10 times alone in each browser (9 December 08:49 to 12:40,
aed307084): 20 of 20 passed (xonotic-10/summary.log). fix/gpu-tests merged into main, 5ee83260f.

Left for "Done when": games, clipboard and local-llm 10 runs (5 so far), photocraft 10 (3), the
GPU tests that did not fail in round 10 and each suites test 3; then three rounds, the GPU stage
under 60 minutes.

Godot's "refusing dma-buf with software rendering" (Firefox) is printed in passing runs too: not
the cause of 10i's hang.

Each test's time alone: xonotic 11 min a browser, local-llm 4, clipboard 2.8, godot 2.6,
photocraft 1.8, games 1.1, airtime 0.6.

## Evidence

Round 10 of 0.1.10 ran the GPU stage (`scripts/round.sh gpu`: the tests one at a time on Xvfb :148,
in Chromium and Firefox) 13 times from 6 to 9 December, and two runs passed (10m's rerun, 10o). Each took 104 to 133
minutes (`build/round-seed10h.log`, `round-seed10i-b.log`, `round-seed10.log` in work/night-1201). The
suites stage takes 108 minutes and failed once. Each run overwrites `build/round/gpu.log`, so the
runs of 6 and 7 December left only the failures the tasks recorded:

- desktop-xonotic: Firefox's page black after the fullscreen replay (7 Dec); the window framed just
  after the test's 10 s wait (10h, now 30 s); Chromium's fullscreen frames read as "shown" (7 Dec,
  alone). Task xonotic-test-flaky.
- local-llm: Chromium out of GPU memory. A bug in the engine's client, fixed in ea399a18e. It failed
  again in round 10n (8 Dec), so a second cause: Chrome frees a destroyed buffer's memory only when
  the device next ticks, and an idle device does not, so the refused million-token engine's 11 GB
  stayed until the next model's first allocations had failed (alone: 1 of 3 runs failed, all 3 had
  the errors; work/llm-probe/build/probe-before/, nvidia-smi each second). Fixed in f59ee7130:
  gpu@0 submits after a release, and the memory is freed within a second (3 of 3, probe-?.log).
- godot-gpu: Firefox at the editor step past the test's 25-minute deadline (7 Dec, 10i). In 10k both
  browsers took 5 minutes together, so it hung rather than ran slow. The stack (gpu-10i.log) is
  at godot-gpu-browser.mjs:270, the loop pressing F5 every 3 s until the 2D game's 640-wide
  window takes the page: the game never showed in 25 minutes. The test keeps no /tmp/run.out
  when it fails, so why the editor did not run it is unknown; first, bound that loop and print
  run.out.
- desktop-airtime: Chromium, the click on the title bar's close button did not close the window
  (10i). Not traced.
- desktop-clipboard: Chromium, Pi's typed 0.65 became 65 in GridCraft (10k). GridCraft drops a
  slow frame's keys; fixed in Pi's tool, 13f3af4a0.
- theme-browser (suites): the frame read before printf's blocks were drawn; fixed in 91ab82e55.
- dso-browser (suites, 10l, 8 Dec): the signals fixture killed `git update-index` as soon as
  index.lock appeared, and the lock stayed. Git creates the lock before it installs the handlers
  that remove it, so a signal in between finds none. Fixed in 38ad42ff5: the fixture waits for
  Git's trace2 `do_read_index`, which comes after both.

Two of these were bugs in Dolly that the tests found (local-llm, Pi's typing). The rest wait by fixed
sleeps and deadlines (the clipboard test's 30 s, the window frame's 10 s, Godot's 25 minutes) or
find state by reading pixels (accent-coloured frames, sampled colours), so a slow frame or a late
window fails them.

Time in 10k, each test file in both browsers: desktop-xonotic 23.6 min, godot-flyover 9.7,
deep-hedger 8.0, local-llm 7.3, desktop-zero-ad 7.3, desktop-gpu-window 6.1, godot-gpu 5.2; the
other 27 under 4 each.

## Approach

1. Measure first: each GPU test 10 times alone in each browser on :148, every failure's log and
   screenshot kept. round.sh keeps each run's logs instead of overwriting them.
2. A test waits for the program's own signal (a file, a log line, a window title, a frame count)
   rather than a sleep or a pixel guess, and a failure names the signal that never came.
3. A cause in Dolly or a port is fixed there, as the local LLM's was.
4. No retries and no skips: a test is made deterministic.
5. The GPU stage under 60 minutes, Xonotic's 24 first.

## Done when

- Each GPU test passes 10 runs in a row in each browser on :148, and each suites test 3, recorded here.
- Three rounds in a row pass their suites and GPU stages with no rerun.
- A round's GPU stage takes under 60 minutes.

## Closed, 9 December 2026

Moved to `tasks/20261209-125055-tests-audit` (the owner, 9 December: an audit of every test, whether it
earns its time; flaky tests are part of it). What this task left: games, clipboard and local-llm to 10
runs alone (5 so far), photocraft to 10 (3), the GPU tests that did not fail in round 10, each suites
test 3 times; then three rounds with no rerun and a GPU stage under 60 minutes.

## Reopened, 16 December 2026: one screenshot after a wait or a sleep (lane A)

Round 11q's GPU stage failed desktop-clipboard's "a key held through XTest types once" in Firefox.
Rerun alone on its images, 1 of 10 failed the same way (load 12, beside a build). The verdict's
wait ended on a screenshot with 42,560 pixels of the right colour and 70 of the wrong. The
assert's fresh screenshot then had under 500, while the screenshot taken at the failure shows the
shell's 6 and its green line. A loaded Firefox's screenshot of the display can lack the frame the
ones around it have, and a test that judges one screenshot alone fails on it
(work/evidence-2026-12-16/clipboard-held/).

- Done (fix/clipboard-verdict): desktop-clipboard's verdict is now the screenshot's that ended the
  wait. desktop-gpu-window waits up to 10 s for its change instead of keep(), 500 ms and one
  changed(). The other desktop tests read the page's painted frame (snapshotDisplay), not a
  screenshot.
- Next conversion: the office GPU tests take one screenshot after a fixed sleep, which is the same
  risk:
  - wordcraft-gpu: shownShades of the ribbon and margin, then shownColor of the page;
  - gridcraft-gpu: the ribbon and cells, then an empty cell and Sales' header;
  - deckcraft-gpu: the ribbon and slide, then the slide and its band.
  Each waits for its colour instead, and keeps its first-frame theme check on the frames it waits for.
- Open: whether Firefox's compositor also shows the frame that the screenshot lacked. A diagnostic
  pairs screenshots with __dolly.frame() and an x11grab of the display, beside the GPU stage's
  neighbours (work/evidence-2026-12-16/clipboard-neighbours/).

## 16 December, later (lane A)

fix/clipboard-verdict's reruns on round 11q's images: desktop-clipboard 3 in Firefox (the held-key
verdicts 42,560 right and 70 wrong each; one run failed on a lost key, tasks/20261215-204302-xsdl-lost-key),
desktop-gpu-window 3 per browser, all passed (work/evidence-2026-12-16/clipboard-verdict/).

Whether Firefox's compositor shows the frame a screenshot lacked: 10,000 screenshot and painted-frame
pairs (__dolly.frame()) on a still screen, beside the GPU stage's neighbours, found no short frame in
either, nor did the x11grab of a quiet run (work/evidence-2026-12-16/clipboard-neighbours/diag/,
frame-diag/alone/). A still screen cannot show a stale screenshot. Queued (lane A stopped): the failing
pattern, a block drawn, then five screenshots beside the painted frame at once, 150 rounds:
work/evidence-2026-12-16/diag-tests/frame-diag2-browser.mjs in a tree's demos/desktop/test/, e.g.
`DISPLAY=:151 DOLLY_BROWSER=firefox flock /home/daug/dev/dolly/work/gpu-151.lock node
demos/desktop/test/frame-diag2-browser.mjs 150` in work/lanea-r11p; short frames are saved beside the
log as frame-diag2-*-shot.png and -painted.png. A short screenshot with a whole painted frame is the
screenshot's; both short would be a frame Dolly painted.

## Firefox FATAL "invalid array type for the operation" (17 December, 22:48)

Round 16c's ending (Firefox), round 16's libc-test (Firefox) and libc-test alone (Firefox, run 10 of
10 failed in 25 s; Chromium 10 of 10) ended the runtime with "TypeError: invalid array type for the
operation". Cause: the process supervisor's doorbell loop (page/process-supervisor.mjs, #launchWorker)
answered a call that ended its caller (a SIGKILL it sent itself, its failure); #disposeThread nulled
the thread's control, and the loop then armed Atomics.waitAsync on it again. Where the answer ran as a
microtask (the doorbell rung before its wait was armed) the TypeError was the runtime Worker's
uncaught error; otherwise an unhandled rejection. Not Firefox's: 100 `sh -c 'kill -9 $$'` in a row
ended the runtime at once in both browsers (Chrome: "null is not an int32 or BigInt64 typed array";
build/probe/sigpipe-fatal.mjs in night-1201). Fixed in 9ceaa4090 (round/seed-10): the loop stops once
its thread is disposed; 500 such in each browser after it, no error. test/ending-browser.mjs's SIGKILL
entry ends 100 children so first: without the fix it failed at once in Chromium, with it passed in both.

## Round 16e's gpu stage (18 December, 02:27)

Round 16e (9ceaa4090): seed, images, compiler, lint and suites passed; the gpu stage failed two
tests. The first round on Firefox 162.0.1: the snap refreshed itself from 159.0.1 at 19:59 on 17
December, between rounds 16d and 16e.
- thread-workers, Firefox's 6 GiB run: alone 0 of 10 (3 hung, 7 FATAL with an empty message from the
  display's paint). The threaded process commits 4 GiB (16 and 8 refused) and the rest of the page no
  longer fits: unlimited, the content process peaks at 19.4 GiB, 16 of them the process's; under
  8 GiB the same 4 GiB commit passes. Firefox sets its content processes no data limit (unlimited in
  /proc/PID/limits); prlimit models Chrome's sandbox, which caps a renderer's sum. On a small machine
  Linux's overcommit heuristic weighs each allocation alone. The limited run is now Chrome's alone:
  4035de642 (fix/round-16e-gpu); both browsers pass alone after it.
- godot-gpu, Chromium: the editor did not quit on Ctrl+Q after the game, 20 minutes to the test's
  deadline, which closed the browser (the error seen was the pending editor command's "Target
  closed"). Round 16d's Firefox failure was the test's own: F5 every 3 s with one look between, and
  the 2D game's 300 frames at 177 a second came and went unseen (the game ran again and again in
  run.out). The fix (fix/round-16e-gpu): each F5 is watched for 3 s at 100 ms; the final quit is
  bounded to a minute and, failing, reports the frames drawn and a screenshot (8e3879626). Alone 10 of 10
  in both browsers (02:26 to 03:16). Both merged into round/seed-10 (8167f3756); the gpu stage again from 03:16.

The gpu stage again (round16f, 03:16 to 04:10): 36 of 36 passed. The verdict wanted one chain (seed to
suites had run on 9ceaa4090), so seed to suites ran again on 8167f3756 (round16g, all passed); verdict
passed at 04:59 (06:26: merged into main, ede63fca2).

## Closed (18 December 2026, 18:59)

Done for round 16: every failure of its stages was fixed and the verdict passed (8167f3756); a flaky test found later gets its own task.
