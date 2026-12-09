# Module review: packages@0, the release's published packages, for amy

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: amy's downloads.

## What it owns ([`host/packages/module.json`](../../host/packages/module.json))

Imports: none.

- `host` (41 lines): [`host/packages/packages.mjs`](../../host/packages/packages.mjs)
- `files` (232 lines): [`host/packages/transport.mjs`](../../host/packages/transport.mjs), [`host/packages/worker.mjs`](../../host/packages/worker.mjs)
- `kernel` (181 lines): [`host/packages/kernel.c`](../../host/packages/kernel.c)
- `client` (43 lines): [`host/packages/client.c`](../../host/packages/client.c)
- `contracts` (52 lines): [`host/packages/dolly-packages-0.wat`](../../host/packages/dolly-packages-0.wat)
- `headers` (66 lines): [`host/packages/packages.h`](../../host/packages/packages.h), [`host/packages/packages-abi.h`](../../host/packages/packages-abi.h)

Audit findings that belong here: arch-03 (fetches without `dolly_http_dispatch`).

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl packages@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/packages/worker.mjs` and the transport's choice: the page's own image directory is read as the page's own files (same-origin, no redirect); any other directory (`amy server URL`) file by file, each GET admitted and counted by the page's HTTP policy, `credentials: "omit"`, no referrer, no redirect, bounded by the rule's `maxResponseBytes` and timeout; only a package of the catalog with the asked pin passes. No defect found. The audit's arch-03 (it fetches another directory's files through the page network's admission, not `dolly_http_dispatch`) is stated in `docs/browser-boundary.md` as it is. 3 tests name it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
