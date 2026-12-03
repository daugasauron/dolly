# Sources and bootstrap

Outside the browser, a pinned container builds only the kernel. Every program,
the compiler itself among them, is compiled inside Dolly from pinned upstream
source, and so is the C runtime they link: the seed carries it as source.

```mermaid
flowchart TD
  P["source-pins.sh<br/>package-lock.json"] --> C[".cache: verified downloads"]
  C --> RT["npm run build:runtime<br/>kernel + seed (container)"]
  C --> ST["prepare-image-sources.sh<br/>dist/static, deterministic tars"]
  RT & ST --> IMG["image builds in a browser"]
  IMG --> CC["llvm-cc: the next seed compiler"]
  CC -. "pinned for the next round" .-> RT
```

## Bootstrap exceptions

| Built outside Dolly | How | Result |
| --- | --- | --- |
| Kernel | Emscripten 6.0.8 in a digest-pinned container ([`scripts/build.sh`](../scripts/build.sh), [`toolchain/CMakeLists.txt`](../toolchain/CMakeLists.txt)); its libc and WasmFS are inside it, where no program sees them | `dist/dolly.wasm` |
| Awk's grammar | Bison 3.8.2 on the host ([`scripts/generate-awk.sh`](../scripts/generate-awk.sh)) | `awkgram.tab.c`, which `system-build` compiles |
| Ghostty's build graph | The host's Zig ran it once | [`programs/ghostty/generated/`](../programs/ghostty/generated/README.md), which `ghostty-build` compiles |
| The seed compiler's recipes | In the `llvm` demo, which needs CMake and Python | The core reads only its pin and its runtimes' (`DOLLY_LLVM_RUNTIMES_*`, the same commit) |
| Rust's seed, for the first round on Dolly's own libc | The pinned Rust 1.98.1 on the host, with Dolly's `cc` built natively in Emscripten's place ([`build-rust-toolchain.sh`](../demos/rust/build-rust-toolchain.sh)); its `rustc` and `cargo` hold a libc and an LLVM compiled on the host | `DOLLY_RUST_SEED`, which that round's `rust-build` replaces with a seed built in Dolly |

Host preparation may patch pinned trees, never compile what an image claims to
build. A recipe runs an Autoconf `configure` itself, over the `gnu-config`
package's `config.guess` and `config.sub`; `system-build` builds what a
configure runs (sbase's commands, awk, `chmod`, `sh`) before it configures GNU
Make. One configure of what an image builds stays on the host: OpenSSL's Perl
`Configure` for Ladybird.

## The seed compiler

```mermaid
flowchart LR
  S0["seed N<br/>(pinned archive)"] --> B["llvm-build, llvm-cc<br/>inside Dolly"] --> S1["seed N+1"]
  S1 -- "same bytes again:<br/>fixed point" --> S1
```

Clang and LLD of LLVM with Dolly's driver
([`programs/compiler.cpp`](../programs/compiler.cpp)), one private process
behind `cc`, `c++`, `ld`, `ar`, for `wasm64-unknown-dolly`
([`llvm-dolly-os.patch`](../demos/llvm/llvm-dolly-os.patch)). Pinned as
`DOLLY_SEED_COMPILER_*` in [`config/source-pins.sh`](../config/source-pins.sh),
with the bootstrap `llvm-cc` built beside it; each GitHub release carries its
seeds. Rust and Go seed their demos the same way (`DOLLY_RUST_SEED_*`,
`DOLLY_GO_SEED_*`).

## The seed

`dist/dolly.data` ([`toolchain/CMakeLists.txt`](../toolchain/CMakeLists.txt)):
the compiler and the bootstrap, both built inside Dolly by the previous seed,
and source. The bootstrap ([`programs/bootstrap.c`](../programs/bootstrap.c))
first runs the compiler over `/usr/src/libc/build.list`
([`libc/prepare.sh`](../libc/prepare.sh)): Dolly's libc (musl 1.2.6 with the
port in [`libc/`](../libc/)), compiler-rt's builtins at the compiler's LLVM
commit, mimalloc and the seed's host clients, into `/usr/lib/dolly/process`.
Then it compiles the recipe engine and runs the first recipe,
[`Dollyfile-system-build`](../Dollyfile-system-build), which builds libc++,
libc++abi and libunwind of the same commit. The libc is a function of the
compiler's pin and the source: there is no libc binary to pin.
`npm run image` runs the bootstrap once a seed and keeps what it adds, the
engine and `/usr/lib/dolly/process`, in `dist/dolly-seed-runtime.data`
([`scripts/build-seed-runtime.mjs`](../scripts/build-seed-runtime.mjs)), keyed by
the image build ID. A root build lays it over the seed and starts the engine; it
runs the bootstrap only on a site that has none for its seed.
[`libc/build-host.sh`](../libc/build-host.sh) runs the same list with the
container's clang for the libc's tests; nothing it builds is shipped.

## Pins and identity

- Versions, URLs and digests: [`config/source-pins.sh`](../config/source-pins.sh)
  and each demo's `source-pins.sh`. Recipes pin the exact bytes served.
- The image build ID covers the seed and the process-side contracts: a
  kernel-only change reuses every image. The runtime build ID adds the kernel;
  sessions require it ([`scripts/write-build-id.mjs`](../scripts/write-build-id.mjs)).
- `npm run image -- system-build --reproducible` checks two cold builds match.
