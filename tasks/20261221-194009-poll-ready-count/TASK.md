# poll's ready count and its results come from two scans: a change between them is EIO

- STATUS: CLOSED
- PRIORITY: 950
- TAGS: core,kernel,bug,0.1.12

## Finding (Codex's release triage, 21 December 2026, about 19:30)

kernel/process-kernel.c `fd_poll_packet` (line 1989 at 4a309de73, the 0.1.11 candidate's) counts
ready descriptors in a first scan and computes each result again in a second; the header's `ready`
is the first scan's. libc (libc/musl/src/dolly/descriptors.c:243-256) counts the results and
returns EIO from poll() when the two differ. Readiness that another thread changes (a host module's
ring, input, display, the GPU's completions) can change between the scans. Codex's controlled
transitions (/home/daug/dev/auto/codex/audit/cutover/poll.sh): 10 of 16 disagree on this function, 0
of 16 with /home/daug/dev/auto/night/poll-count.patch (the second scan counts what it writes). An
earlier instrumented cher on another kernel with this same function recorded ready=0 actual=1
(/home/daug/dev/auto/night/out/arrows/desktop.log) and lost its compositor. No rate measured on the
candidate; none of round 21's suites failed of it (cher's nine tests among them).

## Decision (21 December, 19:35)

Not a 0.1.11 blocker: the fix is the kernel's (a seed), so a full core round, and the candidate's
rounds show no failure of it. First item of the first core round (0.1.12): it matters once Dolly is
developed in Dolly or Donna (long sessions, a compositor's poll loop).

## Fix

The patch's: `ready` counted in the pass that writes the results. The other direction (ready in
the first scan, none in the second, as when another thread takes the event between them) then
answers 0 before the deadline, which the results already written over the queries cannot defer:
decide with the test whether it needs the results built aside first.

## Done when

A kernel test drives readiness across the two scans (Codex's transitions as a test) and passes;
the round's suites pass with it; Donna (the same kernel) passes its cases.

Closed 22 December: in main and in 0.1.11; its tests passed 10 times alone and in the final round
(ca6ac9516: suites 173, gpu 50).
