# Module review: build@0, start an image build from a Dollyfile

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium: only image builds use it.

## What it owns ([`host/build/module.json`](../../host/build/module.json))

Imports: none.

- `host` (18 lines): [`host/build/build.mjs`](../../host/build/build.mjs)
- `files` (177 lines): [`host/build/service.mjs`](../../host/build/service.mjs), [`host/build/ui.mjs`](../../host/build/ui.mjs)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl build@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed only: the local service admits one `POST /v1/builds` under its byte limits (`BUILD_LIMITS`), through http@0's reserved URL; only Dollyfile Studio declares it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
