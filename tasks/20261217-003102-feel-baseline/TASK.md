# The whitney path's baseline: the drag on the screen, the counts per frame, the time of each stage

- STATUS: CLOSED
- PRIORITY: 647
- TAGS: cher,whitney,aretha,performance

## State (17 December 2026, 13:30)

Step 1 done, on the one core (laneb-win df30e2a9c) rather than 6bcaa1f17: the table is in
`tasks/20261217-003101-feel-harness` (closed). Judged against the control (Xvfb's ceiling): Firefox
cher 88.4% against 75.7%, N3 26 against 42 ms; Chrome cher 60.2% against 66.7%, N3 64.5 against 47.8
ms. Steps 2 to 6 next, on a quiet machine, Chrome first (where cher is behind).

## State before (17 December 2026, 09:40)

Not started; needs `tasks/20261217-003101-feel-harness`. Run on imgui-whitney while Ladybird builds, and again on Ladybird in `tasks/20261217-003905-cher-ladybird`. Step 7 of
`work/fable-cher-plan/PLAN.md`. Changes no code that ships.

## Why

The first figures of the whitney path (6bcaa1f17, 17 December about 09:40) were taken under load 30
and inside the page: Firefox 54.8 frames shown a second with one 103 ms hitch, Chrome 19.5 with the
page's own frames at 29.5, the GPU Worker 211 frames in 2 s, imgui-whitney 22.97 ms a frame idle.
They are not a baseline, and they do not say where a frame's time goes. The plan's predictions P1
to P4 (two frames drawn per one shown; cher's wait spent in system calls; the app paying for the
whole window; four passes on the GPU) come from reading code. This task turns them into numbers
and decides which of the next tasks are done, in what order, and which are closed as moot.

## Steps

All on `work/laneb-win` at 6bcaa1f17 (9157 serves its dist), Firefox first, then Chrome.

1. The harness, quiet machine (or the browser pinned off the round's CPUs; the load written
   down): N1, N2, N3 for cher and the control, three runs each.
2. Counts per page frame during the 10 s drag (N4). From what the programs already print and the
   page already counts, with no new code where that is enough:
   - app frames: imgui-whitney's "N frames" lines (`demos/whitney/imgui/main.cpp`, every 120);
   - cher's frames: cher's report every 100 (`demos/cher/screen.mojo` `report`);
   - page frames: the animation frames the probe counts;
   - gpu@0: `__dolly.gpu.stats` (`frames`, `packets`, `packetBytes`, `readbackBytes`) before and
     after; which scope's batches count as frames (settles the 211).
   If a line every 100 frames is too coarse for 10 s, read the counts at the drag's start and end
   from the session's console; do not add reporting to the programs for this task.
3. System calls per frame shown, per program: one Chrome trace of the drag
   (`TRACE=1`, the categories of the morning's probe) through
   `/tmp/claude-1000/s/372183105665/scratchpad/drag/waits.py` and
   `/tmp/claude-1000/s/372183105665/scratchpad/drag/stacks.py`: how often each process Worker
   blocks in `Atomics.wait`, and the kernel Worker's share in `#syscall`, in the GPU dispatch and
   in `Atomics.notify`. cher's passes of its loop a second while a present is on its way (P2).
   Copy the three parsers into `work/fable-cher-plan/` first: the scratchpad does not last.
4. The stages of the budget (PLAN section 2), each in ms, median and 95th percentile:
   - app: ImGui's frame against whitney's and aretha's part. imgui-whitney prints one figure for
     both; split it with the trace's samples inside the app's Worker (functions under
     `ImGui::` against `whitney_`), not with new timers;
   - cher: its report's "composing" and "drawing";
   - GPU Worker: the trace's time in `execute` a batch;
   - GPU: gpu@0's timestamp queries if the scopes have them (`scope.gpuMs` in
     `host/gpu/worker.mjs`); else say it is unmeasured and why.
5. The hitch: in Firefox's run, the longest gap's time against the trace or Firefox's profiler:
   which Worker was busy or blocked for those 100 ms (a collection, a buffer grown in
   `gpu.mojo` `_up` or `grow_pixels`, the bar's tick, the round's load).
6. Write the table into this task: target, control, measured, verdict, for N1 to N4 and each
   stage; then one line for each of P1 to P4: confirmed with its number, or struck.

## Decide (this task's output)

- P1 confirmed (app frames or cher presents per page frame over 1.2): do
  `tasks/20261217-003103-cher-pace` next.
- cher's calls while waiting over 100 a second: `tasks/20261217-003104-cher-loop-calls`, and
  `tasks/20261217-003107-frame-descriptor` keeps its place in the next round's batch.
- The app's stage (ImGui's frame and whitney's part) is written down and not acted on: imgui-whitney
  leaves workspace 2 for Ladybird, whose frame is one bitmap (`tasks/20261217-003902-whitney-bitmap`).
- The GPU's stage over 3 ms: open a task for showing the surface with no copy (PLAN section 7);
  else leave it.
- A task whose stage is inside its budget is closed with this table as its evidence.

## Verify

The three runs agree as the harness's task requires (N1 within 2 points, N3's median within 4 ms).
Each count is taken twice. Every number names tree, browser, display and load.

## Done when

The table and the four verdicts are in this task; the order of the next tasks is written in
`tasks/20261216-235134-cher-native-feel`'s State; the moot ones are closed.

## Closed (18 December 2026, 18:59)

Done: the baseline is tasks/20261217-003101-feel-harness's table, and the comparisons after the merge and after cher's pacing are tasks/20261218-110117-gpu-newest-frame's. Its later steps went into cher-pace and gpu-newest-frame.
