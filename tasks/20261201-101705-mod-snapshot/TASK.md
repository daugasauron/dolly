# Module review: snapshot@0, save the session in this browser and restore it

- STATUS: CLOSED
- PRIORITY: 310
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: sessions, Save and the image builder's snapshots.

## What it owns ([`host/snapshot/module.json`](../../host/snapshot/module.json))

Imports: none.

- `host` (163 lines): [`host/snapshot/snapshot.mjs`](../../host/snapshot/snapshot.mjs)
- `files` (623 lines): [`host/snapshot/offline.mjs`](../../host/snapshot/offline.mjs), [`host/snapshot/session-store.mjs`](../../host/snapshot/session-store.mjs), [`host/snapshot/snapshot.h`](../../host/snapshot/snapshot.h), [`host/snapshot/transport.mjs`](../../host/snapshot/transport.mjs), [`host/snapshot/ui.mjs`](../../host/snapshot/ui.mjs)
- `kernel` (643 lines): [`host/snapshot/kernel.c`](../../host/snapshot/kernel.c)
- `contracts` (55 lines): [`host/snapshot/dolly-snapshot-0.wat`](../../host/snapshot/dolly-snapshot-0.wat)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl snapshot@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/snapshot/session-store.mjs`: names checked, a save capped at 8 GiB compressed and decompressed, every stored record validated before use, custom sessions by their recipe and artifact identity, a save opened only on a runtime of its image build ID. Saves live in one IndexedDB database per version (`dolly-sessions-vVERSION`), so a new version's pages list none of an older one's; `docs/sessions.md` says so again (the rewrite had dropped it). `kernel.c` (643 lines) not read tonight. 17 tests name it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
