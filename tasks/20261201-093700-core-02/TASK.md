# Open tasks whose work is on main: modules-modular, modules-r3/r4/r5, cc-flto and two libc fixes await a closing check

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: audit,cleanup

## Closed, 5 December 2026

Six of the seven tasks were closed on their done-when (State of 2 December). The seventh,
`20261126-124000-resident-stacks`, stays open with what is left in its own State (the fixture and
Ladybird's tab memory on Dolly's own libc); nothing else of this task is left.

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, battle tested: open core defects).

## What it is

The open core backlog reads larger than it is. These open tasks have a State that says the work
is done and waits for a round that has since been released:

| task | priority | State says |
|---|---|---|
| `20261112-074501-modules-modular` | 450 | 2026-11-17, done on `ws/modules` |
| `20261104-143110-modules-r5` | 340 | 2026-11-17, done; "what is left is the round's" |
| `20261104-143110-modules-r4` | 220 | 2026-11-17, done; the catalog build is the 0.1.8 round's |
| `20261104-143110-modules-r3` | 150 | 2026-11-17, done; the catalog build is the 0.1.8 round's |
| `20261104-124135-cc-flto` | 170 | 2026-11-18, done on `fix/compiler-batch` |
| `20261126-124000-resident-stacks` | 140 | fixed in `117bad506`, to verify |
| `20261126-123229-nonblocking-eintr` | 150 | fixed in `412c96075`, to verify |

`ws/modules` merged before v0.1.8 (`ff0ae4e7d`). The audit confirmed in the tree at v0.1.9 that
no `service.mjs` exists, that the Dollyfile engine and amy link no HTTP client, and that the
core's code names no module outside comments (the done-when grep of modules-modular). It did
not re-run that task's drop test (remove a module's directory, build, run the suite), which is
its stated proof.

`modules-modular` is the owner's top architecture issue ("the host-module actually being modular
is extremely important, this is top priority to fix"); that it is still open at priority 450
two releases after the work merged hides that it was done.

Counted with these: 30 open tasks carry a core, kernel, host-modules, bug, compiler, performance
or memory tag, 14 of them without a demo tag; one is older than 30 days (a demo task). Opened
against closed per release interval: 20/12, 39/39, 32/17
(`work/audit-1201-evidence/core/open-core-tasks.tsv`, `q5-intervals.txt`).

## Departs from

AGENTS.md, Issue tracking: "Close it only after verifying the result, recording the evidence or
commit." Here the verification is what is missing, not the work.

## What would settle it

For each row: run its done-when on main at v0.1.9 (for modules-modular the drop test with one
module, in a scratch tree) and close with the evidence, or rewrite its State to what is left.

## State, 1 December 2026

The integrator's to do (told the owner, 1 December): run the done-when of each of the seven tasks on main and close each with its evidence, or rewrite its State to what is left. modules-modular's drop test ran on 1 December (its State); the identity half is decided (arch-05). Not started; tonight is arch-06.

## State, 2 December 2026: five closed, two wait for their measurement

Closed with the evidence of today's main and this morning's core browser suite (Chromium and
Firefox): `modules-modular` (its process-contract coupling moved to growth-01's identity
proposal), `modules-r3`, `modules-r4` (`go-sdk`'s `http@0` is r3's rule since `3a3697936`),
`modules-r5`, `cc-flto`. Open, each with what is left in its State: `resident-stacks` (Ladybird's
tab memory with 1 and 3 tabs, before and after) and `nonblocking-eintr` (Emacs started 15 times
with the package manager open, in both browsers). This task closes when those two do.

## State, 2 December 2026, 15:00: six closed

`nonblocking-eintr` closed: its 15 Emacs starts stay in both browsers. Open: `resident-stacks`
(Ladybird's tab memory with 1 and 3 tabs, before and after its fix).
