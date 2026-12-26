# The memory a program is told it has is its limit with threads, and its present size without

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,core,libc,memory,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed. DuckDB's numbers are from 20261214-224456-duckdb (closed), whose three points for the core include this one for Donna only.

## The finding
`sysinfo` (`libc/musl/src/dolly/identity.c`), and so `sysconf(_SC_PHYS_PAGES)` and `_SC_AVPHYS_PAGES`, gives `__builtin_wasm_memory_size` as total and as free memory. A threaded program's memory takes its
maximum at the start, so it reads its ceiling, 16 GiB. An unthreaded one's grows as used, so it reads what it holds at that moment.

- DuckDB without threads took 80 % of 19.5 MB as its limit, and its first join ran out of memory. With threads: 12.7 GiB.
- In Donna, where threaded memory grows too, the same program reads 281 MB.
- `free` equals `total` always: a threaded program that has used 15 of 16 GiB reads 16 GiB free.
- libuv's port answers 0 to all four of its memory questions (`demos/cmake/libuv/platform.c`), its word for "unknown".

The kernel knows better: each process's ceiling and size (`dolly_process_memory_ceiling`, shown in `/proc/memory`) and its address limit, which `getrlimit(RLIMIT_AS)` already asks for (`MEMORY_LIMIT`). On an iPhone
that limit is 512 MiB; the unthreaded program sees neither.

## Ways to reconcile
1. Recommended: total is the program's declared maximum or its address limit, whichever is less; free is that less the heap's break (`__dolly_heap_break`, in the process). The page grows no more than the program's
   declared maximum, which the linker can define as a symbol. libc and maybe `cc`; no contract change; the seed. Then libuv's four zeros can go.
2. Read `/proc/memory` from libc. No new fact, but text in a libc.

## Done when
One source built with and without `-pthread` prints the same total, which is the smaller of its maximum and `ulimit -v`, and less free after a 100 MB `malloc` it touched.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
