# Starting a thread takes 200 to 390 microseconds

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: threads,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Many programs start threads for each piece of work and join them: a parallel sort, OpenMP without a pool, `std::async`. In Dolly a start and join takes 200 to 230 us in Chrome and 375 to 390 in Firefox, natively 14. Sixteen of them are most of a frame.

**Measured** (one `pthread_create` with `pthread_join`, load 40 to 50)

| | native | Dolly now | with `swarm/fast-calls` |
| --- | --- | --- | --- |
| Chrome | 13.8 us | 233 us | 141 us |
| Firefox | 13.8 us | 387 us | 59 us |
| waking a waiting thread, Chrome | 3.2 us | 6.4 us | 5.9 us |

Waking a thread that exists is only twice the native cost: a program with a pool of its own loses little. That's the way round.

Again: `./hardware threads` (`swarm/hardware`).

**Where.** `page/process-supervisor.mjs` line 51 and 1104: an ended thread's Worker is kept, 8 at most, but the next thread is handed to it by messages: its end is posted, its memory comes through a new MessageChannel (`page/process-worker.mjs` lines 100 to 122), and it waits by `waitAsync` between two messages. A new Worker, when none is kept, costs more.

**What it would unlock.** Programs that fork and join in small pieces, as written, without a patch: Rust's scoped threads, Go's early `GOMAXPROCS` growth, parallel C++ algorithms.

**Ways to do it**
1. A kept Worker waits on a word of its control block and finds the next thread's fields there; no message, no channel, because it already holds the memory. Page side only; no contract and no image changes. Written on `swarm/fast-calls`, the figures above. The threads browser test passed in both browsers on an earlier state; the last state was not run. The branch also holds the watching that slowed system calls in Chrome (`09-system-calls.md`): take the parking alone.
2. Keep as many Workers as there are processors (`09-processors.md`), not 8. Costs memory on phones.

**How to know it's done.** Under 80 us in both browsers, the thread and process browser tests pass, no Worker is left when a process ends.

**Measured later** (24 December, 02:03, the last state of `swarm/fast-calls`, in which a waiting caller watches only as long as that paid before; Chrome, two pairs in turn, load 36 to 41): start and join 186 and 190 us before, 77 and 65 after. A system call 7.7 and 7.8 us before, 7.1 and 7.7 after, so the calls are no longer slowed, nor made faster. The pipe stayed the same in one pair (833 and 829 MB/s) and lost 9 % in the other (830 and 758). Firefox was not run on this state, nor the thread and process tests.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
