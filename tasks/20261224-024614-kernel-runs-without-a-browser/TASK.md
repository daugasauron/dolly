# The kernel can be run and tested without a browser in seconds, and no test does it

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: audit,core,kernel,bug,parked

## State
Tried on 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing in the tree is changed.
All of it is in `work/swarm/audit/scratch-A1/`, which is not in git: `fuzz.c`, `go.sh`, `listing.c`, and in `k/` `build.sh`, `shim.h`, `files.c`,
`guest.h`, `streams.c`, `storm2.c`, `link.c`.

## The finding
`test/poll-packet.test.mjs` cuts one function out of `kernel/process-kernel.c` by a regular expression and compiles it natively. The whole kernel compiles
that way, unchanged: `process-kernel.c`, `sockets.c`, `pty.c`, `device-lease.c`, `dolly.c`, `fs.c`, `host/threads/kernel.c` and `host/console/kernel.c`.
What it lacks is 180 lines: the libc's file calls sent to `fs.c`, a clock the test turns, and a supervisor that starts, retires and wakes. The machine's own gcc builds it
in seconds, with AddressSanitizer and UBSan, which no browser test has. Today a kernel fault is found by a round, in hours, or by a user.

What ran, each run under a minute:
- **`fs.c` against Linux** (`fuzz.c`): the same random calls on both, comparing result, content, type, size and times. With the mend of
  20261224-021840-removed-directory in a copy (`fs-fixed.c`, some 20 lines, one of them for a `pwrite` of no bytes, which the libc never sends) 12,210 sequences of 60 and 300 calls showed no difference in what succeeds or in content,
  and no sanitizer report. Left out: hard links, permission bits, `pwrite` on O_APPEND (POSIX's way, chosen), links near 4 KB, and which of two errors is named. Without the mend it finds that task's faults.
- **Listings** (`listing.c`): 32,539, read in pieces while names came and went. Each name there throughout was given exactly once.
- **Pipes and local sockets against Linux** (`streams.c`): 15,930 sequences of 150 calls. Pipes behave alike. Sockets differ in two small things (A1-small-from-random-runs).
- **Many processes** (`storm2.c`): threads, spawn, exec, wait, signals, alarms, locks, pseudo-terminals, malformed packets. In the last runs 15,040 storms, and 14,902 with one
  allocation in 40 failing: no sanitizer report, no file or socket left open at the end, `poll` never promising what a one-byte read or write then lacks. Each of the two runs had one waiting call that nobody woke
  at once; the supervisor's tick of 16 ms does. These runs used `fs-fixed.c`. An earlier version, without threads, reached 80% of
  `process-kernel.c`'s lines in 25 seconds.

It also shows two open faults from a process's own packets (`k/link.c`): `./link dir` is the use after free of 20261224-021840, five calls;
`./link pipe` is 20261224-021839 (65,000 bytes in the pipe, poll says writable, a write of 4096 gives EAGAIN).

Not reached: the other modules' kernel sides (most compile as they are; they need a page's half), the libc, and real concurrency: the page and other Workers write to the mailboxes while the kernel runs.

## Ways to reconcile
1. Recommended: the shim and the drivers go to `test/fixtures/` with one Node test beside `poll-packet.test.mjs`: fixed seeds, some ten seconds, and longer by hand
   before a round. About 500 lines after tidying, so take `fuzz.c` and `storm2.c` first. It rebuilds nothing. A kernel mend is then tried before its round, not in it.
2. Only the two known faults as native tests. Smaller, but finds nothing new.

## Done when
`node --test` runs the kernel natively, and it fails on the kernel of e65e5edec because of the removed directory.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
