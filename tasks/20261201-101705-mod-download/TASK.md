# Module review: download@0, offer a file to save; the user clicks

- STATUS: CLOSED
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

## State, 1 December 2026 (night review)

Read the provider: a file is saved only from the Save button's handler, the user's click (`host/download/download.mjs:92`); a name is checked and the size capped (1 GiB); a second stream while one is open is `EBUSY`; object URLs are revoked after a minute and only a few are kept. No defect found. 6 tests.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
