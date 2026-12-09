# rustc exports what a loaded library imports, not all 254,215 functions

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: rust,dso,donna,toolchain

Found by Donna (2026-11-12): wasmtime refuses `/opt/rust-sdk/bin/rustc-real`, "failed to
parse WebAssembly module: effective type size exceeds the limit of 1000000". wasmparser
0.263.0 charges each imported or exported function 2 + its parameters + its results and
refuses a module whose sum reaches 1,000,000, a constant with no wasmtime setting.
`rustc-real` has 254,215 exports of its 328,403 functions and 2 imports: 1,194,067. Chrome and
Firefox load it.

## State, 5 December 2026

Done, on main since `fix/compiler-batch` (merged for 0.1.8): `demos/rust/rust-linker.c` links a
host (`-rdynamic`: `rustc-real`, rustdoc's driver) with `-Wl,--no-export-dynamic` (lines 91 and
104), so it exports what `cc -rdynamic` exports explicitly (libc, the allocator, the C++ runtime
of `dynamic-provider.symbols`, `__dolly_dso_allocate`) and the names std's loaded libraries
import. Measured first (18 November, Chromium): a procedural-macro library Cargo built in Dolly
imports 22 names, all from `env`, none of rustc's own functions. Round 5 built `rust-build` with
it and passed `demos/rust/test/rust-browser.mjs` and `vendor-crates-browser.mjs` in Chromium and
Firefox (`work/night-1201/build/round-seed5-demos.log`).

Left: wasmtime parsing the new `rustc-real`. Donna's `tests/cases.rs` still lists
`rustc /tmp/amy.rs` as blocked by this task; run Donna's cases on a round's `rust` package and
drop the entry (a listed step that passes fails that test). The new export count was not taken.

## Do

List the imports of the proc-macro libraries Cargo builds in Dolly (`vendor-crates`, a crate
with `serde_derive`) and keep only those exported from `rustc-real`: an export list in place of
every function, given to the link by its `cc`. No change for Donna's engine: if the imports do
need the compiler's own functions, this is an engine limit and the task closes so.

## Done when

`rustc-real` exports what the libraries it loads import, its proc-macro builds pass in Chromium
and Firefox (`demos/rust/test/vendor-crates-browser.mjs`), and wasmtime parses it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Rust's libraries load with today's exports.
