# wasm@0: run guest-supplied WebAssembly in the browser's own engine (Ladybird's WebAssembly, Dolly in Ladybird)

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: design,core,contract,ladybird

## State (15 December 2026)

Investigated (lane B): the verdict below is to scrap it, with what fails measured. It waits for the
owner's word. If the owner agrees, close it not done, pointing at the verdict.

## The owner (14 December 2026)

"Ladybird in dolly can't run wasm so it can't run dolly itself in ladybird. Could this be solved with a
host module for wasm that gets patched into ladybird?"

## Idea

Dolly's processes are already Wasm modules the host compiles and runs. A host module, wasm@0, offers
that to programs: compile guest bytes, instantiate them in a Worker of their own with only the imports
the module grants (a mailbox back to the caller), call exports, and have imports call back
synchronously, as syscalls do. Ladybird's LibJS implements `WebAssembly.*` on wasm@0 instead of LibWasm
(compiled today, an interpreter inside Wasm, likely lacking memory64, threads and shared memory).

## Open questions

- Memory: page code reads and writes Wasm memory through typed arrays all the time; across a Worker
  boundary every access is a call. Measure; consider the nested instance in Ladybird's own Worker with
  its memory as a second memory Ladybird addresses.
- Perimeter: AGENTS.md says no userspace value reaches a sink that runs code; program modules are
  compiled from the guest's filesystem already, so this extends an accepted pattern, but the wording is
  the owner's decision. Quotas for instances and memory.

## Next

Measure what fails in Ladybird-in-Dolly today; a short design note here; a prototype running a small
module through WebAssembly.compile/instantiate before Dolly itself. Queue: lane B after the window
system and the phone shell.

## Verdict (lane B, 15 December 2026): scrap wasm@0

**Recommendation: scrap it.** The architecture gets convoluted where page code meets memory: in
LibJS, typed arrays over memories that live in another engine. Even then, Ladybird's own gaps
would still keep Dolly from starting. The straight path is Ladybird's own: its WebAssembly with
threads, cross-origin isolation and OffscreenCanvas. That is browser work, with no Dolly change,
and it would run Dolly at about a ninetieth of Chrome's speed. 
**Measured: Ladybird in Dolly today.**
- Setup: `ladybird --headless=text` on a page of the test server, in a default session on Xvfb
  `:154`, Chrome 156.
- Evidence: `work/evidence-2026-12-15/wasm-host-module/` (`ladybird-wasm.mjs`, `mods.mjs`,
  `probe-*.log`).
- Results:

  | What Dolly's page and runtime need | Ladybird in Dolly |
  | --- | --- |
  | `WebAssembly`, a module's add, a memory64 module, `Memory({address: "i64"})` | Works |
  | A module that declares a shared memory (the kernel's and every process's: `memory i64 … shared`) | Refused: "A parsed tag did not make sense in context". LibWasm has no threads proposal: no shared flag in its limits (`Parser.cpp`), no atomic instructions |
  | `SharedArrayBuffer`, `Atomics.wait`, `Atomics.waitAsync`, `Worker`, a shared `WebAssembly.Memory` from JS | Present |
  | `crossOriginIsolated` | `false`, even when the page is sent `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`. Dolly's route requires it (`site/route.mjs`) |
  | `OffscreenCanvas` (display@0 paints from a Worker) | Absent |
  | `navigator.gpu` | Absent (gpu@0 is optional) |
  | A Wasm loop of 10^6 iterations | 43-45 ms in LibWasm's interpreter, against 0.49 ms in V8 (Node 22 on the same machine): about 90 times slower. LibJS's own loop: 35-36 ms |

- Dolly's own page, loaded the same way, stops at its first check: not isolated.

**The architecture wasm@0 would need**, which is why it is scrapped:
- **V8 runs the guest's modules.** wasm@0 compiles and instantiates them in Workers of the outer
  page, so threads and speed come free, but:
  - **Dolly's runtime is JavaScript.** About 500 lines in `page/` and `host/` read and write
    Wasm memory through typed arrays and `Atomics`, and seven files wait with `Atomics.wait`. In Ladybird that
    code runs in LibJS, and the memories it touches would be V8's, outside Ladybird's own memory.
  - LibJS would need a new kind of `ArrayBuffer`, backed by another engine's memory: every
    element access, `set`, `slice`, `DataView`, `TextDecoder.decode` and `Atomics` operation would
    become a synchronous call out.
  - A synchronous round trip between Workers costs 3.7-4.0 µs (`host/gpu/bridge.mjs`), against
    about 36 ns for a LibJS operation: about a hundred times more for each access.
  - Every import a nested instance calls (a process's system call, the kernel's browser imports)
    is the same round trip back into LibJS.
- **The other way, rejected too:** the guest's memory inside Ladybird's own, run by V8.
  - Wasm has no memory windows. Each guest module would be rewritten (every load, store, grow,
    fill, copy, atomic and data segment offset into a region of Ladybird's memory), a Binaryen pass
    of its own.
  - A nested Dolly's kernel and processes would all fit in Ladybird's one memory of 16 GiB.
- **Ladybird's gaps remain either way:** no isolation and no `OffscreenCanvas`.
- **Perimeter and quotas:**
  - Guest-supplied bytes compiled by the browser extend an accepted pattern (process Workers are
    compiled from the guest's files), bounded by the imports wasm@0 grants.
  - Every nested process is a shared memory of the outer page, and Chrome holds 62 in a page
    (docs/process-model.md). Outer and inner Dolly would share that budget and the 4 GiB of
    process memory.
- **Impact:**
  - a new host module, page JavaScript that runs guest code;
  - a Ladybird patch in LibJS's buffers and LibWeb's WebAssembly;
  - a contract reviewed in docs/browser-boundary.md.
  All of that for a demo that would still need Ladybird's own features first.

**What would make Dolly run in Ladybird, without Dolly's help:**
- the threads proposal in LibWasm (shared memories, atomic instructions, `memory.atomic.wait` and
  `notify` with LibJS's agents);
- cross-origin isolation;
- `OffscreenCanvas` in Workers.

At the measured speed a session would boot in minutes. No prototype: none was cheap enough to
tell more than the measures above.

## The owner's direction (14 December 2026, later)

"I want to deeply investigate this idea simply because it would be cool to run dolly in ladybird in
dolly in chrome. But if the architecture becomes too convoluted I prefer scrapping it." Low priority,
on a lane: lane B, after the window system and the phone shell. The outcome is a feasibility verdict:
the simplest architecture that works, measured, or a recommendation to scrap it.

## Closed, 15 December 2026

Not done: scrapped. The owner, on lane B's measured verdict: "scrap it". Ladybird itself blocks
Dolly first (no shared memories in LibWasm, no cross-origin isolation, no OffscreenCanvas), and
wasm@0 would put page code over another engine's memory at about a hundred times the cost of each
access. Dolly in Ladybird waits on Ladybird's own threads proposal, isolation and OffscreenCanvas.
