# Sources and bootstrap

Outside the browser, an external toolchain builds only the kernel and the
seed's libc and bootstrap. Every ordinary program, the seed's compiler among them, is compiled
inside Dolly from pinned source during an image build. This page lists the
bootstrap exceptions, how inputs are pinned, and what the core ports support.

```mermaid
flowchart TD
  pins["config/source-pins.sh + package-lock.json"] --> prep["fetch and prepare scripts: verified .cache checkouts"]
  prep --> runtime["npm run build:runtime: kernel dolly.wasm, seed dolly.data"]
  prep --> static["prepare-image-sources.sh: dist/static inputs, deterministic ustar"]
  runtime --> images["in-browser image builds (dollyfile.md)"]
  static -- "SOURCE by site path, SHA-256 pinned" --> images
```

## Bootstrap exceptions

| Component | Built outside Dolly | Result |
| --- | --- | --- |
| Emscripten 6.0.8 | Digest-pinned container links the kernel, process sysroot, gate and seed ([`CMakeLists.txt`](../toolchain/CMakeLists.txt), [`build.sh`](../scripts/build.sh)) | Kernel plus process libc with its compiler-rt builtins, which the first link needs; the seed holds headers and the Dollyfile engine source, which [`bootstrap.c`](../programs/bootstrap.c) compiles before the first recipe |
| Bison 3.8.2 | Built natively on the host ([`build-bison.sh`](../scripts/build-bison.sh)); [`generate-awk.sh`](../scripts/generate-awk.sh) runs it on One True Awk's `awkgram.y` | `awkgram.tab.c` and `awkgram.tab.h`, which `system-tools` compiles into `/bin/awk` |
| Zig 0.17.0 | The host's Zig ran libghostty-vt's build graph once; its output is committed in [`programs/ghostty/generated/`](../programs/ghostty/generated/README.md) | The two options modules and `wuffs-c.zig`, translate-c's output for Wuffs' header, which `ghostty-build` compiles |

libc++, libc++abi and libunwind are not among them: [`Dollyfile-system-build`](../Dollyfile-system-build)
compiles Emscripten's pinned copy with the flags of Emscripten's own build,
before the first C++ program. The container's build of them names what an
`-rdynamic` host exports ([`prepare-process-sysroot.sh`](../scripts/prepare-process-sysroot.sh)).

