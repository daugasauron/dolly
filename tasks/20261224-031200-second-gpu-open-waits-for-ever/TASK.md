# A program that opens the GPU a second time waits for ever

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: audit,core,kernel,gpu,craft,godot,parked

## State
24 December 2026, at main 35cb5208e; the same on round/0.1.12 and swarm/core-batch. Seen in native runs of the kernel against a stand-in that answers as `host/gpu/worker.mjs` does
(`scratch-A1/k/modules.c`, `DOUBLE=1`): 25 of 25 runs. Not run in a browser. Nothing is changed.

## The finding
A process has one GPU scope. OPEN on an open one should fail with EBUSY, as audio@0, microphone@0 and nena@0 do (`reopen_busy` 1). gpu@0 alone has 0 (`host/gpu/kernel.c:45`), so the kernel sends the second OPEN on. The GPU Worker
says EBUSY, since the slot is in use (`worker.mjs:1795`), and the kernel reads EBUSY after an OPEN as "the slot's last owner is still being cleared: ask again" (`kernel/device-lease.c`). It asks for as long as the program lives. The program
hangs without a message; a signal still ends it.

The second harm is to others. Where another program's surface is shown, `admit` refuses that second OPEN and the kernel drops the lease without telling the page. The Worker keeps the scope, its memory too, and the next program given that slot waits
for ever at its first call, though it did nothing wrong. Two of the 25 runs ended so. There are eight slots.

Who can meet it, from reading:
- **wgpu's port**: each adapter asked opens a scope for its limits, and each device its own (`demos/craft/platform/wgpu/mod.rs:535`, `:575`), as does "is WebGPU supported" (`:449`). Asking while a device is open is ordinary in wgpu, for a second window or a second device: it
  hangs where the port's code expects an error and answers `NotFound`.
- **Godot**: one device for the screen and another made with `create_local_rendering_device` (compute shaders in scripts) both reach `dolly_gpu_open`. That Godot gets there in the port is a guess.
- Any program with two libraries that each open the GPU.

## Ways to reconcile
1. **Recommended, with the next core round:** `reopen_busy` 1 for gpu@0. One digit. That check stands before `admit`, so the second harm goes as well. Tried in the scratch copy: 140 runs, none bad. As all four devices then agree, the field can go: less code.
   One sentence in `docs/gpu.md`: a process has one scope.
2. Until then, no core: wgpu's port reads the adapter's answers once and keeps them.
3. Several scopes for one process: a new feature, only if a port needs it.

## Done when
A fixture that opens twice gets EBUSY the second time, its first scope still draws, and a program started after it opens the GPU.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
