# The programs' 4 GiB budget doesn't see a process that grows between system calls

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: kernel,memory,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** Say how many compilers a tab can hold (`/rise/`, "4 compilers at work"). `/proc/memory` was to give each compile's peak.

**Measured** (25 December, 15:21 to 15:25, Chromium, the image `rise` of `scratch-02/rise-9`, once; load 60 to 100). Eight compiles of SQLite's one file (`-O1`) at once:

| told by | the most at one time |
| --- | --- |
| `/proc/memory`, read every 20 ms, all processes of the eight compiles | 726 MiB |
| Chromium's renderer from outside (Pss), over its idle 700 MB | about 2,670 MiB |

The outside figure also holds what the browser needs beside the Wasm memories (compiled code), so the two are not the same thing. But with 1, 4, 8 and 12 compiles of a C++ file (100 MiB each) that part grew in step with the memory and stayed small, so it does not explain the difference.

**Where.** `page/process-supervisor.mjs`: `memoryBytes`, which admits a spawn against `processMemoryBudgetBytes` (line 33, 307 to 312), is set from the message of each system call (line 876). A compiler reads its headers, then works and grows for a minute without a call, then writes its object and ends. Read, not proved by a run at the limit.

**What follows.** A build of many large files can be admitted well past the 4 GiB, and a tab that has no more memory ends. Not seen: nobody has driven a tab there on purpose.

**What it would unlock.** A `make -j` that slows down by itself where memory is short, so no program needs a number of its own. rise now counts 350 MiB a compile instead.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
