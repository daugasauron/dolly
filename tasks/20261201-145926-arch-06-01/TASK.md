# Rust names the platform Dolly: target_os, std and the libc crate

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: libc,arch-06,rust

From the design of Dolly's own libc (`tasks/20261201-093700-arch-06`,
`work/libc-evidence/DESIGN.md` 2.4).

## What it is

Rust builds for a target file that says `os: emscripten` and
`llvm-target: wasm64-unknown-emscripten` (`demos/rust/toolchain/wasm64-emscripten-probe.json`),
with a 174-line patch of the `libc` crate's Emscripten module
(`demos/rust/toolchain/libc-0.2.186.patch`) and crate patches keyed on
`target_os = "emscripten"` (`demos/rust/config/patches/`: ring, nix, jiff, socket2, jobserver).
The libc design gives C and C++ the triple `wasm64-unknown-dolly` and removes Emscripten from
what programs link. Rust then still calls the platform Emscripten in its own sources.

## State, 2 December 2026

Not started. It waits for arch-06's round 1 (the new libc in the seed). Within arch-06 Rust
only follows the libc's layouts: the `libc` crate patch takes the changed types (`struct stat`,
`dev_t`, `blkcnt_t`, `clock_t`, `suseconds_t`, `pthread_attr_t`), and the target keeps its
Emscripten names.

## What is left

- A target `wasm64-unknown-dolly` in rustc (`os: dolly`, families `unix` and `wasm`,
  `env: musl`), on LLVM's Dolly OS (arch-06 step 10; Rust links LLVM 22, so the patch is
  carried there too).
- `std`: `target_os = "dolly"` wherever the Unix code lists operating systems; panics unwind by
  WebAssembly exceptions without Emscripten's module.
- The `libc` crate: a Dolly module with the libc's layouts, in place of the patched Emscripten one.
- Every vendored crate that lists operating systems (the patches above are the known ones).
- Its own seed rounds: rustc with the new target built by the seed's rustc, then by itself.

## Done when

`rustc --print cfg` in the `rust` image shows `target_os="dolly"`, no patch under
`demos/rust` names Emscripten, the Rust demos' tests pass, and `rust-build` reproduces its seed.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 2 December. An audit finding not taken up.
