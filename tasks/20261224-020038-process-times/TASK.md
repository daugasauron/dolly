# A process has no start time and no processor time

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: kernel,agent-experience,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Coding agents look after what they started: is it still running, since when, does it work or does it hang? They ask `ps -o pid,etime,args` and `ps aux`. `swarm/tool-ps`
gives Dolly a `ps` with those options, but it must print `-` for both columns, because the kernel does not keep them.

**Measured.** In 99,642 different shell calls of coding agents on this PC, 1,133 ask `ps` for the time a process has run (`etime`, `lstart`), 359 for its processor time or share (`pcpu`, `time`, `aux`).


The failing command: on today's Dolly `ps -eo pid,etime,args` ends with status 2; on the branch it prints `-` under ELAPSED.

**Where.** `kernel/process-kernel.c`: `open_process_list` (around line 1224) writes `PID PARENT STATE ARGUMENTS`; the process record has no time. Processor time: the kernel is not asked for a program's own
computing, which happens in a Worker, and a browser does not tell a page a Worker's processor time.

**What it would unlock.** `ps -o etime` and `lstart`; `pgrep --oldest`; `top`-like programs with an age column; an agent that ends what has hung for ten minutes and not what began just now; for the city, the
programs at work with their age.

**Ways to do it**
1. The start alone: the kernel notes the clock when it makes the process and prints it. A new column in the middle of `/proc/processes` breaks those who read it (`ps`, `pgrep`, agents' scripts), and at the end it would follow
   free text; a file of its own, or a line format with a version, is the choice to make. A few lines of the kernel, which is in the seed.
2. Processor time as well: only an estimate is possible, the time between a program's calls into the kernel. Guess: it is not worth it, since a program that computes without calling is what one looks for.

**How to know it's done.** `sleep 5 & sleep 2; ps -o etime= -p $!` prints `00:02`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
