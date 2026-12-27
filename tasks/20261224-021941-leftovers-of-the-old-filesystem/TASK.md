# The kernel still works around a filesystem it no longer has

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,core,kernel,cleanup,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. Follows from 20261215-072154-no-emscripten (closed), which brought `kernel/fs.c`.

## The finding
`kernel/fs.c` is Dolly's own, but its users treat it as the one before.

- **Sockets.** "WasmFS has no socket node" (`process-kernel.h:157`): a bound path is an empty regular file with the sticky bit, set by `fchmod` (`sockets.c:198`), decoded again in `stable_file_type` and masked out of the mode in `encode_stat` (`process-kernel.c:1448, 1476`). `fs.c` can have a socket kind in one line.
- **/dev.** "WasmFS makes /dev read-only": `dolly_kernel_make_device` (225) stats `/dev`, makes it writable, makes the file and puts the mode back. `fs.c` checks no mode.
- **Retries that never happen.** Loops on EINTR in `fd_read`, `fd_pread`, `fd_write` (1609, 1630, 1744), `fs-record.h:40, 55`, `system-snapshot.c:399`, and "EAGAIN, so defer" for a file (1610, 1745). `fs.c` returns neither error. A deferral there would hang the caller.
- **Answered twice.** `fill_statfs` with `__dolly_sys_statfs` and `fstatfs` in `fs.c:1137-1160`: nothing in the kernel calls `statfs`; processes get `encode_filesystem_stat` (`process-kernel.c:1485`), which says type 0 and no inode limit where the other says TMPFS and 1,048,576.
- **Unreachable.** O_PATH (seven places) and RENAME_NOREPLACE in `fs.c`: the contract has no flag for either and the kernel passes none. libc answers `renameat2` with flags EINVAL, and drops O_PATH without a word: `open(link, O_PATH|O_NOFOLLOW)` gives ELOOP.
- **By hand in two places.** `struct kstat` in `fs.c:33` and `libc/musl/arch/dolly/kstat.h`: a field moved in one breaks every `stat` in the kernel. `BLOCK` in `fs.c:60` and DOLLY_FS_BLOCK_SIZE in the supervisor's WAT: no check joins them, and the page reads executables by it.

## Ways to reconcile
1. Recommended: take it all out in one commit with the next kernel change; about 80 lines less, a `_Static_assert` or an include for the last pair. Either give the contract a NOREPLACE flag (coreutils' `mv -n` wants it) or delete the branch.

## Done when
`kernel/` has no `S_ISVTX`, no `chmod("/dev")` and no EINTR loop; the lifecycle, sockets and image tests pass.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
