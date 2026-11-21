# Chromium inside Dolly, built there from its release

- STATUS: OPEN
- PRIORITY: 150
- TAGS: chromium,port,0.1.9

The owner (2026-11-21): "a serious attempt to try to run chromium inside dolly, everything done
by the book". By the book: upstream's release at a pin, built inside Dolly by Dolly's compiler and
build tools, unchanged where upstream has a portable path, the smallest patch where it has none,
capabilities reported truthfully, no new browser authority.

## State (2026-11-21, 20:30): milestones 1 and 2

Done: the measured plan below; stage 0, the `gn` package (`aefdc13d0`); stage 1, the `d8`
package (`cd9bfc516`): V8 built inside Dolly runs scripts, tested with `gn` in Chromium and
Firefox (`npm run test:demos -- chromium`, both passed 20:16). No file outside
`demos/chromium/`, `demos/README.md` and this task is changed; the seed is untouched.

Since then (21:45): `d8` is rebuilt without pointer authentication (`989844560`) and measured
in both browsers beside QuickJS; the owner decided to go on to the browser; Rust is decided by
measurement (below): Chromium's pinned rustc and Crubit are built inside Dolly.

Left, in order: stage 2. First whether Dolly's rustc 1.98.1 builds rustc `8a9dd7abdf01` (and
how long), then Crubit and bindgen against it, the Dolly entry in `rust.gni`, then base with
its Dolly files (a `poll` pump, `posix_spawn`, the shared memory mapper verified below). No
wall met: nothing needed a new interface or authority. This tree's `dist/dolly-images.*` names
`gn`, `d8`, `default`, `binaryen`, `quickjs` and what they are built from; a plain
`npm run image` restores the whole catalog (it stages every demo's sources, 5 GB).

Done when: `headless_shell --single-process --screenshot` draws a page inside Dolly, from sources
built there, with a browser test in Chromium and Firefox; or the attempt stops at a measured wall
with the contract that would pass it written here.

## Milestone 2 as it goes (2026-11-21)

- **GN is a package** (`demos/chromium/Dollyfile-gn`): 218 units in 200 s at four jobs in the image
  build, a 4.6 MB snapshot. `gn-dolly.patch` (174 lines) adds Dolly to GN's lists of systems and
  starts `exec_script`'s program with `posix_spawn`. In Dolly `host_os` is `dolly`, `host_cpu`
  `wasm64`. Dolly's driver names the options it takes: `-fdiagnostics-color` without a value is
  not one, which is one line of the patch.
- **V8 needs no libclang**: `v8_use_metagen=false` is upstream's switch (Torque writes the
  instance types, the path V8 keeps as its reference). The plan's first question is gone.
- **V8 is built as upstream builds it alone**: V8's own tree as the root with `build/`,
  `buildtools/` and its `third_party/` libraries from the same archive, and
  `gn gen --root-pattern=//:d8`, which defines `d8`'s 247 targets and loads no test's build file.
  In Chromium's layout V8's dependencies load `//base`, which needs Rust and Crubit to load.
- **Chromium's build files take a new system in six places** (`build-dolly.patch`): the
  toolchain (`//build/toolchain/dolly`, upstream's `gcc_toolchain` with Dolly's `cc`, `c++`,
  `ar`), the two toolchain choices in `BUILDCONFIG.gn`, the host's library suffix, Clang's
  runtime library (the driver links its own), `ar`'s word order, and the options Dolly's driver
  does not take, each behind `current_os != "dolly"`: `-fno-delete-null-pointer-checks`,
  `-fno-ident`, the Clang diagnostics block, `-fcrash-diagnostics-dir`, `-mllvm`,
  `-no-canonical-prefixes`, `-frtti`, `-fno-unique-section-names`, the trapping sanitizers,
  `-fmodule-name`. The others are upstream's arguments (`use_custom_libcxx=false`,
  `clang_use_chrome_plugins=false`, `simple_template_names=false`, `init_stack_vars=false`,
  `use_lld=false`, `clang_base_path="/usr"`). With them every flag of `d8`'s 1,554 units is one
  the driver takes. Samurai builds this graph.
