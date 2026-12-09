# Duplication that recurs across audits: core recipes, the 14 libdolly recipes, the lease state machine in four kernels

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: audit,cleanup,dollyfile

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, bloat). `kernel/`, `process/` and
`page/` have no duplicated block at a 6-line window (`work/audit-1201-evidence/core/dup/`); the
duplication is in recipes and module kernels.

## What it is

- Flagged by the audits of 2026-10-13 and 2026-11-07 and still there: `Dollyfile-posix:15-57`
  against `Dollyfile-system-tools:42-85` (43 lines); `Dollyfile-core:14-29` against
  `Dollyfile-system-build:177-192`; `echo.c`, `printf.c` and `test.c` are SOURCEd twice in
  `Dollyfile-system-build` (`:68-70`, `:88-95`).
- Grown: 14 `Dollyfile-libdolly-*` recipes, 327 lines, differ in the module's name only (5
  copies at the November audit). Each restates what `host/NAME/module.json` already says, so a
  new device module adds a manifest and a recipe that repeats it.
- New: `Dollyfile-git` and `Dollyfile-git-http` share about 66 lines (`2f1f91169`; Git's objects
  are compiled twice, once `NO_CURL`, `tasks/20261104-143110-modules-r3` gives the reason);
  `host/packages/kernel.c:122-145` against `host/upload/kernel.c:93-117`.
- The foreground-lease state machine is written out in four module kernels (display, input,
  touch, clipboard); the November audit counted three (its 3.4, item 1), clipboard added the
  fourth, although `kernel/device-lease.c` exists for the per-process device lease.
- Packaging names what manifests know: `scripts/package-npm.mjs:46` lists eight "runtime
  machinery" modules, `:98-99` and `scripts/package-pages.sh:71-72` name the dso and stack
  bundles that `scripts/bundle-process-worker.mjs` derives from the manifests.

## Why it is so

A Dollyfile has no include or parameter, by design (`docs/dollyfile.md`): a recipe is read whole.
Views (`posix`, `core`) restate the files they keep because a view lists what it retains. The
lease machines differ in what they hand over.

## The question

For recipes: is repeating rows the accepted price of a language with no abstraction, or should
the 14 libdolly packages come from the manifests (generated recipes, or one recipe the engine
applies per module)? For the kernels: is a fourth copy the point at which the lease belongs in
`kernel/`?

## What would settle it

The owner's choice. For the lease: a diff of the four state machines, to see whether one
parametrised implementation covers them (the audit did not diff them line by line).

## State, 1 December 2026

The integrator's to do: diff the four lease state machines (display, input, touch, clipboard) and move them into `kernel/device-lease.c` if one implementation covers them; make the packaging scripts read the module lists from the manifests; remove the duplicated core recipe blocks. The recipe half now follows the owner's pkg-02 decision (every package its own build). Not started.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. An audit finding not taken up.
