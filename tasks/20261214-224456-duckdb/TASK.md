# DuckDB as a package: SQL straight over CSV, JSON, Parquet and SQLite files

- STATUS: CLOSED
- PRIORITY: 450
- TAGS: packages,building-block,0.1.11

The owner, 14 December: building blocks like ffmpeg are "exactly what I'm talking about. This is the
product." DuckDB is to data what ffmpeg is to media: one tool an agent already knows (SQL) that reads
CSV, JSON, Parquet, Excel and SQLite files in place, joins and aggregates them fast.

Done when: `duckdb` (CLI) runs in Dolly from amy, with the Python module if cheap; a browser test
queries a CSV, a Parquet and a JSON file and joins them, 10 of 10 alone per browser; size and speed
against native on this machine recorded here. Upstream builds for Wasm (duckdb-wasm, wasm32): note
what wasm64 and threads needed.

## Done (lane A, 15 December 2026; feature/duckdb)

Evidence: `work/evidence-2026-12-15/duckdb/`. DuckDB 2.0.1 (8d78114e90), demos/duckdb.

- Works: the `duckdb` shell from amy (`amy install duckdb`, nena enables threads@0), with the
  extensions upstream links in: core functions, Parquet, JSON, ICU's time zones and collations.
  CSV, JSON and Parquet read and written in place, joined; 4 worker threads, memory limit 12.7 GiB
  (80% of the 16 GiB a process may grow to). duckdb-browser (a CSV, a JSON file and a Parquet file
  DuckDB wrote, joined; the Parquet footer's schema) 10 of 10 alone per browser (`series/runs.log`).
- Not there: extensions beyond those four. `INSTALL`/`LOAD` are off (`ENABLE_EXTENSION_LOAD=OFF`): a
  session has no sockets, and upstream's builds are another machine's code. So no SQLite, Excel or
  httpfs reader (sqlite_scanner and excel are out-of-tree extensions fetched by git at configure
  time); a SQLite database goes through the sqlite package's `.dump`. The Python module is not
  built: it is its own project (duckdb-python, pybind11 and scikit-build-core), not cheap.
- What wasm64 and threads needed (upstream's own Wasm build, duckdb-wasm, is Emscripten wasm32 and
  was not used: Dolly's cc builds the native CMake project):
  - no jemalloc (`ENABLE_JEMALLOC=OFF`), which has no wasm64 port (`LG_QUANTUM` undefined);
  - `-pthread`: CMake's FindThreads adds none where the libc holds pthreads, and without it the
    executable records no threads@0, so it ran no worker thread and, unthreaded, its memory was
    the 19.5 MB it starts with, of which DuckDB took 80% (15.5 MiB) as its limit: the first join
    ran out of memory;
  - `sched_getcpu`, which DuckDB's scheduler calls under `_GNU_SOURCE` and Dolly's libc leaves out
    (link error): a recipe object answers ENOSYS, and DuckDB keys its caches by thread.
- Size: the package is 78.0 MB (the executable 77.6 MB; upstream's native Linux x86-64 one is 78.1
  MB). Built in Chrome in 580 s, peak 4.9 GB (bigbuild slot); in a Donna session the same build took
  12 min at -j8.
- Speed against native (bench/bench.sql: 2 million rows made, written as Parquet and CSV, read and
  aggregated, a self-join; upstream's x86-64 binary on CPUs 8-15): each statement 1.4x to 5.6x
  native's wall time; the whole run 0.99 s in Chrome and 1.26 s in Firefox against 0.31 s native,
  most of the difference the 78 MB executable's start (`bench/`).
- For the core: (1) Dolly's libc declares `sched_getcpu` (musl's header) but omitted it; the
  core round's libc has musl's, which answers ENOSYS, and the recipe's is gone (core/queue). (2) Every threaded CMake build in Dolly needs `-pthread` by hand: the
  cmake-build toolchain could prefer it (`THREADS_PREFER_PTHREAD_FLAG`). (3) Donna disagrees with
  the page: there a threaded process's memory does not take its maximum at start, so
  `sysconf(_SC_PHYS_PAGES)` reports what it has grown to (a probe: 281 MB in Donna, 16 GiB in
  Chrome), and DuckDB would take a small limit there.

## The SQLite and Excel readers (lane A, 15 December 2026; feature/duckdb-readers)

Evidence: `work/evidence-2026-12-15/duckdb-readers/`. Built into the shell as Parquet is, from the
commits DuckDB 2.0.1's `.github/config` pins: sqlite_scanner (with its database-connector
submodule) and duckdb-excel, through `DUCKDB_EXTENSION_CONFIGS`. `ATTACH 'f.sqlite' (TYPE
sqlite)` reads and writes a SQLite database; `read_xlsx` reads a workbook and `COPY ... (FORMAT
xlsx)` writes one. duckdb-browser now also attaches a database sqlite3 wrote and joins it with
the CSV, and writes the totals as a workbook and reads them back: 10 of 10 alone per browser
(`series/runs.log`; 8 to 12 s a run in Chrome, 12 to 18 s in Firefox).

- The Excel reader needs minizip-ng as its vcpkg port builds it (`MZ_LIB_SUFFIX=-ng`, zlib alone):
  the recipe builds it from the tools demo's pin, over the expat and zlib packages.
- One patch: the reader names a calendar field `ERA`, which musl's `<langinfo.h>` defines as a
  macro (`excel-langinfo-era.patch`, an `#undef`). glibc's `ERA` is an enumerator, so upstream's
  Linux builds never meet it.
- Size: the package 81.7 MB (78.0 MB before). Built in Chrome in 1,585 s beside round 11p and
  another build (586 s alone with the SQLite reader only), peak 4.8 GB.

## Closed (17 December 2026)

In main with round 11q's merge (d0855cbe7), which passed every suite: the branches above are ancestors of
main. Verified with `git merge-base --is-ancestor`.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
