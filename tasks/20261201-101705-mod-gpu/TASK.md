# Module review: gpu@0, WebGPU on the browser's adapter, over the display

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: low (the owner: "GPU is mostly for show at this point").

## What it owns ([`host/gpu/module.json`](../../host/gpu/module.json))

Imports: `env.dolly_gpu_dispatch`.

- `host` (138 lines): [`host/gpu/gpu.mjs`](../../host/gpu/gpu.mjs)
- `files` (1757 lines): [`host/gpu/bridge.mjs`](../../host/gpu/bridge.mjs), [`host/gpu/worker.mjs`](../../host/gpu/worker.mjs)
- `kernel` (47 lines): [`host/gpu/kernel.c`](../../host/gpu/kernel.c)
- `client` (167 lines): [`host/gpu/client.c`](../../host/gpu/client.c)
- `contracts` (355 lines): [`host/gpu/dolly-gpu-0.wat`](../../host/gpu/dolly-gpu-0.wat)
- `headers` (148 lines): [`host/gpu/gpu.h`](../../host/gpu/gpu.h), [`host/gpu/gpu-abi.h`](../../host/gpu/gpu-abi.h)

Audit findings that belong here: arch-04 (the GPU Worker 699 to 1,712 lines).

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl gpu@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Last, as the owner said ("mostly for show"). Not read tonight: 2,696 lines, the largest module, 13 open tasks and 18 tests name it. `docs/gpu.md` rewritten short. The audit's arch-04 (its Worker 699 to 1,712 lines) is where a pass would start, if the owner wants it smaller rather than better.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
