# Small faults of the kernel found by random runs and in the modules' kernel sides

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: audit,core,kernel,small,parked

## State
24 December 2026, at main e65e5edec. Nothing is changed. The first five were seen in native runs (A1-kernel-runs-without-a-browser), the last two are read
from the code. No port is known to suffer from any.

## The finding
- **`open` changes the file, then fails.** `__dolly_sys_openat` (`kernel/fs.c`) makes or empties the file and only then allocates the open description. Out of memory it answers ENOMEM with the
  file made, or its content gone (4035 bytes became 0). The same order as 20261222-001023-rename-loses-old-file, whose patch can take it along: allocate first. A write that fails for space also renews the file's time.
- **A socket closed with unread bytes ends cleanly.** Its peer reads end of file; Linux says ECONNRESET, so a writer there learns that its last bytes were not read (`socket_close`, `kernel/sockets.c`).
- **Both directions shut down is no hang-up.** After `shutdown(SHUT_RDWR)` Linux's poll reports POLLHUP at both ends, Dolly only once the peer closes (`socket_poll`). A program that polls for the hang-up alone waits on.
- **A link's target and the rest of the path share 4096 bytes** (`walk_path`): a target near that length gives ENAMETOOLONG where Linux follows it.
- **A child that ended without exec wakes nobody.** `spawn_exited_packet` sets SIGCHLD and never `wakeup_pending`, so another thread's `wait` goes on at the supervisor's next tick, up to 16 ms later (longer in a
  hidden tab, which is a guess).
- **An uploaded or fetched file has another mode than every other.** `mkstemp` in `host/upload/kernel.c:100` and `host/packages/kernel.c:88` makes it 0600; a program's file is normally 0755, and nothing can change it. `access` says it may be run, `stat` says not:
  a program that looks at the bits (Git, a `which` written in JavaScript) treats it as no program.
- **A transfer a signal interrupts stays open.** Upload and download keep their owner until the process ends. A long-lived program whose handler interrupts the call and then asks for another file gets EBUSY, and another process's download waits until it exits.

## Ways to reconcile
1. Recommended: the first with the rename's mend, the others with the next kernel batch, one to five lines each. All are kernel changes: every image.
2. The socket and link lines as sentences in `docs/process-model.md` under "Unsupported".

## Done when
Each line is mended or stands in the document, and the native test covers the first five.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