- **Torque and the bytecode list generator are built and run in Dolly.**
- **The simulator calls C++ through one function type**, twenty 64-bit arguments, whatever
  the function's own; WebAssembly traps on that. Dolly has the answer already: the link's
  `--dolly-cast-emulation` (Binaryen). And a function that returns one word cannot be called as
  one returning a pair, as on Windows x64, whose path in `simulator-arm64.cc` the WebAssembly host
  takes too.
- **The embedded builtins are written as C**, two arrays of bytes
  (`platform-embedded-file-writer-dolly`): Dolly has no assembler and a Wasm code section takes no
  foreign bytes.
- **Finding for Blink (stage 7): a conservative stack scan cannot see WebAssembly locals.** V8's
  own heap is precise and does not need it; Oilpan scans the stack conservatively when it
  collects with one. Emscripten's answer spills locals (Asyncify); to be measured there.
- The generated CSA initializers (231 units, which only `mksnapshot` runs) are the heavy
  part: natively 38 s each on average, 297 s the longest, over 1 GB apiece.
- **Oilpan's cage is on by default for a 64-bit target**: `cppgc::InitializeProcess` reserves
  16 GB at start, with pointer compression and a young generation on it. A WebAssembly memory
  has no address space beyond what it holds, so `cppgc_enable_caged_heap=false` (upstream's
  switch), beside the sandbox and V8's own pointer compression. Blink builds on that cage by
  default: stage 7 takes the same switch.
- In a session, `mksnapshot`'s first 815 of 1,339 edges (the 231 initializers among them) took
  2,539 s at five jobs with the machine at load 25 to 38, and no unit failed to compile: the 22
  failures of the plan's sample were all the lists the patches now extend.

- **The image build compiled all of it**: the generators 348 s, then 1,343 edges to `mksnapshot`
  in 5,226 s at four jobs (machine at load 25 to 38, a session of mine building beside it), peak
  5,103 MiB of the 6 GB slot. Six jobs in a session passed the cap: the tab was killed at 5.95 GB.
  `mksnapshot` linked with cast emulation, ran, and stopped at V8's check that the embedded
  code's pages took `kReadExecute`: `platform-dolly.cc` refused it as Dolly refuses `PROT_EXEC`.
  On this host no machine code runs, the pages are the simulator's input, so the platform now
  grants what V8 marks executable as memory that is read.
