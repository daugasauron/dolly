# Ladybird inside Dolly, to compare with Chromium

- STATUS: OPEN
- PRIORITY: 140
- TAGS: ladybird,port,0.1.9

The owner (2026-11-24): "I want to also start a separate agent that builds a ladybird package, so
I can compare with chromium." At 22:45 the owner said: "Ladybird is now the highest focus!" That puts
it above Chromium. Builds and browser runs here run at normal priority, and they have first claim on the slots
(`work/slot.sh`); the Chromium agents run under `nice -n 10`. Brief: `work/briefs-2026-11-21/ladybird.md`. Milestones: LibJS's `js` in Dolly
measured against QuickJS and V8's jitless `d8`; `headless-browser` renders a page fetched through
the HTTP broker; a window; the comparison with Chromium.

## Pin

Ladybird `48f845b3b4c23b272a650c7886da10f376aa0535` (2026-06-14), chosen by the first agent; its
reason is not recorded. Upstream's head on 2026-11-23 (`cbc053b1b`) has 37 Cargo crates where the
pin has 12; the pin is kept until `js` runs, then moving it is a measured question. The pin's
`vcpkg.json` overrides name the dependency versions (ICU 78.2 exactly, OpenSSL 3.5.3, simdutf 7.4.0,
simdjson 4.2.4, fast-float 8.1.0, mimalloc 2.2.7, libtommath 1.3.0, libedit 2024-08-08, libpsl
0.21.5, fmt 12.1.0, Skia 144, curl 8.19.0).

## Milestone 1, LibJS's `js` (2026-11-24 evening): done

`3bcd0ca1f` (binaryen's `--spill-pointers` on wasm64, a shared tool step, `demos/tools/README.md`;
65 recipes repinned in `dc22410f4`: glib and gtk-build rebuild, the GTK programs after them),
`1bb08b8e1` (the `ladybird-js` package, `demos/ladybird`). `npm run test:demos -- ladybird`
passed in Chromium (3.9 s) and Firefox (10.6 s), the script also with a collection at every
allocation; the source suite passes. The package builds in about six minutes at four jobs (437
steps, ICU first); its snapshot is 47.6 MB (ICU's data 32 MB of it).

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

**Measured in one session, from the packages** (`ladybird-js` as linked, `quickjs`, `d8`, a
default session, the same files, one engine after another; machine at load about 20):

| | Richards | DeltaBlue | Crypto | RayTrace | Splay | NavierStokes | Score |
|---|---|---|---|---|---|---|---|
| `ladybird-js`, Chrome | 6.3 ms | 8.9 | 141 | 65 | 5.6 | 108 | 841 |
| `qjs`, Chrome | 5.0 | 8.3 | 158 | 55 | 3.0 | 92 | 1,019 |
| `d8 --jitless`, Chrome | 434 | 734 | 22,574 | 3,229 | 111 | 19,154 | 11 |
| `ladybird-js`, Firefox | 6.7 | 10.9 | 148 | 69 | 5.9 | 120 | 773 |
| `qjs`, Firefox | 5.7 | 10.9 | 198 | 66 | 3.4 | 111 | 846 |
| `d8 --jitless`, Firefox | 863 | 1,705 | 48,061 | 7,268 | 276 | 46,287 | 5 |

LibJS's bytecode interpreter is within a fifth of QuickJS (faster at Crypto, half its speed at
Splay) and some 75 times faster than V8's interpreter on its arm64 simulator (150 in Firefox).
All six programs check their own results.

**But its collector misses pointers held in WebAssembly locals: measured.** With
`--gc-on-every-allocation` almost every script fails (`[1,2,3].map(x => x * 2)`: "function
signature mismatch", a freed object's table index; `JSON.parse`: `ASSERTION FAILED: m_ptr`;
`split/join`: a DescriptorArray check). Without it the same scripts, a 2,000-round stress of
`map`/`JSON`/`fromEntries` (`12045340`, right) and Octane pass, because a collection rarely falls
where a live object is held only in a local. That is luck, not correctness.

**The fix, measured: Binaryen's `--spill-pointers`, made to work on wasm64.** The pass stores
each pointer-sized local live across a call to the shadow stack before the call, which the scan
reads. Its stack arithmetic was written for wasm32 only; `binaryen-spill-wasm64.patch` (14 lines,
`src/abi/stack.h`: the subtraction, addition and constant at the address type) makes it run. A
`wasm-opt` with the patch was built in the session (285 units, 485 s). Then with
`--gc-on-every-allocation` every probe above and the stress script give the right results (they
failed without the pass). Without `--flatten`, a call result held on the value stack across a
later call is not spilled; no probe found one, and the pass is what Emscripten offers a
conservative collector. Cost, Octane one after the other in one session (load about 20):

