# Ladybird inside Dolly, to compare with Chromium

- STATUS: OPEN
- PRIORITY: 140
- TAGS: ladybird,port,0.1.9

The owner (2026-11-24): "I want to also start a separate agent that builds a ladybird package, so
I can compare with chromium." Chromium stays the main focus: every build and browser run here is
under `nice -n 10`. Brief: `work/briefs-2026-11-21/ladybird.md`. Milestones: LibJS's `js` in Dolly
measured against QuickJS and V8's jitless `d8`; `headless-browser` renders a page fetched through
the HTTP broker; a window; the comparison with Chromium.

## Pin

Ladybird `48f845b3b4c23b272a650c7886da10f376aa0535` (2026-06-14), chosen by the first agent; its
reason is not recorded. Upstream's head on 2026-11-23 (`cbc053b1b`) has 37 Cargo crates where the
pin has 12; the pin is kept until `js` runs, then moving it is a measured question. The pin's
`vcpkg.json` overrides name the dependency versions (ICU 78.2 exactly, OpenSSL 3.5.3, simdutf 7.4.0,
simdjson 4.2.4, fast-float 8.1.0, mimalloc 2.2.7, libtommath 1.3.0, libedit 2024-08-08, libpsl
0.21.5, fmt 12.1.0, Skia 144, curl 8.19.0).

## Milestone 1, LibJS's `js` (2026-11-24 evening)

**`js` builds and runs in Dolly** (a session of `rust-build` with cmake, cc, ninja, python, fmt,
libterminfo; Chrome 138, machine at load 18 to 29). The build is upstream's: its libraries' own
`CMakeLists.txt` (AK, LibCore, LibCrypto, LibFileSystem, LibGC, LibJS, LibMain, LibRegex, LibSync,
LibSyntax, LibTextCodec, LibThreading, LibUnicode), its Python generators, its Rust crates through
its `rust_crate.cmake`, under Dolly's top level (`demos/ladybird/CMakeLists.txt`) in place of
upstream's, which asks for every dependency of the browser. 277 steps, about 4 minutes at four jobs;
`js` is 12.6 MB. `print([1,2,3].map(...))`, `2n ** 100n` (libtommath), `Intl.NumberFormat("de-DE")`
(ICU 78.2) and `Math.f16round(1.337)` (1.3369140625) are right; a script's first line prints in
0.2 s.

Octane 2.0's first six programs, the driver and runs `d8` was measured with
(`octane/src/short.js`), one run's time:

