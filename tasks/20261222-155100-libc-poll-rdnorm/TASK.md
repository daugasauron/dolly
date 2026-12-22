# libc's poll ignores POLLRDNORM, and a threaded program starts at 270 MiB

- STATUS: OPEN
- PRIORITY: 80
- TAGS: libc,0.1.12

Both found by Padu's port (20261222-035650-pi-gpui-and-padu); both are libc's, for the next batch that
rebuilds it.

1. `poll` (libc/musl/src/dolly/descriptors.c) maps POLLIN, POLLOUT and POLLPRI only. An entry that asks
   for POLLRDNORM alone never wakes and no error says so. POSIX's POLLRDNORM is POLLIN's synonym here, and
   POLLWRNORM POLLOUT's. Rust's `polling` crate waits on its wake-up pipe with POLLRDNORM alone (3.11.0,
   src/poll.rs:717), so a thread in its `wait` is not woken by `notify`. Padu patches the crate
   (demos/padu/config/patches/polling.patch); the patch goes when libc answers.
   Seen: a command typed into Padu's terminal is not echoed. Read in the source, not yet confirmed by
   the patched build.
   Done when: a libc test polls a pipe with each synonym alone.
2. mimalloc reserves its first arena before it can read the environment: 1 GiB, a quarter of it where
   memory cannot be reserved virtually. An idle `padu-daemon` counts 283,115,520 bytes in /proc/memory,
   the same with MIMALLOC_ARENA_RESERVE from 16 to 128 MiB. That the arena is the 256 MiB of it is an
   inference from arena.c and the size. Not measured: how much of it a browser really commits.
