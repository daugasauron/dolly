# Ladybird

Ladybird, the browser, built inside Dolly from a pinned commit of its main branch, to compare
with Chromium. The first part is LibJS's shell.

## Images

- `ladybird-js`: `ladybird-js`, Ladybird's `js`: LibJS with its bytecode interpreter, BigInt on
  libtommath and Intl on ICU 78.
- `ladybird-deps`: a build stage, gtk-build with the libraries the browser links that Dolly has no
  package of, built into `/opt/ladybird` ([`browser-deps.slop`](browser-deps.slop)): Skia,
  OpenSSL, ICU 78, the image codecs, SDL3's gamepad part and the rest.

## How it is built

Upstream's libraries are built by their own `CMakeLists.txt`, their Python generators and their
Rust crates (with Cargo, offline), under Dolly's top level, [`CMakeLists.txt`](CMakeLists.txt),
in place of upstream's: upstream's asks for every dependency of the browser, and its compiler
options include some Dolly's driver does not take. The dependencies Dolly has no package of are
built first by [`deps.mk`](deps.mk) at the versions Ladybird's `vcpkg.json` pins.

- Clang has no `_Float16` for WebAssembly; `__fp16` computed as half is the same IEEE binary16
  (flags in `CMakeLists.txt`).
- AK allocates with the C library, upstream's path for sanitizer builds: a threaded program's
  allocator in Dolly is mimalloc already.
- [`ladybird-dolly.patch`](ladybird-dolly.patch): Dolly where upstream lists systems or
  processors (stack bounds, entropy, the NaN-boxed pointer's width, frame records), Rust linked
  through Dolly's rustc adapter, and LibJS's archive not merged with `ar -x`.
- Staged on the host ([`prepare-ladybird-sources.py`](prepare-ladybird-sources.py)): OpenSSL's
  `Configure` and the headers it generates, which are Perl ([`openssl-dolly.conf`](openssl-dolly.conf)),
  and libedit's function tables, which its `makelist` shell script writes.

LibGC scans the stack for pointers, and a WebAssembly function's locals are not in memory: a
collection at the wrong moment would free a live object. Binaryen's `--spill-pointers` (with
`demos/tools/binaryen-spill-wasm64.patch`, for wasm64) stores the pointers a function holds
across a call on its stack first, then `-O2` optimizes: `ladybird-js -g`, which collects at
every allocation, runs right only so.

Test: `npm run test:demos -- ladybird` ([`test/`](test/)).
