# SQLite is made safe without shared memory in three ways, and the package's way locks other programs out

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,agent-experience,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
SQLite's write-ahead log needs an index shared between processes by `mmap`; here a mapping is a copy (`docs/process-model.md:84`), and it succeeds, so SQLite cannot notice. Three answers:
- the `sqlite` package, which Python uses too: `SQLITE_DEFAULT_LOCKING_MODE=1`, a database stays locked by the process that has it open (`demos/tools/Dollyfile-sqlite:11-14,52`);
- Codex: no log, one connection and the lock-file method `unix-dotfile` (`demos/codex/config/sqlite-options.patch`). Locks of files work in Dolly now (`libc/musl/src/dolly/descriptors.c:131-206`), so
  the lock file and probably the single connection have lost their reason;
- Padu: `journal_mode = DELETE`, `synchronous = OFF` (`demos/padu/config/padu.patch:1268-1273`), with ordinary locks.

What the package's way costs: by SQLite's documentation a connection in exclusive mode keeps the lock after its first write until it closes. A Python web server that has written to `app.db` and stays up makes
`sqlite3 app.db .tables` in the next shell say "database is locked". That is an everyday thing for an agent to do. A Rust program with SQLite built in and the log on has no guard at all and may read
stale data or damage the file (a guess from the mapping's meaning; not tried).

## Ways to reconcile
1. Recommended: build the package with `SQLITE_OMIT_WAL` and SQLite's normal locking: asked for the log it keeps the rollback journal and says so, which is its documented answer, and programs share a database.
   Rebuilds `sqlite` and what links it. Codex drops `unix-dotfile`; Codex and Padu then need no more than the same define for `libsqlite3-sys` (`LIBSQLITE3_FLAGS`).
2. libc refuses a writable shared mapping of a file: honest for every program, but it breaks those that map, write and `msync` alone. Core.

## Done when
In a session, a Python program that has inserted a row and still runs does not keep `sqlite3` from reading and writing the same file, and `PRAGMA journal_mode=WAL` answers `delete`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
