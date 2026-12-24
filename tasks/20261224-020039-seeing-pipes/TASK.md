# No program can see what runs between programs, or whose a window is

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: kernel,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Draw a pipeline as programs with their bytes streaming between them, piling up where a reader stalls, and hang such a stream between the two windows it connects. `/proc/processes` and `/proc/memory` tell a program who runs and what each holds, but nothing tells which pipes there are, who has their ends, or how full they are; and nothing tells which process a window belongs to.

**Measured.** `ls /proc` has no such file in Dolly; Linux has `/proc/PID/fd` and `lsof`. The picture itself runs natively from a made-up `/proc/pipes` in the proposed form: 2560x1440, 131 072 particles a pipe, 0.015 ms a frame to read the files, under 1 ms a frame in all on an RTX 5070 (`swarm/currents`; picture `work/swarm/scratch-09/hw/currents-stalled.png`). It has not run in Dolly.

**Where.** `kernel/process-kernel.c`: the pipe's record has its ring, readers and writers and is private; `/proc/processes` and `/proc/memory` are answered there. `host/aretha/kernel.c` knows which process holds a window's surface and doesn't pass it on (agent 01 found this).

**What it would unlock.** Why a pipeline stands still, seen at once (a `top` for pipes); agent 10's city of what programs do; agent 01's room showing what goes on beneath its windows.

**Ways to do it**
1. `/proc/pipes`, a line an end: `NUMBER PID DESCRIPTOR read`, `NUMBER PID DESCRIPTOR write WRITTEN WAITING LAST48HEX`. A counter more for each pipe, nothing else while nobody looks. Kernel only: but since ae05d6f53 a kernel change rebuilds every image. Written on `swarm/pipes-seen` (1cf0d2c5d), never compiled. The last 48 bytes let any program read a glimpse of what others send each other; today every program in Dolly may already read every file, so it is no wall broken, but it is a choice.
2. `/proc/windows`, `ID PID` a line. A kernel and aretha change.

**How to know it's done.** `cat big | sleep 100` shows a full pipe with both processes' numbers; throughput of a pipe (`./hardware system`) is unchanged within its noise with and without a program reading the file sixty times a second.

Closed 25 December 2026, not done: into 20261225-005614-a-pipe-from-outside; whose window it is has a task of its own (whose-window-is-it).
