# Processes

Every command runs in its own Worker with its own wasm64 memory. It shares
nothing with other processes but what the kernel holds for it: files,
descriptors, pipes, signals.

```mermaid
sequenceDiagram
  participant P as Parent (Slop)
  participant K as Kernel
  participant S as Supervisor (page)
  participant C as Child Worker
  P->>K: SPAWN path, argv, env, descriptors
  K-->>P: pid
  S->>K: next event?
  K-->>S: launch pid: executable bytes
  S->>C: new Worker: memory, gate, _start
  P->>K: WAIT pid (parked)
  C->>K: EXIT status
  K-->>P: status
```

| Part | Code |
| --- | --- |
| Process table, spawn, wait, exec, signals | [`kernel/process-kernel.c`](../kernel/process-kernel.c) |
| Workers, compiled-module cache, memory budget | [`page/process-supervisor.mjs`](../page/process-supervisor.mjs) |
| A process's side: memory, gate, packets | [`page/process-worker.mjs`](../page/process-worker.mjs) |
| libc's system calls as process operations | [`libc/musl/src/dolly/`](../libc/musl/src/dolly/gate.c), the table [`syscalls.def`](../libc/musl/arch/dolly/syscalls.def) |
| The contract: operations, packets, errors | [`include/dolly/process.h`](../include/dolly/process.h), [`abi/dolly-process-0.wat`](../abi/dolly-process-0.wat) |

## An executable

- Imports one memory and one function, `dolly_process_0.call`; exports `_start`.
- Carries a `dolly.host` record naming each host module it links; the loader
  refuses it, status 126, where the session lacks one.
- Is found on `PATH`; `#!` scripts nest four deep.
- Sees `__dolly__`, `__unix__`, `__wasm64__`; `uname` says `Dolly wasm64`.

## Limits

| | Limit | Where |
| --- | --- | --- |
| Processes | 56: Chrome holds 62 shared memories in a page | kernel |
| Descriptors a process | 1024, the libc's `FD_SETSIZE` | kernel |
| Pseudo-terminals | 32 | [`abi/dolly-pty-0.wat`](../abi/dolly-pty-0.wat) |
| Thread Workers in the page | 384: Firefox starts 512 Workers for an origin | [`host/threads/threads.mjs`](../host/threads/threads.mjs) |
| Memory a process | 16 GiB, the browsers' maximum | link time |
| A call's packet | 1 MiB | `process.h` |
| Memory of all processes | 4 GiB, then a spawn with a live child waits | supervisor |

Pipes (64 KiB each), local sockets, file locks and a process's threads are
allocated as they are asked for, and an executable is as large as the engine
compiles. The kernel's limits are the contract; the supervisor's are this browser
host's own; another host (Donna) sets its own. The memory budget paces builds
and is no security limit: one process may grow to 16 GiB, and a compromised
guest can exhaust its own tab as any page can, which the browser bounds.

## Spawn, exec, wait

- No `fork`. `posix_spawn` and `execve` work; a spawn inherits descriptors
  without `FD_CLOEXEC` and replays its file actions.
- `vfork` runs its child in the parent until it execs or exits
  ([`vfork.c`](../libc/musl/src/process/dolly/vfork.c)): its exec is a spawn
  from the descriptors, directory and signal state it left, which are the
  parent's again afterwards; its exit is a child that has ended
  (`SPAWN_EXITED`). In the child `getpid` is the parent's, and `abort` or a
  crash ends the parent; with threads, or inside a child, `vfork` fails.
- Each process is its own group. No job control.
- A child spawned to lead a session (`POSIX_SPAWN_SETSID`, `setsid` in a
  `vfork` child, Janis's `detached`) is out of reach of what passes down a tree:
  the signal or deadline that ends its parent, and Ctrl-C at the page's
  terminal. `kill(-PID)` ends it and its children. Closing a pseudo-terminal it
  holds still ends it. Left alone, it runs until the page closes; an image
  build ends it before the image is captured.
- `make -j`, Ninja and `xargs -P` run children in parallel Workers; only the
  kernel's dispatch is serial.

## Signals

- `SIGHUP INT QUIT ABRT KILL USR1 USR2 PIPE ALRM TERM CHLD WINCH`.
- Delivered at the next system call, which returns `EINTR`; libc runs the
  handler ([`libc/musl/src/dolly/gate.c`](../libc/musl/src/dolly/gate.c)).
- A handler still running 500 ms later ends the process.

## Files and the terminal

- One user, no permission bits: `chmod` and `chown` change nothing.
- The terminal is a pseudo-terminal the kernel holds ([`kernel/pty.c`](../kernel/pty.c));
  it starts as `stty sane` leaves it. Ctrl+C is `SIGINT` to the foreground.
- `mmap` makes copies; `MAP_SHARED` writes back on `msync` and `munmap`
  ([`libc/musl/src/dolly/mmap.c`](../libc/musl/src/dolly/mmap.c)).
- `/proc/processes` lists the processes: PID, parent, state (`starting`,
  `running`, or `waiting` in a call that waits; a program with threads is
  `running`) and command.
  `/proc/memory`: `budget BYTES`, the memory all programs share; `kernel BYTES
  MAXIMUM`; `shared ROOM RESERVED`, the browser's room for shared memories,
  which reserve their ceilings at once (zero: unspecified), and what the
  kernel's and the shared programs' ceilings take of it; `limit BYTES`,
  the address limit a process the host spawns starts with; `files BYTES`, the
  files' share of the kernel's; `processors COUNT`, the browser's, which
  `sysconf` and `nproc` answer; then `PID BYTES CEILING KIND STARTED` for each live
  process: its memory as its Worker last reported it (once a second), the most
  it may have, `shared` or `unshared`, and when it started, in seconds since
  1970.

  A program's memory: a program without threads gets an unshared memory, which
  grows as it is used and reserves nothing. A threaded program's is shared, and
  reserves its ceiling at once, until it ends: its declared maximum, no more than
  the process's address limit (`RLIMIT_AS`). Where the browser refuses that size it gets
  half, or half of that, less the room for a thread's Worker on each processor where that
  would not fit beside it. A process inherits that limit; a
  program sets its own with `setrlimit`, and `prlimit --as=4G COMMAND` runs a
  command with one. Where the browser gives shared memories little room (WebKit
  on iOS: 16 GiB in all), the page starts processes with a limit of 512 MiB and
  gives the kernel 4 GiB, unless it set its own (docs/embedding.md, `memory`).

## Unsupported

`fork`, job control, process groups of more than one process, leaving a session after the start,
network sockets, users and groups: each fails with an errno.
