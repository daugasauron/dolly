# A minimal GPU contract for the new rendering stack, designed from its needs

- STATUS: OPEN
- PRIORITY: 260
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
