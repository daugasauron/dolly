# Firefox: a home planner test's content process ran away to 36 GB during a Blender render

- STATUS: OPEN
- PRIORITY: 120
- TAGS: bug,demo

## State (13 December 2026)

Seen once, not reproduced. The home planner's loops now cap every browser they start at 12 GB
(below), so a recurrence kills that browser, not the host. Left: catch it again with the evidence
below, or close it after loops long enough to say it was a one-off.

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
