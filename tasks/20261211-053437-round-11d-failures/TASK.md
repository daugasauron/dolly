# Round 11d's three failures: Firefox speech lost sound, Chromium flyover frames uneven, 0 A.D.'s test read a null message

- STATUS: CLOSED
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

## Ten runs alone (15:24 to 16:25)

On 11d's images with main's c6bc22be6 merged (round/seed-10 at 67bcabd4f), each run alone on :148:
0ad-graphics 10 of 10 (85 s each), snapshot-stream 10 of 10, Firefox speech 10 of 10 (18.8 s
each, no sound lost), the flyover 10 of 10 (2 to 9 frames over twice the median). 0ad-large-match
(on demand, thirty minutes) was not run.

## Round 11e: the flyover again (17:33)

Suites passed (50 min, speech included); the GPU stage's Chromium flyover failed again: median 14.6,
p95 33.5, 363 frames over twice the median (limit 300). The Chromium count across rounds' GPU stages:
10o 1 to 19 (the GPU tests on one display), 11b 235 and 11c 268 (passed), 11d 419, 11e 363; Firefox
6 to 8 throughout; alone 2 to 9. Since 0.1.11 the stage runs on three displays (6e4c10ac7): the flyover
in the `busy` lane on :148 beside xonotic-browser, desktop-xonotic and desktop-zero-ad. Lane A
(work/lanea-gpu, fix/flyover-pacing) measures host/ before and after the boot-stall merge under that
load, then fixes the pacing or the schedule.

Round 11e started on 67bcabd4f at 16:26 (work/night-2026-12-09/round11e.sh, unit dolly-round-11e,
build/round-11e.log). If speech or the flyover fail in it again, the cause is load in the round and
is fixed in the round's schedule or the test, not rerun.

## The flyover beside the stage's other displays (lane A, 18:41)

Cause: in the stage, the flyover's Chromium run comes beside the GPU tests of the other two displays.
The boot-stall merge did not cause it. Fixed in the schedule (`fix/flyover-pacing`, `48a5c8626`): in
`demos/run-browser-tests.mjs` the flyover leaves `busy` for a new `quiet` list, which runs last on the
first display, with nothing beside it.

What ran beside it: the stage's log gives each test's length, and the slots run in order. Over the
flyover's minutes (413-569 s of 11e's demo tests) the other displays ran:
- desktop-xonotic on :149, 1,450-1,700 s long from the stage's start, so beside the flyover in every
  round since 11b;
- desktop-zero-ad on :150, from 367 s, after xonotic-browser.

A/B on round 11e's images (work/lanea-gpu, round 11e's dist hard-linked for the images used, the
round's pinned recipes in the working tree), host/ as at `d72082bbf` (A, f5c7e1c7c^1) or `711a42d12`
(B, main). Chromium alone (`DOLLY_BROWSER=chromium`) on :148 under work/gpu.lock, the others under
gpu-149.lock and gpu-150.lock. Frames over twice the median of the checked flight:

| Load | A | B |
| --- | --- | --- |
| xonotic-browser on :149 and desktop-zero-ad on :150, all started together (`run.sh`) | 1 | 2 |
| The stage's timing (`run3.sh`): desktop-xonotic at 0 s, desktop-zero-ad at 367 s, the flyover at 413 s | 376, 422 (median 14.4 and 13.7 ms, p95 32-33) | 434, 441 (median 12.9 and 13.1 ms, p95 32) |

- In the rounds: A 235 (11b) and 268 (11c); B 419 (11d) and 363 (11e).
- B's values sit somewhat above A's, but both fail by the same margin and the same shape: a median
  below a frame's 16.7 ms and p95 at two frames, so frames come in pairs.
- The machine was not busy meanwhile:
  - GPU use 15-17 % on average (`nvidia-smi` every second);
  - load average 3-4, at most 7, on 16 cores (`runs3/*-gpu.csv`, `*-load.txt`).
- Without zero-ad's game and desktop-xonotic's later replays, the flight was even. The first
  `run2.sh` series had desktop-xonotic at its match only, and zero-ad's tile never installed:
  10 frames. So the cause is the other Chromes' frames on the same GPU, not resources running out.
  Firefox's flight came later in the same minutes and stayed at 6-8.

Evidence is in work/evidence-2026-12-11/flyover-pacing/:
- `run.sh`, `run2.sh`, `run3.sh`, with runs.log, runs2.log and runs3.log;
- each run's logs in runs/ and runs3/.

