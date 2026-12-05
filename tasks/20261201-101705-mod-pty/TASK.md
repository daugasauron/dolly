# Module review: pty@0, pseudo-terminals: a terminal one program gives another, as tmux does

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: modules,host-modules

## Closed, 5 December 2026: no module to review

`pty@0` is no module since arch-05 (`a8a0dca48`, in main): `host/pty/` is gone, its contract
`abi/dolly-pty-0.wat` and its kernel `kernel/pty.c` are `runtime@0`'s, `openpty` the libc's
(`libc/musl/src/misc/dolly/openpty.c`). Their review is `mod-runtime`'s, where this task's skim
(32 pseudo-terminals, `DOLLY_PTY_LIMIT` in `include/dolly/pty-abi.h`) moves.

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/pty/module.json`](../../host/pty/module.json))

Imports: none.

- `host` (3 lines): [`host/pty/pty.mjs`](../../host/pty/pty.mjs)
- `kernel` (46 lines): [`host/pty/kernel.c`](../../host/pty/kernel.c)
- `client` (41 lines): [`host/pty/client.c`](../../host/pty/client.c)
- `process` (45 lines): [`host/pty/dolly-pty-0.wat`](../../host/pty/dolly-pty-0.wat)
- `headers` (18 lines): [`host/pty/pty.h`](../../host/pty/pty.h), [`host/pty/pty-abi.h`](../../host/pty/pty-abi.h)

Audit findings that belong here: arch-05.

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl pty@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed only: 99 lines of its own, 32 pseudo-terminals (`DOLLY_PTY_LIMIT`, asserted equal to the kernel's); the pseudo-terminal itself is the kernel's (`kernel/pty.c`). Its process-side contract (`dolly-pty-0.wat`) makes it an input of every image: dropping it from the manifests changes every image's build ID (see modules-modular).
