# Firefox's boot stops for good in some loads under a busy machine

- STATUS: CLOSED
- PRIORITY: 330
- TAGS: bug,firefox,performance,flaky,0.1.11

## State (2026-12-11, 11:30, lane A, `fix/firefox-boot-stall` in `work/lanea-boot`)

Cause found and fixed on the branch, ready to merge: `6a3b20d86` (the fix and its test),
`565a60b62` (the GPU Worker takes only the page's message; the GPU boundary fixture speaks the new
protocol), `b2722608c` (a comment). Host module JavaScript and tests: it rebuilds nothing
(`scripts/core-impact.sh main HEAD`: none). Under the same loads, no stop in 200 starts and 5,000
gpu@0 switches after the fix, against 4 stops in 193 starts and 5 in 5 switch runs before. The
start-related browser tests passed 10 of 10 alone in each browser on `565a60b62`, CPUs 8-15, no
load added: `nested-worker` (new), `memory-growth-notify`, `boundary`, `host-compute`, `nena`, and
`gpu-render` in the installed browsers on Xvfb `:151` (`ten.log`). Close once the merge's round runs
the suite with the fix.

**Cause.** The runtime Worker still made two Workers of its own: runtime@0's memory grower
(`host/runtime/grower.mjs`), which then waits in `Atomics.wait` for good, and gpu@0's GPU Worker
(`host/gpu/bridge.mjs`). In Firefox 159, `new Worker()` in a Worker can wait for good while
another Worker it made waits or ends (tasks/20261117-090000-dh-34): at the stop, the runtime
Worker is inside `new Worker()` of the GPU Worker and its thread runs nothing again.

**Evidence** (probes, logs, the bench and the temporary marks' patch:
`work/evidence-2026-12-11/firefox-boot-stall/`). `boot-probe.mjs` starts `gridcraft-sales` (gpu@0)
in a fresh installed Firefox (159.0.1, Xvfb `:151`) and reads marks the runtime Worker posts at
each boot step (temporary). Every stop's last marks were `start gpu`, `gpu: new Worker`, then
nothing; two pings the page sent the runtime Worker 60 s later went unanswered; every Firefox
thread slept on a futex, none used CPU. `toggle-probe.mjs` makes the same hang in seconds:
`nena enable gpu` and `nena disable gpu` in a loop in `default` make and end a GPU Worker in the
runtime Worker each time. Outside Dolly (`spawn-run.mjs`, no load added on CPUs 8-15), a
Worker that made Workers one after another and ended each, beside another it had made that waited
in `Atomics.wait`, stopped at the 62nd in one of two tries; with no waiter, or none ended, each
made its 300. The runs before 08:33 shared the whole machine with other lanes' tests
(its load average); from 08:35 the load and Firefox share CPUs 8-15 alone (taskset: this user
manager has no cpuset controller, so `AllowedCPUs` does nothing), and the load recorded is the
threads runnable there.

| Before the fix | Probe | Runs | Stopped |
| --- | --- | --- | --- |
| whole machine, 16 busy loops at nice 10, load 20-31 | start | 40 | 1 |
| whole machine, 16 busy loops at nice 0, load 28-41 | start | 40 | 1 |
| whole machine, 32 busy loops at nice 0, load 42-55 (stopped at 33 for the other lanes) | start | 33 | 1 |
| CPUs 8-15, 16 busy loops, 17-30 runnable there | start | 40 | 1 |
| CPUs 8-15, 24 busy loops, 26-44 runnable there | start | 40 | 0 |
| CPUs 8-15, 16 busy loops, 17-24 runnable there | 1,000 gpu@0 switches | 5 | 5 (after about 10 to 40 s) |

| After the fix (`6a3b20d86`), CPUs 8-15 | Probe | Runs | Stopped |
| --- | --- | --- | --- |
| 16 busy loops, 17-43 runnable there | start | 100 | 0 |
| 24 busy loops, 26-47 runnable there | start | 100 | 0 |
| 16 busy loops, 19-26 runnable there | 1,000 gpu@0 switches | 5 | 0 (214-235 s each) |

A stop is a start not "ready" in 60 s, or a switch loop with no new mark of the runtime Worker in
30 s (before the fix every one stopped at `gpu: new Worker` with its pings unanswered;
`probe-after-toggle-16n0.jsonl`'s first six records are the first version's refusals and a run
judged by its total time). The start
took as long after as before: a median of 3.6 s against 3.9 s with 16 loops, 4.6 s either way with
24.

**Fix.** The page makes both Workers, as it makes process and thread Workers, from their own
files: the runtime Worker sends the page one end of a new channel (`grower-start`,
`gpu-start`), and the page hands it to the Worker once that has loaded, or says on it that the
Worker failed to load. The runtime Worker keeps the other end: a first version where the page
sent both ends of a channel it made, one to each Worker, lost the GPU Worker's configure message
at the 7th of 30 switches in Firefox; with one end kept, 900 of 900 passed. A GPU request now
rings a word of the control buffer (address and size beside it) instead of a message: a round
trip took 3.7 µs in Firefox and 4.0 µs in Chrome, against 6.6 and 5.0 µs as a message to a
nested Worker and 20 and 5.9 µs on a port (`bench-run.mjs`, 20,000 each, CPUs 8-15 idle).
`test/nested-worker-browser.mjs` (new) makes the runtime Worker's `Worker` throw and boots
`default`, then switches gpu@0 on twice: it fails before the fix ("the runtime Worker made a
Worker") and passes after, in Chrome and Firefox.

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
stopped another demo's on 10 December (Firefox 8 of 10, two stalls at load 18–26). It stops at "Dolly
runtime loaded", before the image runs, which is the runtime's start in the page and Worker, the
core's. Find the cause with the page's and the Worker's state at a stall, reproduced under a
measured load. A fix that reaches the seed goes to core/next with an impact note.

## Closed, 13 December 2026

The fix (6a3b20d86, 565a60b62) went in with round 11g's batch; round 11m (e2a047a0a, main 288974750) ran the suite with it and passed every stage. Lane B's desktop-xonotic gate saw one Firefox boot hang beside 12 busy loops on 12 December (tasks/20261212-172244-firefox-boot-hang, on fix/xonotic-stall), on a tree without this fix; its stall series runs with it.
