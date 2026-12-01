# Module review: download@0, offer a file to save; the user clicks

- STATUS: OPEN
- PRIORITY: 200
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/download/module.json`](../../host/download/module.json))

Imports: `env.dolly_download_dispatch`.

- `host` (153 lines): [`host/download/download.mjs`](../../host/download/download.mjs)
- `kernel` (95 lines): [`host/download/kernel.c`](../../host/download/kernel.c)
- `client` (11 lines): [`host/download/client.c`](../../host/download/client.c)
- `contracts` (27 lines): [`host/download/dolly-download-0.wat`](../../host/download/dolly-download-0.wat)
- `headers` (30 lines): [`host/download/download.h`](../../host/download/download.h), [`host/download/download-abi.h`](../../host/download/download-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl download@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 2 December 2026 (night review)

Not read tonight. 6 tests.
