# vfork in a process with threads: the child's state is the process's today, so Lean, Geany, the X server and CPython keep their own spawn code

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: libc,process

The libc's vfork (`libc/musl/src/process/dolly/vfork.c:49`) is refused in a process with more than
one thread (`libc.threads_minus_1`).
- The child's state is one process-wide flag, `__dolly_vfork_child` (`src/dolly/gate.c:36`).
- `sigaction`, the signal mask, `setsid`, `exit` and the descriptor hooks read that flag. Another
  thread's call made while one thread is a vfork child would be taken for the child's.

Upstream vfork suspends only the calling thread. A per-thread child state would admit it here.

What waits on it:
- the spawn code of Lean (`demos/lean/lean-dolly.patch`), Geany (`demos/gtk-apps/geany-dolly.patch`)
  and the X server, whose processes have threads;
- CPython's `_dolly_subprocess` adapter (71 lines) and `_dolly_process.spawn`. Upstream's
  `_posixsubprocess` path (`VFORK_USABLE`) would replace both. A threaded Python program could
  then start no program, unless this task is done or `posix_spawn` is the fallback.

Inventory and reasons: arch-06's section of 4 December 10:26.

Done when:
- a vfork child in a process with threads passes `libc/test`'s vfork case (wherever
  `fix/libc-cases` puts it), with a second thread calling `sigaction`, `close` and `dup2` while
  the child runs;
- at least one of the patches above has dropped its spawn code, its recipe's tests passing in
  both browsers.

Design with Fable, implement with Opus. This changes the libc, which is a seed input, so it goes
in a round after round 6.

## State, 4 December 2026

Not started.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 4 December. The programs keep their own spawn code, which works.