| `js` | wasm-opt time | size | Richards | DeltaBlue | Crypto | RayTrace | Splay | NavierStokes | Score |
|---|---|---|---|---|---|---|---|---|---|
| as linked | | 12.6 MB | 6.9 ms | 14.2 | 188 | 93 | 9.0 | 149 | 603 |
| `--spill-pointers` | 3.7 s | 14.7 MB | 9.6 | 16.8 | 235 | 115 | 9.7 | 186 | 492 |
| `--spill-pointers -O2` | 75 s | 12.6 MB | 9.5 | 17.1 | 188 | 104 | 8.6 | 153 | 546 |

Octane's programs check their own results: under `-g`, one run each, the spilled `js` passes
Richards, DeltaBlue, Crypto and RayTrace (65 s with a collection at every allocation); the linked
one stops at its first collection in Richards (the DescriptorArray check). The package takes
`--spill-pointers -O2`: some 10% slower than unsafe, and right.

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

## Milestone 2, as it goes (night of 24 to 25 November, full priority)

**Decided: the helpers are threads of the browser's process on Dolly**, the second contract
above done inside Ladybird (no kernel change, nothing of the seed): a Dolly path in
`LibWebView/Process.cpp` starts each helper (WebContent, RequestServer, ImageDecoder, WebWorker,
Compositor) at its program's entry, linked into the browser under its own name
(`ladybird_main` renamed per service by Dolly's CMakeLists), on a thread of its own; it takes over
its socket as a process would (`SOCKET_TAKEOVER`, per thread in `SystemServerTakeover.cpp`).
Descriptors go between the threads as numbers, a duplicate each, in a message's last words
(`LibIPC/TransportSocket.cpp`); an anonymous buffer is an unlinked file in `/tmp` (no
`memfd_create` or `shm_open`), and every mapping of one file in the process is its first,
counted (`LibCore/AnonymousBuffer.cpp`), since Dolly's `MAP_SHARED` is the mapper's own copy.
RequestServer: Dolly's libcurl takes no socket or timer callbacks (the broker has no socket),
so `curl_multi_perform` runs every 2 ms; and the broker resolves names, so the DNS state goes
straight on (`Request.cpp`). All in `ladybird-dolly.patch`, under `__dolly__`. Written, compiling
next.

Built in a session (`rust-build` with cmake, gn, meson, the codec packages; Chrome):
- **Skia m144** (vcpkg's port's commit), by its own GN for `target_os="dolly"`
  (`skia-dolly.patch`: `is_dolly`, its stdio debug port, no `-fstrict-aliasing`, which Dolly's
  driver does not take and Clang does by default; and vcpkg's two patches Ladybird's builds take:
  SkPath's editing methods, pathops in the library), without its GPU backends, PDF, codecs or
  Wuffs (Ladybird decodes images itself): 791 units, about 20 minutes at four jobs; 10.9 MB.
- **OpenSSL 3.5.3**'s libcrypto (6.7 MB) and libssl (1.4 MB) by the Makefile its `Configure`
  wrote at staging, with every source it generates by Perl made there too (`buildinf.h` with the
  time 0), Dolly's `make` told not to remake the Makefile (`-o configdata.pm`), its shell Slop.
- libpsl, libwebp, libpng 1.6.50 with the APNG patch, lcms2 2.17, SDL3 (joystick and gamepad,
  `CMAKE_DISABLE_PRECOMPILE_HEADERS`: CMake's precompiled headers add an option the driver does
  not take), HarfBuzz; dav1d after `c_std=gnu99` (its `clock_gettime` check is strict C99 where
  musl then hides it). woff2 (`CANONICAL_PREFIXES`, `-lbrotlicommon` for its tools), highway
  (`highway-dolly.patch`: Clang's option block left out, the driver takes none of it) and libavif
  (its bundled libyuv kept) rebuilding.

- In the same session the browser's CMake configured (`ENABLE_GUI_TARGETS`, without the GTK
  front end, which the session's base lacks: 2,680 steps), then the tab crashed ("Target
  crashed") ten minutes into the compile: the kernel's filesystem is in the tab's memory, and
  the session held every dependency's tree and objects beside the browser's. So each
  dependency's tree goes once its library is in (`browser-deps.slop`), and the browser builds in
  a stage of its own over `ladybird-deps` (`Dollyfile-ladybird-deps`, `Dollyfile-ladybird`).
- Three options the driver refuses met in the codecs' builds (`-fmerge-all-constants`, Clang's
  warning and vectorizer options in highway and libjxl, `-no-canonical-prefixes` in woff2) and
  one tool (`ar -M`, libavif's archive merge): small patches or switches, each said where.
- Lesson for staging: a demo's `source-pins.sh` is sourced after the core's, so a pin of the same
  name replaces it. `DOLLY_WUFFS` (Ghostty's) was so replaced for an hour, which restaged
  `ghostty.tar` and repinned 253 recipes; reverted, the pin is `DOLLY_LADYBIRD_WUFFS`. Stopping
  an image build's unit leaves its snapshot browser running (it is in slot.sh's scope): kill it
  too, or it builds on with the old pins and overwrites snapshots (five were, restored from
  `work/integrate-018`).
- What the threads model meets beyond the first patch, found by reading before the compile:
  the browser keeps its processes by pid (`ProcessManager`, a second entry of one pid is a
  `VERIFY`), so a helper thread is known by a number no process has (`Core::Process::helper_thread`,
  a signal to it finds nothing); the Compositor and WebContent each install a font provider
  into `FontDatabase::the()`, once per process (a `VERIFY`), so the database is per thread;
  WebContent asks OpenSSL for a thread pool (`OSSL_set_max_threads`), so OpenSSL has POSIX
  threads now (it shares the process with the helpers anyway); the RequestServer's socket
  callbacks and its curl WebSocket's reads and writes call `curl_multi_socket_action`,
  `curl_easy_recv` and `curl_easy_send`, which Dolly's libcurl does not define: left out on
  Dolly (a WebSocket asks the DNS first, which fails, so it never connects). Still the same
  process: LibWeb's plugins (`FontPlugin`, `EventLoopPlugin`, `ImageCodecPlugin`) are installed
  once, so a WebWorker beside WebContent would stop at a `VERIFY`; the launcher polls
  `SOCKET_TAKEOVER` while the helper unsets it (`getenv` beside `unsetenv`). For the same reason
  there is one WebContent on Dolly: no spare beside it (upstream starts one with the first) and
  no site isolation (a cross-site navigation would start another). Enough for one page, headless
  or in one tab; a second tab, or a worker, needs LibWeb's state per thread, or processes.
- The deps stage, all of it in one image build: about 20 minutes, peak 2.7 GB (the build's
  Node and Chrome), with each tree removed after its install. Three runs failed first: OpenSSL's
  headers made from `.h.in` are in its Makefile's `GENERATED_MANDATORY`, not `GENERATED` (staged
  now); libjxl adds its `tools` directory with its tools off (kept now); a toolchain without
  `ENTRY` fails at sealing ("snapshot ENTRY does not match"), as `docs/dollyfile.md` says (it has
  one now). The libraries never built before (highway, lcms2, libjxl) go first in
  `browser-deps.slop`, so a failure among them comes early. Staging twice gave two `deps.tar.gz`:
  OpenSSL's `Configure` writes its Makefile's lists in Perl's hash order, random per run, so each
  staging repinned the deps stage; `PERL_HASH_SEED=0` makes two stagings byte for byte the same
  (all five parts, measured).
- `ENABLE_CRANELIFT_JIT` is on upstream (LibWasm's compiler of a page's WebAssembly, a Rust
  program of its own): off on Dolly, which makes no machine code; LibWasm interprets.
- The coordinator (22:50): GLES stays Mesa's behind `PkgConfig::angle` (Dolly's Mesa has desktop
  GL only, `-Dgles2=disabled`; if GLES-only symbols are missing at the link, say so before
  changing that recipe: gtk-build, Ghostty and Godot are on it). Qt 6 later. A second agent
  writes GTK 4's GDK backend for Dolly's display (`work/gdk4`, `feature/gdk4-dolly`, in
  `demos/gtk/`), so the GTK front end runs on the page as well as on X.

## Milestone 2, what stands before it (read, not yet built)

- **No `headless-browser` at the pin**: headless is a mode of the browser itself,
  `--headless=screenshot --screenshot-path=...` (`LibWebView/Application.cpp`), with
  `HeadlessWebView`; the front ends are `UI/Qt` and `UI/Gtk` (Ladybird has a GTK 4 front end at
  the pin, `gtk4` and `libadwaita-1 >= 1.4`: Dolly has GTK 4 on X11 (`gtk-build`) and
  libadwaita 1.10 (`demos/ghostty-gtk`), so the GTK front end is the first candidate for
  milestone 3, and with the GDK backend for Dolly's display it would run on the page too).
- LibWeb links Skia (m144 by `pkg-config skia=144`), ANGLE's EGL and GLES (required at
  configure at the pin and at upstream's head), SDL3 (WebContent), FFmpeg (LibMedia),
  libxml2, Fontconfig; LibGfx HarfBuzz, WOFF2, libjpeg, libpng; LibImageDecoders WebP, AVIF
  (dav1d), JPEG XL, TIFF, wuffs; RequestServer curl; LibURL libpsl; LibCrypto and LibTLS all of
  OpenSSL. Dolly has curl (the broker's), FFmpeg, FreeType, libpng, libjpeg-turbo, libtiff,
  libxml2, SQLite, Brotli, zlib, SDL2 and Mesa (EGL, surfaceless, softpipe). Missing: Skia,
  ANGLE, SDL3, libwebp, libavif with dav1d, libjxl, woff2, libpsl, OpenSSL's library.
- ANGLE is an implementation of EGL and GLES; Mesa is another. LibWeb enables WebGL only on
  macOS or with Vulkan dma-buf images (`WebGL/OpenGLContext.cpp`: elsewhere `create` returns
  nothing, upstream's path for Dolly), but it compiles against ANGLE's extension headers
  (`eglext_angle.h`, `gl2ext_angle.h`) and calls GLES functions, so the link needs a GLES
  library: ANGLE's, or Mesa's if it builds GLES. Skia: Chromium's agents
  build Chromium 158's (`chromium-skia`); whether Ladybird builds against it or needs m144 is
  the first measurement of milestone 2.

- **Size, from upstream's own CMake configured natively** (`bin/native-graph.py` in the
  evidence: every dependency a stub, the GTK front end, CMake's file API; nothing built): C and
  C++ units over each program's target closure, and the crates in `Cargo.lock`'s closure of the
  Rust it links (build tools such as cbindgen included):

  | program | units (generated) | Rust crates |
  |---|---|---|
  | `ladybird` (GTK) | 2,599 (686) | 138 |
  | WebContent | 2,550 (684) | 138 |
  | WebWorker | 2,538 (684) | 138 |
  | Compositor | 2,542 (684) | 138 |
  | ImageDecoder | 231 (2) | 99 |
  | RequestServer | 196 (2) | 95 |
  | `js` | 426 (2) | 102 |
  | all of them | 2,600 | 138 |

  Without its dependencies (Skia, ANGLE, FFmpeg, ICU, curl, the codecs): Chromium's
  `headless_shell` loads 28,511 units, eleven times as many. The helper processes at the pin are
  WebContent, WebWorker, Compositor, ImageDecoder and RequestServer.
- **The helper processes are the wall to measure first.** WebContent, RequestServer and
  ImageDecoder are processes the browser spawns, joined by local sockets that pass descriptors
  (`LibCore/Socket.cpp`, `SCM_RIGHTS`), and they share memory (`AnonymousBuffer`:
  `memfd_create` or `shm_open`, `mmap(MAP_SHARED)`; a page is painted into such a buffer).
  Ladybird has no single-process mode at the pin. In Dolly each process is its own WebAssembly
  memory; Dolly's libc has no `memfd_create` (the link says so); `socketpair` without
  `libdolly-sockets` and `sockets@0` is `ENOSYS`. Measured with both (`ipc-probe.c` in the
  evidence, a default session in Chrome): `socketpair` and `posix_spawn` work; `sendmsg` with
  `SCM_RIGHTS` fails `ENOTSUP`, honestly; a file the parent and the spawned child both map
  `MAP_SHARED` (the child through its inherited descriptor) is not shared: the child's write is
  seen by the parent neither while both hold the mapping nor after the child exits.
  Every transport upstream has (`LibIPC`: sockets, Mach ports, Windows handles) assumes memory
  two processes both see, which two WebAssembly memories cannot be. The contracts that would
  serve, smallest first, to be decided by measurement: descriptors over Dolly's local sockets
  plus a shared file mapping written back and read anew at each message (a copy a frame, some
  2 MB at 800 by 600; not POSIX's coherence, so upstream would see torn frames only if it
  painted while the other side read); or a helper started inside the caller's memory, as a
  module on a thread of its own (dso@0 and threads@0 exist), where descriptors and memory are
  the same process's and Chromium's single process is the model.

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
