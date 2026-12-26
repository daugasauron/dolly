# More threads read files no faster

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: kernel,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A search over many files (ripgrep, ast-grep, `swarm/sweep`) opens and reads tens of thousands of small files. Natively more threads make it faster until the processor is
full. In Dolly it is fastest on one to four threads and slower with more, whatever the machine has.

**Measured** (24 December, Chrome, a PC with 16 threads, other jobs beside it, one run each; Git's 643 C files several times over)

| Threads | ast-grep, a pattern | ripgrep, a word |
|---|---|---|
| 1 | 3,614 ms | 206 ms |
| 2 | 2,134 ms | |
| 4 | **1,426 ms** | 243 ms |
| 8 | 3,167 ms | 325 ms |
| 16 | 2,933 ms | 394 ms |

fd: 150 ms on one thread, 250 on 16. ast-grep computes much for each file and gains up to four; ripgrep computes almost nothing, and only loses.
`sweep -t FOLDER TEXT` on `swarm/agents-city` measures the same without a language: 100,560 files, 1 to 16 threads. Its figures in Dolly, on a quiet machine and natively, follow here.

**Where.** Every `open`, `fstat`, `read` and `close` is a call answered by the one kernel, one after another (`kernel/process-kernel.c`, `docs/process-model.md`). That the kernel's queue is what the threads wait for is
**a guess** until `sweep -t` has run; the table above says only that they wait.

**What it would unlock.** Search as one types over a whole tree on the PC, language servers, compilers with many headers, `git status` and `git grep` with threads.

**Ways to do it**
1. One call for the whole of a small file, open to close: a third to a quarter of the calls. Programs that use `fopen` or `read_to_end` would not know; libc can do it for `O_RDONLY`. Guess at the gain.
2. Files read without the kernel: their bytes lie in the kernel's memory, and a program's Worker cannot see it. Lending it read-only pages changes the memory model: large.

**How to know it's done.** `sweep -t` on 100,560 files takes on 8 threads at most half of what it takes on one.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
