# Module review: touch@0, fingers on a touchscreen, every one that is down with its id, and a program's buttons

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/touch/module.json`](../../host/touch/module.json))

Imports: none.

- `host` (214 lines): [`host/touch/touch.mjs`](../../host/touch/touch.mjs)
- `kernel` (167 lines): [`host/touch/kernel.c`](../../host/touch/kernel.c)
- `client` (54 lines): [`host/touch/client.c`](../../host/touch/client.c)
- `contracts` (74 lines): [`host/touch/dolly-touch-0.wat`](../../host/touch/dolly-touch-0.wat)
- `headers` (140 lines): [`host/touch/touch.h`](../../host/touch/touch.h), [`host/touch/touch-abi.h`](../../host/touch/touch-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl touch@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed only: 14 errno refusals; the boundary row (10 fingers, 512 queued, 12 labelled buttons) not re-checked against the code tonight. 3 tests.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
