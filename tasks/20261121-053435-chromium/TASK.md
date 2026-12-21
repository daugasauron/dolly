# Chromium inside Dolly, built there from its release

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: chromium,port

The owner (2026-11-21): "a serious attempt to try to run chromium inside dolly, everything done
by the book". By the book: upstream's release at a pin, built inside Dolly by Dolly's compiler and
build tools, unchanged where upstream has a portable path, the smallest patch where it has none,
capabilities reported truthfully, no new browser authority.

## State (2026-12-05): paused

The owner, 5 December 2026, after the musl reconcile: "Ignore chromium, keep it paused." Its
branch `port/chromium` is the only one left off main on purpose; it would need porting to the musl
libc before it builds again.

Its tree (`work/chromium`, 91 GB with the evidence and the stages' outputs) moved to the build
VM on 8 December 2026 (owner: the VM takes what is not a priority): `dolly-vm:archive/uber/work/chromium/`,
copied with hard links kept and compared identical. To resume: `git worktree add work/chromium
port/chromium`, then `rsync -aH --exclude=/.git dolly-vm:archive/uber/work/chromium/ work/chromium/`.

Paused on 25 November at 14:00 (owner: Ladybird is the main focus, and the 9 GB slot is
needed for Ladybird, Qt and the round). The chain of stages, each an image keeping what it wrote
in the tree: base → net → ui → v8 → media → platform → blink, then content and the link. Each
stage needs the 9 GB slot, one image run at a time (integrator); the tree runs one image build
at a time (two share the builder's Chrome profile and its port). Round scripts are in
`build/chromium-evidence/bin/*-round.sh`; each writes `logs/NAME-round.status`.

- **Built:** `chromium-base`, `chromium-net` (`a0fc0fc8b`), `chromium-ui` and
  `chromium-window-check` (with the window's input fix and Janis's, 25 November, 11:23; the
  window test passes in Chromium and Firefox, below).
- **`chromium-v8`: built, its check fails.** 12:55 to 13:47, all 1,509 steps, peak 8,225 MiB
  (near the slot's 9 GB); the reassembly proof holds (Ninja: nothing to do). Then the stage's
  own check, `gin_shell v8-check.js`, traps: `RuntimeError: function signature mismatch` in
  `v8::internal::Simulator::DoRuntimeCall`, from `Script::Run` (full stack in
  `build/image-logs/chromium-v8.log`). The image is not saved. Dolly's standalone `d8` (same
  simulator, same `v8-dolly.patch`, no ICU or Temporal) runs the same script's script,
  ArrayBuffer, RegExp, error and promise cases without a trap (`bin/v8-bisect.mjs`), so the
  call that traps is one Chromium's V8 adds: gin's `log()` callback, or ICU's or Temporal's
  runtime functions. A WebAssembly indirect call must match the callee's type exactly, and
  `DoRuntimeCall` calls each redirected function through a pointer of the type its
  ExternalReference kind names. To resume: let the stage keep its image when its check fails
  (the check package proves it), then in a session over it run each case of `v8-check.js` alone
  and find the redirection whose type differs from its target's; fix in `v8-dolly.patch`. Then
  `bin/v8-round.sh` (V8 alone, 9 GB), its amy case in a 6 GB slot (`bin/amy-only.mjs`).
- **`tsgo` (`demos/go`, `a93a213c5`): staged, pinned, not built.** It needs the 9 GB slot (two
  OOMs at 6 GB, below). Resume: `bin/tsgo9-round.sh` (tsgo and go-tools, then demos/go's test in
  both browsers and the bench).
- **`chromium-crubit`: staged, pinned, not built** (its check's Cargo half verified natively).
  Resume: `bin/crubit-round.sh` (9 GB).
- **`chromium-media`: staged, pinned, not built** (`228c523d6`: FFmpeg off, Dawn's templates;
  below), FROM `chromium-v8`. Resume after V8: `bin/media-round.sh` (9 GB), then its amy case.
- **`chromium-platform`: staged, pinned, not built** (`0bab8be47`), FROM `chromium-media`, with
  Crubit, gperf, esbuild and tsgo. Its check is Viz's demo (`test/platform-browser.mjs`). Resume
  after media, Crubit and tsgo: build `chromium-platform,chromium-platform-check` in the 9 GB
  slot (projected peak near 9 GB, below), then the browser test in a 6 GB slot.

**Before media's build (native GN on a hardlinked union of the staged trees, 25 November).**
`//media` takes FFmpeg, whose sources no stage had staged, and Chromium's FFmpeg has no
configuration for Dolly (`tasks/20261125-001810-chromium-ffmpeg`): it would have compiled none
of its sources. Media builds with `media_use_ffmpeg = false` (`media-args.gn`, staged as
`dolly-media.gn`, so no earlier stage changes): libvpx, dav1d and Opus decode, and FFmpeg's
demuxer, which plays a media file given by URL, is missing. Two templates of Dawn's generator
were not staged either. With both, media's closure and V8's have every input in the staged
trees.

**The chain's memory (measured so far, 25 November).** The kernel's memory at each image's
capture: net 2,872 MiB, ui 3,920 MiB. A stage's outputs are small (net kept 230 MiB, ui 244
MiB); its sources are not (staged: base 560 MB, net 386, ui 580, V8 147, media 796, the platform
410), and every later stage unpacks all of them and keeps the compressed archives in `/tmp`
until its reassembly proof. Projected from those, the platform stage's kernel holds about 6 GB
before its compiles run, against the 9 GB slot; its recipe drops each archive once unpacked
(SOURCE again for the proof). V8's build peaked at 8,225 MiB (its outputs: 246 MiB, 61 MiB
compressed): the platform's projection is at the slot's limit, and the later stages are over it
unless a stage holds less of the tree.

The platform stage's census, in a session over the ui image
(`build/chromium-evidence/repl-platform`), was killed by the 6 GB slot's OOM killer at 07:08 in
its first Ninja step (the drawing batch, two jobs): the kernel's memory for the ui tree is 3.9 GB
alone (chromium-ui's build). It needs the 9 GB slot, and the platform stage's own build
(`ninja -k 0`) collects the same errors, so it is not run again. The network
service's units all compile (below).

**ui's first image build (24 November, 22:35 to 23:15, `ninja -k 0`).** Unpacking, GN and
Ninja ran through; Ninja found base and net built, and of the window check's 3,035 steps five
units failed, each a list of systems without Dolly:

- `ui/events/keycodes/dom/keycode_converter.cc`, the table of native key codes: Dolly takes
  Fuchsia's, the USB usage (Dolly's platform maps keys by their DOM code and key strings).
- ANGLE's `Display.cpp`: its OpenGL backend knows no system's GL by Dolly's name. Dolly has no
  GL driver: `angle_enable_gl=false` (`args-ui.gn`, as on Fuchsia); the null backend stays.
- `ui/gfx/native_pixmap_handle.cc`: a plane is a dma-buf descriptor on Linux and a VMO on
  Fuchsia. Dolly has no native pixmaps: a plane is its layout alone.
- `ui/base/dragdrop/os_exchange_data_provider_factory.cc`: Dolly takes Fuchsia's provider, which
  holds the data itself (`ui/base/BUILD.gn` compiles it for Dolly too).
- `ui/base/webui/web_ui_util.cc`: the web font strings of `app_locale_settings.grd` are in a
  block for Linux, Android, BSD and Fuchsia; grit's platform is Python's `sys.platform`, which is
  `dolly` here, so the block takes `os == 'dolly'`.

All five are in `ui-dolly.patch` and `args-ui.gn`. The X11 stage's patch also changes
`ui/base/BUILD.gn`, so its staging applies ui's patch first. Peak 6,295 MiB.

The second build (23:20 to 23:57, peak 6,644 MiB) compiled every unit and stopped at the
window check's link: ANGLE's system utilities (`GetEnvironmentVar`, `GetTempDirectory`,
`SetCurrentThreadName`, `IsDebuggerAttached`, `BreakDebugger`) are compiled for Linux,
ChromeOS, Android and Fuchsia only (`libGLESv2.gni`). ANGLE takes Dolly for POSIX already
(`platform.h`); its POSIX and `/proc` utilities are now compiled for Dolly too.

**The window on the page (25 November, 00:45, `test/window-browser.mjs`).** chromium-ui's third
build passed (`716065eca`). Chromium's Ozone on Dolly's platform draws on the page: the first
frame 0.1 s after the command; animating at 1280x800 the program presents 614 frames a second
in Chrome (429 in Firefox), the page paints 60.0 of its 62.0 animation frames a second (58.6 of
61.4), a frame's drawing takes 0.34 ms (0.24) and its copy to the display 1.27 ms (1.22).
**Input did not arrive**: no square under the pointer, no key. A probe (`bin/input-probe.c`,
`input-probe.mjs`) shows input@0 delivers pointer and key records to a program in either order
of leases and to a thread other than the one that took the lease. The cause was Dolly's
window: its event reader was a member constructed before the window's weak pointer factory, so
the callback it posts every record to held a weak pointer of a factory not yet made, and every
record was dropped. The reader is now made in the constructor's body (`ui-dolly.patch`); ui is
built again when the 9 GB slot is free.

Proved without the slot (01:10 to 01:27, `bin/window-session.mjs`): a session over the
`chromium-ui` image (it opens: 962 MB) puts the tree together from the three source archives
and the three output archives in 176 s; with the fixed window's two files newer, Ninja plans 3
steps (two units and the link, 10 s). The window test's input then passes, and the test's own
timing of keys was wrong: the page's key handler stops a key's propagation, so a key is timed
from just before it is pressed (`test/window-browser.mjs`). Input to the frame painted:

| | pointer | wheel | key | in the program, event to present |
|---|---|---|---|---|
| Chrome | median 16.6, p95 23.6 ms | 16.6, 18.2 | 9.1, 9.6 | median 2.37, p95 2.98 ms |
| Firefox | 16.8, 19.4 | 7.8, 21.5 | 8.9, 21.5 | 2.60, 4.08 |

70 events, five keys and 2,400 pixels of scrolling arrived in each. So an event costs the
program 2.4 to 2.6 ms to its frame; the rest is the page's next animation frame.

The image built again with the fix (25 November, 09:23) passes the window test as it stands:

| | pointer | wheel | key | in the program, event to present | frames presented, painted |
|---|---|---|---|---|---|
| Chrome | median 16.6, p95 16.7 ms | 16.6, 23.4 | 13.8, 14.2 | median 1.59, p95 2.30 ms | 452 a second, 54.5 of 61.4 |
| Firefox | 16.9, 17.6 | 13.2, 16.0 | 13.3, 15.1 | 1.48, 1.84 | 531, 47.7 of 61.3 |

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

Night of 21 to 22 November: the chain of Rusts builds as unit `dolly-chromium-rust` in the 9 GB
slot (its section has the times), and beside it base's C++ side: the port is
`demos/chromium/base-dolly.patch`, and base's whole closure of C++ (2,039 units) compiles in
Dolly but the six units that wait for Rust's bridge. Left for base: Chromium's rustc (the
chain), bindgen with a libclang, the link, and a test that runs base's pump, launch and shared
memory in both browsers. `headless_shell`'s build files load for Dolly (28,511 units).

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

**Staged and stopped at the build slot's memory (23:10).** `demos/chromium/rust/` carries
`demos/rust`'s compiler patch to the three revisions (one file serves 1.99.1 and 1.100.0,
Chromium's revision moved two places) and its libc patch to 0.2.189, which all three lock (two
of its declarations are upstream's now); `prepare-rust.py` stages each Rust's sources (100 MB,
35,000 files) and all three stage. `Dollyfile-chromium-rust1.99` compiled 256 of the
compiler's crates three times and was killed each time by the 6 GB cap of a build slot: at
two jobs at the 190th crate (peak 6,170 MiB), at one job at `rustc_interface`, the last but a
few (5,800 MiB), and the same without incremental compilation (5,786 MiB). The link is still
to come. It is the filesystem, which is memory: the target directory grows with every crate.
`rust-build` itself peaks at 8,635 MiB and is built in the 24 GB slot. No Dolly limit is met;
the chain needs the 9 GB slot (`bigbuild`), which is the integrator's to give. No source
error has shown: every crate that was reached compiled with `--cfg bootstrap`.

**In the 9 GB slot (integrator, 23:20), as unit `dolly-chromium-rust` (night of 21 to 22).**
rustc 1.99.1 is compiled and linked inside Dolly by Dolly's rustc 1.98.1: 2,440 s with the
machine's cores, 3,558 s on the three the round leaves, peak 6,125 to 6,516 MiB; its standard
library by the new compiler in 207 s. Two things stopped the image after the compiler, each a
full run to find, and each a difference between a rebuild and a step up:

- The standard library's build scripts are programs of the build: Cargo compiles them without
  `--target`, against the installed library, which the compiler before built ("found crate
  `compiler_builtins` compiled by an incompatible version of rustc"). `rust-build` never meets
  this, since its seed is the same release. The recipe keeps the compiler before beside the new
  one for the length of the step and its `RUSTC_WRAPPER` gives it what has no `--target`.
- rustc 1.99 asks Emscripten's linker for a program's entry by its JavaScript name, `_main`,
  where 1.98 named the WebAssembly symbol (`___main_argc_argv`); Dolly's link driver
  (`demos/rust/rust-linker.c`) takes every name for the symbol ("symbol exported via --export
  not found: main"). The chain's first image wraps the driver to rename it. `chromium-rust1.99` is built with both (02:29: compiler 2,949 s, library 174 s, peak
5,974 MiB; `rustc 1.99.1` compiles and runs a program). **`chromium-rust1.100` stops after 15 s
of its compiler step:** "cannot compile `proc-macro` crate to wasm targets without
-Zwasm-proc-macros" (the first procedural macro, `displaydoc`). Rust 1.99 has a gate that 1.98
lacked; the recipe has to pass the flag before the chain goes on. Bindgen 0.73.2 at Chromium's
pin, with a libclang compiled from Dolly's LLVM sources against `llvm-build`, is built in a
session by Dolly's rustc 1.98.1 and writes base's two bindings as expected (84 MB; `-l c++`
and a `mallinfo` for LLVM on the link); its recipe is not written (`rust/prepare-bindgen.py`
stages its sources).

**The chain is built (22 and 23 November).** `chromium-rust1.100`: compiler 1,300 s, peak
5,621 MiB, after three stops (the proc-macro flag; the `object` crate defining its native file
format twice on a target that is unix and wasm, patched in staging; documentation examples
the compiler includes from `tests/ui`). `chromium-rust`, rustc 1.101.0-dev (8a9dd7abd):
compiler 958 s, library 58 s, peak 5,678 MiB. `bindgen` is a package (peak 5,143 MiB).

**base is an image (24 November).** `chromium-base`, a build stage: Chromium's GN and Ninja
build base and its closure with Chromium's rustc and bindgen (913 to 1,535 s, peak 4,573 MiB)
and keep the built tree as `/opt/chromium/base-tree.tar` (a snapshot keeps no file times; the
recipe proves that Ninja finds nothing to build after unpacking it). `chromium-base-check` is
the check program as a package; `npm run test:demos -- chromium` passes in Chromium and
Firefox with it. rustfmt is not built: on Dolly `run_bindgen.py` leaves bindings unformatted.

Since 23 November a second agent (branch `port/chromium-gfx`) has the drawing stages (Skia,
ui/gfx, cc, viz, the window); this task keeps base, //net and Mojo, media and PDF as needed,
Blink, content and the final link. Prebuilts met on that path are replaced by what Dolly
builds or left out, each noted here: so far `tsgo` (TypeScript, for WebUI and the DevTools
overlay), undecided.

**//net, Mojo and ipc (24 November).** For Dolly they are 3,926 units with base's closure,
about 1,500 beyond it (net 969, Mojo 230, components 81, services 43, ipcz 37, crypto 31,
url 26) and 98 Rust crates. In a Chrome session the first build ran 4,302 of 4,494 steps with
seven failed jobs and no Dolly change to them; with `net-dolly.patch` and four arguments the
stage builds (`libnet.a` 20.5 MB) and `test/net-check.cc` passes its six lines: a digest, a URL,
response headers, a TCP socket that is refused ("Function not implemented"), a message pipe
and a mojom interface whose bindings Dolly's Python generated. The seven, and what they got:

- Kerberos (3 units): `use_kerberos=false`.
- The certificate verifier: `chrome_root_store_only=true`, and Chrome's roots alone where
  Linux takes NSS for a user's own (an `IS_DOLLY` condition beside ChromeOS's).
- The resolver's state (`res_ninit`): its two files are out for Dolly, which has no DNS.
- `getpeereid`: a Dolly socket pair carries no credentials of its peer.
- The variations platform: none of those a study names (not the Linux fallback BSD gets).
- The mojom parser: Dolly's Python has no `_multiprocessing`; the parser has no serial
  switch, and now takes its own serial branch when that module is absent.

Prebuilts on this path: **Node, left out.** Its one action in this build writes TypeScript
for a protobuf; `enable_js_protobuf=false` is upstream's argument. **`tsgo`**: GN loads its two
paths for this stage and runs neither; the patch names them for a Dolly host until the
drawing stage's `tsc` rule replaces the entries.

**The network edge: an `HttpTransaction` on http@0 (24 November, 05:10).** Not a loader factory
of Dolly's own: `net/http/http_transaction_dolly.{h,cc}` is what `HttpNetworkTransaction` is on
sockets, and `URLRequestContextBuilder` makes its factory the network layer of every context
on Dolly. Everything above stays Chromium's: the cache, cookies, redirects (the broker is not
asked to follow; URLRequest does, with its own checks), `URLRequest`, and so the network
service's `URLLoader` unchanged. It starts a request with `dolly_http_start` and polls
`dolly_http_poll` from the message loop every 2 ms while it waits (the broker has no
descriptor to watch; if that shows in a page's load time, a readiness descriptor for http@0 is
the contract to ask for, not taken now). Measured in the Chrome session: `net-check URL` builds
a `URLRequestContext`, and a `URLRequest` fetches the session server's file through the
broker, status 200, 778 bytes. What the broker being the browser's fetch means, written in
the file: no address, certificate or timing of the connection reaches Chromium; the body
arrives decoded, so `Content-Encoding`, `Content-Length` and `Transfer-Encoding` are not
passed on; a request body is sent whole, and one that is not in memory is `ERR_NOT_IMPLEMENTED`
for now. Not yet measured: what fetch does with the headers a page may not set (`Cookie`,
`User-Agent`), which decides whether Chromium's cookies reach a server. The first link with
the transaction also found two more functions base owes a system (total memory, a process's
creation time): `sys_info_dolly.cc`, `process_dolly.cc`, carried in `net-dolly.patch` until
base's image is next rebuilt.

