# Module review: display@0, the terminal and programs' frames; the selection on Ctrl+Shift+C

- STATUS: OPEN
- PRIORITY: 410
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: very important (the owner: "runtime and display are very important").

## What it owns ([`host/display/module.json`](../../host/display/module.json))

Imports: none.

- `host` (469 lines): [`host/display/display.mjs`](../../host/display/display.mjs)
- `kernel` (582 lines): [`host/display/kernel.c`](../../host/display/kernel.c)
- `client` (186 lines): [`host/display/client.c`](../../host/display/client.c)
- `contracts` (116 lines): [`host/display/dolly-display-0.wat`](../../host/display/dolly-display-0.wat)
- `headers` (302 lines): [`host/display/display.h`](../../host/display/display.h), [`host/display/display-abi.h`](../../host/display/display-abi.h)

Audit findings that belong here: arch-04 (trusted page code without a bound).

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl display@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.