- **In V8's own project GN gives `v8_initializers` no order after the generated headers**
  (in Chromium's tree the same targets have it): a clean `ninja d8` compiled
  `interpreter-generator-tsa.cc` before `bytecodes-builtins-list.h` existed. The recipe builds
  the two generators' targets first.
- **The Dolly writer of the embedded blob is checked natively**: a native `mksnapshot` with
  `--target_os=dolly` writes a 44 MB `embedded.c` that a C compiler takes, with the blob's four
  symbols.

### The simulator's speed, measured natively (2026-11-21, 19:00)

The same V8 (15.8.62.31, arm64 on its simulator, an x64 host, release, no DCHECKs,
`d8 --jitless`) against Node 22's V8 12.4 on the same machine, load 20, by Octane 2.0's first
six programs at a fixed number of runs (`octane/src/short.js`: Octane's own loop wants thousands
of iterations a program, which the simulator does not finish in an hour):

| Program | native V8, JIT | native V8, `--jitless` | arm64 simulator, `--jitless` | simulator / jitless |
|---|---|---|---|---|
| Richards | | 2.5 ms a run | 805 ms | 320 |
| DeltaBlue | | 4.4 ms | 1,500 ms | 340 |
| Crypto | | 92 ms | 41,565 ms | 450 |
| RayTrace | | 21 ms | 6,164 ms | 290 |
| Splay | | 1.6 ms | 221 ms | 140 |
| Octane's score, its own loop | 49,340 | 1,954 to 2,734 | | |

So V8's arm64 simulator runs JavaScript some 300 times slower than V8's interpreter does on
the machine, and the interpreter is 20 to 25 times slower than the compilers. With DCHECKs on
(Chromium's default for a build that is not official) it is twice that again.

**`d8` built in Dolly runs, at the native simulator's speed** (20:00, a session in Chrome, the
same driver): Richards 1,089 ms a run, DeltaBlue 1,878, Crypto 52,767, RayTrace 5,960, Splay 169,
NavierStokes 31,897. WebAssembly costs 1.0 to 1.35 of the native simulator; the simulator is
the whole cost. `d8` is 14.4 MB, `mksnapshot` 26 MB; a script's first line prints in 0.37 s;
recursion ends in a `RangeError` at 12,800 to 25,600 frames, not in the browser's stack.

**Half of it is arm64's pointer authentication**, which the simulator computes in software
(`v8_control_flow_integrity`, on by default for arm64): natively without it Richards 376 ms,
DeltaBlue 718, Crypto 19,933, RayTrace 3,046, Splay 147, NavierStokes 18,612. The switch
goes into the recipe; the simulator is then some 150 times the interpreter. V8's riscv64
simulator is no faster (natively 473, 798, 23,008, 3,455, 121 and 18,644 ms): the choice of
simulated processor does not change the order.

**The package is built without it** (`989844560`, 21:35): in Chrome 437, 744, 21,537, 3,506,
137 and 18,960 ms, within a sixth of the native simulator; in Firefox 803, 1,506, 36,379, 5,588,
209 and 38,015. QuickJS's `qjs` in the same sessions: 6.9, 11.8, 181, 73, 4.1 and 133 ms in
Chrome (5.8, 8.8, 172, 57, 3.2, 103 in Firefox), so `d8` is 34 to 143 times slower than the
interpreter Dolly already has. The owner (2026-11-21): the browser matters more than this
speed; nothing more is spent on it.

This is the plan's central number. Stage 1 works, and a page's scripts would run at a
hundredth to a thousandth of a browser's interpreter: pages that are mostly layout would
draw, script-heavy ones would not be usable. A code generator for the host is the other
path: V8 has an interpreter for WebAssembly modules (DrumBrake) but none for its own builtins.

### Stage 2 begins with Rust (owner, 2026-11-21: "give it your best shot. Running Chromium as a browser is more important than JavaScript speed.")

Measured on `headless_shell`'s graph (native GN, `bin/rustcount.sh`):

| | crates for the browser | crates for the host's tools |
|---|---|---|
| as released | 194 | 65 |
| every switch off that GN accepts | 152 | 57 |

- The switches: `enable_harfrust`, `enable_jxl_decoder`, `media_use_symphonia` and its two,
  `rtc_rust`, `use_rust_mdns_parser`, `use_rust_rtp_parser`, `v8_enable_ecma402_icu4x`,
  `v8_enable_temporal_support`. `pdf_enable_rust_png=false` does not load: PDFium's own libpng
  is not in Chromium's checkout.
- What no switch removes: base (its JSON reader, its log bridge), net (structured field
  values), url, crypto and BoringSSL's bindings, Skia's PNG codec and its fonts (Fontations:
  `read_fonts`, `skrifa`), Blink's fonts and its ICU4X (`icu_capi` and 20 data and locale
  crates), CBOR and web bundles, the XML data decoder, AVIF (`crabbyavif`), and `cxx` under
  all of them. For the host: `cxxbridge`, and twelve procedural macros, which rustc loads as
  shared libraries.
