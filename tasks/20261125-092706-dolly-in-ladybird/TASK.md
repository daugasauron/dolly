# Dolly inside Ladybird inside Dolly: what stands between Ladybird at its pin and Dolly's own page

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: ladybird,research

The owner's end goal: run Dolly inside Ladybird inside Dolly. This task lists what stands between
Ladybird at its pin and Dolly's page: measured with probe pages where they reach, read from the
pin's source where they do not. Each gap has the smallest change found and a rough size.

The owner (2026-11-28, 00:05): Donna inside Dolly and Dolly inside Ladybird inside Dolly are
"major bonuses" beside the 0.1.9 release candidate, worth trying overnight.

## State (2026-11-25)

Research done; no change started. Dolly's page stops at its first step in Ladybird: Ladybird never
reports cross-origin isolation, and the service worker Dolly falls back to does not run, so the
page stays blank. Past that, Dolly needs WebAssembly threads (shared memories, atomic
instructions, a `SharedArrayBuffer` shared with Workers, `Atomics.wait` and `notify`), which
Ladybird lacks in LibWasm, LibJS and LibWeb alike, upstream too: about 3,500 lines in Ladybird.
Even then Ladybird interprets, at 110 to 380 times Chrome's time per Wasm step.

Gaps 9 and 10 end the whole browser on ordinary web pages with WebAssembly and take a few lines
each: for the Ladybird task first.

## How it was measured

Ladybird as packaged at 14:17 on 25 November (`work/ladybird-serve3`, `5ce18da89`, before the
Workers change `ea9fa0fee`), installed with `amy install ladybird` in the default image in headless
Chrome, opened each page of `probe/` as `ladybird --headless=manual URL`. `probe/serve.mjs` serves
those pages, this checkout's default image and its kernel (`/probe/kernel.wasm`) on a port of its
own; the session's HTTP policy allows that origin (`routeAttributes` of `test/browser.mjs`), and
each page posts its results to `/probe-report`, which appends them to a log. `?skip=WORD|WORD`
leaves out checks whose names hold a word (those that end the browser). The same pages in headless
Chrome are the baseline. Chromium only. Ladybird's paths below are under `Libraries/LibWeb`,
`LibJS` or `LibWasm` of the pin's source (`work/ladybird/build/ladybird-evidence/src`).

## Gaps, in the order Dolly's page meets them

| # | Gap | Known by | Smallest change | Size (lines) |
|---|-----|----------|-----------------|--------------|
| 1 | Cross-origin isolation | measured, read | Ladybird: read COOP and COEP, grant the capability | 150 |
| 2 | `WebAssembly.Memory` descriptor: BigInt, `address` | measured, read | Ladybird: as `Table.idl` already does | 80 |
| 3 | Threads in LibWasm | measured, read | Ladybird: shared memories, atomic instructions | 2,000 |
| 4 | `SharedArrayBuffer` shared with Workers | measured, read | Ladybird: a shared data block, passed by reference | 400 |
| 5 | `Atomics.wait`, `notify`, `waitAsync` | measured, read | Ladybird: the waiter list | 300 |
| 6 | `WebAssembly.Module` and `Memory` through `postMessage` | measured | Ladybird: both serializable | 200 |
| 7 | Workers | measured (old build) | the Ladybird Workers task | none more |
| 8 | `transferControlToOffscreen` | measured, read | Dolly: paint on the page's thread; or Ladybird | 150; 500 |
| 9 | Any 32-bit memory ends the browser | measured, read | Ladybird: no 8 GiB reservation on Dolly | 3 |
| 10 | A Wasm loop of 100 steps ends the browser | measured | Ladybird's build: Wasm tail calls, or no direct threading | 1 to 3 |
| 11 | `WebAssembly.Tag`, `Exception` | measured | Dolly: test before `instanceof`; Ladybird: both | 1; 250 |
| 12 | The kernel memory's 8 GiB maximum | read | Dolly: halve it on `RangeError` as a process's | 10 |

1. **Cross-origin isolation.** `crossOriginIsolated` is false. Ladybird reads neither
   `Cross-Origin-Opener-Policy` (`obtain_an_opener_policy` in `HTML/Navigable.cpp`, all FIXME) nor
   `Cross-Origin-Embedder-Policy`, and `cross_origin_isolated_capability()` returns No in the Window
   and the Worker settings objects (FIXME). `site/route.mjs` then registers `coi-serviceworker.js`,
   and Ladybird throws `InternalError: TODO(Run Service Worker is not implemented in LibJS)`; the
   page stays blank (screenshots at 20 and 60 s). Change: parse the two headers of a navigation's
   response into its policy container and give both settings objects the capability; enforcing
   `require-corp` on subresources completes it (`Fetch/Fetching/Fetching.cpp` has a part). On Dolly,
   where a page, its Workers and the helpers are threads of one process, isolation protects nothing
   it protects natively. No Dolly fallback: isolation gates `SharedArrayBuffer`.
