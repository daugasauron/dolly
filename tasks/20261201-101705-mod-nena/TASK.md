# Module review: nena@0, enable and disable host modules with nena; disabling it fixes them

- STATUS: CLOSED
- PRIORITY: 280
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: the switch whose security the owner named (arch-02).

## What it owns ([`host/nena/module.json`](../../host/nena/module.json))

Imports: `env.dolly_nena_dispatch`.

- `host` (131 lines): [`host/nena/nena.mjs`](../../host/nena/nena.mjs)
- `kernel` (19 lines): [`host/nena/kernel.c`](../../host/nena/kernel.c)
- `client` (73 lines): [`host/nena/client.c`](../../host/nena/client.c)
- `contracts` (48 lines): [`host/nena/dolly-nena-0.wat`](../../host/nena/dolly-nena-0.wat)
- `headers` (57 lines): [`host/nena/nena.h`](../../host/nena/nena.h), [`host/nena/nena-abi.h`](../../host/nena/nena-abi.h)

Audit findings that belong here: arch-02 (explicit sandboxes without nena).

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl nena@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/nena/nena.mjs`'s page side: packets of exact sizes, a NUL-terminated name checked to its end, only modules of the page's registry, `/etc/dolly/enabled` read only where the image declares nena. Changed tonight (`8dbc591d5`): a page that leaves nena out has no provider at all; the npm image packages' `index.mjs` never lists it. 4 tests name it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
