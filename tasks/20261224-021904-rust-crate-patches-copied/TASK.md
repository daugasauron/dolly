# Each Rust workspace carries its own copies of the same crate patches, and a user's own project gets none of them

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,rust,cleanup,unlock,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
Rust's target is `os = "emscripten"` (decided, tasks/20261116-141316-ports-06: 37 patches, 178 lines then). Today 46 patch files add 268 lines naming it.
The decision is not questioned here; how the patches are kept is. The same crate is patched again for each workspace:

| crate | files | difference |
| --- | --- | --- |
| `cc` | `demos/codex/config/cc.patch`, `demos/craft/config/patches/cc-1.5.1.patch`, `cc-1.6.0.patch`, `demos/padu/config/patches/cc.patch` | line numbers and order; 113 to 120 lines each |
| `mio` | codex, craft | context lines only |
| `tokio` | `demos/codex/config/tokio-target.patch`, `demos/craft/config/patches/tokio-1.54.1.patch`, `demos/padu/config/patches/tokio.patch` | the first two by version; codex's and padu's the same but for context |
| `zlib-rs` | rust, craft | context only |
| `open` | `demos/craft/config/patches/open-5.4.5.patch`, `demos/typst/open-emscripten.patch` | by version |
| `libc` | `demos/rust/toolchain/libc-0.2.185.patch`, `libc-0.2.186.patch` | |

Six scripts write the function `apply` again and list by hand which patch goes on which crate version (`demos/{rust,codex,craft,padu,pi-gpui,typst}`,
734 lines together), beside the shared `demos/rust/rust_sources.py`. `nix` is patched by a file for `fd` and by Python string replacement for Codex
(`demos/codex/prepare-codex-sources.py`). `rust_sources.py` was made to share this and shares fetching, `libc` and the licences only.

The larger cost is outside the repository: `vendor-crates`, the one way a session gets crates.io's crates, patches `libc` alone
(`demos/rust/vendor-crates.mjs:247-257`). So a user's or an agent's project that depends on `tokio` with `net`, `mio`, `ring` or `socket2` meets the errors
these patches mend, though the answer lies in Dolly's tree. (From the code: `tokio`'s and `mio`'s `compile_error` for this target; no such project was built.)

## Ways to reconcile
1. Recommended: one folder, `demos/rust/config/crates/NAME-VERSIONS.patch`, and one function in `rust_sources.py` that, after `vendor`, applies to each locked
   crate the patch whose version range holds, and fails where a known crate has a version no patch fits. A workspace keeps only what is its own. Then the `rust` package installs
   that folder and `vendor-crates` does the same. Rebuilds the Rust demos only, not the seed.
2. `"os": "dolly"`: a port of std and `libc`; larger, already decided against.

## Done when
`git ls-files | grep -c '/cc.*\.patch'` is at most 2, no `prepare-*-sources.py` defines `apply`, and in a session `cargo add tokio --features net,rt`, `vendor-crates`, `cargo build` ends with a program.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
