# The contracts and documents of the core say things the code doesn't do

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,core,docs,abi,cleanup,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Each was read on both sides. More of the kind, `take_raised` among them, is in A2-contracts-that-no-longer-hold.

## The finding
**What a reader would act on**
- `docs/kernel.md:48`: `/tmp` and `/run` are "Scratch, never saved". A session's save leaves out `/dev`, `/proc` and `/run` only (`kernel/session-records.h:32`): `/tmp` is saved, and counts in its size. Only an image leaves out `/tmp`.
  And nothing makes `/run` (`kernel/dolly.c:238`), so `touch /run/x` fails until a program makes it.
- `docs/process-model.md`, Signals: no word that a signal which ends a process passes to all its descendants (`mark_process_exited`, `process-kernel.c:559`), SIGPIPE and SIGABRT included: `x | head` whose `x` started helpers ends them. It follows from
  having no groups; 20261224-020036-process-groups should replace it.
- `abi/dolly-sockets-0.wat`: a BIND path has "1 to PATH_MAX bytes"; the same file's DOLLY_SOCKET_PATH_MAX is 107, which the code holds to. "ENFILE when the kernel holds no more sockets"; the code has no such limit and answers ENOMEM. So does `dolly_kernel_pipe_open`, "ENFILE past the kernel's pipes" (`process-kernel.h:128`).
- `kernel/system-snapshot.h:13`: "Begin consumes the expected SHA-256 from the staging range". The kernel hashes nothing (`abi/dolly-image-0.wat` says so).
- `process-kernel.c:3030`: "-EFBIG past what the supervisor compiles": never returned.

**Names of what is gone**
- WasmFS, replaced on 15 December: `abi/dolly-image-0.wat:74`, `include/dolly/runtime.h:106`, `kernel/fs.c:133`, `kernel/process-kernel.h:157` and 185, `programs/compiler.cpp:1873` (there it is given as the reason for code).
- Files: `kernel/file-blocks.cpp` (`abi/dolly-supervisor-0.wat:140`), `process/crt1.c` (`abi/dolly-process-0.wat:28,33`), `libc/build-host.sh` (`libc/config.mak:3`), `DESIGN.md 2.2` (`libc/omit.txt:1`), `thread_start.S` and `c_longjmp.S`, which are `.c`.
- "today's libc", meaning Emscripten's, in nine places of the port (`mmap.c`, `affinity.c`, `__timedwait.c`, `pthread_barrier_init.c`, `pthread_cancel.c`, `pthread_create.c`, `sleep.c`, `default_attr.c`, `omit.txt`). The port is today's libc; the reason has to be said or dropped.

## Ways to reconcile
1. Recommended: `docs/` now. The comments in WAT, headers and sources with the next core batch, since `runtime.h` and the port reach every image though not one instruction changes. Decide `/tmp` first: saved, or not.
2. A test that every file a comment names exists. It would have caught seven of these; not worth a test alone.

## Done when
`git grep -nE "WasmFS|today's (two )?libc|file-blocks|build-host|DESIGN.md 2.2" -- kernel libc include abi programs` finds nothing, and `docs/kernel.md` says what a save holds.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
