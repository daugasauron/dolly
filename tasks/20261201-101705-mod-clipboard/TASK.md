# Module review: clipboard@0, a clipboard a program copies to and reads the user's paste from

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/clipboard/module.json`](../../host/clipboard/module.json))

Imports: none.

- `host` (109 lines): [`host/clipboard/clipboard.mjs`](../../host/clipboard/clipboard.mjs)
- `kernel` (142 lines): [`host/clipboard/kernel.c`](../../host/clipboard/kernel.c)
- `client` (64 lines): [`host/clipboard/client.c`](../../host/clipboard/client.c)
- `contracts` (39 lines): [`host/clipboard/dolly-clipboard-0.wat`](../../host/clipboard/dolly-clipboard-0.wat)
- `headers` (94 lines): [`host/clipboard/clipboard.h`](../../host/clipboard/clipboard.h), [`host/clipboard/clipboard-abi.h`](../../host/clipboard/clipboard-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl clipboard@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read the provider: a write reaches the browser's clipboard only while the page has the focus and the user's activation (`navigator.userActivation.isActive`), as the boundary says. No defect found. 1 test: thin for a module that writes to the user's clipboard.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