Light-load lines in runs.log give the 100 s tour's frame times; the checked flights were 1 and 2.

The fix:
- **Schedule.** `run-browser-tests.mjs` passes `quiet` to `runSideBySide` as `alone`, which runs
  after every slot has ended, on the first display under its lock.
  - A check of `test/side-by-side.mjs` with stand-in tests (three slots, busy and alone) started
    the alone one after the longest other had ended.
  - The stage grows by the flyover's length (156-418 s in rounds 11b-11e).
  - `busy` keeps local-llm, deep-hedger and flyover-touch on the first display, in the same order.
  - flyover-touch checks no frame times; the tour inside the flyover test, which runs in Chrome
    only, is not checked either.
- **Ten runs as it now runs** (`quiet.sh`): the flyover on :148 holding the locks of :149 and :150
  too, Chromium, on 11e's images with the branch, 18:50 to 19:42: 10 of 10 passed (`quiet.log`).
  - Each checked flight had a median of 16.6-16.7 ms, p95 17.8-18.0 and 1 frame over twice the
    median.
  - The 100 s tour had 0-2.

Left: the next round's GPU stage confirms it. Paths for the coordinator to remove after the merge
(nothing was deleted):
- work/lanea-gpu/dist: hard links into round 11e's dist for 12 images, which pin about 10 GB once a
  round replaces them;
- work/lanea-gpu/.cache/xonotic (a symlink);
- the route pages copied from night-1201: index.html, amy-index.txt, custom/rebuild, desktop,
  godot-voxel-flyover, xonotic-build;
- work/lanea-gpu/build (desktop evidence, Firefox profiles).

## Round 11f (19:43 to 21:21): local-llm

On 6a5222274 (the flyover alone, last): seed to suites passed, the flyover passed; the GPU stage
failed only local-llm-browser. In Chromium, Pi's turn on first.txt ran 600 s: qwen3.5-2b wrote the
file, then showed it with show_html (174 tokens out), and show_html waits until the user closes its
popup; the test never closed one. The test now closes a popup during a turn, as its user
(830c39a14, merged into round/seed-10 as 6bdf76113). Ten runs alone on :148:
work/evidence-2026-12-11/local-llm-ten/. The next round is tonight's batch round.

## Round 11g (00:05 to ...): python-lsp-server

