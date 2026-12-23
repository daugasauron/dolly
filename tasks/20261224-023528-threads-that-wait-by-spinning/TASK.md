# More threads can make a program six times slower: sched_yield gives nothing away

- STATUS: OPEN
- PRIORITY: 240
- TAGS: threads,libc,performance,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A tower of 118 772 loose stones falls, its physics (Box3D 0.1.0) spread over the PC's 16 threads. Box3D's threads work in very short stages and wait for each other between them by spinning, calling `sched_yield` now and then so that somebody else gets the processor. In Dolly that call does nothing. While other programs keep the machine busy, the thread everybody waits for isn't running, and the ones that wait hold the processors until their turns are used up.

**Measured** (24 December, the same C program, 360 steps with 4 400 to 14 000 stones moving, mean of a step, one run each; not a quiet machine, and that is the point)

| threads | native, load 70 to 80 | Dolly, Chrome, load 44 to 53 |
| --- | --- | --- |
| 1 | 89 ms | not run |
| 4 | 93 ms | 67 ms |
| 8 | 94 ms | not run |
| 16 | 94 ms | **390 ms** |

In the last step of the 16-thread run, the stages that synchronise most take the time: warm start 207 ms, impulses 135, relaxing 209, against 14, 8 and 8 with 4 threads. Finding contacts, which synchronises rarely, goes from 38 to 60.

That the empty `sched_yield` is the cause is so far a reading of the code, not proven: a build whose waiting threads sleep 20 microseconds after some spinning is queued against the plain one, and its figures follow here. What is certain is the slowdown, and that it appears in Dolly and not natively.

Again: `demos/babel` on `swarm/babel`; `stones.c` with `work/swarm/scratch-09/hw/fall.c`: `./fall 16 40 THREADS b 6`.

**Where.** `libc/musl/src/dolly/futex.c` line 139, `__dolly_sys_sched_yield`: `return 0`, with the comment "there is no scheduler to cede to". The operating system under the browser does have one. In Box3D: `src/solver.c`, `b3ExecuteMainStage` (spins with a pause that is empty on WebAssembly) and `b3SolverTask` (`b3Yield`).

**What it would unlock.** Programs whose threads wait by spinning and yielding: this physics engine, and by the same pattern (guess, not tried) OpenBLAS, OpenMP runtimes, ggml, Jolt and lock-free queues. It also decides whether telling programs the true processor count (`09-processors.md`) helps or hurts: with 16 told, this one would have become six times slower.

**Ways to do it**
1. `sched_yield` waits on a word of its own that nobody writes, with the shortest time-out (`memory.atomic.wait32`). The thread leaves the processor, and the system runs another. No contract change; libc, so the seed. Its cost must be measured first: a wake takes about 6 us in Chrome (`09-thread-start.md`), so programs that yield often on a quiet machine lose something.
2. The same only after some calls in a row without a pause between them, so that a short wait stays as cheap as today.
3. Outside the core, in each program's package, as `demos/babel/patience.h` does. That is the way round today: 8 lines and one `sed` for Box3D.

The browser's main thread may not wait this way; Dolly's programs run in Workers, where it is allowed.

**How to know it's done.** `./fall 16 40 16 b 6` on a machine whose processors are all busy takes at most 1.3 times as long as with 4 threads, and `09-system-calls`' pipe and thread figures don't get worse on a quiet one.
