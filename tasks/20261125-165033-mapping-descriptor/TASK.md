# A read-only shared mapping holds a descriptor the program sees

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: core,libc,0.1.9

Round 019e: `demos/python/test/python-browser.mjs` fails in "descriptor flags, inheritance, pass_fds and
shared offsets" (`demos/python/test/fixtures/python-process.py`): with `close_fds=False` the child
prints `5 0`, the parent's `os.dup` duplicate (fd 5, close-on-exec) open in the child.

It is not the parent's. Measured in the round's python (a probe child listing its own descriptors, in
Chromium): every Python child holds one close-on-exec descriptor of its own, the zone file
`/usr/share/zoneinfo/Asia/Tokyo` (same inode, 213 bytes), at the second free number: 4 when it
inherits nothing, 5 when it inherits fd 3. With `TZ` unset or `UTC` it holds none.

The cause is `process/mmap.c`: a `MAP_SHARED` mapping keeps a `dup` of its descriptor for writeback,
whatever the descriptor's mode. musl maps the zone file `MAP_SHARED`, `PROT_READ`, from an `O_RDONLY`
descriptor, for the life of the process (`__map_file`). Since this round every process has `TZ`
(runtime@0 hands it the browser's zone) and core installs tzdata, so every program that reads the local
time holds that descriptor. Linux's mappings take no descriptor number.

The fix, on `fix/core-0.1.9-mmap` (its tip): a shared mapping of a descriptor not open for writing
keeps none. It can never be written back (`mprotect` to write is `EACCES`, as now); `MADV_DONTNEED` on it
is `ENOTSUP`, as on a private file mapping. `test/fixtures/process-lifecycle.c` checks that the number
is free again. A seed change: every program links it, so it waits for a round that rebuilds the seed.

## Done when

The fix is in a seed, `test/process-browser.mjs` passes, and `python-browser.mjs` passes in both browsers.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): `3ccba0c08` in the seed; `test/process-browser.mjs` and `python-browser.mjs` passed in the round's suites, both browsers.
