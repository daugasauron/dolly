# A command and all it started can't be ended together

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: kernel,agent-experience,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** An agent runs `bash -c '...'` with pipes and background jobs, and after its time limit ends the lot. On Linux it starts the command as a group and ends the group. Dolly has no
process groups: each process is its own. So a harness must walk the tree of parents itself, and what has lost its parent is missed. Job control in a shell (Ctrl+Z, `fg`, `bg`) needs groups as well.

**Measured.** In 99,642 different shell calls of coding agents on this PC: `setsid` 389, `nohup` 354, `fg`, `bg`, `jobs` or `disown` 57, a `kill` of a whole group 19. Those are the calls themselves; the harnesses under them
(Node's `spawn` with `detached: true`, Python's `start_new_session=True`) are not in that count. `set -m`: 0.

What fails: `posix_spawn` with `POSIX_SPAWN_SETPGROUP` or `SETSID` returns ENOTSUP; `setpgid(0, other)` EPERM; Node's `detached: true` in janis is refused (`demos/javascript/janis.js` line 1673).
Bash's language itself does not need them: of 701 real agent calls 688 did the same in brush, a shell without groups, as in Bash (natively, `swarm/tool-bash`).

**Where.** `libc/musl/src/dolly/identity.c` lines 110 to 134 (`own_group`, `setpgid`, `setsid`); `libc/musl/src/process/dolly/posix_spawn.c` line 88; `docs/process-model.md` line 68, which states it as a decision.

**What it would unlock.** `kill -- -PID`, `timeout` that ends grandchildren, Node's and Python's usual way to end a command, Ctrl+C that reaches the pipeline and not the shell by the kernel's own rule instead of the
foreground owner's descent, and job control in brush and zsh. Agents that end what they start leave no servers behind, which on a phone is memory.

**Ways to do it**
1. Groups alone: a number in the process record, taken from the parent, set at spawn (`SETPGROUP`) and by `setpgid`, and `kill` with a negative number. No stopping, no sessions. The kernel and libc, so the seed; the spawn
   request of the process contract gets a field.
2. Job control too: a stopped state (SIGSTOP, SIGCONT, SIGTSTP), the terminal's foreground group, `waitpid` with WUNTRACED. Much more, for 57 calls in 99,642. Agents would not notice its absence.

**How to know it's done.** `setsid sh -c 'sleep 100 | sleep 100 & sleep 100' & sleep 1; kill -- -$!` leaves no `sleep` in `/proc/processes`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
