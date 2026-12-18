# gpu@0: a surface that wants the newest frame (a window manager's), beside one paced in turn (Godot's)

- STATUS: OPEN
- PRIORITY: 955
- TAGS: core,contract,gpu,cher,performance,owner

## Why (18 December 2026, 11:01)

The owner on cher's fps (tasks/20261218-073206-cher-morning-feedback, item 1): "I just remember like CS
1.6 where 100fpx actually changed how the game felt even though the refresh rate of the monitor was
lower, I just want everything to be snappy."

gpu@0 acknowledges a surface's presents (`show`, host/gpu/worker.mjs): since round 16e's revert
(41653baaf) one a page frame, in turn; before it (3d8304f1c) every one at the page's frame, so a
program could draw faster than the page shows, the canvas showing the newest. The revert was for
Godot, which paces itself on those acknowledgements (its flyover unpaced at 76 fps, a quarter of its
frames over twice the median). cher, a window manager, lost by it: the feel harness (input to photon,
a drag of ImGui's window on workspace 3, Xvfb :160, the RTX 5070, quiet machine, 3 runs each):

| cher | N1 (new place a refresh) | N3 median input to photon | gpu@0 frames / s |
| --- | --- | --- | --- |
| before the merge, acks all at once (laneb-win df30e2a9c) | Firefox 88.4%, Chrome 60.2% | 26.4 / 64.9 ms | 117.8 / 84.7 |
| merged, acks in turn, cher's pacing (main 688594493) | Firefox 86.7%, Chrome 63.3% | 60.3 / 82.8 ms | 59 / 60 |
| merged, cher one present on its way (feature/cher-pace) | Firefox 66%, Chrome 57.2% | 27.6 / 50.4 ms | 59 / 60 |

The control (WebGPU alone, no Dolly) measured the same each time (Firefox 42 ms, Chrome 47 ms N3).
Evidence: work/evidence-2026-12-16/feel-merged-1050, feel-pace-1057; the first row is
tasks/20261217-003101-feel-harness's table.

cher's own pacing (one present on its way, its windows told FRAME when it is shown) gets the latency
back without the core, but a third of Firefox's refreshes then show no new place: the round trip
(shown, FRAME, the app's frame, cher's composition) misses the refresh. Acknowledging every present at
the page frame for cher's surface alone would give both (the first row), Godot keeping its pacing.

## Proposed

An open flag beside DOLLY_GPU_OPEN_OFFSCREEN (host/gpu/gpu-abi.h): DOLLY_GPU_OPEN_NEWEST, a surface
whose presents are all acknowledged at the page's next frame (it may draw faster than the page shows;
the canvas shows the newest); without it, one a page frame, as now. tina's device opens cher's screen
with it. A contract change (the header is in the seed): the next core round's batch, decided by the
owner (the API's shape is theirs).

## The owner's decision (asked 11:01, answered about 18:10)

"Add it": the newest-frame surface in gpu@0, verified on a branch and put in the next core round's
batch; cher's own pacing (one present on its way, a054309b0 in main) stays until then.
