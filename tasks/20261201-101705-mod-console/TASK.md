# Module review: console@0, the standard streams of a program the host starts: a terminal or three pipes

- STATUS: CLOSED
- PRIORITY: 280
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: Donna's and the page's standard streams.

## What it owns ([`host/console/module.json`](../../host/console/module.json))

Imports: none.

- `host` (153 lines): [`host/console/console.mjs`](../../host/console/console.mjs)
- `kernel` (174 lines): [`host/console/kernel.c`](../../host/console/kernel.c)
- `contracts` (63 lines): [`host/console/dolly-console-0.wat`](../../host/console/dolly-console-0.wat)

Audit findings that belong here: arch-05.

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl console@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/console/console.mjs`'s page side: a console's output is held up to a 4 MiB window, past which the program waits on the page's reader instead of the page growing; nothing but bytes, size and the end reaches the program. No process-side contract, so dropping it from `host/manifests.mjs` changes no image build ID (the drop test candidate). 1 test names it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
