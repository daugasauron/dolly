# The supervisor's memory and module policy is where demo-found defects and regressions cluster

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: audit,core,memory

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, battle tested). The counts are
measured; that they mean a design problem is a judgement.

## What it is

All 98 commits that touched `kernel/ process/ include/ abi/ page/` from v0.1.5 to v0.1.9 were
classified (`work/audit-1201-evidence/core/q4-classified.tsv`). Every change a demo drove was
settled in the core generically (18 of 18; no demo recipe or patch carries a copy of the fix),
and five core regressions were each caught and fixed in the interval that made them.

Where they fall: of the 21 such commits from v0.1.7 to v0.1.9, six tune or fix the page's
process supervisor, its memory budget, reservation and module cache (`f7c035612`, `6148eb92d`,
`47d979f58`, `712a2e432`, `2a0314ac4`, `ec5fc6617`), and three of the five regressions
(`696810c1a`, `9f7bd90c3`, `47d979f58`, `20f82b012`, `ec5fc6617`) came from changes there.
`page/process-supervisor.mjs` is among the three most changed core files in each of 0.1.6, 0.1.8
and 0.1.9 (`work/audit-1201-evidence/growth/`). Its numeric policy constants went from 12 to 14;
`reservationPatienceMilliseconds = 5000` is defined in the supervisor (line 40) and again in
`page/process-worker.mjs:26`. The class is 917 lines, the largest trusted unit.

The policy it holds: 56 processes, a 4 GiB budget that bounds fan-out but admits a chain under
the count alone (`page/process-supervisor.mjs:286-299`, with its reason: refusing the one child
a process waits for stops a build the machine can hold), a compiled-module cache of 64 entries
or 256 MiB, a grace for large modules, held Workers, a 5 s patience. Each constant cites a
measurement in a browser (Ladybird's 547 MB module, lean's export table, Chrome's tab cage).
Open tasks beside it: `20261104-074510-spawn-budget`, `20261117-220855` (62 MiB a Worker for a
program with many exports), `20261129-123000-sandboxed-renderer-crash`.

## Why it matters

AGENTS.md, Runtime model: "Prefer simple serial semantics over multiprocessing or performance
machinery." This is the one place in the core where per-browser tuning accumulates, and it is
trusted code: the limit that keeps a compromised guest from exhausting the tab lives here. The
kernel and the process contract did not change in the same period.

## The question

Is a per-browser memory policy part of the core's contract (then: its constants in one place,
stated in `docs/process-model.md` as the host's, with a test per constant), or a host's private
matter that another host (Donna) sets differently? And is the chain exemption of the budget
acceptable under "assume total compromise" (a chain of 56 processes at their maximum is admitted)?

## What would settle it

Track per release: constants in the supervisor, commits and regressions there. Keep the
process-memory browser tests in both browsers as the gate. For the chain: measure what a chain of
maximal processes does to a tab in a 6 GB slot, as `spawn-budget` plans for fan-out.

## State, 1 December 2026

The integrator's to do: check the process budget's exemption for a chain of waiting processes against "assume total compromise" (it belongs with arch-03's perimeter work), and state the per-browser limits as the browser host's in docs/process-model.md. Not started.

## Closed, 2 December 2026

- The chain exemption weakens nothing under "assume total compromise": the budget (4 GiB) cannot
  bound a guest's memory, since one process may grow to 8 GiB, its link-time maximum, past it
  alone. A compromised guest can exhaust its own tab with one process, as any page can with Wasm
  memory; the browser bounds the tab (its renderer or content process), and nothing of the host's
  is reached. The budget paces builds (fan-out under `make -j`), which is what the exemption
  serves. `docs/process-model.md` says so beside its limits.
- The per-browser limits are stated as the browser host's own (`docs/process-model.md`, "Limits":
  "the supervisor's are this browser host's own; another host (Donna) sets its own"), since the
  documentation rewrite of 1 December.
- Tracking the supervisor's constants and regressions per release joins growth-01's per-release
  record of rounds; the process-memory browser tests stay the gate.
