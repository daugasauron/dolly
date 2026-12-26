# A record of a command's calls, kept by the kernel

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: kernel,tools,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what it takes now.** `machine` (`swarm/machine`) shows a command from inside: which programs start, what they ask the kernel, which bytes go where. The kernel sees all of it and tells nobody, so every program of the image is rewritten at build time: `tape.c` stands where its one import was, with a second memory, and writes each call into a file in `/tape`.

**Measured** (25 December, 06:15, this PC, Chrome, 20 runs of `ls /bin | grep z | wc -l`, five rounds, medians): 1.03 s plain, 1.03 s with the rewritten programs and no `/tape` folder, 1.27 s taped. 23 % more, or 12 ms for a line of three programs. The first picture of a memory was the larger part of a short program's own cost. Made cheaper, the same line names 6.7 ms of its 56 ms as taping, where it was 29 of 107 (07:11, one line each; the 20 runs were too uneven then, with other work on the PC, to say more).

**What the rewriting leaves out.** Programs that come from elsewhere: what `cc` makes there is rewritten before it starts, and the shell waits for it. Host modules' calls and the kernel's side of a call (how long it lay there, who held the kernel). Two programs that write at once wait for each other a little more than they did.

**Ways to do it.**
1. `/proc/PID/calls`, a ring of fixed size for a process that asked for it: operation, begin, end, result, the first 64 bytes both ways. 100 bytes a call; `ls | grep | wc` makes about 270 calls. Off, it costs one comparison a call.
2. The same for a process and its children, asked for as one starts them: `strace -f`, which nothing in Dolly can do today.

Pictures of a program's memory stay outside: only the program can read it.

**Who else would use it.** `strace` for whoever ports a program (a wrong `errno` is found by reading), an agent that asks why nothing happens, `needs/07-a-pipe-from-outside.md`.

**How to know it's done.** `machine` runs on unchanged images and shows the same calls as with its tapes; the 20 runs above take as long with the ring off as without it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
