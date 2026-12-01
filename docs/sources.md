# Sources and bootstrap

Outside the browser, a pinned container builds only the kernel and the seed's
libc. Every program, the compiler itself among them, is compiled inside Dolly
from pinned upstream source.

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
| Kernel, process sysroot, gate, seed libc | Emscripten 6.0.8 in a digest-pinned container ([`scripts/build.sh`](../scripts/build.sh), [`toolchain/CMakeLists.txt`](../toolchain/CMakeLists.txt)) | `dist/dolly.wasm`, `dist/dolly.data` |
| Awk's grammar | Bison 3.8.2 on the host ([`scripts/generate-awk.sh`](../scripts/generate-awk.sh)) | `awkgram.tab.c`, which `system-tools` compiles |
| Ghostty's build graph | The host's Zig ran it once | [`programs/ghostty/generated/`](../programs/ghostty/generated/README.md), which `ghostty-build` compiles |
| The seed compiler's recipes | In the `llvm` demo, which needs CMake and Python | The core reads only its pin |

Host preparation may configure and patch pinned trees, never compile what an
image claims to build.

## The seed compiler

```mermaid
flowchart LR
  S0["seed N<br/>(pinned archive)"] --> B["llvm-build, llvm-cc<br/>inside Dolly"] --> S1["seed N+1"]
  S1 -- "same bytes again:<br/>fixed point" --> S1
```

Clang and LLD of LLVM with Dolly's driver
([`programs/compiler.cpp`](../programs/compiler.cpp)), one private process
behind `cc`, `c++`, `ld`, `ar`. Pinned as `DOLLY_SEED_COMPILER_*` in
[`config/source-pins.sh`](../config/source-pins.sh); each GitHub release carries
its seeds. Rust and Go seed their demos the same way
(`DOLLY_RUST_SEED_*`, `DOLLY_GO_SEED_*`).

## Pins and identity

- Versions, URLs and digests: [`config/source-pins.sh`](../config/source-pins.sh)
  and each demo's `source-pins.sh`. Recipes pin the exact bytes served.
- The image build ID covers the seed and the process-side contracts: a
  kernel-only change reuses every image. The runtime build ID adds the kernel;
  sessions require it ([`scripts/write-build-id.mjs`](../scripts/write-build-id.mjs)).
- `npm run image -- system-build --reproducible` checks two cold builds match.
