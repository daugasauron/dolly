# Owner decisions from the musl audit of 4 December: setrlimit, thread signals, SysV IPC, contract digests, Donna, the order after round 6

- STATUS: CLOSED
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

Items 1 to 7: the owner was given the recommendations on 5 December and wants to work through
them. A Fable design of the batch (`work/round7-design/DESIGN.md`) found:
- Item 1 needs no work: prlimit keeps answering EPERM.
- Item 3 is done: main dropped gpu@0's 4 GiB cap in `478f8b60a` (3 December); rounds 5 and 6 have it.
- Item 4, narrowed (implemented on `fix/round7-a` as `4799fcfbc`, decided 5 December):
  - Only the named semaphores leave: `sem_open`, `sem_close`, `sem_unlink`, `sys/sem.h` and
    `sys/msg.h`.
  - `shmget`, `shmat`, `shmdt`, `shmctl`, `ftok`, `sys/shm.h` and `sys/ipc.h` stay, and fail with
    ENOSYS as before.
  - Why: a scan of every staged archive found two ports that call the shm functions
    unconditionally and use MIT-SHM only when the X server offers it, which Dolly's does not.
    These are cairo's Xlib surface (gtk-build, `-Dxlib=enabled`) and Qt's xcb backing store. No
    configuration turns them off, so removing shm would mean source patches.
  - libc-test's `sem_open` and `sem_close-unmap` become nobuild.
  - The other ports are clean: ffmpeg, xonotic, wine, sdl2-mixer, SDL2 and SDL3, OpenSSL, mesa,
    LLVM, python, WAMR and bullet.
- Item 5: only the dso, stack and threads digests read WAT text. They are to hash the compiled
  `build/NAME.wasm` instead, with headers staying exact bytes, as `abi/README.md` decided.
  Implemented on `fix/round7-a` (`36cb219c3`, `ce00404de`). Round 7 restamps the Rust seed:
  `rustc-real` (the threads and dso digests) and `cargo` (threads). The Go seed has only http@0,
  so nothing changes there.
- Items 4, 5 and the AltGr modifier (task craft-close-chord-altgr) are implemented on
  `fix/round7-a` for round 7, with `fix/round6-b` (robust PI mutexes).
- Item 2, decided by the owner on 5 December: not done. No port in the catalog needs `pthread_kill`
  to another thread. The staged sources were checked:
  - Rust's libc, nix and ndk-sys crates only declare or wrap it.
  - jobserver (Cargo, cc) uses it to wake its helper at shutdown, and works without it.
  - SpiderMonkey's JIT and profiler paths are unused in Dolly.
  - Emacs forwards a signal to the main thread, which already takes them.
  - CPython only exposes `signal.pthread_kill`.
  - WAMR's tests pass without it.
  - Only Python's configure checks for it.
  The 5 libc-test programs test the function itself. Design B is kept, unmerged, on
  `fix/pthread-kill` (`da319ed91`, task `20261205-023236-pthread-kill` there) in case a port needs
  it. Two things it fixed in passing look like existing bugs, though neither has been seen
  failing; they are fixed only if a test shows them:
  - dso@0's hosts are never woken at the process's end;
  - a stray EINTR can turn a non-blocking read into EINTR, which ends libxcb's connection.
- Items 6 (Donna) and 7 (the order after round 6) are unchanged.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Decisions the work has not needed since.
