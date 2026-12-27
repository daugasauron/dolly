# gpu@0: a surface that wants the newest frame (a window manager's), beside one paced in turn (Godot's)

- STATUS: CLOSED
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

## Verified on feature/gpu-newest (18 December, 20:04)

As SHOW's value 2, DOLLY_GPU_SHOW_NEWEST (not an open flag): the WAT, gpu-abi.h and abi.mjs, the
Worker's show(), client.c and gpu.h; MAX's runtime shows cher's screen so. IMPORT and MAX_IMPORTS
(shared GPU surfaces) entered the contract beside it. gpu-offscreen.c checks that SHOW takes it on an
offscreen surface and refuses the value past it (test/gpu-render-browser.mjs).

Measured with the harness on cher rebuilt over it (feature/cher-evening 633aa05f5, 9157, Xvfb :160,
three runs each; work/evidence-2026-12-18/feel-newest):

| | N1 | input to photon (median / 95th) |
| --- | --- | --- |
| Firefox, cher's pacing alone (d312a8085) | 66% | 27.7 / 46.3 ms |
| Firefox, with SHOW_NEWEST | 65.1-66.9% | 27.3-27.8 / 45.9-46.7 ms |
| Chrome, cher's pacing alone | 59.2% | 49.7 / 66.2 ms |
| Chrome, with SHOW_NEWEST | 52.9-56.9% | 49.2-51.1 / 65.4-77.5 ms |

(The last two Chrome runs overlapped the source tests: load 3.9 and 4.5.) No change, as the design
says once cher paces itself: one present on its way, so the Worker never holds two to do together.
The gain needs cher to present without waiting for FRAME, which SHOW_NEWEST now allows: a demo
change, measured after the round. It goes in tonight's core round.

## Next, after the round (20:13)

The table's first row is the target: every present done at the page's frame (now SHOW_NEWEST, cher's
surface alone) with cher presenting as it did before its one-present pacing, Firefox 88.4% and
26.4 ms. So: cher's pacing back to before a054309b0 (pace.mojo, cher.mojo, phone-shell.mojo,
solo.mojo: 32 lines), cher's images rebuilt (a demo change, no core), the harness again, and cher's
tests 10 of 10. Then this task closes.

## Measured on round 19 (19 December, 10:48)

cher's pacing back to before a054309b0 (feature/cher-newest-pace) with SHOW_NEWEST, on round 19's
images (test/cher-after-19 72317e423 in night-1201, with feature/cher-phone-full; 9157, Xvfb :160,
the RTX 5070, load 1.2-1.9; work/evidence-2026-12-19/feel-pace-back):

| | N1 | input to photon (median / 95th) | gpu@0 frames / s |
| --- | --- | --- | --- |
| Firefox, three runs | 88.3-88.9% | 26.4-26.5 / 31.9-32.3 ms | 117.7 |
| Chrome, three runs | 60.3-61% | 50.7-52.2 / 66.7-73.4 ms | 112.5 |
| control (WebGPU alone), same minutes | Firefox 76.6%, Chrome 66.1% | 42.2 / 49.1, 47.7 / 59.8 ms | |

Firefox is the target row (88.4%, 26.4 ms) again, its 95th from 46 to 32 ms against cher's
one-present pacing; Chrome as before (59.2%, 49.7 ms). cher presents about 115 times a second and
the page shows the newest at each of its frames. Next: cher's tests 10 of 10 (fix-10x-d.sh lanes,
started 10:48), then the branch into main and this task closed.

## Done (19 December, 12:05)

cher's tests 10 of 10 on round 19's images with the branch (and feature/cher-phone-full beside it,
night-1201 test/cher-after-19, build/10x-cher): cher-browser, sdl-cher, phone-shell, workspaces,
spaces, surface and nest on the displays, capture without one. feature/cher-newest-pace merged into
main (9e579ddff): SHOW_NEWEST in the contract since round 19 (a57c5a262), cher presenting without
waiting for its frame, Firefox at the target row (88.6%, 26.5 ms, its 95th 32 ms). Its recipes'
pins follow at the next round's seed stage.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
