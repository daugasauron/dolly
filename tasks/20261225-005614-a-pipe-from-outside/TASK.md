# Nobody but its two ends sees a pipe: how full it is, and who waits for it

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: kernel,libc,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `cat file | sort | uniq -c | head` with its pipes shown live: how many bytes wait in each, which program waits for which. No program can learn this of another's pipes.

`09-seeing-pipes.md` asks for the same from another side (`/proc/pipes`); this is what it takes for a program that starts the line itself.

**Read in the source** (25 December, main at d6af4da7a)
- `/proc/processes` (`kernel/process-kernel.c`, `open_process_list`): PID, parent, `running` or `starting`, arguments. A process whose write waits for room, or whose read waits for bytes, is `running` as one that computes; the kernel knows the difference (`DOLLY_PROCESS_DISPATCH_DEFERRED`), and tells nobody.
- A pipe's `size` (the same file, `dolly_kernel_pipe`) has no way out: no `FIONREAD` in the kernel or in `libc/musl/src`, no list of a process's descriptors. `poll` says empty, not empty or full, and only to who holds an end.
- A pipe is 64 KB, always (`DOLLY_KERNEL_PIPE_CAPACITY`); there is no `F_SETPIPE_SZ`.

**Who would use it.** `ps` and `top` (a state "waits" beside "running"), `pv`, `lsof`-like questions when a line of programs hangs, and an agent that asks why nothing comes. glass-pipes (`swarm/mojo-app-glass-pipes`) goes without: it stands between the programs and holds a copy of each end. That is honest, but works only for lines it starts itself, and shows "full" only after 64 KB.

**Ways to do it.**
1. `FIONREAD` on a pipe's, a socket's and a terminal's descriptor: the usual question, small, for who holds an end.
2. A third state in `/proc/processes`: `waiting`, for a process with a deferred call. One word; readers that compare with `running` have to be looked at.
3. The descriptors of a process in a file of `/proc`: the most work, and nobody has needed it so far.

The first two with the next batch that touches the kernel.

**How to know it's done.** 1,000 bytes written into a pipe read as 1,000 from `FIONREAD`; `yes | sleep 100` shows `yes` as waiting.

**Also from** 20261224-021901-fionread, closed as the first way above: who asks for FIONREAD today and is patched round it: the `cc` crate (Codex, Craft,
Padu), crossterm in Codex, Emacs twice (`emacs_cv_usable_FIONREAD=no`). It is done when Emacs's two answers are gone too. No gain in speed is to be expected.

**Also from** 20261224-020039-seeing-pipes, closed as the third way above: `/proc/pipes`, a line an end with its process, how much was written and how much
waits, is written on `swarm/pipes-seen` (1cf0d2c5d) and was never compiled. Its last 48 bytes of each pipe are a choice of their own. Whose a window is has
a task of its own.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