| | Richards | DeltaBlue | Crypto | RayTrace | Splay | NavierStokes |
|---|---|---|---|---|---|---|
| Ladybird `js`, Chrome, this session | 5.7 ms | 9.4 | 166 | 79 | 6.2 | 120 |
| QuickJS `qjs`, Chrome (Chromium's task, 21 Nov) | 6.9 | 11.8 | 181 | 73 | 4.1 | 133 |
| V8 `d8 --jitless` on its arm64 simulator, Chrome (same) | 437 | 744 | 21,537 | 3,506 | 137 | 18,960 |

So LibJS's bytecode interpreter runs as fast as QuickJS does here and 60 to 150 times faster than
V8's simulated interpreter. To be measured again in one session beside `qjs` and `d8`, in both
browsers, from the package.

**But its collector misses pointers held in WebAssembly locals: measured.** With
`--gc-on-every-allocation` almost every script fails (`[1,2,3].map(x => x * 2)`: "function
signature mismatch", a freed object's table index; `JSON.parse`: `ASSERTION FAILED: m_ptr`;
`split/join`: a DescriptorArray check). Without it the same scripts, a 2,000-round stress of
`map`/`JSON`/`fromEntries` (`12045340`, right) and Octane pass, because a collection rarely falls
where a live object is held only in a local. That is luck, not correctness: the fix is the spill
below, measured next.

What it took, each the smallest form found:

- `_Float16` as `__fp16` in native-half mode (toolchain flags, below).
- AK takes the system allocator (`AK_USE_SYSTEM_ALLOCATOR_INSTRUMENTED`, upstream's path for
  sanitizer builds): a threaded program's malloc in Dolly is Emscripten's mimalloc 3, so a second
  mimalloc (2.2.7) would define `mi_*` twice, and mimalloc's Unix layer would recurse through
  Dolly's `mmap`, which allocates with `posix_memalign`. `js` must be threaded: LibGC starts a
  decommit thread at its first sweep and `VERIFY`s `pthread_create`.
- `ladybird-dolly.patch`, five places upstream has no path for Dolly: `AK/StackInfo.cpp`
  (`pthread_getattr_np`, which Dolly's threaded libc has: 8 MiB stack measured),
  `AK/Random.cpp` (`getentropy`, 256 bytes a call; Dolly's libc has no `getrandom`),
  `LibGC/NanBoxedValue.h` (a wasm64 address has its top 16 bits zero), `AK/StackUnwinder.h`
  (no frame records to walk; upstream's `#else` names undeclared constants), and two CMake lines:
  `rust_crate.cmake` sets the C compiler as Rust's linker, where Dolly's rustc links through its
  own adapter, and LibJS merges the Rust archive into its own with `ar -x`, which Dolly's `ar` does
  not have and wasm-ld does not need.
- libtommath's `mp_set_double` and libedit's wide characters are compiled only where the C library
  predefines `__STDC_IEC_559__` and `__STDC_ISO_10646__` (glibc's `stdc-predef.h`); both are true
  of Dolly and given as flags. libedit links `-lterminfo` (the libterminfo package).
- Staged on the host (`prepare-ladybird-sources.py`): OpenSSL's `Configure` (Perl) with a Dolly
  target (`openssl-dolly.conf`) and its generated headers; libedit's six tables, which its
  `makelist` (a shell script) writes. Dolly has no Perl and no `sh`.
- LibURL is an empty target: LibCore names it, `js` links nothing of it (the link says so); the
  browser's build adds it with libpsl.

## Findings (measured in a session of `rust-build` with cmake, cc, ninja, python, fmt, binaryen)

- **LibJS's Rust half builds in Dolly**: `cargo rustc --lib --package libjs_rust --release`, 26
  crates vendored offline (151 crates for the workspace), 40 s at four jobs; it writes
  `RustFFI.h` and an 11 MB archive.
- **`_Float16` does not exist for WebAssembly in Clang**: `AK/Types.h` declares
  `using f16 = _Float16` unconditionally, and Clang's WebAssembly target never sets `HasFloat16`
  (even with `+fp16`), so every AK unit fails. Toolchain configuration serves without a patch:
  `-D_Float16=__fp16 -Xclang -fnative-half-type -Xclang -fnative-half-arguments-and-returns`
  and the six `__FLT16_*` macros Clang leaves undefined. Measured in Dolly: double to half rounds
  to nearest even (1.337 to 0x3d59, 65520 to infinity, half the smallest subnormal to 0), half
  arithmetic, `sizeof` 2, a half passed and returned.
- **LibGC scans the stack conservatively, and WebAssembly locals are not in memory.** A pointer
  held only in a local or on the value stack across an allocation is invisible to the scan.
  Binaryen's `--spill-pointers` stores the live pointer-sized locals to the shadow stack at each
  call; on wasm64 it aborts (`unhandled pointerType`, `src/abi/stack.h:64`: only `i32` stack
  arithmetic is written; upstream main is the same). The pass itself is generic over the address
  type. LLVM also keeps call results on the value stack across later calls (`f(a(), b())`), which
  the pass sees only after `--flatten`.
- Dolly's driver takes no `-fsyntax-only`; the C++ interpreter is upstream's path for a CPU
  without an AsmInterpreter (`ASMINT_ARCH` is set only for x86_64 and aarch64).
- Upstream's `check_for_dependencies.cmake` requires every dependency of the browser (Skia, ANGLE,
  SDL3, FFmpeg, ...) even for `js`. OpenSSL is needed by LibCrypto (for `js` only its headers,
  through `Utilities/js.cpp`'s unused `SHA2.h`); its `Configure` and headers are generated by
  Perl, which Dolly has no port of.
