# Shared GPU surfaces across processes: a window's pixels never leave the GPU

- STATUS: OPEN
- PRIORITY: 650
- TAGS: core,contract,gpu,window-system,0.1.11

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
