# A build takes three processes a job, and the table has 56 places

- STATUS: OPEN
- PRIORITY: 150
- TAGS: kernel,commands,performance

The browser's processor count (`nproc`, `sysconf`) made builds start more jobs than the process table holds. 300 small C
files in the trial `system` (round/core, 25 December 2026, load 46 to 57, one run each), before the change below; Workers:
the most at once, 4 or 5 of them the page's own:

| | Chrome | Workers | Firefox | Workers |
|---|---|---|---|---|
| make -j4 | 26.8 s | 14 | 21.7 s | 14 |
| make -j12 | 17.0 s | 30 | | |
| make -j16 | 10.3 s | 38 | 18.6 s | 38 |
| ninja, 14 jobs | 16.8 s | 48 | | |
| ninja -j18, its default at 16 processors | refused after 1.2 s, 17 built | 59 | 18.2 s, cc tried again twice | 59 |

The table (`DOLLY_KERNEL_PROCESS_LIMIT`, 56) stays below the 62 memories of 64-bit programs that Chrome holds a page
(`test/process-room-browser.mjs`), so a larger number moves the refusal into the browser.

## Done in the page (0.1.12)

- A spawn without a place waits for one, in order, instead of failing at once: ended processes nobody had collected yet
  filled the kernel's table while the page counted only processes with a Worker.
- The last places are kept for the processes further down (`placesKept`), or make -j64 fills the table with shells that all
  wait for a compiler.
- EAGAIN at once where every process left waits for a place or for one that does; after 5 s where others only stand in
  calls that wait.

After it, same machine, load 28 to 59, no "retrying" in any, Chrome and Firefox: make -j16 12.9 and 14.3 s, make -j32
16.4 and 13.8 s, make -j64 11.0 and 15.2 s, ninja -j18 17.1 and 17.4 s, ninja -j32 26.8 and 26.1 s.

Still refused: ninja -j64, in both, after 11 to 13 s with 52 built. ninja starts its jobs one after another without
collecting the ended ones, each of which keeps its place in the kernel's table until then.

`test/process-places-browser.mjs` fails at its first line on the page code before, in both browsers, and passes after. It
also holds a process killed while its spawn waits (nothing starts for it, the next is served), Ctrl-C on such a program,
and a pipeline of 50 stages, which goes on at once (1.1 and 1.5 s).

- `nproc` and `sysconf` say at most 18, the places divided by three (`host/runtime/runtime.mjs`). Programs with threads read
  the same number, though a thread takes no place: on a PC with more than 18 processors they get fewer than they could.

## To do, in the next core round

- `cc` becomes the compiler (exec) instead of starting it and waiting; its three tries at status 126 (`programs/commands/toolchain.c`)
  then need another place.
- The shell becomes its last command (`sh -c 'cc ...'`, as dash and bash do).
- An ended child keeps its status, not a place of the table (ninja -j64 above).
- One process a job then, so the bound of 18 goes and `nproc` says the browser's number.

Done when ninja and make -j64 build with one process a job, measured against the table above.
