# Contract versions: every module is @0 after incompatible changes; the digests are what gates

- STATUS: CLOSED
- PRIORITY: 40
- TAGS: audit,abi,host-modules

## State, 1 December 2026: later, on the owner's word

The owner (2026-12-01): "This is not a problem yet. I want the host module setup to stabilize
before versioning them individually." Nothing to do until the module reviews (tag `modules`)
have settled the modules; then each module is versioned on its own.

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, host modules). An investigation for
the owner to decide; nothing is proposed to go.

## What it is

All 22 host modules and all eight `abi/dolly-*-0.wat` contracts carry version 0, and contracts
changed incompatibly between releases without the number moving (measured with `git diff` between
tags):

- v0.1.5 to v0.1.6: `abi/dolly-supervisor-0.wat` lost `next_launch`, `signal`,
  `deadline_remaining`, `take_alarm`, `exit_signal`, `take_interrupt` and `take_wakeup` for
  `next_event` and `service_milliseconds`; `dolly_terminal_write_bytes` gained a parameter.
- v0.1.7 to v0.1.8: `abi/dolly-image-0.wat` lost `dolly_snapshot_format_version` and the restore
  call went from `(param i64 i32)` to `(param i64)`.
- v0.1.8 to v0.1.9: `host/gpu/dolly-gpu-0.wat` OPEN body from 8 to 16 bytes (flags), reply bytes
  from 65,536 to 262,144, a new operation SHOW; `DOLLY_GPU_VERSION` is still 0
  (`host/gpu/gpu-abi.h:3`).

What gates compatibility is not the number: `host/requirements.mjs:56-58` refuses a program whose
module digest differs ("has a different layout than this program was built for"), the process
contract is stamped by hash, snapshots by the image build ID (`page/packaged-snapshot.mjs`),
sessions by build ID and release (`host/snapshot/session-store.mjs`). An old image on a new page
is refused, never adapted. The version comparison itself cannot fail while every number is 0.

## Why it is so

The digests replaced the version checks of the first design (`tasks/*codex-host-modules*`), and
with full rebuilds of the catalog a digest is a stricter check than a number. That is coherent for
the browser host. What it leaves open: AGENTS.md asks for an interface that is "small, typed,
inspectable, and versioned" and to "evolve a versioned contract deliberately"; a second host
(Donna, Rust on wasmtime) and anyone who embeds the npm package learn of a break from the digest
refusing, not from a number or a changelog.

## The question

Does N in `name@N` and `dolly-NAME-N.wat` mean anything before 1.0? Either (a) the digest is the
version and the suffix is decoration until a contract is declared stable, said so in
`abi/README.md`; or (b) N moves on every incompatible change from some release on; or (c) a
contract gets a number only when it is frozen.

## What would settle it

The owner's choice among those, written in `abi/README.md` and AGENTS.md's Hard constraints. For
(b), a test that fails when a contract's digest changes while its number does not (the tags give
the history to try it on: it would have fired at v0.1.6, v0.1.8 and v0.1.9).

Evidence: `work/audit-1201-evidence/arch/imports-per-tag.txt`, `growth-per-tag.txt`.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. An audit finding not taken up.