2. **`WebAssembly.Memory`'s descriptor.** `initial` and `maximum` are `unsigned long` and there is
   no `address` (`WebAssembly/Memory.idl`), where `Table.idl` has `AddressValue` and `AddressType`.
   Dolly's own check (`host/runtime/runtime.mjs:11`), `new WebAssembly.Memory({ initial: 1n,
   maximum: 1n, shared: true, address: "i64" })`, throws `TypeError: Cannot convert BigInt to
   number`. Memory64 modules themselves validate, compile and run.
3. **Threads in LibWasm.** A module with a shared memory, 32- or 64-bit, and Dolly's kernel fail
   to validate and compile (`compileStreaming` too): `CompileError: A parsed tag did not make sense
   in context`. `Limits::parse` refuses the shared flag (`flag & ~0b00000101`,
   `Parser/Parser.cpp:219`), and LibWasm's own synthetic instructions use the 0xFE prefix of the
   atomic ones. The kernel imports `env.memory` with flags 0x7 (shared, i64, maximum) and has 302
   atomic instructions; programs (`qt-check`, `cmake`) import the same memory and have tens of
   thousands; Ladybird's own binary 47,359. Change: the shared flag; the 67 atomic instructions in
   the parser, validator and interpreter; shared memories that never move (allocated at their
   maximum) and that another Worker's thread can import. No Dolly fallback: every module is built
   with atomics against a shared memory.
4. **`SharedArrayBuffer` shared with Workers.** `postMessage` of one throws `DataCloneError:
   Cannot serialize SharedArrayBuffer when cross-origin isolated` (gate 1). Past it,
   `HTML/StructuredSerialize.cpp` copies the bytes (`ByteBuffer::copy`, FIXME agent cluster) and the
   receiver gets a new block, so a Worker's writes would not reach the page. Change: a
   reference-counted shared data block in LibJS, serialized by reference. On Dolly that is a
   pointer, since Workers are threads of the page's process (`ea9fa0fee`). Natively a Worker is a
   process, and the native way, a shared mapping, does not carry over: Dolly's `MAP_SHARED` is a
   copy even within one process (`process/mmap.c`).
5. **`Atomics.wait`, `notify`, `waitAsync`.** On a `SharedArrayBuffer`, `notify` and `waitAsync`
   throw `InternalError: TODO(SharedArrayBuffer is not implemented in LibJS)`
   (`Runtime/AtomicsObject.cpp`: "Implement the remaining steps when we support
   SharedArrayBuffer"); `wait` in the window throws `TypeError`, as in Chrome. Dolly calls `wait` in
   7 files, `waitAsync` in 10 and `notify` in 13; its system calls block on them. Change: the
   spec's waiter list by block and index, a condition variable per waiter, `waitAsync` settled
   through the waiting agent's event loop.
6. **`WebAssembly.Module` and `Memory` through `postMessage`.** `structuredClone` and
   `MessagePort.postMessage` of a compiled module throw `DataCloneError: Cannot serialize platform
   objects`. Dolly posts compiled modules to process Workers (`page/process-supervisor.mjs:60`) and
   a threaded process's memory to its threads (`page/process-worker.mjs:133`). Change: both
   serializable, by reference on Dolly. A Dolly fallback for the module (post its bytes, compile in
   each Worker) costs each process start a compile at 1.4 MB/s.
7. **Workers.** This build throws `NotSupportedError: Workers are not supported on Dolly`, the
   state before `ea9fa0fee`, with which `tasks/20261125-004827-ladybird-workers` measured a page's
   Worker answering. Module Workers are implemented at the pin (`Services/WebWorker/WorkerHost.cpp`).
   Dolly's page starts Workers of its own (runtime, grower, display, some from `blob:` URLs) and one
   per process and thread, each a LibWeb and LibJS of its own in Ladybird. Re-run
   `probe/workers.html` with that package.
8. **The display.** Dolly paints in a Worker through `canvas.transferControlToOffscreen()`
   (`host/display/display.mjs:276`, `host/gpu/gpu.mjs:77`). Ladybird has `OffscreenCanvas` only with
   `--expose-experimental-interfaces` and no `transferControlToOffscreen` at the pin. Change: a
   display that paints on the page's thread from frames its Worker posts (Dolly), or
   `transferControlToOffscreen` with a placeholder canvas (Ladybird).
9. **Any 32-bit memory ends the browser.** `new WebAssembly.Memory({ initial: 1 })`, or a module
   defining a 32-bit memory, stops Ladybird: `UNEXPECTED ERROR: mmap: Out of memory (errno=48)` at
   `AbstractMachine/AbstractMachine.cpp:155`. `MemoryInstance` reserves 8 GiB of address space for
   every 32-bit memory (`reserve_wasm32_address_space`, for Cranelift's bounds checks); Dolly's
   `mmap` allocates and zeroes what it maps, and a process has 8 GiB in all. Dolly's page has only
   64-bit memories; most WebAssembly on the web is 32-bit. Change: no reservation on Dolly, where
   Cranelift is off; `MemoryBuffer` falls back to a `ByteBuffer`, as for 64-bit memories.
10. **A Wasm loop of 100 steps ends the browser.** The i32 loop of `probe/bench.html` (15
    instructions a step) runs 80 steps in one call and ends the browser at 100: `dolly: process N
    failed: Maximum call stack size exceeded`; a recursive function ends it at depth 100.
    `AbstractMachine/BytecodeInterpreter.cpp` defines `TAILCALL` as `[[clang::musttail]]` for every
    clang and threads its instruction handlers directly, each tail-calling the next. Dolly's clang,
    without the tail-call feature, ignores the attribute (`warning: unknown attribute
    'clang::musttail' ignored`, the session's `c++` on a two-line test), so every instruction nests
    a call until V8's stack runs out. Ladybird's binary has no `return_call` and no `tail-call` in
    its target features; `-Xclang -target-feature -Xclang +tail-call` makes the same test emit
    `return_call` (Dolly's `cc` refuses `-mtail-call`). Change: compile LibWasm with Wasm tail calls
    (Chrome and Firefox run them; Dolly's loader with them is unmeasured), or turn
    `should_try_to_use_direct_threading` off when `__wasm__` is defined without
    `__wasm_tail_call__`; then measure both. JS recursion is sound: 30,000 deep runs, 100,000 throws
    `InternalError: Call stack size limit exceeded`. Whether LibWasm's own stack check (`StackInfo`,
    the C stack, which on Dolly lies in linear memory) traps before V8's stack runs out is to
    measure once this is fixed.
11. **`WebAssembly.Tag` and `Exception`** are undefined; LibWasm runs `try_table` and `throw_ref`
    itself. Dolly's `failureMessage` tests `error instanceof WebAssembly.Exception`
    (`page/process-worker.mjs:329`), a `TypeError` when it is undefined.
12. **The kernel memory's maximum.** Dolly makes the kernel's memory with an 8 GiB maximum
    (`host/runtime/runtime.mjs:144`) and commits a threaded process's memory at its maximum,
    halving it on `RangeError` (`page/process-worker.mjs`). A shared memory that never moves (3) is
    allocated at its maximum, and in Ladybird on Dolly that is real memory of a process that has 8
    GiB in all.

Not needed by the default image: OPFS (`navigator.storage.getDirectory` is undefined;
`page/pack-store.mjs` downloads every pack instead), WebGPU (gpu@0), `AudioWorklet` (microphone@0),
JSPI (`WebAssembly.promising` and `Suspending`, stack@0).

Measured to work: memory64 modules (an i64 store and load at an i64 address), `WebAssembly.Table`
with `address: "i64"`, `compileStreaming` and `instantiateStreaming`, `SharedArrayBuffer` and
`Atomics.add` on it, `import()`, `MessageChannel`, gzip through `CompressionStream` and
`DecompressionStream`, `crypto.subtle` SHA-256, `caches`, `indexedDB`, `ResizeObserver`, pointer
lock, `BigInt64Array`.

## Speed

| | Chrome | Ladybird in Dolly in Chrome | ratio |
|-|--------|-----------------------------|-------|
| JS loop, per step | 0.94 ns (0.89 to 4.03) | 119 ns | 127 |
| Wasm i32 loop, per step (15 instructions) | 0.85 ns (0.82 to 1.26) | 95 ns (80 steps, 20,000 calls) | 112 |
| Wasm memory64 load, add, store loop, per step | 0.48 ns (0.47 to 0.51) | 181 ns (80 steps, 20,000 calls) | 377 |
| A call from JS into Wasm | | 1.3 µs | |
| Compiling a 1 MB module | 84 and 136 MB/s | 1.37 MB/s | 61 to 99 |
| Recursion, JS | 10,000 deep; 30,000 throws | 30,000 deep; 100,000 throws | |
| Recursion, Wasm | 10,000 deep; 30,000 throws | 100 deep ends the browser (gap 10) | |

Chrome's loops: the median of three runs and their range, the machine shared with builds.

Ladybird's Wasm numbers carry gap 10's nested calls; without them it may be faster. Cranelift is
off in Dolly's build and cannot run there (no executable memory in WebAssembly), so Ladybird on
Dolly interprets. Dolly's default image reaches its prompt in Chrome in 1 s and runs a command in
15 to 20 ms; at these ratios, inside Ladybird the prompt would take minutes and a command seconds
(an estimate from the ratios, not measured).

## Done when

Dolly's default image reaches its prompt in Ladybird in Dolly, in Chromium, with `probe/` passing
on the way; or the owner drops the goal.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. Ladybird ships as it is in v0.1.10.
