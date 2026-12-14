# wasm@0: run guest-supplied WebAssembly in the browser's own engine (Ladybird's WebAssembly, Dolly in Ladybird)

- STATUS: OPEN
- PRIORITY: 150
- TAGS: design,core,contract,ladybird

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

## The owner's direction (14 December 2026, later)

"I want to deeply investigate this idea simply because it would be cool to run dolly in ladybird in
dolly in chrome. But if the architecture becomes too convoluted I prefer scrapping it." Low priority,
on a lane: lane B, after the window system and the phone shell. The outcome is a feasibility verdict:
the simplest architecture that works, measured, or a recommendation to scrap it.
