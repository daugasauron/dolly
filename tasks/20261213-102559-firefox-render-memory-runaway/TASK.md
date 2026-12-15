# Firefox: its parent process runs away under load (36 GB in a render, 10.6 GB at boot): gpu@0's unbounded writes

- STATUS: OPEN
- PRIORITY: 120
- TAGS: bug,demo

## State (15 December 2026)

Seen three times now, each in Firefox's parent process on a loaded machine (below). The cause, found
by lane A: gpu@0 bounded none of its queue writes, which Firefox's parent stages until the GPU has
run the work before them. The fix is fix/gpu-write-window (791df4c48, host/gpu/worker.mjs: at most
128 MiB of writes waiting). Left: the home planner's Firefox run under load with that worker,
memory sampled, after round 11p's tests; then merge and close.

## Seen again (15 December 2026): twice at boot, the parent process

Two Firefox runs of the home planner's browser test (v1, 7a9a98243's app) were killed by their
scope's 12 GB cap before the page was ready, with the machine loaded (round 11p and other lanes;
the 15-minute load about 57 at the second):

| Run | Started | Killed | Process killed | anon-rss | total-vm | Scope's anon, file |
| --- | --- | --- | --- | --- | --- | --- |
| hp-single-95 (work/home-planner) | 12:35:30 | 12:37:06 | 2150527 (firefox), the parent | 10.70 GB | 15.8 GB | 12.70 GB, 0.13 GB |
| hp-v1-loop-f run 1 (work/home-planner-test) | 18:11:27 | 18:14:07 | 3780808 (firefox), the parent Playwright launched | 10.56 GB | 15.7 GB | 12.68 GB, 0.15 GB |

The kernel's records: `journalctl -k` at those times ("Memory cgroup out of memory: Killed process
…"). Both pages stopped at "the page undefined": the boot had not finished.

So the process that runs away is Firefox's parent, not the page's content process. In a normal run
the parent holds about 1 GB, the content process 1.5 to 4 GB. This Firefox has no GPU process (its
processes: parent, tab, rdd, socket, utility, forkserver), so WebGPU runs in the parent. Not
measured here what in the parent grows; lane A found it: gpu@0 put no bound on its queue writes
(writeBuffer, writeTexture), and Firefox's parent keeps a staged copy of each until the GPU has run
the work before it, so on a starved machine it grows without end (fix/gpu-write-window, 791df4c48:
at most 128 MiB of writes waiting).

Since 18:14 the loops sample every Firefox scope's memory (anon, file, shmem) and each of its
processes' RSS every 5 s (the home planner agent's ff-sampler.sh), to catch the growth curve of a
third.

## What happened

The home planner's browser test (demos/home-planner/test/home-planner-browser.mjs, at step 5,
91a42c863), run 8 of 10 in Firefox 153 on :153, failed after 489 s: "the model's last request
after "Show me the room as I would stand in it." never came". That step asks `plan render
from=40,270 to=330,60,40`: Blender renders the test's room at eye level (1280 by 506, 32
samples), ffmpeg smooths it. The page could no longer be read or screenshotted afterwards.

The host's kernel log at 18:44:23, about 5 minutes into that run, during the render:

    esbuild invoked oom-killer ... task_memcg=/user.slice/user-1000.slice/user@1000.service/app.slice/snap.firefox.firefox-ee8022b0-922b-40b3-82bd-65db849a6eba.scope,task=firefox,pid=1389556
    Out of memory: Killed process 1389556 (firefox) total-vm:43434316kB, anon-rss:36086120kB

The scope was that test's Firefox, not the owner's (whose scope is another). Another job's esbuild
asked for memory at the moment; the host has 60 GB.

## What is normal

The same test's Firefox content process, sampled every 5 s through whole runs: about 4 GB at
most (3.9 GB in a full run; 4.0 GB through run 10). Chrome's largest process: 3.3 GB. The other
19 runs of that loop passed (all 10 in Chrome).

## Containment

Each browser moves itself into a systemd scope of its own (Firefox's
`snap.firefox.firefox-UUID.scope`, Chrome's `app-com.google.Chrome-PID.scope`), out of the cap
of the unit that runs the test. work/home-planner/build/hp-runs.sh gives each new browser scope
`MemoryMax=12G MemorySwapMax=0` (`systemctl --user set-property --runtime`), runs in a unit with
the same cap, and logs each run's peak memory in its summary.

## What to capture if it recurs

- The run's peak in the loop's summary, and which step was running (the test's log).
- Before it is killed, at about 8 GB: `about:memory` (Measure and save) from the test's
  Firefox, and `/proc/PID/smaps_rollup` and `/proc/PID/status` of the growing content process.
- Whether a Dolly process (Blender, ffmpeg, node) was still running in the session, and its
  Wasm memory, from the page's process list if it still answers.
