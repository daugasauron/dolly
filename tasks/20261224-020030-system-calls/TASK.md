# A system call takes 7 to 11 microseconds

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: kernel,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Programs that talk through pipes, read many small files or write in small pieces make a system call each time. In Dolly each one wakes the page's kernel Worker and waits to be woken again: 7 us in Chrome, 10 to 11 in Firefox, natively 0.04. A pipe in small pieces, a `git status`, a build with many headers spend their time there.

**Measured** (load 40 to 50; Chrome and Firefox from one run each on edf841846)

| | native | Dolly, Chrome | Dolly, Firefox |
| --- | --- | --- | --- |
| the smallest call | 0.043 us | 7.1 us | 11.2 us |
| reading the clock | 0.018 us | 0.52 us | 0.64 us |
| a byte to another process and back | 3.0 us | 36.6 us | 55 us |
| pipe | 7093 MB/s | 831 MB/s | 596 MB/s |
| write a file, 4 KiB at a time | 5409 MB/s | 498 MB/s | 332 MB/s |
| read a file, 4 KiB at a time | 7908 MB/s | 539 MB/s | 346 MB/s |
| read a file, 1 MiB at a time | 8771 MB/s | 6410 MB/s | 11570 MB/s |
| open and close | 0.58 us | 15.1 us | 25.0 us |

In large pieces a file is as fast as natively: the cost is the call, not the copy.

Again: `./hardware system` (`swarm/hardware`).

**Where.** `page/process-worker.mjs` around line 332: the call rings the `doorbell` word and sleeps in `Atomics.wait`. `page/process-supervisor.mjs` line 757: the kernel's Worker hears it by `Atomics.waitAsync`, whose answer passes through its event loop. Two wake-ups of a sleeping thread, one of them through a queue of promises.

**A try that failed, so that nobody repeats it.** Letting the caller watch the answer's word for 20 us before it sleeps (`swarm/fast-calls`) made calls slower in Chrome on this loaded machine, 7.1 to 16.8 us, and the pipe four times slower (831 to 213 MB/s); in Firefox nothing changed (11.2 to 10.9). The watchers took the processor from the kernel's Worker. A version that gives up watching when it doesn't help was written and not measured.

**Ways to do it**
1. Answer what needs no kernel in the process: the clock's part is done this way already. Guess: `getpid`, `isatty` and a file's position could follow. libc, so the seed.
2. Several calls in one ring (as Linux's `io_uring`): `readv`-like batches for a program that asks. A contract addition.
3. A pipe whose ring lies in memory both processes share, the kernel only called when it is full or empty. The kernel gives up its place between them; large.
4. In programs, today: larger pieces. 4 KiB to 1 MiB is a factor of 3 (write) to 12 (read) in Chrome.

**How to know it's done.** The byte there and back takes less than half as long in both browsers on the same machine under the same load, and no other row gets slower.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