**`chromium-net` is an image (24 November, 06:46)**, built in the 9 GB slot: 1,943 steps on
base's reused tree, peak 6,413 MiB, snapshot 1.07 GB. `chromium-net-check` is its check as a
package; the demo's cases pass in Chromium and Firefox, with a fetch of the site's
`/amy-index.txt` by Chromium's `URLRequest` through the broker (a run with a wrong expectation
fails, as it must). The cases ran without `chromium-skia`'s, whose image is in the drawing
stage's tree. An image holds 2 GiB at most (`DOLLY_SNAPSHOT_MAX_MEBIBYTES`): the tree as plain
files, 2.9 GiB, could not be saved, so the stage keeps it as `net-tree.tar.gz`, written as a
stream. **That limit, before any slot's memory, is the wall for keeping a whole tree:** Blink's
will not fit, compressed or not. To decide at the next stage, by measurement: a stage keeps
what later ones read (libraries, headers, generated headers, the build files that name them)
if GN can take a component's static libraries without its BUILD files being forked.

**The stage layout, measured and chosen (24 November, 07:00).** What base's and net's tree is
made of (the session's `/tmp/chromium` after the net stage, 1,324 MiB in 46,000 files):

| Part | MiB | Files |
|---|---|---|
| Sources (`.cc .h .rs .py`, data, build files) | 520 | 36,500 |
| Rust libraries (`.rlib`, `.rmeta`), both toolchains | 487 | 241 |
| Objects (`.o`) | 82 | 3,942 |
| Static libraries (`.a`) | 70 | 179 |
| Generated sources and headers | 43 | 2,096 |
| Procedural macros, the rest of `out` | 122 | 1,100 |

The image's limit is on files, not on this sum: with the tree as files a capture was 2,892 MiB
(91,645 paths) and refused; as one compressed archive the image is 1,023 MiB on disk.

- **Libraries, headers, generated headers and build files only: not with Ninja as it is.**
  Objects are 6% of the tree, so dropping them saves little; and Ninja wants every edge's
  output and input in place: with one object of `url` removed it plans the object, the
  library and the link again (measured, `ninja -n`: 3 steps), which needs the sources. A stage
  cannot hand on a component as a prebuilt library without that component's `BUILD.gn` saying
  so, which is the fork to avoid.
- **A component build's shared libraries: Dolly's linker does not take them.** `c++ -shared`
  makes one, and a program cannot be linked against it ("wasm-ld: attempted static link of
  dynamic object"; `-l` does not find it): a shared object is what `dlopen` loads (dso@0), not
  what a program names at link time. The contract that would allow it, a main module with
  dynamic dependencies the loader resolves at start, is not asked for: it would not shrink the
  tree either.
- **Chosen: no stage keeps the tree.** A stage's image keeps the outputs it added (`out/` files
  newer than its start, one compressed archive in a folder of its own,
  `/opt/chromium-STAGE/out.tar.gz`). A later stage puts the tree together from parts, in order:
  each stage's sources from its pinned source archive (static files of the site; their files
  carry one old time, so they never look newer than an output), each stage's outputs by `COPY`
  from its image. Every image then stays far below 2 GiB, whatever the tree's size. What it
  costs: the assembling stage holds the whole tree in memory, as before, and that, not the
  image, is the next limit (6,413 MiB at the net stage in the 9 GB slot). `stage-tree.py` does
  both ends; `chromium-net` proves it on itself by building the tree again from base's
  archive, its own sources and its own outputs and finding nothing to build.
  `chromium-base` still keeps its whole tree as one archive (sources and outputs, 1.6 GiB
  image); it moves to the same layout when its image is next rebuilt.
