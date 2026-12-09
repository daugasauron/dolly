# Module review: threads@0, threads, a Worker each: 128 in the page

- STATUS: CLOSED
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

## State, 1 December 2026 (night review)

Read the limits: 64 threads a process in the kernel (`host/threads/kernel.c:12`), 128 thread Workers in the page (`host/threads/threads.mjs:8`); the old documents' "32 a process and 64 in total" was wrong and is gone. Of 10 open tasks that name it, only `20261126-124000-resident-stacks` is about threads itself (fixed in `117bad506`, to verify). No change.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
