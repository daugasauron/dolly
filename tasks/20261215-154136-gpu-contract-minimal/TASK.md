# gpu@1: a core for the new stack plus a render layer for engines, gpu@0 retired (postponed)

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: core,contract,gpu,design,future

## The owner (15 December 2026)

"Since this is an attempt to do everything properly regarding rendering, it might be better to start a
new contract that's more simple, but probably that's too much work at this point since we would need to
rebuild mojo etc?.. Might be good to add as a task for the future. I feel the current gpu module we just
threw a bunch of stuff in there without much thought."

## Today

gpu@0 (host/gpu, 2,760 lines with its worker, kernel side, client and ABI) grew as a general WebGPU-shaped
command set for ported programs (Godot, wgpu, Dawn): render and compute passes, draws (indexed, indirect,
mesh), textures, samplers, views, query sets, frame capture, feature flags (about 60 names in
gpu-abi.h). The new stack (aretha, whitney, tina, the managers, the Mojo terminal) uses a small part:
storage buffers, WGSL compute pipelines, dispatch, buffer copies and uploads, present, and soon shared
surfaces (tasks/20261215-132928-shared-gpu-surfaces, being added to gpu@0 as one IMPORT record for now).

## The idea

A second, minimal GPU contract designed from the new stack's needs, coexisting with gpu@0 as whitney
coexists with display.c: gpu@0 stays for full-WebGPU ports. Candidates for its whole surface: buffers
(create, upload a range, read back), compute kernels (WGSL in, dispatch with buffer bindings), present a
buffer as the frame, share a buffer between processes, quotas, device loss. Every record justified by a
user in aretha, whitney or tina; nothing for the sake of WebGPU completeness.

## Cost, as known now

- Mojo: only the max package's libmojo-gpu (Dolly's AsyncRT over the contract) changes; the Mojo
  compiler and its LLVM do not rebuild (the WGSL backend is unaffected). A max rebuild is minutes.
- Core: a new host module (page worker, kernel side, C client, ABI in WAT), its perimeter row in
  docs/browser-boundary.md, quotas; a core round.
- Programs on the new stack relink; gpu@0's programs are untouched.

## Next (when picked up)

Audit gpu@0: what each record serves and who uses it. Draft the minimal contract from aretha's, whitney's,
tina's and the managers' actual calls. Then decide: a new module, or a cleaned gpu@1.

## Refined, and postponed (the owner, 15 December 2026)

The owner asked whether all programs could leave gpu@0 for the new contract. Realistic only as one GPU
contract in two layers, not two modules: a core (buffers, WGSL compute, upload and readback, present,
share, quotas, device loss) used by whitney, aretha, tina, the managers and Mojo programs; and a render
layer (render pipelines, textures, samplers, depth) designed from what Godot, wgpu, Dawn and the GL
layer actually call, used only by 3D engines and GPU-API ports. One module keeps one device and one
quota, so an engine's output is a shared surface the managers compose. Path: gpu@1's core, the new stack
onto it, the render layer from an audit of real use, each engine backend retargeted (wgpu, Dawn, GL: a
backend rewrite each), gpu@0 retired after its last user.

The owner: "Add it to gpu for now, I want to postpone this work but keep the idea open." So shared
surfaces go into gpu@0 (tasks/20261215-132928-shared-gpu-surfaces); this task stays open, postponed.

## Closed (18 December 2026, 18:59)

Not done: postponed by the owner ("keep the idea open"): the idea is here to reopen.