- **Built so (09:00, 9 GB slot):** Ninja 1,943 steps in 2,481 s; the stage's outputs are
  3,491 files, 258 MiB, a 79 MiB archive; reassembled from base's archive, net's sources and
  that archive, `ninja -n` says "nothing to do"; the snapshot is 690 MB (1.07 GB with the tree),
  peak 6,765 MiB. `chromium-net-check` passes its six lines in the image build.

What its tries found on the way: a recipe's `FROM` files carry the build's start time, so
Ninja rebuilt base (`tasks/20261123-193103-chromium-01`; an interim step in the recipe gives
tools and headers the image time, after which Ninja has "nothing to do" for base and the stage
is 1,939 steps, not 4,468); and memory: with base's tree unpacked the build reached 5,673 MiB
at step 927 and the tab crashed in the 6 GB slot. A session cannot start from
`chromium-base` at all (1.66 GB of kernel memory exceeds the browser's storage quota when a
session captures its image).

**One set of arguments for every stage (24 November, evening).** An argument that changes a
define or flag of an earlier stage's units makes a later stage build that stage again, so all
stages share `demos/chromium/args.gn`, staged in base's source archive as
`//build/args/dolly.gn`; a stage's `args.gn` is `import("//build/args/dolly.gn")` and what is
its own. A later stage's own arguments go in its source archive as
`//build/args/dolly-STAGE.gn` and every stage after it imports them too, so base is never
repinned for them. Only what changes base's or net's units, or is a choice for the whole
browser, is in `dolly.gn`. Measured with native GN on the scratch tree (`bin/argsdiff.sh`,
`bin/argsimport.sh`, `bin/census.sh`), by `ninja -t commands`:

