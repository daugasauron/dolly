# Module review: stack@0, recursion deeper than one browser stack

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/stack/module.json`](../../host/stack/module.json))

Imports: none.

- `host` (18 lines): [`host/stack/stack.mjs`](../../host/stack/stack.mjs)
- `process` (27 lines): [`host/stack/dolly-stack-0.wat`](../../host/stack/dolly-stack-0.wat)
- `headers` (5 lines): [`host/stack/stack-abi.h`](../../host/stack/stack-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl stack@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed only: `stack-wrap`'s rewriter parses a module's sections with checked counts; the provider runs the program's own `dolly_stack_continue` on a fresh stack. `docs/browser-stack.md` rewritten (measurements kept as ranges). 2 tests.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
