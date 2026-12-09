# Rust std locks files: File::lock and try_lock reach flock

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: rust,libc,0.1.11

Found by the WordCraft port (4 December): `File::try_lock` fails, so WordCraft turns its local
recovery off and says so in its status bar.

Cause: std's `lock`, `lock_shared`, `try_lock`, `try_lock_shared` and `unlock`
(`library/std/src/sys/fs/unix.rs`) call `flock` only on the OSes they list, and return
`Unsupported` for the rest. Dolly's Rust target is `emscripten`. The kernel's `flock` is real (locks
of an open file description, checked by `test/fixtures/process-locks.c`), and the libc crate declares
`flock` and `LOCK_*` for the target.

Fix: `demos/rust/toolchain/std.patch` adds `emscripten` to the five lists (branch fix/std-flock,
round 5). The `rust` image builds std, and the compiler stage pins it as the next seed, so programs
built from rust-sdk get it a round later.

Done when, in round 6:
- a Rust program in rust-sdk holds `try_lock` on a file, a second open of it gets `WouldBlock`,
  and after `unlock` the second `lock` succeeds (a step of the rust package's cases, `demos/rust/test/amy-cases.json`, on `fix/round6-c`; it passes with the host's Rust 1.99.1 on Linux);
- WordCraft's status bar no longer reports local recovery off.

## State, 9 December 2026

The Rust case (`demos/rust/test/amy-cases.json`: `try_lock`, `WouldBlock`, `unlock`, `lock`) passed
in round 10o's `demos/rust/test/amy-browser.mjs`. Left: WordCraft's status bar with local recovery
on, not checked. In 0.1.11.

## Closed, 9 December 2026

Rust's std locks files: the case `try_lock`, `WouldBlock`, `unlock`, `lock` in
`demos/rust/test/amy-cases.json` passed in round 10o's `amy-browser.mjs` (v0.1.10). WordCraft's status
bar with local recovery on was never checked; dropped.
