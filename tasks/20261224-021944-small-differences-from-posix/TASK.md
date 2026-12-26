# Small answers of the core that differ from POSIX without saying so

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,core,libc,kernel,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Read from the code, not run. None has a port that is known to suffer.

## The finding
- **All pipes, sockets and terminals are the same file.** `fd_stat_packet` (`process-kernel.c:2298`) gives them device 0 and inode 0. A program that compares `st_dev` and `st_ino` to see whether two descriptors are one (`cmp`, `diff`, `os.path.sameopenfile`) says yes for two different pipes. A number at creation is enough.
- **A limit can't be lowered.** `prlimit64` (`identity.c`) answers EPERM to any value but the present one. POSIX lets everyone lower a limit: `ulimit -c 0` and `ulimit -n 256` say "Operation not permitted" though a core dump never happens. Take a lower one for RLIMIT_CORE, which is met already; the others can't be kept and stay refused.
- **A large write isn't one write.** libc cuts it into 16 KiB calls (`IO_CHUNK`, `files.c:16`; `CHUNK`, `sockets.c:18`), a read into 1 MiB ones. Two programs that append 100 KB each to one log interleave in pieces; on Linux each stays whole. For whoever takes 20261221-152835-window-frame-writes, which has the cost.
- **A directory in use never forgets.** `insert` (`fs.c:219`) closes the gaps removals leave only while nobody has the directory open, and a shell's working directory is open. Each temporary file made and removed in `/workspace` leaves 8 bytes, and each listing walks them.
- **Flags dropped silently.** `open_flags` (`files.c:245`) ignores O_TMPFILE's own bit and O_SYNC and O_DIRECT; `O_TMPFILE` then opens the directory and fails EISDIR (right by luck), while `fcntl(F_SETFL)` refuses O_SYNC with EINVAL, where Linux ignores it.
- **Times before 1970 wrap.** `encode_stat` multiplies a signed second into an unsigned nanosecond, so a file dated 1969 by `tar` reads as the year 2554.

## Ways to reconcile
1. Recommended: the first two with the next batch, a few lines each; the others when their file is open. Or a line each in `docs/process-model.md` under "Unsupported".

## Done when
`python3 -c "import os; a, b = os.pipe(), os.pipe(); print(os.path.sameopenfile(a[0], b[0]))"` prints False and `ulimit -c 0` is silent.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