The libc's and libc++'s headers, and libc++'s sources, are staged with their
`__EMSCRIPTEN__` tests renamed to `__dolly__`, and LLVM generates code under the
libc's triple, `wasm64-unknown-emscripten`; a program sees neither name
([process model](process-model.md#executables)).

Host preparation may configure and patch pinned trees deterministically and
reviewably, but must not compile the programs an image claims to build.

## The seed's compiler

`cc`, `c++`, `ld` and `ar` spawn one executable, Clang and LLD of LLVM 24 with
Dolly's driver ([`compiler.cpp`](../programs/compiler.cpp)), as a private process.
It is built inside Dolly by the previous seed's compiler: the `llvm` demo's
images compile LLVM from `DOLLY_LLVM_COMMIT` (`llvm-tablegen`, `llvm-build`)
and link the compiler without its names (`llvm-cc`).
`demos/llvm/pin-seed-compiler.mjs` puts that compiler and Clang's resource
headers, as `llvm-build` generated them, at their seed paths in one archive,
pinned in [`source-pins.sh`](../config/source-pins.sh) (`DOLLY_SEED_COMPILER_*`).
[`build.sh`](../scripts/build.sh) takes the archive by that SHA-256 alone and
checks the compiler against `dolly-process-0`.

- The recipes are the one part of the core's bootstrap that lives in a demo:
  `llvm-tablegen` configures LLVM with CMake and Python, which are demos too.
  Nothing of the core reads them; it reads the pin alone.
- A checkout without the archive downloads it from the GitHub release that
  carries it: every release uploads the seeds it was built with, this one and
  the Rust and Go demos' ([below](#the-rust-and-go-seeds)).
- Changing the compiler (its driver, the LLVM pin, the libc it links) takes a
  round: build `llvm-cc` with the current seed, pin it, rebuild the runtime and
  the catalog. `llvm-cc` built by the new seed gives the pinned bytes again, or
  is pinned for another round.
- The compiler writes the digests of `dolly-process-0` and
  `dolly-kernel-plugin-0` into what it links. A new kernel plugin contract is
  such a round. A new process contract that only adds operations and layouts
  starts with a bootstrap exception: after the runtime build has refused the
  seed compiler's stamp, [`restamp-seed-compiler.mjs`](../scripts/restamp-seed-compiler.mjs)
  writes the new digest into the two places the pinned compiler holds the
  old one, its stamp and the copy it writes into what it links, and pins the
  result. Its own libc stays the old contract's, which is sound only because
  every operation it calls is unchanged. The round then builds `llvm-cc`
  under the new contract and pins that, and no restamped compiler is left.
- The first compiler built inside Dolly was linked by a seed whose compiler
  was a host build of the same sources and driver (`scripts/build-toolchain.sh`,
  last in commit `3fc9d5da`); a bootstrap from nothing starts there.

## The Rust and Go seeds

Rust and Go are written in themselves, so their demos' images start from a
compiler of the previous round, pinned like the C seed's, in the demo's
`source-pins.sh`: `demos/rust/pin-seed.mjs` archives `rust-build`'s rustc and
standard library with the `cargo` package's Cargo (`DOLLY_RUST_SEED_*`),
`demos/go/pin-seed.mjs` the `go` package's commands (`DOLLY_GO_SEED_*`).
Staging ([`seed-archive.mjs`](../scripts/seed-archive.mjs)) takes each by its
SHA-256 alone and refuses one whose executables are for another process
contract or host module.

- A round pins the three seeds after its images; one that leaves them
  unchanged is their fixed point. A crate or Go patch, a libc or a contract
  change rebuilds images, as for C, and the next round's seeds are their
  result.
- For a process contract or host module that only adds, `node
  scripts/seed-archive.mjs restamp DOLLY_RUST_SEED` (and `DOLLY_GO_SEED`)
  writes the new digests wherever the seed's executables hold the old ones:
  their stamps, their `dolly.host` records, and the copy Go's linker writes
  into what it links. The round's builds replace the restamped seeds. Go's
  linker is built with the current digests: staging writes them into its
  source (`zdolly.go`).
- The first of each was taken from 0.1.7's images, which seeds built on the
  host had built: Rust's cross-built in Podman
  (`demos/rust/build-rust-toolchain.sh`, last in commit `6a610431`), Go's by
  `demos/go/build-go-toolchain.sh`, which stays for rclone's staging. A
  bootstrap from nothing starts there.

## Pins and identity

- Upstream versions, URLs and archive digests live in
  [`source-pins.sh`](../config/source-pins.sh) for what the core reads, in each
  demo's `demos/DEMO/source-pins.sh`, which it sources, and in the npm
  lockfile. Dollyfiles pin the exact served bytes, since preparation can change
  bytes without changing upstream.
- [`prepare-image-sources.sh`](../scripts/prepare-image-sources.sh) stages the
  selected catalog's inputs (each demo adds a `prepare-sources.sh` hook);
  [`generate-routes.mjs`](../scripts/generate-routes.mjs) checks every
  site-path `SOURCE` row against its bytes. Only those rows and module texts are
  trusted build inputs; adding one means referencing it from a recipe.
- [`build-source-tar.mjs`](../scripts/build-source-tar.mjs) writes deterministic
  ustar archives (regular files only, fixed metadata, no host paths). The in-Dolly
  `/bin/tar` ([`Dollyfile-system-build`](../Dollyfile-system-build)) extracts only regular files and
  directories inside WasmFS.
- [`write-build-id.mjs`](../scripts/write-build-id.mjs) derives two identities.
  The image build ID covers the seed (`dist/dolly.data`), the process-side
  contracts the module manifests name (`process`) and the kernel-plugin and
  image contracts; images and caches use it, so kernel-only changes reuse
  images. The runtime build ID adds the kernel bytes; sessions require it.
- Preparation writes to unique staging paths and publishes completed,
  verified results atomically.

## Core ports

| Family | Support | Limits |
| --- | --- | --- |
| Slop, sbase, Dolly commands | Shell scripts and POSIX file/text tools ([Slop](slop.md)) | Not Bash; POSIX flags, not GNU |
| C/C++ | Clang/LLD, archives, libc++, process-local DSOs with `dso@0`, `-pthread` with `threads@0` | No native target or `fork` |
| Make, Ninja | GNU Make 4.4.1 and Samurai 1.3 | Ninja runs two jobs unless told `-j N`: libc counts one processor without `-pthread` |
| Git, curl | Git 2.55, local and over HTTP by Fetch-backed libcurl ([HTTP](http.md)) | CORS applies; no sockets; clean/smudge filters unported |
| Awk, zlib, gzip | One True Awk (Bison output prepared outside), zlib 1.3.2, Dolly `gzip` | |
| Time zones | IANA's database 2026f, compiled by its own `zic` (`tzdata`, which `core` installs); `TZ` names a zone, the browser's, which the runtime hands over | No zone without the package: libc then shows UTC |
| less | less 692 over GNU termcap 1.3.1, from upstream's archives; the recipe states what `configure` would find | No later less: from 701 on it asks termcap for a key before `tgetent` when its output is not a terminal, which termcap 1.3.1 does not survive |
| Zig, Ghostty | Zig 0.17 built from source by `cc`; source-built terminal ([display](display.md#zig-and-the-ghostty-build)) | Builder images only; Zig emits only C |

Everything above Dolly's core (Python, JavaScript and Pi, Neovim, Rust, games) is
a demo under `demos/`, listed in `demos/README.md`.

## Reproducibility

`npm run image -- system-build --reproducible` compares two cold browser builds and
a cached build. With the pinned toolchain and browser, compiler scratch files are
named by their output path and LLD section merging is fixed, so the snapshots
match. Cross-browser bit reproducibility is not claimed; every input byte is
still pinned and verified.
