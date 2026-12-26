# Shared GPU surfaces across processes: a window's pixels never leave the GPU

- STATUS: CLOSED
- PRIORITY: 650
- TAGS: core,contract,gpu,window-system,0.1.11

## Done (19 December 2026, 08:41)

The file path's figure, measured beside the surface's under cher on round 19's images (night-1201,
surface-window `gpu` and `file`, 900 frames each, damage to shown from window.c's log):

| cher, 1280x720 | Chromium median / 95th | Firefox median / 95th |
| --- | --- | --- |
| shared surface (IMPORT) | 16.5 / 19.2 ms | 16.9 / 18.0 ms |
| frame file | 16.0 / 19.9 ms | 16.5 / 17.8 ms |

At 480x320 the same: file 16.6 / 20.1 (Chromium), 17.0 / 18.1 (Firefox) against the surface's 16.5
and 17.0. Both reach the page at its next frame, so the file path's 24-25 ms of 15 December (the
design's comparison) no longer holds, and the surface buys no latency at these sizes; it keeps a
window's pixels on the GPU (no read-back, no copy through the kernel). The contract (IMPORT,
MAX_IMPORTS) is in main with round 19 (5df773bf0), its round's verdict pending on desktop-games'
test fix (tasks/20261218-183906-cher-evening-feedback), not on this. Solo's file path shows through
the display, not gpu@0, so the probe's wait for gpu@0 frames timed out there: not measured.

## State (18 December 2026, 20:12)

