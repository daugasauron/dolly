# Firefox runs Dolly's GPU programs slower than Chrome on the same RTX 5070: where the time goes

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: firefox,gpu,performance,0.1.11

## State (11 December 2026, 22:00)

`feature/firefox-gpu` (on main `8759bee12`) now carries only CLOSE's fix. Firefox's process exits
with a GPU scope take 3-8 ms instead of 146-196, and Chrome is unchanged. The test requires a CLOSE
under 50 ms. Ready for the batch round: gpu-render and gpu-explicit passed 10 of 10 per browser
(below).
`scripts/core-impact.sh`: none.

The shared completion poller of 10 December is no longer on the branch. Re-measured on main's
request word (f5c7e1c7c), it slowed Chrome, so the branch's `settled()` is main's again:
per-promise timers, the first at 2 ms.

Left: Firefox's completion waits.
- About 2.2 ms a WAIT or map, against Chrome's 0.2.
- 0.26 ms of timers a SUBMIT.
- Measured: a poller shared by all pending completions halves the waits and removes the timers'
  cost, but must not touch completions Chrome settles by itself.
- To be found on a quiet GPU. Tonight's GPU carried the coordinator's local-llm series and lane B's
  X series, and the same worker's readback varied from 0.2 to 2.5 ms in Chrome.

Re-measure, 11 December 21:22-22:00: round 11e's images in work/lanea-gpu, served on 9281, each
worker in front of it (`work/evidence-2026-12-11/firefox-gpu/`, `results/table-2026-12-11-costs.md`).
- Chrome 156 and Firefox 159.0.1 on :151, holding the locks of :151 and :149.
- Workers interleaved run by run, so each saw the same background.
- Labels: `main` = before, vbefore, sbefore, cbefore; `poller` = after, vafter, safter;
  `closeonly` = ccloseonly, now the branch.

| Measure | Chrome main | Chrome poller | Chrome close only | Firefox main | Firefox poller | Firefox close only |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| CLOSE, ms | 1.69 (10) | 0.76 (5) | 0.87 (3) | 158 (9) | 2.0 (5) | 4.1 (3) |
| dispatch, copy, MAP_READ and READ, ms | 0.23 (10) | 1.01 (5) | 0.28 (3) | 2.36 (9) | 1.06 (5) | 2.38 (3) |
| WAIT after a small dispatch, ms | 0.19 (10) | 0.13 (5) | 0.21 (3) | 2.22 (9) | 1.08 (5) | 2.26 (3) |
| BATCH of a dispatch and SUBMIT, ms | 0.09 (10) | 0.05 (5) | 0.10 (3) | 0.28 (9) | 0.06 (5) | 0.30 (3) |
| Mojo: small kernel, launch and synchronize, ms | 0.63 (12) | 3.09 (4) | 0.83 (6) | 2.30 (12) | 1.16 (4) | 2.30 (6) |
| Mojo: small kernel, launch and `to_host`, ms | 2.26 (12) | 4.28 (4) | 2.26 (6) | 2.99 (12) | 1.32 (4) | 3.03 (6) |

What else was measured on the poller:
- Chrome's map took 0.64-1.06 ms in 5 of 5 runs. On main it took 0.17-0.31 ms in 8 of 10 runs;
  the other two, 2.3 and 2.5 ms, came with the background.
- Variants did not keep Chrome's maps:
  - the poller's timers set without a message (`worker-chain.mjs`);
  - empty submissions only for completions pending a millisecond (`worker-stale.mjs`).
- Per-promise timers from 1 ms (`worker-steps*.mjs`) kept Chrome as on main in their first runs.
  They cost Firefox 0.2-0.36 ms a SUBMIT, with no other change measured.
- The model, Godot and the desktop window were not re-measured: the background left this table's
  sub-millisecond effects readable only where they were large.

The rest of this section is 10 December's, with the poller.

Firefox runs Dolly's GPU work on the RTX 5070 and loses time in two places:

1. **The GPU runs the same shaders slower in Firefox (Firefox's).** The local model is the
   workload where Firefox is "a lot slower": prompts 3.4 times, generation 1.8 times. GPU
   timestamps put all of it on the GPU, and a WGSL probe shows Firefox's shader compiler making
   matmul kernels 1.5 to 9 times slower.
2. **gpu@0's completion waits (Dolly's).** Each WAIT or map waited at least 2 ms in Firefox, a
   process exit 100 to 200 ms. With the poller: about 1 ms and 2 ms. The branch now keeps the exit's
   fix only (above).

Elsewhere Firefox was as fast or faster under Xvfb: Godot, the desktop GPU window, Mojo's matmul.

Table: Xvfb `:151`, Chrome 156 (Vulkan) and the snap Firefox 159.0.1, RTX 5070 shared with lane B's
tests, runs interleaved. Each cell is a median, with the number of runs in brackets. "Before" is
the worker round 11a serves (main's); "after" is the branch's then, with the poller, served in front
of it.

| Workload | Measure | Chrome before | Chrome after | Firefox before | Firefox after |
| --- | --- | ---: | ---: | ---: | ---: |
| gpu@0 | WAIT after a small dispatch, ms | 0.21 (7) | 0.15 (6) | 2.24 (7) | 1.09 (6) |
| gpu@0 | WAIT on a finished queue, ms | 0.13 (7) | 0.12 (6) | 1.86 (7) | 1.08 (6) |
| gpu@0 | dispatch, copy, MAP_READ and READ, ms | 0.32 (7) | 0.37 (6) | 2.44 (7) | 1.08 (6) |
| gpu@0 | BATCH of a dispatch and SUBMIT, ms | 0.11 (7) | 0.07 (6) | 0.30 (7) | 0.08 (6) |
| gpu@0 | CLOSE (a process's exit), ms | 0.85 (7) | 0.96 (6) | 136 (7) | 2.0 (6) |
| gpu@0 | 1280x720 surface on the page, frames/s | 56.7 (7) | 50.7 (6) | 59.4 (7) | 59.6 (6) |
| gpu@0 | offscreen surface, each frame read back, frames/s | 344 (7) | 273 (6) | 405 (7) | 366 (6) |
| Mojo | 1024x1024 matmul, launch and synchronize, ms | 8.0 (6) | 7.3 (4) | 5.9 (6) | 4.5 (4) |
| Mojo | small kernel, launch and synchronize, ms | 0.47 (6) | 0.47 (4) | 2.36 (6) | 1.39 (4) |
| Mojo | small kernel, launch and `to_host`, ms | 1.92 (6) | 1.49 (4) | 2.75 (6) | 1.41 (4) |
| pi-local, qwen3.5-2b | prompt of 5,316 tokens, tokens/s | 641 (3) | 646 (1) | 188 (3) | 190 (1) |
| pi-local, qwen3.5-2b | generation of 256 tokens, tokens/s | 68.4 (3) | 53.2 (1) | 37.8 (3) | 39.1 (1) |
| Godot voxel-flyover | `--autopilot 30`: frames/s, median and p95 frame ms | 49.2, 18.5, 34.9 (2) | - | 58.5, 16.8, 21.4 (2) | - |
| desktop: gpu-window in an X window | gpu@0 frames/s, ms a frame | 25.9, 39.0 (1) | - | 43.7, 23.9 (1) | - |

- The "after" rows with Chrome's lower frame rates came at 07:33-07:36 UTC, when Chrome's
  display-paced surface also fell to 40-55 frames/s, which the change cannot touch: load from the
  shared GPU. The offscreen rate ranges 195-640 frames/s within one label.
- The model, Godot and the desktop window have no "after" with the branch's code: round 11a's
  server stopped first. An earlier variant with the same 1 ms cadence (an `Atomics.waitAsync`
  pause) gave:
  - Chrome 633 and 71.8 tokens/s (2 runs, labels `poll1` and `after`);
  - Firefox 197 and 41.1 (3 runs, `poll1`, `nosub` and `chf16`, whose changes are Chrome's only);
  - the desktop window 29.1 frames/s in Chrome and 51.3 in Firefox (1 run each).

Causes:

- **Completion waits (Dolly's, fixed).** Firefox settles `onSubmittedWorkDone` and `mapAsync` at
  its queue's next submission (wgpu-core's `queue_submit` polls the device), or else on its 100 ms
  timer (`WebGPUParent.cpp`: `POLL_TIME_MS`, `wgpu_server_poll_all_devices`; bug 1870699).
  `worker.mjs`'s `settled()` set 33 timers per pending promise, at 2, 5, ..., 98 ms. So:
  - a WAIT or map waited 2 ms at least;
  - a GPU job over 98 ms waited for Firefox's timer;
  - each SUBMIT's timers cost the worker 0.22 ms (BATCH 0.30 ms, 0.08 without).

  Now one poller serves every pending promise: an empty submission each 1.3 ms while any is
  pending. Each timer is set from a `MessageChannel` message, because:
  - chained timers wait 4.2 ms in both browsers;
  - Firefox ends an `Atomics.waitAsync` under 1 ms at once (3-30 µs a loop: a spin);
  - with an `Atomics.waitAsync` pause, or a submission at once, Chrome's maps took 0.6-1.1 ms in
    most runs instead of 0.25-0.45.

  Measured on `timer-probe.mjs` and the `costs` runs (`late`, `relay`, `nosubmit`, `relaylate`).
- **CLOSE (Dolly's, fixed).** `retire()` awaited `onSubmittedWorkDone` twice without `settled()`:
  Firefox's timer twice, 108-202 ms per process with a GPU scope.
- **Shader execution (Firefox's).** `llm-phases.mjs`, with every pass timed (`phases.py`,
  `results/llm-phases-prof1.txt`):

  | Phase | Chrome wall | Chrome GPU | Firefox wall | Firefox GPU |
  | --- | ---: | ---: | ---: | ---: |
  | Prompt, 5,310 tokens | 8.4 s | 7.6 s | 27.4 s | 27.0 s |
  | Generation, 256 tokens | 3.9 s | 2.4 s | 6.9 s | 5.4 s |

  The time outside the GPU is about the same in both, 1.4 and 1.5 s. Ruled out:
  - shader-f16, which Firefox grants and Chrome on NVIDIA does not. Firefox without it: 139 and
    42 tokens/s. Chrome with Dawn's `vulkan_enable_f16_on_nvidia`: 531 and 72.
  - subgroups, which Firefox 159 does not implement (`Adapter.cpp`). Chrome without them: 663
    and 69.

  `wgsl-probe.mjs` runs the same kernels in both browsers, timed by timestamp queries, 2-3 runs
  each (`results/wgsl-probe.txt`). Workgroup memory's zero-initialisation costs nothing
  measurable. The 1024x1024 matmul kernels:

  | Kernel | Chrome | Firefox |
  | --- | ---: | ---: |
  | One output a thread, from storage | 1.0 ms | 2.1-2.3 ms |
  | 16x16 tiles in workgroup memory | 0.76 ms | 1.15-1.26 ms |
  | 4x4 outputs a thread, accumulators in a `var array<vec4f, 4>` | 0.15 ms | 1.39 ms |
  | The same with four variables | 0.16 ms | 0.30 ms |

- **Presentation** cost Firefox nothing here: frames are paced at 59.4-59.6 a second, and it
  drew Godot and the desktop window faster than Chrome. The owner's display (Xorg on the RTX
  5070, where Firefox may present through DMABuf instead of a readback) was not measured: `:1` is
  the owner's.

Only Firefox can fix:
- its WGSL code generation: the local model's 3.4 and 1.8 times;
- completions that settle only at a submission or on a 100 ms timer: about 1 ms a wait with
  gpu@0's poller, against 0.15-0.3 ms in Chrome;
- the missing `subgroups` feature, which cost nothing measurable here.

Measured, not taken: an empty submission at once in WAIT (`worker-waitnow.mjs`) brought
Firefox's WAIT to 0.08-0.14 ms and Mojo's launch and synchronize to 0.19-0.22 ms. It also slowed
Chrome's maps to 1.05 ms (2 of 2 runs, as every variant that submitted at once did), and why is
not known.

Tests: `test/gpu-render-browser.mjs`'s boundary proof now requires a CLOSE under 50 ms.
- With the branch's present worker (main's plus CLOSE's settled waits, `10182c000`, 11 December):
  `gpu-render-browser` and `gpu-explicit-browser` each passed 10 of 10 alone per browser,
  21:45-22:08. Ran in work/lanea-gpu with round 11e's images, on :151, holding the locks of :151
  and :149 (`work/evidence-2026-12-11/firefox-gpu/ten.log`).
- The GPU stage's whole display list on the branch (`761aae900`), 22:10-23:21, round 11e's images, on
  :151 and :149 (`gpu-stage.log`): 26 passed, 3 failed. None is the branch's:
  - desktop-donna-wine and desktop-games: work/lanea-gpu's dist lacked images their runs open (Wine,
    for `donna run wine`; ClassiCube's tile, "amy: classicube-game: not installed"). With them
    linked, each passed once in both browsers (`rerun-*.log`).
  - godot-flyover: Chromium had 436 frames over twice the median (median 13.2 ms, p95 32.1), the
    pattern of rounds 11b-11e. Lane B's X series ran desktop-xonotic on :150 and :154 the whole time
    (`laneb-xt-gpu-150`, `-154` from 21:24). Firefox's flight had 7.
- With the poller, on the branch rebased onto f5c7e1c7c (`b297fc85b`, `tests/ten-slim.log`):
  - Firefox failed it once with main's `worker.mjs` ("GPU close took 199 ms", the log's first
    line);
  - with the branch's worker, `gpu-render-browser` and `gpu-explicit-browser` each passed 10 of
    10 alone per browser, 11:37-11:50.
- These ran on Xvfb `:151` under `work/gpu-151.lock`, in the installed Chrome 156 and Firefox
  159.0.1. The tree was the slim `work/lanea-gpu-test`, with round 11c's images from
  `work/night-1201`, and its route pages copied from there.
- Before the rebase (10 December), the same: 10 of 10 in each browser against round 11a's
  catalog (`tests/ten.log`), and Firefox failed with main's worker at 202 ms.

Evidence is in `work/evidence-2026-12-10/firefox-gpu/` (11 December's in
`work/evidence-2026-12-11/firefox-gpu/`):
- `bench.mjs`, `series.sh`, `matrix.sh`: the workloads in both browsers;
- `gpu-costs.c`, `gpubench.mojo`, `llm-phases.mjs`, `measure-11a.mjs`: what runs in the session;
- `proxy.mjs` and the `worker-*.mjs` variants, `instrument.py` (the profiling worker);
- `table.py` (`results/table-2026-12-10.md`), `phases.py`;
- `wgsl-probe.mjs`, `timer-probe.mjs`;
- `results/*.jsonl` (each run's row), `tests/`.

## Known

- The owner, 10 December: Firefox picks the integrated GPU, "This makes firefox a lot slower for
  gpu stuff".
- `20261210-045242-firefox-webgpu-adapter` measured that Dolly's pages already get the RTX 5070 in
  Firefox: `powerPreference: "high-performance"` gives 31,939 GFLOP/s of compute there. So the
  slowness the owner sees has another cause.
- Known Firefox costs:
  - a GPU readback waits up to 100 ms (Firefox polls its mapAsync); `host/gpu/worker.mjs`
    already works around one case;
  - earlier measurements: Firefox slower on local LLM inference
    (`20260914-150636-llm-firefox-performance`, closed).
- The owner was asked which program felt slow; no answer yet.

## Work

- Measure the same workloads in Chrome and Firefox on the RTX 5070:
  - a Mojo kernel;
  - local LLM tokens/s (pi-local's bundled model);
  - Godot frame times (voxel-flyover);
  - a desktop GPU app;
  - gpu@0's own costs: dispatch, submit, readback latency, frame presentation.
- Find where Firefox loses the time, in Dolly's code or in Firefox's WebGPU.
- Fix what is Dolly's, in `host/gpu/worker.mjs` or the programs' use of gpu@0, without new
  browser authority.

## Done when

- The table of workloads in both browsers is recorded, before and after.
- Each loss is attributed with evidence.
- Dolly's own losses are fixed and tested (changed tests 10 of 10 alone per browser).
- What only Firefox can fix is written down (no upstream reports).

## Closed (18 December 2026, 18:59)

Not done: the measurements above stand; Firefox's own losses are Mozilla's.