| Arguments over net's | net stage's 4,526 commands that change |
|---|---|
| `use_ozone`, `use_aura` (global defines `USE_OZONE`, `USE_AURA`) | 3,944 |
| then the window stage's (Ozone's platform, ANGLE, Dawn, SwiftShader, P2P, Linux's services) | 0 |
| then `headless.gn`'s | 1,661, all from `icu_use_data_file=false` |

- **DCHECKs off** (`dcheck_always_on=false`): on by default in a build that is not official,
  with the expensive ones; they doubled V8's time on the simulator and are in every unit. A
  snappy browser is built as a release is. Every unit changes, once.
- **ICU's data stays a file** (upstream's default for `content_shell`): embedding it
  (`headless.gn`) writes it as assembly (`make_data_assembly.py`; upstream's C++ path is for
  `current_cpu == "wasm"` only), and Dolly has no assembler.
- **Verified:** with `dolly.gn` imported, base's 2,586 commands are identical in net's graph
  (only `base_check`'s two edges are not in it), no unit has `DCHECK_ALWAYS_ON`, every one has
  `USE_OZONE` and `USE_AURA`; the browser's choices change none of base's or net's commands
  (0 of 2,588 and 0 of 4,526). base's `gn gen` warns of arguments its files do not declare and
  goes on.
- **base moves to the layout** with them: no `/opt/chromium/base-tree.tar`; base keeps what it
  wrote in its tree (`/opt/chromium-base/out.tar.gz`), a later stage `SOURCE`s base's archive
  and unpacks both. `stage-tree.py keep` keeps every file the stage wrote under
  `/tmp/chromium` (its arguments and the build files its recipe writes too), from the whole
  second of `begin`. `chromium-net`'s image keeps base's archive beside its own, so a stage
  `FROM chromium-net` has both.

**The network service is not a stage on net (native GN, 24 November, 21:00).** Its closure
for Dolly is 11,772 units, 8,505 beyond net's stage: `services/network` →
`components/variations/net` → `blink/public/common` → `media/capture` →
`webrtc_overrides:webrtc_component` → WebRTC → its neural echo estimator → TFLite. Beyond net:
WebRTC 1,125, Skia 1,073, generated sources 1,864, ui 516, media 427, the service's own 328,
ANGLE 307, cc 284, TFLite 205, Blink's public part 158. So it is built after the drawing
stages and media; its own 131 units compile against their headers before that, in a session.

**Upstream's switches against content_shell's closure** (31,672 units with the browser's
choices above; `enable_js_protobuf=true` for this count, see below). Measured each alone:

| Switch | Units | WebRTC | TFLite | Kept, and why |
|---|---|---|---|---|
| none | 31,672 | 1,144 | 240 | |
| `rtc_enable_protobuf=false` | does not load | | | Chromium's WebRTC requires it |
| `rtc_enable_sctp=false` | −71 | −71 | | kept: data channels need peers Dolly cannot reach |
| `rtc_build_dcsctp=false` | does not load | | | |
| `build_tflite_with_xnnpack=false` | −31 | | −7 | kept: only the echo estimator runs TFLite |
| `build_with_model_execution=false` | −134 | | | kept: on-device models |
| `enable_media_remoting=false` | −106 | | | kept: playback on another device |
| `enable_libaom=false` | −133 | −2 | | kept: the AV1 encoder (decoding is dav1d's) |
| `media_use_iamf_tools=false` | −84 | | | kept: IAMF immersive audio |
| `enable_printing=false` | −36 | | | kept: Dolly has no printer |
| `webnn_use_tflite`, `enable_ml_internal`, `build_with_mediapipe_lib`, `enable_on_device_translation`, `enable_screen_ai_service`, `enable_vr`, `enable_openxr`, `enable_mdns`, `enable_pdf`, `use_cras`, `enable_cast_receiver`, `media_use_openh264`, `build_tflite_with_ruy`, `rtc_include_opus`, `rtc_build_libvpx`, `rtc_exclude_audio_processing_module` | 0 to −2 | | | not in this closure |
| `enable_plugins=false` | does not load | | | PDF needs it |
| `enable_dav1d_decoder=false` | −2 | | | not taken: AV1 video |
| all of them | 31,070 | 1,071 | 233 | |

So no upstream switch cuts the chain to TFLite: Chromium 158 has no `enable_webrtc`, and the
echo estimator's model handle depends on `//third_party/tflite` whenever
`build_with_chromium`. WebRTC (1,071) and TFLite (233) are built. The kept switches are in
`dolly.gn`. Not yet decided, for content's stage: `enable_js_protobuf=false` does not load
content (`traces_internals`' WebUI writes TypeScript from Perfetto's config proto), and
content's test support names Dolly in no list of systems (`content/test/BUILD.gn`'s `data`).

**base's patch takes PartitionAlloc's port and base's paths (24 November, 21:00).** The Blink
agent's `pa-dolly.patch` (`ebbf8d020`: wasm64 as PartitionAlloc's small address space, its page
allocator for Dolly) and `base-paths-dolly.patch` (`e99394783`: `base_paths_dolly.cc`, the
program's path from `/proc/self/exe`) are in `base-dolly.patch` now, with the three base files
`net-dolly.patch` carried (`sys_info_dolly.cc`, `process_dolly.cc` and their `BUILD.gn` lines):
one diff a file, made by applying them in order to the release's files after
`build-dolly.patch` (`bin/combine-patch.sh`). base's patch is whole again, and a later stage's
extraction of base's files equals base's, so its source archive carries none of them.

**The drawing side after the window is not a stage before V8 (native GN, 21:25).** The
drawing agent's list for ui's root (`//cc`, Viz, the GPU's client and service, `ui/aura`,
`compositor`, `display`, `latency`, `accessibility` and the rest) has 13,558 units, and each of
them reaches `//third_party/blink/public/common` (`blink/public/mojom`, `services/viz`'s
compositing interfaces), and through it media and WebRTC; `ui/accessibility` reaches V8
(`ui/accessibility/platform`). So ui's stage keeps the window check's closure, and cc, Viz,
the GPU and Aura are built after V8, with Blink's public part, media and WebRTC. The chain
(integrator, 21:30): base → net → ui → v8 (Blink agent) → platform → blink (Blink agent).
The platform stage, counted natively as that list's closure less the window's (6,334 units)
and V8's: about 5,700 units, WebRTC 1,052, generated 1,300, media 481, ui 316, cc 231, the GPU
214, Blink's public part 205, Viz 200, TFLite 198, the network service 170, Opus 137. That is
the largest stage yet; if its memory or hours say so, it splits in two along media and WebRTC.
Measured for the split (native GN, 25 November): `//media`, media's capture, its Mojo services
and `webrtc_component` have 3,291 units beyond the window's, WebRTC 1,061, media 594, the
network service 387, the GPU 257, TFLite 202, Opus 137, Dawn 98, Viz 72, and **no V8 and no
Blink**. The platform's other 2,444 units (Blink's public and common parts, cc, the rest of Viz
and the GPU, Aura, the compositor, accessibility) come after it. So two stages: media (on
ui's or V8's tree) and then the platform.

