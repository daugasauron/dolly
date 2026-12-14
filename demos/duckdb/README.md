# DuckDB

DuckDB 2.0.1 from its release's sources, unchanged, built inside Dolly by its own CMake project, as
the `duckdb` package: `amy install duckdb`. SQL straight over files: CSV, JSON and Parquet are read
and written in place (`select * from 'orders.csv'`), joined and aggregated.

## Images

- `duckdb`: DuckDB's shell, SQL over CSV, JSON and Parquet files.

The shell has the extensions upstream links into it: core functions, Parquet, JSON, and ICU's
time zones, calendars and collations; and the SQLite and Excel readers, from their own
repositories (with minizip-ng and the `expat` and `zlib` packages, linked in).

## Use

- `duckdb FILE.duckdb` keeps a database in the session's files; without a file it is in memory.
  `duckdb -c "SQL"` runs one statement, `-csv`, `-json` and `-markdown` choose the output.
- `ATTACH 'shop.sqlite' AS shop (TYPE sqlite)` reads and writes a SQLite database.
- `read_xlsx('book.xlsx')` reads a workbook's sheet and `COPY ... TO 'book.xlsx' (FORMAT xlsx)`
  writes one.
- No other extension: `INSTALL` and `LOAD` are refused (`ENABLE_EXTENSION_LOAD=OFF`), as a session
  has no sockets and upstream's builds are another machine's code. So `httpfs` URLs are not read.
- Queries run threads: an image that installs the package declares `threads@0`, as `default`
  does.

## Building

[`Dollyfile-duckdb`](Dollyfile-duckdb) runs upstream's CMake in the `cmake-build` toolchain, without
jemalloc (no wasm64 port) and with a `sched_getcpu` that answers ENOSYS, which Dolly's libc leaves
out and DuckDB's scheduler calls under `_GNU_SOURCE`; it then keys its caches by thread, as
upstream does where there is no CPU number. [`prepare-sources.sh`](prepare-sources.sh) stages the
release without its tests, benchmarks and data, with its licence and its vendored libraries'.

[`duckdb-browser.mjs`](test/duckdb-browser.mjs) installs the package into `default`, writes a
Parquet file from a CSV and reads its schema back, and joins a CSV, a JSON file and the Parquet
file in one query.
