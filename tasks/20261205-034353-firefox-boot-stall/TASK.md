# Firefox's boot stops for good in some loads under a busy machine

- STATUS: OPEN
- PRIORITY: 330
- TAGS: bug,firefox,performance,flaky,0.1.11

## State (2026-12-05, 12:45)

Reproduced only under load; not investigated further.

Found measuring the Craft apps' first frames (tasks/20261205-022007-craft-perf): in the installed
Firefox on the private Xvfb `:148` (WebGPU on NVIDIA, `dom.webgpu.allow-present-without-readback`
off), with a round building beside it (load average 19-26 on 16 processors, the round at nice
10), some loads of `gridcraft-sales` never drew: no first frame in 20 s, the page's log stopped at
one of the boot's first steps and stayed there.

## Evidence (2026-12-05, `fix/craft-perf` at round 5's images)

Loads in fresh browser contexts of one browser, in sets of 30 alternated between the page code
with and without gpu@0's device made at boot: 4 of 60 stopped with it, 4 of 60 without. Where the
log stopped: before "creating wasm64 userspace kernel" (`__dolly.gpu` undefined, the GPU
indicator already naming the adapter), after "Dolly runtime loaded", and at "loading precompiled
userspace snapshot". Of the loads that drew, one in five to ten took 6-17 s instead of 3 s, the
log having waited at the same steps. Other sets of 30 and 40 that day stopped none to two times.
Chrome, in about 50 loads in the same hours, never stopped.

## Next

Reproduce on an idle machine and under a load made on purpose (`stress -c 16` at nice 10); find
which Worker waits (Firefox's profiler, or the runtime Worker's own marks of each boot step).
A lead: each load followed the previous one's page closing in the same browser, its Workers
ending, and the runtime Worker still makes two Workers of its own at boot (`dolly-memory`,
`host/runtime/runtime.mjs`; `dolly-gpu`, `host/gpu/bridge.mjs`), where Firefox 159's `new
Worker()` in a Worker can wait for good while Workers end (tasks/20261117-122407-godot-firefox-start,
which moved the threads' Workers to the page). Against it: with 4 s between a load's page closing
and the next, 1 of 40 still stopped, and 5 others took 8-13 s.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Seen only under a busy machine.

## Seen again, 11 December 2026 (home-planner's browser test, feature/home-planner)

The installed Firefox on Xvfb `:153`, a fresh browser for each run, the machine's load average
10 to 23 from other work: 3 of about 75 Firefox runs of the test of the `home-planner` image stopped
(03:05, 04:17, 05:08 JST), each for the test's whole 400 s. At 05:08 the test printed the page's
state: `dollyStatus` "loading", the log ending at "Dolly runtime loaded", `__dolly.gpu`
undefined, no console message: the step where this task's loads stopped. Chrome, about 60 runs
the same night, never stopped. 60 starts by a probe of only the start (load 5 to 14) stopped none.
The logs, a screenshot and the probe: `work/evidence-2026-12-10/home-planner/` (`boot-stall-*`,
`hp-start.mjs`).

## Reopened, 11 December 2026

Reopened under the owner's rule that there are no flaky tests. It now stops a demo's test, as it
stopped newera's on 10 December (Firefox 8 of 10, two stalls at load 18–26). It stops at "Dolly
runtime loaded", before the image runs, which is the runtime's start in the page and Worker, the
core's. Find the cause with the page's and the Worker's state at a stall, reproduced under a
measured load. A fix that reaches the seed goes to core/next with an impact note.
