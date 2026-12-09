# Module review: input@0, keys, text, paste, pointer and wheel

- STATUS: CLOSED
- PRIORITY: 330
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: the terminal's and the desktop's keys and pointer go through it.

## What it owns ([`host/input/module.json`](../../host/input/module.json))

Imports: none.

- `host` (779 lines): [`host/input/input.mjs`](../../host/input/input.mjs)
- `files` (26 lines): [`host/input/ring.h`](../../host/input/ring.h)
- `kernel` (328 lines): [`host/input/kernel.c`](../../host/input/kernel.c), [`host/input/ring.c`](../../host/input/ring.c)
- `client` (47 lines): [`host/input/client.c`](../../host/input/client.c)
- `contracts` (81 lines): [`host/input/dolly-input-0.wat`](../../host/input/dolly-input-0.wat)
- `headers` (192 lines): [`host/input/input.h`](../../host/input/input.h), [`host/input/input-abi.h`](../../host/input/input-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl input@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/input/input.mjs`'s ring producer: one producer (the page), records bounded, a record the ring has no room for is counted, reported and marked in the ring's last slot, never queued on the page; pointer lock only after a trusted press on the canvas. 10 tests name it; 5 open tasks mention it, none a defect of the module. No change. `docs/display.md` now covers it (input.md merged there).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
