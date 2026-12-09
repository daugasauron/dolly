# Module review: dso@0, dlopen and FFI in the process's own Worker

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/dso/module.json`](../../host/dso/module.json))

Imports: none.

- `host` (25 lines): [`host/dso/dso.mjs`](../../host/dso/dso.mjs)
- `files` (1064 lines): [`host/dso/ffi.mjs`](../../host/dso/ffi.mjs), [`host/dso/interface.mjs`](../../host/dso/interface.mjs), [`host/dso/threads.mjs`](../../host/dso/threads.mjs)
- `client` (246 lines): [`host/dso/client.c`](../../host/dso/client.c), [`host/dso/ffi.c`](../../host/dso/ffi.c)
- `process` (66 lines): [`host/dso/dolly-dso-0.wat`](../../host/dso/dolly-dso-0.wat)
- `headers` (104 lines): [`host/dso/dso.h`](../../host/dso/dso.h), [`host/dso/dso-abi.h`](../../host/dso/dso-abi.h)

Audit findings that belong here: arch-05.

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl dso@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed only (2,015 lines, the largest after gpu and http): a 512 MiB limit a module (`DOLLY_DSO_LIMIT`), table and memory maxima checked against what a library declares, 19 errno refusals. 8 open tasks name it, most of them ports that load libraries. 6 tests. Its size for what it gives (dlopen and FFI in the process's own Worker) is the question a deeper pass should answer.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
