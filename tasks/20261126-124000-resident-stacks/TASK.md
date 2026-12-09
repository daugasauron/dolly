# A thread's stack and an anonymous mapping are resident from their start

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: core,libc,memory

Found by the Ladybird agent (2026-11-26): every page of every thread's stack is resident from the
thread's creation, as is every page of an anonymous mapping. Ladybird's helpers ask for 8 MiB stacks
and its other threads for 2 MiB, about 60 MiB resident at 13 to 19 threads, plus 8 MiB a tab, mostly
never touched.

- `host/threads/pthreads.c` allocates a thread's block (header, TLS, TSD, stack) with
  `posix_memalign` and zeroed all of it.
- `process/mmap.c` allocates an anonymous mapping with `posix_memalign` and zeroed all of it.

A page nothing wrote reads zero: memory.grow's, and a memory's pages past the break, which is most
of a threaded program's memory (made at its maximum, 8 GiB). The browser makes such a page resident
when it is written, not when it is read.

The fix, on `fix/core-0.1.9-mmap`:
- A thread's block zeroes its header, TLS and TSD only; a stack needs no zeroing.
- A mapping's pages are read, and only one that is not zero is zeroed: a page reused from the
  allocator is zeroed as before, one nothing wrote stays untouched.

Measured with `build/mmap-evidence/fixtures/resident.c` of the `fix/category-apps` tree
(`bin/resident.mjs`), linked with the round's seed libc and with this branch's `mmap.o` and
`threads.o` first. The program fills 24 MiB of heap first, then holds each step 10 s. Read: the
resident part of the program's own memory mapping in the browser's processes (`/proc/PID/smaps`):

| MiB more resident after | Chromium, seed | Chromium, fixed | Firefox, seed | Firefox, fixed |
|---|---|---|---|---|
| a thread with an 8 MiB stack (`-pthread`) | 8.1 | 0.1 | 8.1 | 0.1 |
| an 8 MiB anonymous map (`-pthread`) | 8.0 | 0.0 | 8.0 | 0.0 |
| writing the map (`-pthread`) | 0.0 | 8.0 | 0.0 | 8.0 |
| an 8 MiB anonymous map (plain) | 8.0 | 0.0 | 8.0 | 0.0 |
| writing the map (plain) | 0.0 | 8.0 | 0.0 | 8.0 |

Then mappings made, written, unmapped and made again, between allocations and of sizes that are
not whole pages, all read zero, and a thread made again in a reused block finds its TLS and TSD
zero (`ZERO-CHECKS PASSED`, both browsers, both builds).

## Done when

The fix is in a seed, and Ladybird's tab memory with 1 and 3 tabs is measured before and after it.

## State, 5 December 2026

The fix (`117bad506`) was in v0.1.9's seed, measured above. Dolly's own libc, in main since
arch-06's rounds, keeps it: `libc/musl/src/dolly/mmap.c` zeroes only the pages of a reused block
that are not zero (`zero_written_pages`), and `libc/musl/src/thread/dolly/pthread_create.c` zeroes
a thread's header, TLS and TSD, not its stack; `process/mmap.c` and `host/threads/pthreads.c` are
gone. Left: the `resident.c` fixture (`bin/resident.mjs`, in
`work/evidence-2026-11-27/category-apps/mmap-evidence/`) run on the new libc, and Ladybird's tab
memory with 1 and 3 tabs on it, now on its Qt front end. Nothing was measured since 2 December.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Memory accounting; not a focus.