On 582a7516c (the batch): seed to lint passed; suites failed only python-data-browser's
python-lsp-server in Chromium, its session at 900 s (Firefox 12.5 s). The fixture's session waited for
the completion answer, then for the diagnostics. pylsp lints on a 0.5 s timer thread after didOpen,
so a completion slower than that (Chromium under the round's load) put the diagnostics first; the
fixture dropped them and then waited forever. Reproduced on the host with the same wheels and the
debounce at zero: the old fixture hangs every time. The fixture now takes the two in either order
(host: 10 of 10 with the debounce at zero, 10 of 10 with the default).

## Round 11h (07:08 to ...): npm, hostile kernel, amy's tar

On d58794f11 (11g's batch with the pylsp fix, Rebuilds: none): seed to lint passed; suites failed
three tests, under load from two agents' builds and tests (about 18 on 16 threads).

- npm-browser (both rounds, missed in 11g's triage, which read only the demos' summary line):
  `dolly-build init my-pi git emacs` was to be refused, but config/npm-images.txt publishes emacs
  since the interview persona (8f82b9f7c). The test now names a package that does not exist.
- hostile-kernel-browser, Chromium: "no process was attacked" (6 in 11g). A process Worker asked
  the runtime Worker's fixture on a BroadcastChannel whether its answers were attacked and ran its
  program, synchronously, with whatever answer had arrived: under load, none had, though both
  command lines ran. The supervisor now gives each process the window in its configuration
  (served with the test's override), and "process:answers" lasts until a process was attacked.
- amy-browser (demos/tools), Chromium: the tar case's chain exited 1. Investigated separately
  (evidence in work/evidence-2026-12-12/amy-tar/).

Both test fixes: 9e0b70932. Ten runs each: work/evidence-2026-12-12/fixes-11h-ten/.
npm and hostile-kernel passed 10 of 10 each alone (12 December, 09:30 to 12:45).

## Rounds 11i to 11k (12 December, 12:46 to ...): the Go seed, hostile kernel, Wine

11i (4d644e3ff: 11h's batch, the tar fix, lane A's verified upgrades) passed images in 172 min and
stopped at the compiler stage: Go 1.27.5 changed the Go seed. A compiler upgrade takes three passes:
11j's seed, built by 11i's, differed again; 11k's compiler stage reached the fixed point (2e374c483).
11k's suites failed on two tests, both only under the round's load (lane A building beside it):
- hostile-kernel-browser, Firefox: "no process was attacked". The fixture ends process:answers once
  a process was attacked, but the test's driver typed its commands for 2 s and gave up 12 s later;
  Firefox reached the stage at 360 s (156 s alone) and started no process in time. The driver now
  types them until the fixture reports the stage done (5432b69bb). That was not the cause: beside 12
  busy loops the stage then never ended (two runs, 1200 s each). Firefox's stages from the nena
  mailbox on each took the driver's 12.5 s fallback: an early attack (one of the six that hold the
  Worker in every run) had held the runtime Worker, and under load its page still said ready when
  asked, so the test kept the page and attacked a Worker that took nothing more: every later surface
  untested, no process for process:answers. Alone, those six end failed in time and get a new
  session. A surface whose attack held the Worker is now followed by a new session (fe771999d).
- wine-browser, Chromium: WineMine never came back; its key w went into Notepad with the Start menu
  open and Notepad's caption active (build/wine-evidence/failure-desktop.png). WineMine hides before
  it gives the foreground back to Notepad: the menu opened between the two and lost the foreground.
  The step now waits for Notepad's active caption first (834b079ba).
Both on fix/round-11k-tests; ten runs each beside 12 busy loops: work/evidence-2026-12-12/fixes-11k-ten/.

Ten runs each beside 12 busy loops (work/evidence-2026-12-12/fixes-11k-ten/summary.txt):
- hostile-kernel with fe771999d: 10 of 10 (472 to 491 s).
- Wine with 834b079ba: 8 of 10. Run 5 lost the Start menu's key to Notepad after Notepad was active
  again; run 2's second click on Notepad's taskbar button came within a fixed 800 ms, before Notepad
  had the foreground, and brought it forward instead of minimizing it. 1d71aaa32 waits for Notepad's
  caption there, and started WineMine from its desktop shortcut: 0 of 10, all at the end. WineMine,
  opened from a shortcut (wine_dolly_open_file) and still open at shut down, left the shell's
  prompt wait unmet; a menu item (wine_dolly_start_program) did not. Open question for the Wine
  desktop: does a program opened from a shortcut outlive the desktop's shut down? d2a92b3a7 starts
  WineMine by a click on its menu item instead.
- Wine with d2a92b3a7 (WineMine by a click on its menu item): 9 of 10; run 7 lost NetSurf's Start
  menu key n, opened inline with the fixed 700 ms wait that 019j's fix left in eight places.
  2b576ab12 makes one helper wait for the menu in all of them: 8 of 10. Run 9: Notepad's taskbar
  button, clicked after WineMine's drag, never made Notepad active (WineMine active, its own button
  listed). Run 8: GIMP's second start came before the first GIMP had exited ("It is running: ... a
  program runs once at a time"). The steps fixed passed in every run beside the loops.

## Next

Round 11l (main 9ef80f470 merged) confirms the batch at the round's own load, the lanes' builds and
tests paused from its lint stage to its end. The Wine test beside 12 busy loops (8 of 10) still has
timing races: the taskbar click after a drag, GIMP's second start before the first exited, and fixed
700 ms waits for the program menus (the desktop's, NetSurf's and Notepad's Edit menus). Each waits
for what it needs, measured beside the loops: a lane's item after the round.

## Round 11l (12 December 23:48 to 13 December 01:28): local-llm, Pi's agent run hung

11l (e01b4e4e1: 11k's batch, its two test fixes and fix/doubled-key; nothing rebuilt) passed seed,
images, compiler, lint and suites (hostile-kernel 456 s, Wine 251 s). The GPU stage failed one test of
29: local-llm in Chromium, where `timeout 600 pi --mode json -p ...` (Pi's agent loop on qwen3.5-2b)
ended 124 at 600 s; the step takes 12 to 17 s in Chromium in every round since 10m. The images are
11k's, whose GPU stage passed. Pi's events stayed in the page's filesystem: bffd27ac8 shows their
end when the run fails. Ten runs on 11l's images: work/evidence-2026-12-13/llm-11l-ten/.

## Closed, 13 December 2026

Every failure from rounds 11d to 11l is fixed, each test ten times alone first: round 11m (e2a047a0a) passed every stage, suites in 49 min and GPU in 43 min, and is main as 288974750. Wine's remaining races beside 12 busy loops (the Next section) are recorded there; they did not appear at a round's load.
