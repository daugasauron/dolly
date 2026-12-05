# Owner decisions from the musl audit of 4 December: setrlimit, thread signals, SysV IPC, contract digests, Donna, the order after round 6

- STATUS: OPEN
- PRIORITY: 60
- TAGS: libc,owner

The Fable audit of arch-06 on 4 December (`work/audit-musl-2026-12-04/REPORT.md`, section 6) listed
eleven decisions. The ones below shape the process contract or the order of work, so they are the
owner's. Each has the audit's recommendation. Nothing waits on them before round 6.

1. **`setrlimit`** (6 libc-test programs fail on it). Lowering a limit needs a place in the process
   contract that a child inherits. Recommended: not now. `prlimit` keeps answering EPERM to any change,
   recorded as Dolly's answer until a port needs it.
2. **`pthread_kill` and `pthread_cancel`** (5 programs). A signal to one thread needs the contract.
   Recommended: `pthread_kill` to another thread goes into the contract after round 6;
   `pthread_cancel` stays ENOTSUP, since WebAssembly cannot unwind another thread.
3. **gpu@0's limits**: keep the count of buffers and drop the 4 GiB number. Recommended: yes.
4. **SysV IPC and `sem_open`**: one answer for the class. Today `shmget` is in the libc and says
   ENOSYS, `msgget` and `semget` are left out, and `sem_open` always fails with ENOENT. A configure
   finds `shmget` and `sem_open` present. Recommended: leave `shmget` and named semaphores out
   (`libc/omit.txt`), so a configure finds neither.
5. **Contract digests over the WAT's text**: a comment edit in `dolly-dso-0.wat` changes
   `DOLLY_DSO_ABI_DIGEST`, and every program that links the client rebuilds. Recommended: digest the
   compiled interface. Every digest changes once, so this goes in a round that restamps anyway.
6. **Donna** is outside every round since round 2 (`donna-unbounded-sizes`). Recommended: fix it
   before round 6, so that the fixed-point round is the whole catalog.
7. **After round 6**: pkg-02 steps 3 to 5, then `arch-06-01` and `-02`. Each changes seed inputs.
   Recommended: in that order, one batch a round.
8. **`port/chromium`, `fix/streams`, `audit/2026-12-01` and the November branches**: keep, port or
   drop. None belongs in the musl reconcile.

Decided without the owner, as technical choices:
- The audit's decisions 4 and 5 are done on `fix/libc-cases`:
  - `libc/test/`'s cases moved to tests the rounds run;
  - its host loop deleted;
  - the host Rust seed scripts deleted.
- Decision 8, the 22 GPU-window demo tests, is a measurement: they run on round 4's `dist` on the
  evening of 4 December.

## State, 5 December 2026

Item 8 is answered. The owner: keep `port/chromium` paused. The branch audit
(`work/reconcile-1204/REPORT.md`) found `fix/streams` superseded (only WIP that main lacks) and the
November branches in main, superseded or dropped. `audit/2026-12-01` holds only the 1 December
audit's `REPORT.md`, whose tasks are on main and whose bytes are in `work/audit-1201-evidence`, so
it stays as evidence and nothing merges.

Items 1 to 7: the owner wants to work through them, starting 5 December.
