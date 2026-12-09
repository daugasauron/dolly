# Module review: upload@0, ask for a file; the user picks it

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/upload/module.json`](../../host/upload/module.json))

Imports: none.

- `host` (65 lines): [`host/upload/upload.mjs`](../../host/upload/upload.mjs)
- `files` (168 lines): [`host/upload/transport.mjs`](../../host/upload/transport.mjs)
- `kernel` (136 lines): [`host/upload/kernel.c`](../../host/upload/kernel.c)
- `client` (11 lines): [`host/upload/client.c`](../../host/upload/client.c)
- `contracts` (46 lines): [`host/upload/dolly-upload-0.wat`](../../host/upload/dolly-upload-0.wat)
- `headers` (42 lines): [`host/upload/upload.h`](../../host/upload/upload.h), [`host/upload/upload-abi.h`](../../host/upload/upload-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl upload@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read the provider's bounds: at most 1 GiB (`DOLLY_UPLOAD_MAX_SIZE`) in chunks of the contract's size, a cancel ends the stream with `ECANCELED` and refuses the next request for 2 s. No defect found. 9 tests.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
