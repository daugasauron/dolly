# Firefox runs Dolly's GPU programs slower than Chrome on the same RTX 5070: where the time goes

- STATUS: OPEN
- PRIORITY: 190
- TAGS: firefox,gpu,performance,0.1.11

## State (10 December 2026)

Open. Lane A works on it from 15:35 on 10 December.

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
