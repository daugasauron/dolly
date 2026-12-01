# Module review: threads@0, threads, a Worker each: 128 in the page

- STATUS: OPEN
- PRIORITY: 290
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: every threaded port.

## What it owns ([`host/threads/module.json`](../../host/threads/module.json))

Imports: none.

- `host` (69 lines): [`host/threads/threads.mjs`](../../host/threads/threads.mjs)
- `files` (359 lines): [`host/threads/client.c`](../../host/threads/client.c), [`host/threads/pthreads.c`](../../host/threads/pthreads.c), [`host/threads/pthreads-start.S`](../../host/threads/pthreads-start.S)
- `kernel` (178 lines): [`host/threads/kernel.c`](../../host/threads/kernel.c)
- `contracts` (10 lines): [`host/threads/dolly-threads-supervisor-0.wat`](../../host/threads/dolly-threads-supervisor-0.wat)
- `process` (18 lines): [`host/threads/dolly-threads-0.wat`](../../host/threads/dolly-threads-0.wat)
- `headers` (39 lines): [`host/threads/threads.h`](../../host/threads/threads.h), [`host/threads/threads-abi.h`](../../host/threads/threads-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl threads@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.
