# Release and npm tooling name demos: Pi in package.json and dolly-build's template, Rust's and Go's seed pins

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,release,architecture

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, bloat: does the core depend on
`demos/`).

## What it is

AGENTS.md: "The core (runtime, host modules and minimal userspace) lives at the top level and
never depends on `demos/`, the compiler's bootstrap aside."

Measured (`work/audit-1201-evidence/core/q1-demos-refs.txt`): `kernel/ process/ page/ host/
programs/ include/ abi/` hold no reference to `demos/` and no code keyed on a program's name, a
path or a demo image (0 special cases; 53 comments that record which program a number was
measured on). The rule holds for the runtime.

It does not hold for the tooling at the top level:

- `scripts/round.sh:73` runs `demos/rust/pin-seed.mjs` and `demos/go/pin-seed.mjs` beside
  LLVM's; `scripts/release-checklist.sh:46,50` reads Rust's and Go's pins. `docs/sources.md:75-102`
  records both seeds as bootstrap exceptions; AGENTS.md names only the compiler's.
  `tasks/20261116-142914-ports-07` (open) covers why those seeds exist.
- `package.json` depends on three `@earendil-works/pi-*` packages; only files under `demos/`
  import them (`grep -rl earendil` outside `node_modules`: 10 files, all in `demos/pi`,
  `demos/slopyard`, `demos/rust`, `demos/classicube`).
- `scripts/package-npm.mjs:189` (`installedBy("pi-minimal")`) and the `scripts/dolly-build-init/`
  template make the published `dolly-build` start a Pi project.
- `npm test` runs the demos' tests with the core's: `package.json:10-11,17` glob
  `demos/**/*.test.mjs` and `demos/**/*.artifacts.mjs` (27 and 4 files).

## Why it is so

The npm template is the owner's request of 2026-11-02, "a custom coding agent sandbox in
minutes" (task npm-agent-sandbox). The Rust and Go seeds entered the round in `a547a8e9a`
(2026-11-17) so that a core change restamps them. One `package.json` for the checkout is the
simple thing.

## The question

Is release, packaging and test tooling "the core" in AGENTS.md's sentence? If yes, the exception
list is three seeds and one template, not one compiler, and the sentence should say so, or the
round and the packager learn these from what demos declare (a hook a demo registers) instead of
naming them. If no, say that the rule is about the runtime and its userspace.

## What would settle it

The owner's reading, as one sentence in AGENTS.md. A test for whichever reading:
`grep -rn 'demos/[a-z]' scripts package.json` against an allowlist.

## State, 2 December 2026: decided, closed

The owner: the rule is about the runtime and its userspace ("sounds good"). AGENTS.md now says
so: release, packaging and test tooling may name demos.
