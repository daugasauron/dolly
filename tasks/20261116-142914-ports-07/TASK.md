# Rust's and Go's seeds stay host builds that core changes re-trigger, while Dolly rebuilds both itself; the C compiler's seed is its own previous build

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,ports,rust,go,bootstrap,0.1.8

## State, 5 December 2026

Done (`ws/seeds`, in main since 0.1.8): the Rust and Go seeds are Dolly's own builds of the
previous round, pinned by digest at the release's asset URL as the C compiler's is.
- `demos/rust/pin-seed.mjs` archives `rust-build`'s `/opt/rust-sdk` with the `cargo` package's
  Cargo; `demos/go/pin-seed.mjs` the `go` package's ten commands; staging takes each by its pins
  (`scripts/seed-archive.mjs stage`) and refuses one stamped for another contract
  (`seed-archive.mjs restamp` fixes it). `round.sh`'s compiler stage pins all three.
- No host compiler run is left for `rust-build` or `go`: Rust's host build of the seed is gone
  (`57b163e31`); `demos/go/build-go-toolchain.sh` stays for a bootstrap from nothing (it writes the
  pinned Go archive byte for byte). A crate patch or a contract change rebuilds images, the
  seeds restamped (round 5's `6ccd08305`).
- v0.1.8's GitHub release carries its Rust and Go seeds (`dolly-rust-seed-8b77…`,
  `dolly-go-seed-fd1b…`), each fetched back and checked against its pin (21 November).
- Today's pins (`DOLLY_RUST_SEED_*`, `DOLLY_GO_SEED_*`) name `releases/download/v0.1.10/`; their
  bytes are only in the round's `.cache`.

Left for the done-when: a tree without the seeds in `.cache` building `rust-build` and `go` from
the downloaded seeds; no round has done that. After 0.1.10's release uploads the round's seeds,
a fresh checkout's round shows it.

## What

AGENTS.md, bootstrapping direction: "the seed's compiler is the one the previous seed built
inside Dolly". For C that holds: `demos/llvm/pin-seed-compiler.mjs` pins what `llvm-cc` linked,
and a host build of the compiler is only how a bootstrap from nothing starts (`docs/sources.md`).
Rust and Go are recorded as exceptions (`demos/rust/README.md` "The seed", `demos/go/README.md`
"The seed"), and their seeds are rebuilt outside Dolly whenever their keys change:

- Rust: `demos/rust/build-rust-toolchain.sh:13-19` keys the seed on `include/dolly/process.h`,
  `include/dolly/runtime.h`, every file of the process sysroot, `demos/rust/toolchain/*` and every
  crate patch in `demos/rust/config/patches/`; a change rebuilds it in Podman on Linux x86_64
  (LLVM 22 with emcc, rustc, std, Cargo; `toolchain/build-llvm.sh`, `build.sh`, `build-sdk.sh`,
  `build-cargo.sh`, 448 lines of host scripts). Five of the files there only Codex applies
  (`reqwest.patch`, `reqwest-broker.rs`, `serial2.patch`, `sqlx-sqlite.patch`,
  `tokio-target.patch`: `demos/codex/prepare-codex-sources.py:74-107`), so a fix to one of them,
  or a libc change, means a host Rust build before any image, and then the whole Rust chain.
- Go: `demos/go/build-go-toolchain.sh:11-17` keys it on the process contract's and `http@0`'s
  digests; a contract change cross-builds Go again on the host.
- 19 commits from 2026-10-16 to 2026-11-16 touched those inputs (`git log` of
  `include/dolly/process.h`, `include/dolly/runtime.h`, `process/`, `demos/rust/config/patches`,
  `demos/rust/toolchain`).

Measured from the rounds' logs by the build-time audit (`work/round1113/build/round-1113*-evidence/`,
the files' times): round 1113's seed stage rebuilt the Rust seed in 23 min (`runtime.log` ended
08:17:24, `rust-seed.log` "built and validated the complete Rust seed" 08:40:18); round 1113b's Go
seed took 2 min (11:44:46 to 11:46:40). In rounds 1114, 1115 and 1117 the seeds were "verified
cached" in under a second. Round 1114's first attempt stopped on a failed Rust seed after 6 min
(`round-1114-attempt1.log`).

Dolly already rebuilds both from source: `Dollyfile-rust-build` makes a second-generation
rustc with no seed code in it (README "Built inside Dolly"), and `Dollyfile-go:11,22-25` makes
every Go command and fails unless each is byte for byte the seed's. Either result could be the
next seed, pinned by digest as the C compiler's is.

## Smallest fix

Pin the `rust` and `cargo` packages' compiler, standard library and Cargo (and the `go`
package's GOROOT) as the next seeds' archives, uploaded with the release as the seed compiler is;
keep `build-rust-toolchain.sh` and `build-go-toolchain.sh` only for a bootstrap from nothing, and
take crate patches and the libc out of the seed's key. Until then the step that stands alone:
Codex's five patches move to `demos/codex/config/`, beside its other ten, and leave the seed's
key.

## Done when

A fresh checkout builds `rust-build` and `go` from pinned seeds without Podman or a host
compiler run; a crate patch change rebuilds only images, and a contract change takes a round as
the C compiler's does (`docs/sources.md`, "The seed's compiler").

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. An audit finding not taken up.