**The network service's own units in a session (24 November, 21:00 to 22:00).** A Chrome
session of `chromium-rust` with Python, GN, bindgen and Ninja, the tree from base's and net's
source archives and a third archive for the service (`bin/stage-network.sh`: the window
stage's directories, Blink's public part, media, device, the components and the rest the
closure names, pruned to headers, build files, scripts and what the closure's edges read,
`bin/closure.py`; 41,211 files, 103 MB), and `dolly.gn`. GN loads the graph in Dolly (4,832
targets). Ninja (`-k 0`, three jobs) ran 2,198 steps in 1,934 s, protoc, Perfetto's and
FlatBuffers' compilers and the Rust bridges among them, and built 478 of the service's 614
units without a change. What stopped:

- Samurai plans nothing while an input is missing anywhere in the closure; 142 inputs no
  archive held were given (33 from the release, 109 empty: the window stage's TypeScript
  library and Dawn's version file, which that stage writes).
- TypeScript (`ts_library.py`, five actions): no Janis in this session; the window stage
  installs it.
- **Tint's sources are written by a Go program** (`third_party/dawn/tools/generate-sources-gn.py`
  runs `go run ./tools/src/cmd/gen/sources` from a prebuilt Go in `tools/golang`). It is in
  every graph with the GPU's client: `gpu/command_buffer/client` → Dawn's wire → Tint's WGSL
  reader, with no switch. Dolly builds Go (`demos/go`): the platform stage takes the `go`
  package, the Go modules Dawn's `go.sum` pins, and the path to its `go`.
- `tools/variations/fieldtrial_to_struct.py` has a list of platforms without Dolly (one word).
- Lottie's minifier, and two staging gaps (`sql/`, `third_party/liburlpattern`).

With the two gaps staged, Ninja built 483; the 131 units behind the failed actions were then
compiled each alone (`netsvc/flat.sh`: their commands from `ninja -t compdb cxx cc`, without
the steps they wait for) in 565 s: **all 614 of the service's units compile in Dolly, and none
needed a change to its source.** Left for its stage: the five actions above.