The prototype is in main since round 16. IMPORT and MAX_IMPORTS are now in the contract
(host/gpu/dolly-gpu-0.wat, e50a62df9; the Worker, MAX's runtime and gpu-import.c take the generated
constants, no own 55), with docs/gpu.md's line; tonight's core round builds every image over it.
Every program on whitney's Window shows through a surface where the device shares one (tina's
show_in_window): the Mojo terminal, adele, enya, imgui-whitney, Ladybird's view. Damage to shown on a
surface (surface-browser.mjs, tonight's 10x run, 480x320): 16.5 ms median, 18.3 at the 95th in
Chrome, 17.0 and 18.1 in Firefox, under cher and under solo alike. Left: the file path's figure for
the comparison (window.c logs it; cher-browser does not print it: one run after tonight's round),
then this task closes. SDL's software renderer keeps the file path (sdl-renderer-whitney closed).

## State (17 December 2026, 05:05)

The prototype (gpu@0's IMPORT of another scope's buffer, libmojo-gpu's surface handle, max's
import_surface) is in round/seed-10 as row 6, not yet in main. Round 16's third run (from 04:38)
runs every suite on it; what is left after its verdict stays below.
17 December: in the cher try-it (feature/cher-day 6bcaa1f17) imgui-whitney's window is a surface cher
imports, dragged at 54.8 frames a second in Firefox (tasks/20261216-235134-cher-native-feel).

## The owner (15 December 2026)

"The shared GPU surfaces across processes is a high priority item. Its crucial."

## Why

A window's pixels are a file the program writes on the CPU; the manager uploads its damaged rows to
the GPU (aretha's GPU path). For a program that draws on the GPU (aretha, the Mojo terminal, SDL's
renderer on aretha) to hand its surface to the manager without a readback, a gpu@0 resource must be
shareable between processes, as dma-buf is on Linux (tasks/20261210-110930-gpu-resident-rendering
sketched it).

## Design first (core contract, reviewed in docs/browser-boundary.md)

- A surface as a gpu@0 resource one process creates and another may read: handles passed through the
  kernel (e.g. a /dev/win window's surface handle), with ownership, lifetime and revocation when
  either process ends; gpu@0 holds every scope on one device, so sharing is a lookup.
- Synchronisation: the producer's writes complete before the consumer reads (fences or
  submission order), damage passed with the handle.
- Quotas: shared surfaces counted per image and per process; a consumer cannot pin a producer's
  memory forever.
- After complete Wasm compromise: the page validates every handle against its owner and the grant;
  no cross-image or cross-lease access.
- Fallback: without an adapter, today's file path.

Then a prototype: one aretha program drawing on the GPU into a shared surface the window manager
composes, damage-to-shown measured against the file path.

## Design (lane A, 15 December 2026)

It fills the minimal desktop's seam (contract v0, 5.7): a window's ctl takes `surface HANDLE`, the
frame file is then unused, and `damage` and FRAME keep their meaning. It adds one gpu@0 record and
one ctl line, and nothing else.

**What is shared**: a gpu@0 buffer holding the window's pixels as W×H 32-bit words, RGBA rows top
to bottom: the frame file's layout. aretha, the managers' compositor and Mojo's WGSL kernels all
work on storage buffers, and nothing in the stack samples textures. A program that renders into a
texture copies it into the buffer on the GPU.

**The handle**: a buffer is already named by its scope and its id. gpu@0's kernel side numbers a
lease's scope by its slot (slot + 1, then + 8 at each reuse, never above 2^32), so
`HANDLE = scope << 32 | buffer`. The producer learns its scope from OPEN's reply.

**gpu@0: one record, IMPORT** (`id`, `handle`). In the calling scope, the new object `id` is the
buffer that `handle` names: the same GPUBuffer, bound like any of the scope's buffers.
- There is no EXPORT. Within one page every scope belongs to one userspace, whose processes can
  already read each other's memory through the kernel (internal isolation is not required). A
  grant would add a concept without adding a boundary.
- A buffer is counted once, when it is created (`usedBytes`, bounded by the device). It lives while
  any holder holds it. RELEASE drops only the caller's hold. CLOSE, which runs when a process ends,
  drops all of the scope's holds. The last hold destroys the buffer.
- Quota: a scope holds at most 64 imports (`ENOSPC`). So a manager that never releases the surface
  of a window that is gone pins at most 64 buffers, and only until its own CLOSE.
- The page checks the handle's scope against its slot (`slots[(scope - 1) % 8].id == scope`) and
  that the object is a buffer. A stale or forged handle is `EBADF`. The handle cannot name another
  page's buffers (each page has its own Worker and device), nor survive a lost device (every scope
  goes with it).
- `docs/browser-boundary.md`'s gpu@0 row gains: "a scope may import another live scope's buffer
  of the same device, counted once, 64 a scope".

**Kernel: one ctl line, `surface HANDLE`**. The window's pixels are that buffer from then on;
`surface 0` returns to the file. The kernel keeps the handle as it keeps the size, and its lines to
the manager (`new`, `ctl`) carry it as a field before TITLE (contract 5.8). The kernel does not
check it; the page does. Where there is no adapter, a program never has a scope, so it writes the
file.

**Ordering: no fence**. Every scope submits to the device's one queue, and the page runs batches
one at a time (`serial` in `host/gpu/worker.mjs`). A producer sends its batch, then writes
`damage`. The manager reads the damage, then sends its own batch, which reaches the queue after the
producer's. A producer that writes `damage` before sending shows the frame before it; that is its
own error, as writing the file late is today.

**Showing it**:
- A manager imports each window's surface when it reads the handle, releases it at `gone`, and
  composes from it as from any device buffer. The upload of damaged rows goes away.
- `solo`, and any manager whose one window covers the screen, presents the imported buffer itself
  with `enqueue_present(surface, W, H)`. The page draws it at that size: one GPU pass into the
  canvas, which every frame takes, and nothing in Wasm. This is the GPU counterpart of the CPU's
  direct scanout.
- Pacing is by the page's frames (display@0's frame wait), not WAIT. Measured in Chrome
  (gpu-frame-costs.txt in mojo-current's evidence), WAIT after a frame on the page's canvas takes
  two page frames (30 ms) on gpu@0's own path too; presenting without it runs at 60 Hz.

**For Mojo programs** (max patch and libmojo-gpu, outside the core):
`DeviceContext.surface_handle(buffer) -> UInt64` and `DeviceContext.import_surface[dtype](handle,
count) -> DeviceBuffer[dtype]`. They are like CUDA's IPC memory handles, which MAX does not wrap.
tina's window bindings write the ctl line.

**What it costs**:
- `host/gpu/dolly-gpu-0.wat` gains IMPORT, and `worker.mjs` gains holds per buffer. gpu@0's digest
  changes, so every image that links libdolly-gpu rebuilds: a core round.
- `kernel/windows.c` gains one ctl word and one field, with no image rebuild.
- In the core, nothing else changes.

**The prototype, and what it measures**:
- aretha draws a window on the GPU into its buffer and writes `surface`. The Mojo `wm` imports the
  buffer and composes it; `solo` presents it.
- Damage to shown (window.c's "shown after") for a full 1600×900 frame is measured against the file
  path (24–25 ms in Chrome today) and the lease (1.0 ms).
- Tests: a forged and a stale handle (`EBADF`), the 64-import quota, a producer killed in mid-frame
  (the manager keeps the last frame until `gone`), a lost device, and no adapter (the file path).

## Prototype (lane A, 15 December, 16:30)

Branches: `proto/shared-surfaces` (1e0f9dfad, work/lanea-pkg-build, on feature/mojo-current) has
IMPORT in `host/gpu/worker.mjs` as opcode 55, libmojo-gpu's handle and import, max's
`surface_handle` and `import_surface`, the browser boundary's row and `gpu-render-browser.mjs`'s
step (`test/fixtures/gpu-import.c`). `dolly-gpu-0.wat` gains IMPORT at the core round, and the
fixture and libmojo-gpu then name it. `proto/surface-ctl` (on feature/aretha) has the ctl line
(6120d9268) and the measurement's producer, `demos/windows/test/surface-window.mojo` (fe8fec015).

- Budget: a shared buffer is charged to the page's GPU memory (the worker's `usedBytes`, which the
  device bounds), once, from its creation to its last hold, whoever holds it then. An importer adds
  no bytes, and holds at most 64.
- In Chrome on the GPU (evidence-2026-12-15/mojo/shared-surfaces-prototype.txt): a 640×400 surface
  read back in the consumer with no pixel wrong; a forged scope or buffer EBADF; too many bytes
  EINVAL; the 65th import ENOSPC; a stale handle EBADF; the consumer keeps the pixels after its
  producer has ended; the page's GPU bytes back to the probe's 16,384 after the last holder.
- Next: lane B's consumer (import and release in the Mojo wm, composing from the surface, solo
  presenting it), then damage-to-shown against the file path, paced on the page's frames.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
