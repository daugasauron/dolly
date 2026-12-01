# LLVM

LLVM 24, Clang and LLD built inside Dolly from the seed's pinned sources
(`tasks/20260930-232236-llvm-in-dolly`): the seed's compiler, built by the
seed's own `cc`.

## Images

- `llvm-tablegen`: a build stage: LLVM's TableGen tools and outputs, built inside Dolly.
- `llvm-build`: a build stage: the seed compiler's LLVM libraries, compiled in Dolly.
- `llvm-cc`: a shell whose `cc` and `c++` are the compiler built in Dolly.
- `llvm`: LLVM's tools, libraries, headers and `llvm-config`, from the seed's tree.
- `llvm-runtimes`: libc++, libc++abi, libunwind and compiler-rt as compiled in Dolly.
- `llvm22-tablegen`: a build stage: LLVM 22 configured by CMake inside Dolly, and TableGen.
- `llvm22`: LLVM 22 with Clang and LLD as libraries, in `/usr/lib/llvm22`, for Zig.

`llvm-build` configures the tree again with `llvm-tablegen`'s tools and compiles the compiler's
closure (Clang, LLD, the WebAssembly backend: 2,559 units) at four jobs, keeping
`/usr/lib/llvm-build`: the archives, Clang's resource directory and the configured and generated
headers. Then, in the same tree, it builds the rest of LLVM and installs it under `/usr/lib/llvm`
for the `llvm` package. `llvm-cc`, with that directory copied, compiles the seed's driver
(`programs/compiler.cpp`), links the compiler from those archives without its names
(`-Wl,--strip-all`), requires the same bytes from it as from the seed compiler for two programs and
a sample of LLVM's sources, and installs it for `cc`, `c++`, `ld` and `ar`.

  libc++, libc++abi, libunwind and the compiler-rt builtins from the pinned
  Emscripten sources, as Emscripten's container builds them, DWARF included.
  The seed ships the container's builtins; `system-build` compiles the other
  three itself. A link takes these instead with `-L/usr/lib/llvm-runtimes`;
  `test/llvm-browser.mjs` compares both links. The site does not publish it:
  it serves this comparison, which a checkout runs.

Key files: [`Dollyfile-llvm-tablegen`](Dollyfile-llvm-tablegen),
[`prepare-sources.sh`](prepare-sources.sh) (checks out the pinned commit, applies
[`lld-dolly.patch`](lld-dolly.patch), with which a link without `-mllvm` leaves
LLVM's options as the compile set them, and stages the tree without tests or docs) and
[`llvm-host-triple.patch`](llvm-host-triple.patch) (LLVM runs `config.guess`
even when given `LLVM_HOST_TRIPLE`) and [`llvm-dolly-os.patch`](llvm-dolly-os.patch)
(Dolly as an OS of the triple, `wasm64-unknown-dolly`: `__dolly__` and `__unix__`,
the WebAssembly C ABI's layouts, the thread-local model of loaded libraries with
threads, which upstream gives Emscripten alone). CMake comes from
[`cmake`](../cmake/README.md) and the Python 3 its configure requires from
[`python`](../python/README.md).

## The seed's compiler

[`pin-seed-compiler.mjs`](pin-seed-compiler.mjs) makes the compiler `llvm-cc`
linked the seed's: it puts it and Clang's resource headers, as `llvm-build`
generated them, into the archive `npm run build:runtime` takes, and pins it in
`config/source-pins.sh` ([sources](../../docs/sources.md#the-seeds-compiler)).
Run it after building `llvm-cc`. A digest it leaves unchanged is the fixed
point, a compiler that rebuilt itself; a new one is a new seed, and every image
rebuilds.

## Using it

- `cc` and `c++` are this compiler in every image (the seed's). The `llvm-cc`
  image (`/llvm-cc/`) is the one that linked it.
- In a session, `amy install llvm` adds LLVM itself, with `cc`: the binary
  tools, `opt` and `llc` for IR, and the libraries, headers and `llvm-config`
  that a program building against LLVM uses (`man llvm`).

[`test/llvm-browser.mjs`](test/llvm-browser.mjs) checks both in Chrome and
Firefox.

## Reproducing it

A compiler round requires `llvm-cc`, built by the pinned seed, to give the
seed's bytes again ([the seed's compiler](../../docs/sources.md#the-seeds-compiler)): the
compiler reproduces itself.

## Limits

Clang recurses on the browser's stack, which a page cannot size (Chrome
gives a process about 950 KB, `page/process-supervisor.mjs`). Two of LLVM's own
sources come close. `MSP430.cpp` chains 635 member calls: about 760 fit in
Chrome and 700 in Firefox 155. `SemaARM.cpp` includes 6,020 consecutive `case`
labels, which `-Wimplicit-fallthrough` walks recursively: under 4,000 fit, so
the build is configured with `LLVM_ENABLE_WARNINGS=OFF`. A program past
either limit fails explicitly: `dolly: process N failed: Maximum call stack
size exceeded` (Firefox: `too much recursion`) and status 126, with the shell
intact.

The closure has been built in Chrome only, which is what builds images; the
built compiler runs in Firefox too. [Browser stack](../../docs/browser-stack.md)
has the measurements and the reason Firefox is entered differently.
