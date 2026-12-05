# gpu@0 counts the bytes of buffers, textures and query sets and no other object: a scope may hold 2^32 samplers, views, layouts, pipelines and bind groups

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: security,gpu

From arch-03, step 6 (well-formed hostile GPU packets), 5 December 2026: by reading
`host/gpu/worker.mjs`, while writing the hostile kernel's GPU conversation
(`test/fixtures/hostile-kernel.mjs`, `records:gpu`, which sends a batch of 1024 samplers). Not
measured: how many objects a scope makes before the GPU Worker or the browser's GPU process fails.

## What the code does

Of the records that create an object (`creates: true`), three charge the bytes the scope
allocates (`usedBytes`): CREATE_BUFFER, CREATE_TEXTURE and CREATE_QUERY_SET. Shaders, the compact
and explicit pipelines, views, samplers, bind group layouts, pipeline layouts, bind groups and
resource groups are charged nothing and counted nowhere. The only bound is the scope's object
IDs, which must rise and stay at most 2^32 - 1 (`insert`, `runBatch`'s "GPU object quota"): a
batch creates up to 1024 objects, the next batch more, for 8 scopes. Each is a Map entry in the
GPU Worker and an object of the browser's GPU process, which in Chrome serves every tab.

`docs/gpu.md` says what is bounded ("all buffers and textures are counted, and the device bounds
them"), which holds for bytes. AGENTS.md's porting rule asks that every new resource kind be
counted in its quotas.

## Why it matters, and how much

Denial of service, not an escape: a compromised kernel or program grows the GPU Worker's heap
and the GPU process's objects until one of them fails, which can take other tabs' WebGPU or
compositing with it in Chrome. Any web page with WebGPU can do the same, so the browser's own
limits apply; Dolly grants this through `gpu@0` without counting it.

## Done when

The owner decides between a count of live objects per scope (derived from what real programs
hold: Godot's RenderingDevice and wgpu are the largest users) refused with `ENOSPC`, as IDs are
today, or the documented position that only bytes are bounded and the device bounds the rest. A
test then holds it (`test/fixtures/gpu-boundary.mjs` has the pattern).

## Closed, 6 December 2026

The owner, 5 December 2026, asked whether gpu@0 should count its objects: "gpu - no it's fine". So
the device's own limits bound the samplers, views, layouts, pipelines and bind groups a scope
creates, and only buffer, texture and query-set bytes are counted, as today. Nothing changes.