**The platform stage's session (24 November, from 22:45).** The window's closure taken from
the drawing list's (native GN, headless Ozone): 5,735 objects without V8's (WebRTC 1,061,
Blink's public and common parts and their Mojo 922, the network service 453, cc 208, TFLite
202, Viz 202, the GPU's command buffer 167, media's base 165, `services/viz` 160). Its tree:
base's, net's and ui's source archives and a fourth (`bin/stage-platform.sh`: the directories
of every input the closure names that those three lack, and the files the patches change so
that they apply, pruned as the network service's; 42,542 files, 88 MB), `dolly.gn` and
`dolly-ui.gn`, and Janis. GN loads it in Dolly: 5,130 targets. The closure also names three
prebuilts, each a question for the stage: gperf (`third_party/gperf/cipd`), the DevTools front
end's esbuild, and **Crubit**: the C++ bindings of Rust's `core`, `alloc` and `std`
(`build/rust/std`'s `*_bindings_crubit_action`), so `chromium-crubit` is needed by the
platform stage, before Blink.

**The platform stage's check (native GN, 25 November, 09:20).** Dolly has no GL, Vulkan or
Dawn, so Chromium composites in software there: Viz's software renderer into Ozone's canvas
(`SurfaceFactoryOzone::CreateCanvasForWidget`, which Dolly's platform has). Aura's demo
(`//ui/aura:aura_demo`) cannot: its context factory is the test one, Skia's GPU output surface
only, and its test support adds 883 units (Perfetto, libxml, googletest). Viz's own demo
(`//components/viz/demo:viz_demo`, not test code) composites in software unless given
`--viz-demo-use-gpu`: a client submits frames of solid quads (red, green, yellow, changing every
60 frames) and embedded surfaces to Viz's service in the same process, which draws them in the
window. It adds 9 units to the platform's. So the platform's check is `viz_demo` on the page,
in Chromium and Firefox. `tools/variations/fieldtrial_to_struct.py` takes `dolly` as a platform
(`platform-dolly.patch`): no study of the testing config names it, so the build takes none.

**The platform's JavaScript and TypeScript actions in a session (25 November, 10:30,
`bin/js-actions.mjs`).** Its 34 such targets (WebUI's 26 `ts_library`, Lit's rollup and terser,
Lottie's minifier, DevTools' declarations and the inspector overlay's esbuild) and the 226 steps
they wait for (grit's preprocessing, Mojo's TypeScript bindings, path mappings), from Ninja files
GN wrote natively on the staged trees, run by Samurai in a `system` session with Janis, Dolly's
esbuild and tsgo where the platform's recipe puts them: 259 of 260 steps pass in 86 s. The one
failure was Janis's: DevTools' `esbuild.js` finds the esbuild it runs from
`import.meta.dirname`, which Janis did not set, so the path came out relative and esbuild's API
gave up ("Unsupported platform: wasm wasm64 LE"). Janis now sets `import.meta.filename` and
`dirname` as Node does (`da0a8d516`; demos/javascript's tests pass in Chromium and Firefox,
its Node oracle comparing both): then all 259 steps pass, in 74 s (11:31).

**Blink after the platform (native GN on the staged trees, 25 November, 12:00).** Blink's
graph (`//third_party/blink/public:blink`) loads on the platform's tree: 22,617 units, 9,370
beyond the platform's, and 686 inputs no stage has yet (libzip, Optimization Guide's protos,
TFLite Support, CrabbyAvif, OTS, libutf, CLD 3, libxml, libphonenumber, libxslt, Paint
Preview, Mako, the inspector protocol's C++). `headless_shell`'s graph does not load there yet
(components' policy templates, for sync): the content stage's staging.

**The prebuilts, each with Dolly's own build of the program (25 November, 07:15 to 07:45,
probes in sessions of `system`, `bin/*-probe.mjs`):**

- **Tint's generator runs under Dolly's Go.** `go run ./tools/src/cmd/gen/sources` (what
  `third_party/dawn/tools/generate-sources-gn.py` runs) builds and writes Tint's 26 generated
  sources in 116 s, from Dawn's `go.mod` with no module beyond Dawn's own (its 20 packages
  import only the standard library), `GOPROXY=off`. Its inputs are Dawn's `*.tmpl`,
  `*.tmpl.inc` and `*.def`. The script names a CIPD Go by platform, which raises for
  `sys.platform == 'dolly'`: the platform stage installs `go` and patches that one line to
  take `go` from `PATH` on Dolly.
- **gperf**: Blink's scripts take `//third_party/gperf/cipd/bin/gperf` on a POSIX host; Dolly's
  `gperf` package (GNU gperf 3.1, built in Dolly) is copied there by the stage's recipe.
- **esbuild**: DevTools' `scripts/build/esbuild.js` (the inspector overlay, which Blink's
  resources need) runs esbuild's JavaScript API with `ESBUILD_BINARY_PATH` at
  `third_party/devtools-frontend/src/third_party/esbuild/esbuild`, a Linux binary. DevTools'
  package is esbuild 0.28.2, and so is Dolly's `esbuild` package: it is copied there. Under
  Janis the API's child process starts, and its handshake and the CLI over pipes work, but a
  build never returns: Go on Dolly is one thread, and esbuild's service reads stdin in one
  goroutine while others answer, so a blocking read stops them all (measured;
  `tasks/20261124-224241-go-blocking-read`). (Also: esbuild's API refuses the path
  `/usr/bin/esbuild` itself, so the binary must be a copy.)
- **TypeScript**: Chromium's `ts_library` runs TypeScript 7.0.2, the compiler written in Go
  (`third_party/typescript`: a CIPD binary, its `lib.*.d.ts` beside it with Chromium's patch to
  `lib.dom.d.ts`). ui's patch runs the release's TypeScript 6.0.2
  (`third_party/node/node_modules/typescript`) under Janis instead. The platform stage has 26
  `ts_library` actions (WebUI's resources: `cr_elements`, `cr_components`, Lit, Polymer), each
  running the compiler twice. TypeScript 7.0.2's source (typescript-go, tag
  `typescript/v7.0.2`) cross-builds for dolly/wasm64 unchanged (natively, 59 s). Natively, both
  compile WebUI's `js` resources (25 files, preprocessed as grit would) without an error:
  TypeScript 6 in 0.6 s, tsgo in 0.06 s (tsgo with Chromium's lib patch only). DevTools'
  TypeScript (the inspector overlay's declarations, `ColorUtils`) runs tsgo's binary itself
  (`typescript_vars.gni`), so the platform stage needs tsgo either way. A `tsgo` package
  (`demos/go`, built by Dolly's Go) is staged. Its build outgrew the 6 GB slot twice (OOM killer,
  peak 6,022 MiB with one compile at a time): natively its largest package (`internal/ast`)
  compiles in 1.7 GB, and its build cache holds 1.4 GB, which in Dolly is the kernel's memory
  beside the toolchain's 1.5 GB. It is built in the 9 GB slot (not yet). Timed in Dolly (Chrome, 10:05,
  `bin/tsgo-bench-cross.mjs`, tsgo as the port's Go cross-builds it natively): compiling the
  same 25 files as `ts_library` does takes tsgo 0.7 to 1.1 s and 0.2 s for its second run
  (`--listFilesOnly`), TypeScript 6 under Janis 8.4 s and 6.8 s; both write the same 51 files.
  So the platform stage runs tsgo for Chromium's own `ts_library` too (`platform-dolly.patch`
  takes back ui's route through Janis in `tsgo.gni` and `typescript.py`; it belongs in
  `ui-dolly.patch` when ui is built again).

**For `demos/rust`
  when it moves to 1.99 or later:** the driver needs `_main` to mean the entry (not changed
  here: it is not this demo's file, and it would rebuild every Rust image).

### base's C++ side, unit by unit (2026-11-21, 23:40; the chain builds beside it)

`gn gen --root-target=//base --root-pattern=//base:base` loads for the Dolly target, natively
and in a session: 853 targets, and `base` is 2,386 C/C++ units (base's own 493, Perfetto 673,
ICU 457, BoringSSL 422, Abseil 137, protobuf 135), 44 Rust crates and 142 actions. GN picks
base's `_posix` files for it without a word. The build files' entries so far (in the scratch
repository, not yet a patch of the demo):

- `partition_alloc.gni`: `wasm64` among the 64-bit processors.
- `rust.gni`: Dolly's target (`wasm64-emscripten-probe`, also in `known-target-triples.txt`) and
  `wasm64` among the architectures.
- `toolchain.gni`: a copy command for a Dolly host. Upstream's is `ln -f … || cp -af …`: Dolly's
  filesystem has no hard links and its `cp` has no `-a`.
- An argument, not a patch: `clang_warning_suppression_file=""` (the driver does not take
  `--warning-suppression-mappings`).
- The C++ units wait for Rust's actions even to start (`rustc --print=cfg` is among their
  order-only inputs), so base's C++ is compiled in a session of `rust-build`, with Dolly's
  rustc answering.

The first compile of base's 493 units in Dolly (605 s at three jobs; most stop at a header) by
what stops them:

- **Perfetto has no system for Dolly** (`perfetto/base/build_config.h` ends in "OS not
  supported"; 200 of the errors are its undefined flags and what follows from them: `pollfd`,
  `DIR`, `readdir`). base cannot be built without Perfetto in this release (no
  `enable_base_tracing`). Its list has a WebAssembly entry, keyed on Emscripten, that builds it
  without threads and sockets. Decision: Dolly takes that entry; tracing is not what the first
  browser needs.
- **PartitionAlloc: 8-byte alignment with 64-bit pointers** (22 units): Dolly's
  `alignof(max_align_t)` and default `new` alignment are 8, so the smallest bucket is 8 bytes
  and a freelist entry is 16. PartitionAlloc's own `build_config.h`, like `build/build_config.h`,
  also takes `__wasm__` for a 32-bit processor. To do: `__wasm64__` as 64 bits in both, and a
  16-byte minimum for it.
- **double-conversion** (8 units, base's copy and ICU's): its list of processors has `__wasm32__`
  and not `__wasm64__`.

After those three (00:15): protoc, the first program of Chromium's own that the build runs, is
compiled, linked and run in Dolly by this build (its plugin launch is `fork` and `exec`; a
`posix_spawn` path for Dolly, as GN's). With base's units compiled apart from their order on
Rust (`bin/flat.py`: Ninja holds every C++ unit of base behind `rustc --print=cfg` and the
`cxx` bridge's headers), 459 of base's 490 own units compiled before a line of Dolly's own was
written. What the rest needed, and what the port is so far:

- **Identity.** `build_config.h` already knows a POSIX-like WebAssembly system: `__wasm__` is
  `IS_ASMJS` and `IS_POSIX`, with no claim to be Linux or Emscripten. Dolly takes that path and
  adds one flag of its own, `BUILDFLAG(IS_DOLLY)` (from `__dolly__`), for the places below.
  `wasm64` is new to the lists of 64-bit processors (`build_config.h`, PartitionAlloc's copy,
  double-conversion's two).
- **PartitionAlloc**: a 16-byte minimum slot on wasm64 (its alignment is 8, a freelist entry two
  pointers), and 8 bytes more for the thread cache (measured: 1,528 bytes, the bound 1,520). The
  allocator shim is off by arguments (`use_allocator_shim=false`,
  `use_partition_alloc_as_malloc=false`, BackupRefPtr off): Dolly's malloc stays malloc.
- **Perfetto**: its WebAssembly configuration, with a POSIX clock and `gettid` in Emscripten's
  place.
- **Message pump**: `MessagePumpEpoll` has a poll mode of its own (`pollfds_`,
  `GetEventsPoll`), kept beside the epoll set. On Dolly the epoll calls are compiled out, the
  poll mode is the only one, and a pipe stands for the eventfd that wakes it. It is the pump for
  I/O and for the UI. Smaller than a pump of Dolly's own (Fuchsia's is 528 lines).
- **Launch** (`launch_dolly.cc`): `posix_spawn` with file actions for what `LaunchProcess` does
  between fork and exec. Probed in Dolly (`sample/p5.c`): a child inherits what is not
  close-on-exec and nothing that is; `adddup2`, `addclose` (also of a closed descriptor),
  `addchdir_np` and `addopen` work; a child is already its own process group, and asking for one
  (`POSIX_SPAWN_SETPGROUP`) is refused. No code of the parent runs in the child, so a launch
  with a `PreExecDelegate` or raised limits fails.
- **Shared memory** (`platform_shared_memory_mapper_dolly.cc`): the design below; the region
  stays POSIX's.
- **Process metrics** (`process_metrics_dolly.cc`): a process knows its own memory's size and
  CPU time, and the system's memory from `sysconf`; nothing of another process.
- **Threads**: `gettid` is the thread's id (probed: distinct per thread; `pthread_t` is an
  integer here, not a pointer). The stack sampler's signal copier is out of the build
  (`StackSampler::Create` returns null, as on desktop Linux).
- **Rust in the build** (found on the way, to do with the chain's compiler): Dolly's `rustc`
  entry adds `--target` unless it sees one, and Chromium passes its own inside a response file;
  the target is a JSON file for Dolly's rustc and a name for Chromium (a name found through
  `RUST_TARGET_PATH` does not match the libraries built by path); Chromium links build scripts
  with `-Clinker=c++`; the depfiles name the `.rmeta` too, which Ninja refuses; Dolly's standard
  library has no `profiler_builtins` (off the list for Dolly, coverage only).

The units of what base depends on, compiled the same way (00:50, 1,527 s at three jobs): 1,549
units of Perfetto, ICU, BoringSSL, Abseil, protobuf, RE2 and zlib; six failed, five for
`gettid`'s header in Perfetto's Dolly branch (fixed) and one for the bridge's output. So the
C++ of base and its closure compiles in Dolly: 2,033 of 2,039 units, the six left waiting for
the `cxx` bridge. And the bridge itself: with Dolly's link driver last on rustc's line, the
build's own Ninja target for `gen/base/logging/rust_logger/lib.rs.h` succeeds in Dolly (49
steps: `cxxbridge`, a Rust program of Chromium's with its build scripts, compiled by Dolly's
rustc 1.98.1, linked and run). Dolly's `ninja` is Samurai 1.9.0 here, and warns of each Rust
depfile ("multiple outputs": it names the `.rmeta` beside the `.rlib`); the edge then reruns
every time, which is slow and not wrong.

To do for base's Rust beside the compiler: **bindgen** runs twice in base's build
(`alloc_error_handler_impl.h`, `log_severity.h`) and needs libclang, which Dolly's LLVM build
switches off (`CLANG_TOOL_LIBCLANG`); the Clang libraries it is made of are in `llvm-build`
(`/usr/lib/llvm-build/lib`). No Crubit in base's own build.

**base links and runs in Dolly (02:20, a Chrome session; not yet an image).** With Dolly's
rustc 1.98.1 (every Rust crate of base's build compiles with it), and two bindings written by
hand in the session where bindgen runs, the build's own Ninja builds `obj/base/libbase.a`
(9.1 MB; 2,510 steps, 3,633 s at three jobs beside the chain) and links a program against it.
`demos/chromium/test/base-check.cc` (2.9 MB linked) passes all eight:

    posted-task ok, delayed-task ok, thread-pool-wakes-pump ok, watched-descriptor ok,
    shared-memory-two-mappings ok, shared-memory-survives-unmap ok, launch ok, json-reader ok

So the pump's poll mode with its pipe, the mapper, `posix_spawn` launch and the Rust JSON
reader through the `cxx` bridge work. What the link and the first runs found, all in the patch:

- Undefined at the link, each a function a system gives base: thread types and names
  (`platform_thread_dolly.cc`: a Dolly thread has a name and no priority), the parent process
  (`process_handle_dolly.cc`), the profiler's module lookup, which is ELF's
  (`module_cache_dolly.cc`), a stack trace's printing where there is no `backtrace()`, and
  PartitionAlloc's stack trace (Linux's file, whose branch without frame pointers returns none).
- **A null return address.** `base::Location` takes `__builtin_return_address(0)` as a
  location's identity; in WebAssembly it is null. With DCHECKs on, its constructor's
  `DCHECK(program_counter)` fails, and the failure's message needs a location: every failed
  check, every `NOTIMPLEMENTED()` and every `Join` ended in "Maximum call stack size exceeded".
  On Dolly the identity is the file name's address and the line. Found by narrowing a program
  of probes (`dolly_check/t.cc` in the scratch tree) from the thread pool down to
  `Location::CurrentWithoutFunctionName()`.
- `BeingDebugged()` said `NOTIMPLEMENTED()`, whose message with DCHECKs on asks
  `BeingDebugged()`: a plain `false` for Dolly. `NumberOfEfficientProcessorsImpl`: 0.
- Rust in the build: procedural macros are named `NAME.wasm` without `lib` (Dolly's rustc finds
  a dynamic library by its crate's name and the target's suffix); `rustc_wrapper.py` leaves one
  rule in a depfile (Samurai reads one; before, every Rust edge reran each time).

Not measured: Firefox; DCHECKs off; base's own unit tests. To make it an image: Chromium's
rustc (the chain), bindgen with libclang (below), and rustfmt, which `run_bindgen.py` runs on
the output (a rustc tool; it is built with the compiler's own crates, like rustdoc).

**libclang for bindgen (02:10, the second session).** `llvm-build` holds Clang's libraries but
not the five libclang is made of: 75 units of `clang/tools/libclang`, `lib/Index`, `lib/Format`,
`lib/Tooling` and its `Inclusions` compile against `/usr/lib/llvm-build` in 411 s at three jobs
into six archives. Bindgen 0.73.2 at Chromium's pin is staged with its 71 crates
(`rust/prepare-bindgen.py`, 13.7 MB); upstream builds it `--features logging,static` against
exactly such archives.

### headless_shell's build files for the Dolly target (native GN, 2026-11-22, 00:40)

`gn gen --root-target=//headless --root-pattern=//headless:headless_shell` with base's
arguments and `//build/args/headless.gn` loads after nine stops: 11,759 targets, and
`headless_shell` is **28,511 C/C++ units, 240 Rust crates, 3,891 actions** for Dolly (33,085
units for Linux). GN chooses 84 `_posix` sources, 14 `_ozone`, 18 `_stub` and 3 `_linux` for it.
The stops, in order; the ones marked census are stubs in the scratch tree to see further, each
a piece of work of its stage:

- Arguments: `use_crash_key_stubs=true` (Fuchsia's choice; no Crashpad); ANGLE's Vulkan and
  SwiftShader off (SwiftShader compiles shaders to machine code).
- One word each: `wasm64` in ANGLE's and Skia's lists of processors, Dolly in `ui/menus`' list
  of systems.
- **TypeScript** (census): WebUI resources (`components/net_log/resources`) and the DevTools
  front end's inspector overlay, which Blink's resources depend on, are compiled by `tsgo`, a
  prebuilt native program for Linux, macOS and Windows hosts. Dolly needs a TypeScript compiler
  that runs in it (the JavaScript one on Dolly's Node-compatible runtime) or those resources
  built without it.
- **libxml** (census): its `config.h` is a directory a system, generated by running configure
  offline; Fuchsia takes Linux's. Dolly needs its own run of configure. The same will hold for
  the other libraries with generated configurations.
- **Dawn and SwiftShader's marl** (census): GN resolves every target of the files it loads, and
  these files list the systems and processors they know. Not built for Dolly (`use_dawn` is
  already false there), yet 688 Dawn units are in the graph through Blink's WebGPU: an argument
  or a patch at stage 7.
- **BoringSSL's assembly** (patched, base's stage): 123 `.S` files are in the build of every
  system but MSan's; Dolly has no assembler, and takes MSan's `OPENSSL_NO_ASM` configuration.
  BoringSSL's `target.h` knows `__wasm64__`.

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

## Handover: Blink, and V8 as a library (24 November)

For the agent that takes `third_party/blink` beside this task's services/network and content.
Stage 7 of the order below; its first stage is V8 as a library inside Chromium's tree, which
does not exist yet (`d8` builds V8 alone, from V8's own root with V8's own arguments).

**What a stage is.** A recipe `Dollyfile-chromium-NAME` (a `TOOLCHAIN`), a block in
`prepare-sources.sh` that stages what the stage adds, a patch `NAME-dolly.patch` of its own
(base's, build's and net's are shared and stay as they are; ask the integrator for a change in
them), a check program in `test/` linked against what the stage built, and a small `PACKAGE`
`chromium-NAME-check` that the browser test installs. `chromium-net` is the model for all of it.

**What it starts from.** `FROM chromium-net` (GN, Ninja, Python, bindgen, tar, Chromium's
rustc, and base's and net's archives), then the tree put together from parts, in order: for
each stage before it, that stage's source archive (`SOURCE /dist/static/chromium/STAGE.tar.gz`,
pinned; base's first) and then what it wrote (`/opt/chromium-STAGE/out.tar.gz`, from the
`FROM` image or `COPY` from the stage's image). Blink needs net's (Mojo, //net, ipc, url) and
the drawing agent's (Skia, ui/gfx, cc; branch `port/chromium-gfx`), and V8.
`stage-tree.py` (in base's source archive, at `/tmp/stage-tree.py`): `begin` before the
recipe writes its `args.gn`, `keep /opt/chromium-NAME/out.tar.gz` after Ninja. A recipe copies
from another image only a declared `FOLDER`, to the same path.

**Arguments.** `args.gn` is `import("//build/args/dolly.gn")` (the demo's `args.gn`), the
`dolly-STAGE.gn` of the stages before it, and the stage's own, written as its
`//build/args/dolly-STAGE.gn`. Check natively, with `bin/census.sh`, that a stage's own
arguments change no command of an earlier stage. The root is a `dolly_check/BUILD.gn` of the
stage's own, staged in its source archive, with one group of what the stage builds:
`gn gen out --root-target=//dolly_check --root-pattern=//dolly_check:GROUP`
(GN here takes one pattern with a root target other than `//dolly_check`; several gave "No
targets"). Not `//build/args/headless.gn` whole: its `icu_use_data_file=false` needs an
assembler. TypeScript and Node are prebuilts, with the drawing agent's `tsc` rule.

**The slot.** `slot.sh build` (6 GB) or, for the image the integrator names, `bigbuild`
(9 GB); ask before anything larger. Start every build as a systemd unit and check on it; an
image build is 5 minutes of unpacking before Ninja's first line. `chromium-net` peaks at
6,765 MiB with the tree assembled twice; the tree in memory, not the image, is the limit.

**Traps already met**

- *Image time.* While a recipe runs, the files of its `FROM` image carry the build's start
  time and look newer than an unpacked tree: Ninja rebuilds everything
  (`tasks/20261123-193103-chromium-01`). `stage-tree.py begin` is the interim answer.
- *Whole seconds.* Ninja (Samurai here) keeps each output's time in its log; an archive made
  with Python's default format brought files back a fraction later than their record and 713
  edges were dirty. `stage-tree.py keep` writes whole seconds, rounded down.
- *2 GiB.* An image holds 2 GiB of files at most; a tree as plain files was refused at
  2,892 MiB. No stage keeps the tree, only its outputs' archive.
- *Sessions.* One cannot start from `chromium-base` (1.66 GB exceeds the browser's storage
  quota at capture). Start a session from `chromium-rust` with the tools as packages and
  build inside; a session keeps the build tree between commands, an image build does not.
- *Staged data.* The staging filter (`stage-base.py`) keeps sources by suffix; actions read
  other kinds (//net's root store, pins, `.gperf`, `.html`). Check the staged tree against
  `ninja -t inputs` of a native `gn gen` before the first build, or lose an image build to it.
- *Build files.* GN loads build files of directories a stage does not compile (1,254 for
  //net). They come from the whole archive (`chromium-build-files-*` in `prepare-sources.sh`),
  under the stage's own directories.
- *Host modules.* A package whose program links //net uses http@0 and must say
  `REQUIRES HOST http@0`; the builder refuses it otherwise. A stage that installs Python
  needs `sockets@0`.
- *Static files.* A file a recipe fetches with `SOURCE` needs an entry in an `upstreams.json`;
  for Dolly's own files that is `config/upstreams.json`, not the demo's. Put such a file in
  the stage's source archive instead.
- *Tar.* Dolly's own `tar` extracts whole archives only; the `tar` package creates them.
  Python's `tarfile` and `zlib` work. Dolly's `grep` has no `-o`, `-A` or `-B`.
- *No prelude, no linker.* Rust in Chromium's build needs the rustc entry of `chromium-rust`
  (response files, the target by name, Dolly's link driver last); procedural macros are
  `NAME.wasm`; one rule a depfile.

**What d8 taught about V8 on Dolly** (`Dollyfile-d8`, `v8-dolly.patch`, the sections above)

- *No JIT.* WebAssembly cannot make code at run time: `v8_jitless=true`, and Sparkplug,
  Maglev, TurboFan and V8's own WebAssembly off. V8's builtins and its interpreter's
  handlers are still machine code, generated at build time for a real processor.
- *The arm64 simulator.* So V8 targets arm64 (`v8_target_cpu="arm64"` on a wasm64 host) and
  runs that code on its own simulator. riscv64's simulator was no faster. Cost: about 150
  times V8's native interpreter; `v8_control_flow_integrity=false` (no pointer authentication
  in the simulator) halved it. The simulator calls C++ through one function type, which
  WebAssembly traps on: the program is linked with `--dolly-cast-emulation` (Binaryen's
  `--fpcast-emu`, 32 parameters at most), which `headless_shell`'s link will need too.
- *Memory.* A Dolly process has no page tables and cannot reserve address space:
  `v8_enable_pointer_compression=false`, `v8_enable_sandbox=false`,
  `cppgc_enable_caged_heap=false` (the cage alone asked for 16 GB). `platform-dolly.cc`
  gives pages from the heap without protection. Blink's Oilpan is cppgc: the same holds.
- *The stack.* A conservative stack scan cannot see WebAssembly's locals. V8's own heap does
  not need it; Oilpan does scan the stack. Unsolved, and Blink's first real question.
- *The snapshot.* `mksnapshot` runs inside Dolly at build time (on the simulator) and the
  builtins are written as C arrays (`platform-embedded-file-writer-dolly`), since Dolly has
  no assembler; `v8_use_external_startup_data=false` links the snapshot in.
- *ICU.* d8 has none (`v8_enable_i18n_support=false`). Blink needs it: base's tree builds
  ICU's libraries already (457 units), and `headless.gn` sets `icu_use_data_file=false`, the
  data linked in; base's own arguments do not set it yet.
- *Generated headers.* In V8's standalone layout GN gave `v8_initializers` no order after
  Torque's and the bytecode list's outputs; d8's recipe builds those generators first.
- *The build.* 1,506 V8 units in `headless_shell`'s graph; d8's own build wants `-j4` in the
  6 GB slot (it ran out of memory at six jobs).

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

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December (archived 8 December). The Chromium port is paused (its tree archived on the build VM, 8 December).

The owner, 20 December 2026 about 18:20: d8 was still built in every round though the port is
paused; remove it completely, at least from 0.1.11. Done (b303b6e25 on fix/webkit-memory, merged
into round/21 as f3a360f45): Dollyfile-d8, v8-dolly.patch, build-dolly.patch, the V8 sources and
upstream entry, d8's test steps, its README section and site row. GN stays: Ladybird's
dependencies build Skia with it. Git keeps the rest for when the port resumes.
