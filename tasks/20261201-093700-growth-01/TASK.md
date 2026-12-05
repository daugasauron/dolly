# 0.1.9 took 22 pin rounds and 5 seed rounds while the core changed about 1,000 lines: what triggered each

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: audit,seed,iteration

## Closed, 5 December 2026

The four steps the owner agreed to on 1 December are done or have their own task:
1. Rounds tracked with their times: `b0a363e6a` (task `round-times`, closed); each commit
   `round.sh` makes carries "Round stage STAGE: N min" (round 5's `83518dadd`, `d02a63a24`), and
   `docs/development.md` names the query.
2. A libc conformance suite inside Dolly: `20261201-143005-libc-test` (open, round 6).
3. The compilers' fixed point at the release: `49c429507`, `20261201-143005-fixed-point-release`
   (closed today).
4. Whether an image's identity needs the seed: `20261201-143005-identity-seed` (waits for the
   owner).

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, convergence). Full rebuilds are
intentional and are not the finding. The owner's stated long-term goal is the finding's measure:
"the core things (that triggers rebuilds of everything) ... become stable and reusable. Recently
we're rebuilding from the core all the time because the core has issues."

## What was measured

Lines added in `kernel/ process/ include/ abi/ page/ host/ programs/` per release
(`work/audit-1201-evidence/growth/churn-per-interval.tsv`, non-merge commits, generated tables
and the layout move left out):

| interval | days | core lines added | commits touching the core or its recipes | demos lines added |
|---|---|---|---|---|
| v0.1.4 to v0.1.5 | 6 | 8,223 | 221 of 450 | 47,619 |
| v0.1.5 to v0.1.6 | 8 | 9,004 | 148 of 344 | 31,837 |
| v0.1.7 to v0.1.8 | 5 | 2,072 | 77 of 362 | 49,482 |
| v0.1.8 to v0.1.9 | 9 | 1,034 | 60 of 355 | 55,095 |

The core's change rate fell by a factor of eight while the demos' rose. `kernel/` took 2 commits
in 0.1.8 and 5 in 0.1.9; `include/` none in 0.1.9; the process operation enum is unchanged since
v0.1.5.

Against that, in the nine days of 0.1.9: 22 commits "Recipes: pinned for the round" and 5 "Seeds:
pinned as the round built them; not yet a fixed point" (2026-11-22, 24, 25, 26, 28), plus 3
"Seed: the compiler built ..." (11-21, 11-21, 11-22). In 0.1.8 (five days): 8 and 2. Earlier
releases did not record rounds this way, so there is no older figure to compare.

The twelve commits of 0.1.9 that change what the seed is built from
(`git log v0.1.8..v0.1.9 -- process programs/compiler.cpp kernel`): six in the libc adapter
(`db62c9010` `AT_EMPTY_PATH`, `4d0b7af65` `SA_NOCLDSTOP`, `6a3fdc244` passwd entry, `3ccba0c08`
read-only shared mapping, `117bad506` lazy stacks, `412c96075` EINTR), one in the compiler driver
(`63733f245` `-Wl` order), three in the kernel (`e8ee6c423` 512 pipes, `07fa0911e` and `a4fa49dfc`
`/proc/memory`), two for the time zone (`f25daf365`, `376d727db`). Most came from a
port's need (GLib's three, Ladybird's pipes and stacks, the desktop's System Monitor); the time zone was the owner's request.

## What it says, and what it does not

Small core changes still restart everything, several times a release, and the seed did not reach
a fixed point between them. Whether that is "the core has issues" or the expected cost of ports
as large as Ladybird and Chromium finding the next libc gap is a judgement the numbers do not
make. What they do show is where the gaps are: the libc adapter, not the kernel or the process
contract.

## The question

Is the number of seed rounds per release the convergence measure the owner wants tracked, and
is a libc gap found by a port batched (one seed round a release, ports carry a patch until then,
as Ladybird did for `MSG_NOSIGNAL`) or fixed at once as now?

## What would settle it

Record per release: seed rounds, pin rounds, and for each seed round its trigger (commit and the
port that found it). Two more releases give a trend. A corpus run that finds libc gaps before a
port does (a POSIX conformance subset against the adapter) would move discovery ahead of the
rounds; the audit did not check whether one exists beyond `test/`.

## State, 1 December 2026: the owner

"yesss!!! please!! the current workflow is unsustainable..". To work on now, not only to track.
In 0.1.9 every one of the five "Seeds: pinned as the round built them; not yet a fixed point"
commits was followed by another "Recipes: pinned for the round" within minutes: each seed
change cost a second full round, because the round's own compiler, linked with the changed
libc, differs from the pinned one (`scripts/round.sh`, `stage_compiler`).

The owner agreed (1 December) to the integrator's steps: track the rounds per release with
their triggers and times; run a libc conformance suite inside Dolly to find gaps before ports do
and fix them in batches; take the compiler's fixed point out of development rounds (once at
release), after checking that a compiler differing only in its libc compiles the same output;
bring a measured proposal on whether an image's identity needs the seed at all.

## State, 2 December 2026: the identity proposal covers the modules' contracts too

From `modules-modular` (closed today): a module with a process-side contract (now `dso@0`,
`stack@0`, `threads@0`; arch-05 moves `sockets@0` and `pty@0` into `runtime@0`) is an input of
every image's identity, declared or not (`scripts/write-build-id.mjs`), so adding, dropping or
changing one rebuilds the catalog. The identity proposal says whether an image's identity should
cover only the contracts of the modules it declares.

## State, 2 December 2026: the compilers' fixed point is the release round's

Step 3 done: between releases a round runs `round.sh seed images`, then `round.sh lint suites`;
the `compiler` stage, whose changed seeds cost 0.1.9 a second full round five times, runs at the
release (`docs/development.md`). The condition the owner agreed to holds in every round's build:
`llvm-cc` compiles its sample with the seed's compiler and with its own and requires the same
bytes (in the round-1 form of arch-06 too), and `rust-build`'s second generation must rebuild the
installed standard library byte for byte. The seed of 3 December (arch-06's round 1, compiler
`cea9107d…` from the pre-round) stays the seed until 0.1.10's release round.
