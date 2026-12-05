# Module review: sockets@0, local stream sockets between processes

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: modules,host-modules

## Closed, 5 December 2026: no module to review

`sockets@0` is no module since arch-05 (`a8a0dca48`, in main): `host/sockets/` is gone, its
contract `abi/dolly-sockets-0.wat` and its kernel `kernel/sockets.c` are `runtime@0`'s, its client
the libc's (`libc/musl/src/dolly/sockets.c`). Their review is `mod-runtime`'s, where this
task's skim (512 sockets, now allocated as needed by `limits` stage D; 64 KiB a direction;
107-byte paths; AF_UNIX only) moves.

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/sockets/module.json`](../../host/sockets/module.json))

Imports: none.

- `host` (2 lines): [`host/sockets/sockets.mjs`](../../host/sockets/sockets.mjs)
- `kernel` (330 lines): [`host/sockets/kernel.c`](../../host/sockets/kernel.c)
- `client` (252 lines): [`host/sockets/client.c`](../../host/sockets/client.c)
- `process` (45 lines): [`host/sockets/dolly-sockets-0.wat`](../../host/sockets/dolly-sockets-0.wat)
- `headers` (30 lines): [`host/sockets/sockets.h`](../../host/sockets/sockets.h), [`host/sockets/sockets-abi.h`](../../host/sockets/sockets-abi.h)

Audit findings that belong here: arch-05 (module or fact of `runtime@0`; declared by 100 of 307 recipes).

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl sockets@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed only: 512 sockets, 64 KiB a direction allocated per connection, 107-byte paths, 33 errno refusals; AF_UNIX only. Audit arch-05 (a module, or a fact of runtime@0: 100 of 307 recipes declare it) stands for the owner.
