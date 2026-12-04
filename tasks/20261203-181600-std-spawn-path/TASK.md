# Rust's std cannot start a program by name once the command's environment changes PATH

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: rust,bug

## Closed (2026-12-04)

Fixed in std.patch by dddb9fc06 (`fix/round3-a`, round 3). Round 3 (`round/seed-3` 9c1a6b7dd)
built GridCraft without the craft apps' `CC`/`AR` setting (`port/gridcraft-std`, on main): ring's
build script, through cc 1.6, passed (`work/night-1201/build/round-seed3-images-1.log`). The rust
package's case (`demos/rust/test/amy-cases.json`: `Command::new("true")` with `env_clear` and a
PATH of its own, and with `env_remove("PATH")`) passed in round 4's demo suite
(`demos/rust/test/amy-browser.mjs: exit 0`, `work/night-1201/build/round-seed4-demos.log`), whose
merge is on main (cd0c9a278).

Found porting GridCraft (tasks/20261203-180432-gridcraft): its ring 0.17's build script, through
cc 1.6.0, failed in Dolly with `command "cc" "-E" ... failed to start: Function not implemented
(os error 52)`. cc 1.6 starts the compiler in an environment of its own (`BuildEnv::apply`:
`env_clear`, then every variable it saved), and Rust's std (`sys/process/unix/unix.rs`,
`posix_spawn`) takes posix_spawn only when the program is a path or PATH is the parent's
(`self.env_saw_path() && !self.program_is_path()` returns `None`); otherwise it forks and
searches PATH in the child. Dolly has no fork, so any Rust program that runs a program by name
with `env_clear`, `env("PATH", ..)` or `env_remove("PATH")` fails with ENOSYS.

GridCraft's staging works around it by configuration: the craft apps' Cargo configuration names the
compiler and archiver by path (`CC = "/bin/cc"`, `AR = "/bin/ar"`, `demos/craft/craft_sources.py`).

Done when Dolly's std (`demos/rust/toolchain/std.patch`) searches the command's own PATH itself
and starts the program it finds with posix_spawn, a test runs `Command::new("true").env_clear()`
with a PATH set in Dolly, and the craft apps' `CC`/`AR` setting is gone. Rebuilds rust-build and
every Rust image, so it goes with a round.