- So Rust cannot be switched out of Chromium 158; a fifth of it can.
- **An older rustc compiles nearly all of it.** With the switches off, 181 of the 211 Rust
  outputs can be built natively from the archive's Rust sources and headers alone (the other 30
  wait for C++ objects or for Crubit). rustc 1.99.1 (2026-10-13, a release after Dolly's 1.98.1,
  two before Chromium's 1.101-dev), with `RUSTC_BOOTSTRAP=1` for the `-Z` options the build
  passes, built 155 of them and failed one: `bytemuck`, whose `nightly_portable_simd` feature
  names `core::simd::LaneCount`, gone from the newer library; the 25 others wait on it (the
  font crates). bindgen 0.73 with a libclang wrote all nine bindings.
- **Crubit is what ties the build to one rustc.** Eight outputs come from
  `cc_bindings_from_rs` (C++ headers for `core`, `alloc` and `std`, CBOR, web bundles ×2,
  Blink's font format and patcher). That tool is a rustc driver: it links rustc's own
  libraries, so it exists only for the rustc it was built with, and Chromium pins the pair
  (rustc `8a9dd7abdf01`, Crubit `d757594f`).
- **Decision: build Chromium's pinned Rust inside Dolly**, as `demos/rust` builds its own
  (rustc, the standard library, then Crubit and bindgen against it, with Dolly's 1.98.1 as
  the compiler that starts it), and keep the switches above off-by-choice only where a part is
  not wanted. The other path, Dolly's rustc with one patched crate, stops at Crubit: there is
  no Crubit for 1.98. First step, to measure: whether 1.98.1 builds rustc `8a9dd7abdf01`'s
  stage 1 in Dolly, and its time; `rust-build` took the longest image build of the catalog.
  Rust's own rule is that a compiler is built by the release before it, which from 1.98 to
  1.101 would be three builds in a row (1.99, 1.100, then Chromium's): to measure before
  anything is built, since `demos/rust` builds rustc with Cargo and its own patches, not with
  Rust's bootstrap. LLVM is not in the way: rustc links `rust-llvm`'s LLVM 22.

### The chain to Chromium's rustc (measured 2026-11-21, 21:50, before any of it is built)

Rust 1.98.1 does not build rustc `8a9dd7abdf01` (1.101.0-dev): with upstream's own 1.98.1
(the release `demos/rust` pins), `--cfg bootstrap` and `RUSTC_BOOTSTRAP=1`,
`cargo check -p rustc-main` stops at the first four crates under everything, `rustc_arena`,
`rustc_serialize`, `rustc_proc_macro` and `rustc_macros` (the `!` type, and library features
1.98's standard library does not have). That source names its own compiler: 1.100.0-beta.1.
So the chain is Rust's own, each built inside Dolly by the one before:

| | Built by | Source | Hours |
|---|---|---|---|
| Rust 1.99.1 | Dolly's `rust` (1.98.1) | upstream's tag and its `rust-src` | 2 |
| Rust 1.100.0 | 1.99.1 | the same of 1.100.0 (2026-11-12) | 2 |
| rustc 1.101.0-dev `8a9dd7abdf01`, its standard library | 1.100.0 | Chromium's pin | 2 to 3 |
| Crubit `d757594f`, bindgen | that rustc, Dolly's Clang libraries | Chromium's pins | unknown: 3 or more |

- Hours are mine to carry `demos/rust`'s patches to each version (`rust.patch` over six
  compiler files, `std.patch`, the libc crate's, the procedural-macro host's) plus the build:
  in Dolly a rustc is 251 crates in 8.5 minutes at four jobs and its standard library one
  more (`rust-build`, measured in earlier rounds), with a peak of 8.6 GB, which is over the
  6 GB slot: two jobs here, and slower beside tonight's round.
- Every rustc of the chain links `rust-llvm`'s LLVM 22, which Dolly has; an intermediate
  compiler needs no rustdoc, no Cargo of its own and no second generation.
- Nine hours or more in all, so the chain is the night's work and Crubit the next question.

### Decided for stage 2: shared memory in one process is ordinary memory

The integrator (2026-11-21): base's shared memory "can be plain allocations shared by threads";
anything it needs of the kernel or a host module is a finding, not a change. Read against base's
sources, it needs neither:

- A region stays what it is on POSIX: a descriptor of an unlinked file
  (`platform_shared_memory_region_posix.cc`; with no `memfd_create` and no `/dev/shm`, base's own
  fallback is a file in the temporary directory). The descriptor is what Mojo carries and
  duplicates, and it needs no shared memory to exist.
- The mapping is where Dolly differs, and base has one mapper a system
  (`platform_shared_memory_mapper_{posix,android,apple,fuchsia,win}.cc`): a
  `platform_shared_memory_mapper_dolly.cc` maps a file once and counts. A table keyed by the
  file (`st_dev`, `st_ino`) holds one `mmap(MAP_SHARED)` of the whole file; every `Map` of that
  file returns the same memory at its offset; the last `Unmap` is the `munmap`, where Dolly writes
  the pages back to the file, so a later `Map` reads them again. Threads of the one process share
  it as they share any allocation.
- Verified in Dolly (Chrome, `bin/probe3.c`, 80 lines of this mapper): an unlinked file keeps
  its `st_dev` and `st_ino` through `dup` and a second `open`, and another file has another; three
  mappings of it are one memory, which a second thread writes too; after the last unmapping the
  file holds the bytes and the next mapping reads them. No kernel or host module change.

The thread limit is measured where it is hit: `d8` first (below), `headless_shell` at stage 8.

Rust, measured for stage 2: Chromium 158 builds with rustc 1.101.0-dev of 2026-10-15
(`8a9dd7abdf01`) and its unstable features; Dolly's `rust` is 1.98.1. Upstream has
`rustc_nightly_capability=false` "without bots that test it". Validations (`|@`) are the DevTools
front end's alone, so Samurai may serve every stage if that front end is left out.

`//base`'s build files loaded for the Dolly target (native GN, `--root-target=//base`), in the
order they stop: PartitionAlloc's list of 64-bit processors (`partition_alloc.gni`, one word);
`rust_static_library` asserts `enable_rust` (base's own targets, and its C++ component depends
on two of them: its JSON reader is `serde_json_lenient`, its log bridge `rust_logger`; so Rust
cannot be off);
`rust.gni` asserts an ABI target for the system, a list of triples by `current_os`. Chromium
also warns that a libc++ other than its bundled one is deprecated ("we plan to remove this
option in M138"; it is still an argument in 158): stage 2 decides between Dolly's libc++ and
building the bundled one.

The size of base's own port, by its neighbours: base has 65 `_posix` files, which Dolly takes,
22 `_linux` ones, which it does not, and Fuchsia's 21 files of its own (2,878 lines) for what
POSIX does not cover: paths, the message pump, threads' names and priorities, process handles,
metrics, launch and kill, system information, the stack trace, shared memory's region and
mapper. Dolly's list is that one: a `poll` pump, `posix_spawn` for launch, the mapper above.

## The pin

- Chromium 158.0.8127.36, Linux stable on 2026-11-21 (chromiumdash). The `-lite` release archive:
  `chromium-158.0.8127.36-lite.tar.xz`, 991,116,980 bytes, SHA-256
  `8a93030a68231ea046479c47d6b26dfae43becef1b5343cf95f8146109291d6d` (matches upstream's `.hashes`);
  7.6 GB and 625,604 files unpacked, so it is unpacked per component, never whole.
- In it: V8 15.8.62.31, GN at `938087829fcb` (`tools/gn`, 218 units), Ninja 1.12.1 named in DEPS.
  Its build expects clang `llvmorg-24-init-14453-ge063be79` (2026-10-15) and Rust at
  `8a9dd7abdf01` with Crubit `d757594f`.

## What was measured

### The build graph (GN run natively on the archive's build files)

`gn gen` for Linux, Ozone headless, release, no symbols; `ninja -t commands TARGET`, counted by
`classify.py`:

| Target | C/C++ units | of generated sources | rustc | Python actions | links |
|---|---|---|---|---|---|
| `headless_shell` | 33,085 | 8,771 | 264 | 4,157 | 28 |
| `d8` as Chromium configures it | 3,144 | 906 | 79 | 134 | 11 |
| `d8`, V8 alone: no ICU, Perfetto, Temporal (Rust), sandbox or pointer compression | 1,730 | 480 | 0 | 7 | 4 |
| the same without WebAssembly and the optimizing tiers | 1,627 | 468 | 0 | 7 | 4 |

- `headless_shell` by component: Blink 9,187 (4,064 generated); content, components, services,
  device, storage 5,872; graphics (Skia, ui, cc, gpu, ANGLE, Dawn, SwiftShader, Vulkan and SPIR-V
  tools) 5,225; base, abseil, ICU, protobuf, Perfetto, BoringSSL, Mojo and the small libraries
  3,486; PDFium, TFLite, XNNPACK 3,117; media, WebRTC, codecs 3,045; V8 1,536; net 1,121; rest 496.
- Upstream's switches do not make it small: with the DevTools front end, Dawn, SwiftShader, Vulkan,
  VR, AV1 and TFLite switched off where GN accepts it, 32,585 units remain. `--root-target=//headless`
  still loads `//chrome` (its tests), which asserts on PDF, printing and Safe Browsing being on.
- The closure's sources are at most 2.8 GB in 197,000 files (the archive's listing, by component).
- Node runs 404 actions, all for the DevTools front end, and 399 of them remain with
  `enable_devtools_frontend=false`; 116 edges are validations (`|@`).
- Rust is not optional: `base` includes generated `*.rs.h` (cxx), `//build/rust/std` asserts a
  Crubit root, and bindgen (9 actions) needs libclang.
- V8 runs a new generator, `tools/metagen`: Python that loads libclang through `ctypes` and asks
  `gn desc` for the flags, at build time. libclang 18 refuses Chromium's flags; it wants the build's
  own clang.

### Dolly's compile rate

A seeded random sample of ten units from each of eleven components, reduced to each unit's own
flags (defines, include paths, language, `-O2`; libc++ the toolchain's), compiled natively (zig's
clang 21, the one C++23 compiler on this machine) and in a session of `llvm-cc` (Dolly's clang 24,
`4bfd08c2`, 2026-08-19). 89 compile natively; the others include headers a generator writes.

| | units | native CPU s | Dolly CPU s | Dolly wall s | Dolly/native |
|---|---|---|---|---|---|
| All that compile in Dolly | 67 of 89 | 0.78 | 1.83 | 1.68 | 2.3 |
| abseil 10/10, ICU 9/10, Skia 9/9, BoringSSL 10/10, RE2 10/10 | 48 | 0.2 to 1.7 | 0.7 to 3.3 | | 1.9 to 2.7 |
| net 6/8, url 4/8, base 3/9, zlib 6/10 | 19 | 0.2 to 1.1 | 0.3 to 3.2 | | 1.6 to 5.3 |

- CPU is the browser's process tree, per unit, at load 8 to 18; at load 36 to 48 the same units
  took 2.60 CPU s (ratio 3.0). All 89 one after another: 154 s; `make -j4` 28 to 45 s; `-j8` 16 to
  33 s (`nproc` is 4; eight jobs still gain).
- 67 objects are 745 KB (11 KB each); LLVM's were 79 KB each.
- The sample is light: a unit that needs generated headers (Blink, most of V8) is not in it. V8's
  two that compiled natively took 1.4 and 3.5 s, and those that failed had run 4 to 5 s before.
  LLVM's round is the heavier bound: 2,559 units in 2,581 s at four jobs.
- Python starts in 0.06 s (0.31 s with `json`, `argparse`, `subprocess`); 50 `subprocess.run` take
  0.48 s. Extracting 10,752 files (22 MB gzip) takes 11 s.
- **None of the 22 failures is the compiler's age.** Ten: `base/synchronization/lock_subtle.h`
  has no `YieldProcessor()` for the architecture. Three: Perfetto, "OS not supported". Two: V8,
  "Host architecture was not detected". One each: double-conversion's target, PartitionAlloc's
  freelist entry (a static assertion on the bucket size), `base/debug/dwarf_line_no.cc` (ELF's
  `Shdr`). Four: zlib's x86 files, which GN chose for the native target.
- The driver refuses `-frtti` with status 64 (it knows `-fno-rtti`); ICU's ten units compile
  without the flag. A line for the toolchain's flags, not a change to the driver.

### What the interface gives (probe programs, in the same session)

| Asked | Answer |
|---|---|
| two `MAP_SHARED` mappings of one file, in one process | not one memory (as `docs/process-model.md` says) |
| `shm_open`; `memfd_create` | `ENOENT`; declared and undefined at the link |
| `munmap` of a mapping's tail | `EINVAL` |
| `mmap` 4 GiB `PROT_NONE`; 1 MiB, then `mprotect` and `MADV_DONTNEED` | `ENOMEM`; works |
| `mmap` with `PROT_EXEC` | `ENOTSUP` |
| `socketpair(AF_UNIX, SOCK_STREAM)` with `-ldolly-sockets`; `poll` on it | works |
| `sendmsg` with `SCM_RIGHTS`; `SOCK_SEQPACKET` | `ENOTSUP`; `EPROTOTYPE` |
| `socket(AF_INET)`, stream and datagram | `EAFNOSUPPORT` |
| `epoll_create1`; `eventfd`, `timerfd`, `inotify` | `ENOSYS`; no header |
| `fork`; `posix_spawn` | `ENOSYS`; works |
| threads in one process | 31 beside the first, then refused |
| `sigaltstack`; the thread CPU clock | `ENOSYS`; `EINVAL` |
| processors; page size; `ctypes` in Python | 4; 65,536; works |

Native Chrome 156, headless, one page, 16 processors: 28 threads in the browser process, 28 in
the GPU process, 15 in the network service, 12 to 23 in a renderer. (Chrome itself crashes with
`--single-process`; `headless_shell` and `content_shell` are what upstream runs so.)

### Upstream's own position on WebAssembly

- `build/build_config.h` takes `__wasm__` for `OS_ASMJS`, 32 bits. `base/BUILD.gn` asserts
  `!is_wasm`: "base must not be built in most wasm toolchains". The wasm toolchain
  (`build/toolchain/wasm`) is Emscripten's, secondary, "NOT to be used to build any Chromium code".
- `v8/include/v8config.h` knows ten host architectures and no WebAssembly; it allows an arm64
  target on an arm64 or x64 host only. V8 has a platform file an operating system
  (`platform-fuchsia.cc`, `-zos`, `-starboard`, `-aix`, `-qnx`, …).
- GN's `build/gen.py` has a list of fourteen platforms; `src/util/build_config.h` ends in
  "Please add support for your platform".

So Chromium has no portable path to an unknown POSIX system: every layer is a list of systems.
The by-the-book port is one more entry in each list, as Fuchsia, AIX, z/OS and Serenity are:
`target_os = "dolly"`, `current_cpu = "wasm64"`, a GN toolchain whose `cc`, `cxx` and `ar` are
Dolly's, and a platform file where upstream has one a system. Never Linux, never Emscripten.

## The hard problems, each with its decision

1. **V8 has no code generator for this host.** Measured: the header refuses the host, and no
   configuration is without `mksnapshot`'s machine-code builtins (the jitless build above still
   compiles 1,627 units, the compiler among them). Decision: V8 for arm64 on its own simulator,
   `--jitless` first: the simulator is C++, V8's bots run it, and wasm64 is the 64-bit
   little-endian host it assumes. The patch: the host in `v8config.h`, `platform-dolly.cc` (aligned
   allocation without `munmap` of a part, no reservation of a cage: pointer compression and the
   sandbox are upstream's switches, off), and the embedded builtins written as data, since a Wasm
   object's code section takes no raw bytes. `PROT_EXEC` is refused, which jitless never asks for.
   Not measured: the simulator's speed. A native simulator `d8` was started for it and stopped at
   metagen's libclang; stage 1 measures it in Dolly, where it matters. `metagen` needs libclang of
   Dolly's clang as a module Python loads: Clang's libraries are in `llvm-build`, its C API
   (`libclang`) is not built there; building it and loading it through `dso@0` is stage 1's first
   question.
2. **Processes.** Processes share no memory here, `fork` does not exist, and a descriptor cannot
   be sent. Decision: one process, upstream's `--single-process` with the GPU and network services
   in it; never the zygote or the sandbox. Shared memory inside the one process: a Dolly
   `platform_shared_memory_region` in base (upstream has one a system) whose regions are heap
   blocks found by descriptor, since two mappings of a file are two memories. base's I/O message
   pump: a `poll` pump, as Fuchsia, kqueue and epoll have theirs (no `epoll`, no `eventfd`).
   In sight: threads. One process is given 32; Chrome's four kinds of process hold 83 to 94
   between them on 16 processors. `headless_shell` in Dolly sees four; stage 8 counts. The number
   is the browser host's own (`docs/process-model.md`), so the contract would be that number.
3. **Drawing.** Ozone's headless platform and the software compositor (`--disable-gpu`), Skia on
   the CPU: nine of nine sampled Skia units compile unchanged. SwiftShader is out: it compiles
   shaders to machine code. Then Ozone's X11 platform on Dolly's X libraries, and the GPU through
   Dawn or ANGLE on `gpu@0`, decided after stage 8.
4. **Network.** `AF_INET` is refused, as designed. `net` is built for what content needs of it
   (URLs, HTTP, cookies, cache) and reaches no socket. `file:` and `data:` first; then a
   `URLLoaderFactory` in the embedder that asks `http@0`, the one broker. No WebSocket, WebRTC or
   QUIC; TLS is the browser's. No new authority.
5. **The build.**
   - GN: C++23, 218 units, 315 CPU s natively; `dolly` added to its two lists.
   - Ninja: Samurai, Dolly's `ninja`, plans V8's whole graph (1,680 edges) and stops at the first
     validation of `headless_shell`'s. Decision: Samurai through stage 1, then upstream Ninja
     1.12.1 as a package of its own.
   - Clang: Dolly's is eight weeks older than Chromium's and no sampled unit showed it.
   - Rust: Dolly builds 1.98.1; Chromium wants a nightly and Crubit, which links rustc's
     internals and Clang's. Unmeasured; stage 2 starts with it, because base needs it.
   - Node: Dolly has Janis on QuickJS, not Node. The 399 actions build the DevTools front end,
     which `headless_shell` serves and no page needs; the switch leaves them in the graph. Undecided
     until stage 8: its targets taken out of `headless_shell`'s dependencies by a patch, or run.
   - Size: an image imports at most 2 GiB and 100,000 paths, a build slot is 6 GB, the kernel's
     memory 8 GiB. So a stage unpacks one component's sources, builds, and keeps archives,
     generated headers and the headers the next stages include. Blink is three stages.
   - The program: an executable may be 512 MiB. Dolly's compiler is 96 MB, the Godot editor
     182 MB; `headless_shell` is some thirteen times the compiler's units. Measured at stage 8;
     what does not fit is left out by upstream's switches first.

## The order, with what proves each stage

Time is the image build at four jobs: units × 1.8 to 4 CPU s (the sample, LLVM's round), over the
3.4 measured for four jobs, plus LLVM's seven minutes a stage for unpacking and the snapshot.

| | Stage (images in `demos/chromium/`) | Units | Time | Kept | Proof |
|---|---|---|---|---|---|
| 0 | `gn`, package; later `ninja-upstream` | 218; 50 | 10 min | 5 MB | `gn gen` and `ninja` build a two-file project in Dolly |
| 1 | `v8`: torque, mksnapshot, `d8` | 1,560 | 0.5 to 1.5 h | 0.3 GB | `d8 --jitless -e 'print([1,2,3].map(x => x * 2))'`; a benchmark against QuickJS |
| 2 | `chromium-base`: Rust's part, base, abseil, ICU, zlib, protobuf, Perfetto, BoringSSL, url, Mojo, ipcz | 3,486 | 1 to 2 h | 0.5 GB | a program on `base::RunLoop`, the thread pool, a Mojo pipe and a shared region |
| 3 | `chromium-skia`: Skia and its codecs, FreeType, HarfBuzz, `ui/gfx` | about 1,700 | 0.5 to 1 h | 0.3 GB | text and a gradient rastered on the CPU to a PNG |
| 4 | `chromium-net` | 1,121 | 0.5 h | 0.2 GB | a `URLRequest` for a `data:` and a `file:` URL |
| 5 | `chromium-gfx`: ui, cc, viz, gpu's software path; ANGLE, Dawn, SwiftShader, Vulkan left out | about 2,000 | 0.5 to 1 h | 0.4 GB | a compositor frame of two layers to a PNG |
| 6 | `chromium-media`, `chromium-pdf`: what content links, each by upstream's switch or whole | 6,162 | 1.5 to 3 h | 1 GB | they link |
| 7 | `chromium-blink-platform`, `-core`, `-modules` | 9,187 | 2 to 4 h | 1.5 GB | Blink's `blink_platform_unittests` subset for text shaping |
| 8 | `chromium`: content, components, services, headless; the link | 5,872 | 1.5 to 3 h | 1 GB | `headless_shell --single-process --screenshot=page.png file:///page.html` |
| 9 | the page on the X server; `http:` through the broker; the GPU | | | | a page in a window; `https://example.com` drawn |

All of it: 33,085 units, 9 to 20 hours of image builds (the arithmetic gives 7 to 14; the sample
is light, and Rust and the 4,157 actions are not in it), about 5 GB of images and 3 GB of staged
sources beside the 1 GB archive; the first two stages are an afternoon. Stage 1's measured time
replaces the range for the heavy components.

## Evidence (this machine, `work/chromium/build/chromium-evidence/`)

Trimmed on 2026-11-21 to 1.8 GB; the archive restores the rest.

- `dl/`: the archive and its hashes. `src/`: a scratch Git repository of `build/`, V8, base,
  GN and V8's libraries, where the patches are made (`bin/mkpatch.sh` writes them into the demo).
- `bin/classify.py`, `sample.py`, `measure.mjs`, `analyze.py`, `probe.c`, `probe2.c`, `probe3.c`:
  the counts, the sample, the session that compiled it, and the probes; `session.mjs` and
  `repl.mjs` run steps in a session. `sample/dolly-idle.json`, `dolly.json` (loaded machine),
  `dolly-icu.json`, `probe-only.json`: the results.
- `hs-commands.txt`, `d8-*-commands.txt`: the command lists counted. `octane/`: Octane 2.0 at
  `570ad1cc` and `short.js`, the driver of the speed measurements. `logs/`: the image builds.
