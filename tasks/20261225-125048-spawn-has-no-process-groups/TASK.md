# posix_spawn refuses process groups aloud; kill(-p) says "done" where it is not

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: kernel,libc,processes,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**First: the flag is a gap, not a fault.** `POSIX_SPAWN_SETPGROUP` makes `posix_spawn` return `ENOTSUP` and start nothing. `posix_spawnattr_setflags` takes it and returns 0, as POSIX lets it.
**But `kill(-p, SIGTERM)` returns 0 in two cases in which the job goes on.** That is success without the effect, the kind that must not be. It is in `__dolly_sys_kill` (`libc/musl/src/dolly/exit.c`), which turns `-p` into `p`.

**What was to be done.** Dominoes types a command and ends it, with all it started, after ten seconds or when the scene is set up again: a group and `kill(-p, SIGKILL)` on Linux. In Dolly every command came back as 127.

**Measured** 25 December, 12:49, Chrome, the images of tree-04v; the native column with the same program on Linux

| | Linux | Dolly |
| --- | --- | --- |
| `posix_spawn` with `SETPGROUP`, group 0 | 0 | `ENOTSUP`, nothing started |
| `setpgid(child, 0)` and `setpgid(child, child)` after the start | `EACCES`: too late, it runs another program already | `EPERM` |
| `setpgid(0, 0)` | 0 (`EPERM` for a session's leader, as in this run) | 0: each process is its own group |
| `setpgid(0, child)`, `setsid()` in a leader | `EPERM` | `EPERM` |
| `getpgid(child) == child`, without having asked for a group | no | yes |
| `tcsetpgrp(0, child)` | - (no terminal in this run) | `ENOTTY` |
| `kill(-p, SIGTERM)`, shell `p` waits for its job | 0, the job ends | 0, the job ends: the kernel passes an ending signal on to all descendants |
| the same, the shell catches the signal | 0, the job ends | **0, the job lives on** |
| the same, `p` has ended but has not been waited for | 0, the job ends | **0, the job lives on** |
| the same, `p` has been waited for | 0, the job ends | `ESRCH`, the job lives on |

So `setpgid` after the start is no way out in either. Beside it: `waitid(..., WEXITED \| WNOWAIT)` is `EINVAL` in Dolly.

**What upstream programs meet** (read in their sources, not run)

- **make 4.4.1**: nothing. It sets `USEVFORK` and the signal mask, no group.
- **ninja** (upstream's): each command that is not on the console is started with `SETPGROUP`, so none would start; it stops with the error. Dolly's `ninja` is Samurai, which does not ask for one.
- **CPython**: `os.posix_spawn(..., setpgroup=0)` would raise. `subprocess` with `process_group=0` or `start_new_session=True` goes through vfork, where Dolly's `setpgid(0, 0)` and `setsid()` return success. The usual `os.killpg(p.pid, ...)` after that then falls under the two bold rows.
- **Rust**: `Command::process_group(0)` uses the same flag where the standard library starts through `posix_spawn`; not looked at in Dolly's port.
- **A shell with job control** (`set -m`, `fg`, `bg`): `setpgid` from the parent and `tcsetpgrp` both fail, so it must run without. `docs/process-model.md` says so.
- **A terminal** wants `setsid` in the child and the keys' signals for the foreground: `setsid` works in a vfork child, and Ctrl-C goes to the foreground tree.

**What dominoes does instead**, without a group: the shell stays after the command (`eval "$1" </dev/null >&2; echo $?; read stay`), so whatever the command left behind is still its child, and the signal that ends the shell ends it. In Dolly this ended an endless loop and a job in the background. It does not reach a job whose own parent has ended, and a command that ends the shell itself (`exit 3`) leaves its jobs. `demos/dominoes/program.h`.

**What would help, smallest first**

1. `kill(-p)` answers honestly, or signals `p` and its descendants always, not only when the signal ends `p`. That closes the row where the shell catches the signal, not the two where `p` has ended: there the children have lost their parent.
2. A group number on each process, inherited, set by `SETPGROUP` and `setpgid(0, 0)`, asked by `kill(-p)`. That closes all of them. It is a word in the spawn request, so it changes the kernel's contract: for a round, with other changes.

**Again**: `work/swarm/scratch-04/domino/groups.c`, `playcard node groups.mjs` from that folder.

**Decided 25 December, 13:01** (coordinator, on R3's design, branch `round/process-groups`, 83576b925): the second way, real groups, in the next core round. One bit in the spawn request ("begins a group"), no new word; joining an existing group is job control and stays out. 80 to 90 lines by estimate against 25 to 35 for the first way, and both rebuild every image; the first cannot reach a job whose command has ended.
`kill(-p)` for a process that leads no group becomes `ESRCH`, as on Linux, so in the same round: Python's and Lean's new session or group must do what it says, and Slop starts each typed command as a group (else `kill 0` in a script reaches the shell). The patches that cut the calls out of Codex, Neovim and Padu can go afterwards.
**Written 25 December, 13:11**, not yet run in Dolly: `round/process-groups` 22c7021e6, 78 lines net in kernel, contract and libc, with the table above as a fixture (started by `posix_spawn` and by vfork). The kernel's part passed natively with ASan and UBSan, 400,000 hostile steps. For the round to show: the table, Slop's `kill 0`, Python's `killpg`, Lean's build; the docs recipe and changed sources need new pins at the merge.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
