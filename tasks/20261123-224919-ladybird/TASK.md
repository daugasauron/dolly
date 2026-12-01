# Ladybird inside Dolly, to compare with Chromium

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: ladybird,port,0.1.9

The owner (2026-11-24): "I want to also start a separate agent that builds a ladybird package, so
I can compare with chromium." At 22:45 the owner said: "Ladybird is now the highest focus!" That puts
it above Chromium. Builds and browser runs here run at normal priority, and they have first claim on the slots
(`work/slot.sh`); the Chromium agents run under `nice -n 10`. Brief: `work/briefs-2026-11-21/ladybird.md`. Milestones: LibJS's `js` in Dolly
measured against QuickJS and V8's jitless `d8`; `headless-browser` renders a page fetched through
the HTTP broker; a window; the comparison with Chromium.

## Dolly inside Ladybird: what is missing (read at the pin, 26 November; not run)

Dolly's page needs, from the browser it runs in:
- `new WebAssembly.Memory({initial: 1n, maximum: 1n, shared: true, address: "i64"})`
  (`host/runtime/runtime.mjs`, `page/process-worker.mjs`).
- JSPI: `WebAssembly.Suspending` and `promising` (`host/stack`, the process supervisor and worker).
- `Atomics.wait` and `notify` on shared memory, in about 50 places.
- Workers and `SharedArrayBuffer`, so a cross-origin isolated page.

In Ladybird at the pin:
- **JS API, memory64:** `MemoryDescriptor` has `initial`, `maximum` (unsigned long) and `shared`, and
  no `address`. A BigInt `initial` throws, and every memory is 32-bit (`WebAssembly/Memory.cpp`).
- **Shared memory between agents:** a `Memory` lives in its realm's abstract machine store, per
  agent (per thread on Dolly). One shared memory in a page and its Workers needs one
  `MemoryInstance` in all of them, whose `ByteBuffer` must not move when it grows.
- **The binary format:** `Limits::parse` refuses the shared flag; memory64's limits (flags 4 and 5)
  parse.
- **Threads:** no atomic instructions; the 0xFE prefix holds LibWasm's own synthetic opcodes.
- **JSPI:** none.
- **Present already:** `Atomics.wait`, `waitAsync` and `notify` in LibJS; SIMD (`v128`) and
  exception tags in LibWasm.
- **Speed:** on Dolly, LibWasm interprets (no Cranelift, no fault recovery). Dolly's kernel and its
  programs would run in an interpreter inside WebAssembly.

So the first gaps are the JS API's memory64, shared memories across agents, atomic instructions and
JSPI. Upstream's LibWasm has moved (Engine, Interpreter, JIT) since the pin; to read again there.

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
- **The browser compiles in Dolly** (25 November, 00:40): all 2,639 steps of `ninja ladybird` in a
  session over `ladybird-deps` (Chrome 138, three jobs, about 50 minutes with the image builds
  beside it), one error of the patch's own to fix (`adopt_own`). Before it, Dolly's top level
  lacked upstream's `Services` include directories, and LibWasm names `cranelift_trap_message`
  where only builds with compiled-code fault recovery define it (a stub where they do not).
- **The link: 224 undefined symbols, all GL ES**, exactly the functions of LibWeb's
  `WebGL/GLFunctions.json`, which its generated `GLFunctions.cpp` calls. Dolly's Mesa (EGL,
  softpipe, no GLX, no GLES, no shared glapi) exports EGL alone: a program reaches GL through
  `eglGetProcAddress`, as `Dollyfile-mesa`'s own check does. Measured, with the coordinator's
  choice of Mesa's own libGLESv2 first: `-Dgles2=enabled` configures with the recipe's options
  (shared glapi off), but Mesa builds libGLESv2 only as `shared_library()`, linked with shared
  glapi (`src/mesa/glapi/es2api/meson.build`), whatever `default_library`; and of LibWeb's 224
  functions, the 358 libGLESv2 would export (Mesa's generator, `glesv2` on its `gl.xml`) lack 33,
  ANGLE's own: the `*RobustANGLE` functions, `glDrawArraysInstancedANGLE`,
  `glVertexAttribDivisorANGLE`, the OES vertex arrays and `glDrawBuffersEXT`. So no Mesa
  configuration links LibWeb. Instead `gles-entry-points.py` writes the 224 from LibWeb's JSON,
  each through `eglGetProcAddress` and stopping the program, named, where Mesa has none; WebGL is
  off on Dolly (no context is ever made), so none is called.
- **Memory at the link.** With the GL ES functions left unresolved (`--unresolved-symbols=ignore-all`,
  in the session only) the link ran for some 20 minutes and the tab died ("Target crashed") in
  its 6 GB slot, the compile with it: the kernel's filesystem holds the whole build tree (objects,
  their archives, cargo's tree with each staticlib's own std) while wasm-ld copies every input,
  and GObject's pkg-config file adds `--dolly-cast-emulation`, a whole-program
  `wasm-opt --fpcast-emu` after the link. Now: the compile session and the package's image build
  take the 9 GB slot (the coordinator's, 01:00); `link-lean.py` builds the link's inputs, deletes
  the objects their archives hold and cargo's intermediates, then links; the recipe moves the
  program out and deletes the build tree before the spill pass. The cast emulation is left out
  of the headless browser (no GTK code runs headless; a call through a mistyped pointer would
  trap and show where): it sends every indirect call through one signature of 32 parameters,
  every C++ virtual call of LibJS and LibWeb among them, so its cost is the window's to measure.
- **The browser links and starts** (01:44): in the 9 GB slot the compile took 41 minutes at four
  jobs; the build tree was 1.04 GB, of which cargo's 715 MB (its intermediates beside the seven
  staticlibs) and the libraries' objects and archives 316 MB (LibWeb's archive 108 MB). Without
  the cast emulation the link took 2.4 s, so the 20 minutes before were `--fpcast-emu`'s, and its
  memory crashed the tab. `UI/Gtk/Ladybird` is 165 MB before the spill pass; `ladybird --help`
  answers in 0.7 s. The first headless load stopped at IPC: LibCore receives with MSG_NOSIGNAL,
  a flag of sending that Linux ignores on receiving and Dolly's `recv` refuses (ENOTSUP), so on
  Dolly LibCore leaves it out of `recv` and `recvmsg` (`LibCore/System.cpp`). Deleting cargo's
  intermediates makes ninja run cargo again: fine for the recipe's one link, not for a session's.
- **The first page (25 November, 02:45, Chromium)**: `ladybird --headless=screenshot` drew the
  NetSurf fixture page (`demos/wine/test/fixtures/netsurf`, the page `demos/gtk-apps` shows),
  fetched with its style sheet, PNG and JPEG through the HTTP broker by the RequestServer thread,
  its pictures decoded by the ImageDecoder thread, laid out and painted by WebContent's: heading,
  boxes, both pictures and the link's box, each colour's pixels exactly the page's (blue and
  orange 12,000, the PNG and the JPEG 9,600; the link's box 11,052 of 12,000 under its text). 5.3 s
  with the 5 s delay; `--headless=text` prints the page's text, 0.54 s warm; `favicon.ico`, which
  the session's policy refuses, fails as a network error. Two more Dolly paths on the way: the
  RequestServer asks curl for timings and the HTTP version, which the broker does not report, and
  `VERIFY`s them (on Dolly: none, as for a cache hit); and WebContent stops without a monospace
  font of weight 400 (the image's is IosevkaTerm SemiBold), so the package carries URW's Nimbus
  Sans, Roman and Mono PS, regular and bold, from `urw-base35-fonts`, with fontconfig's aliases
  for sans-serif, serif and monospace in its `fonts.conf` (without the aliases it still stops).
  Its `fonts.conf` differs from the one-directory file other packages carry at the same path:
  the last package installed wins.
- **The spill pass on the browser**, measured natively (the patched binaryen, this machine) on the
  session's 165 MB program: `--spill-pointers -O2` 1 min 16 s, peak 16.2 GB on all cores; on one
  core `-O1` and `-O2` both passed 13 GB (stopped); `--spill-pointers` alone 22 s, peak 3.2 GB,
  189 MB out (164 MB with `-O2`). So the package runs the pass alone, in its 9 GB stage. Its effect,
  in the session: a script page under `-g` (a collection at every allocation) stops at a `VERIFY`
  in the unspilled browser and prints its sum (`sum 44850 x299`) in the spilled one.
- GObject's cast emulation (`wasm-opt --fpcast-emu --pass-arg=max-func-params@32`, what the
  driver runs) on the same program, natively: 9 s, peak 2.5 GB. So the crashed link's 20 minutes
  and its memory are not explained by the pass's own cost; its speed cost (every indirect call
  through one signature) is still to measure, for the window.
- `ENABLE_CRANELIFT_JIT` is on upstream (LibWasm's compiler of a page's WebAssembly, a Rust
  program of its own): off on Dolly, which makes no machine code; LibWasm interprets.
- The coordinator (22:50): GLES stays Mesa's behind `PkgConfig::angle` (Dolly's Mesa has desktop
  GL only, `-Dgles2=disabled`; if GLES-only symbols are missing at the link, say so before
  changing that recipe: gtk-build, Ghostty and Godot are on it). Qt 6 later. A second agent
  writes GTK 4's GDK backend for Dolly's display (`work/gdk4`, `feature/gdk4-dolly`, in
  `demos/gtk/`), so the GTK front end runs on the page as well as on X.

## Milestone 2: done (25 November, 04:36, `d7ffa6100`)

`ladybird-browser.mjs` passes in Chromium (25.8 s) and Firefox (23.8 s): the package installed
into a default session loads the NetSurf page through the broker, a script page survives `-g`,
the screenshot's colours are exactly the page's. `ladybird-js`'s test and the source suite pass.

**Measured from the packages** (`ladybird`, `ladybird-js` and curl in a default session; 25
November 04:40 to 05:00, the machine shared with two Chromium agents):

- Octane's first six (`octane/lb-short.js`, the milestone-1 driver; in the browser as a page of
  `<script>`s, `octane/lb-page.html`, its result read with `--headless=text`), three alternating
  runs in Chrome: `ladybird-js` 789 to 790, the browser 810 to 819; in Firefox 806 and 880, 813
  and 857. The browser's LibJS (spilled, no `-O2`) is level with `ladybird-js` (spilled, `-O2`):
  some 10% slower at Crypto and RayTrace, faster at Splay (3.2 ms against 5.8). V8's `d8
  --jitless` scored 11 in Chrome and 5 in Firefox (milestone 1; no Chromium browser runs in
  Dolly yet to load a page).
- The browser spilled with `-O2` (164 MB) against the package's spill alone (189 MB): Octane 774
  and 779 against 808 and 833 (faster at Crypto, slower at Richards); `--spill-pointers
  --simplify-locals --vacuum` (14 s, 3.2 GB natively, 177 MB) scores the same as the spill
  alone. `-O1`, `-O2` and `--coalesce-locals` each take over 13 GB on this program.
- GObject's cast emulation on `ladybird-js` (`--fpcast-emu --pass-arg=max-func-params@32`
  natively, 0.9 s; 13.0 MB from 12.6): Octane 670 and 762 against 682 and 757, no cost to
  measure: LibJS's interpreter dispatches without indirect calls.
- The NetSurf page through the broker, `--headless=text`, start to exit: 0.42 to 0.64 s warm
  (Chrome 0.48 to 0.64, Firefox 0.42 to 0.46), 1.9 to 3.4 s in the test's fresh session;
  `ladybird --help` 0.03 s warm. A screenshot waits a whole number of seconds after the load
  starts (`--screenshot-delay`, upstream's).
- Sizes: the `ladybird` package's snapshot 227 MB (the program 189 MB, its resources 2.2 MB,
  six URW faces 0.5 MB, ICU's data 32 MB); `ladybird-js` 47.6 MB; `ladybird-deps` 587 MB. V8's
  `d8` package is 14.6 MB.
- A missing file makes `--headless=text` wait for ever (`file:///` of no file: no load end).

## The owner's first try (25 November, morning; filed on main as `20261124-215235-ladybird-owner-1125`)

The owner, after `amy install ladybird` and the window on 9065 (`d981e4157`): "Thats a good start,
but nothing works. It should be able to open slopshare.dev for example. Also I want the default
theme to be dark theme." Done when, on a served page, in Chromium and Firefox, as the owner does
it: `amy install ladybird`, then `ladybird https://slopshare.dev` (no path) opens the site in its
window on the page, and a click on a link and typing a URL work. The browser's interface is dark
by default. A browser test does each of these steps.

**Reproduced as the owner did it** (06:55; this tree served on 9073, headed Chrome and Firefox
on :160, typed into the terminal, `build/ladybird-evidence/bin/owner-repro.mjs`, screenshots in
`build/ladybird-evidence/owner/`): `amy install ladybird` installs; `ladybird
https://slopshare.dev` opens its window on the page with or without `GDK_BACKEND=dolly` (GDK
chooses its dolly backend where there is no `DISPLAY`), and the window says "Failed to load
https://slopshare.dev/ — Request finished with error: Unable to connect", in both browsers. The
page's console: `net::ERR_FAILED`. slopshare.dev answers 302 to `/v0.1.8/`, both responses with
`access-control-allow-origin: *`. The RequestServer sets `CURLOPT_FOLLOWLOCATION` 0 (LibWeb
follows redirects itself, as Fetch does), so Dolly's libcurl asks without
`DOLLY_HTTP_FOLLOW_REDIRECTS`, and the broker fetches with `redirect: "error"`: the 302 is a
network error. The page's `fetch()` shows a program no redirect (`manual` gives an opaque
response without its `Location`), so the broker follows one itself where `docs/http.md` lets it
(the default policy; explicit rules reject redirects).

**The fix, in Ladybird alone** (the coordinator's approval, 07:00): on Dolly the RequestServer asks
curl to follow (`CURLOPT_FOLLOWLOCATION` 1, so Dolly's libcurl asks the broker to), and when the
response's URL (`CURLINFO_EFFECTIVE_URL`, the broker's) is not the one asked for, it tells LibWeb
of a redirect to it, 303 with its `Location` (and the response's `Access-Control-Allow-*`), and
drops that body; LibWeb's fetch follows as from any redirect, so its URL list and a document's URL
are the target's, and relative links resolve against it. A GET's or HEAD's target response is kept
on the connection, and LibWeb's request for the `Location` is answered with it (until then the
target was fetched twice: the desktop agent measured /v0.1.8/ asked again 118 ms after the first,
done 247 ms after it, at every start). The known cost left: for a method other than GET and HEAD,
what fetch did is not known here (301 and 302 make a POST a GET, 303 too, 307 and 308 keep the
method and body; the broker gives neither the status of the redirect nor the method it went on
with), so 303 is reported, which never sends a body again: after a 307 or 308 LibWeb then GETs the
target, where fetch had POSTed. Removing it needs the broker to report a redirect's status and
target without following it (a response the page's `fetch()` does not give: `redirect: "manual"`
is opaque), a change of the broker's contract.
- Dolly's libcurl sets `CURLINFO_EFFECTIVE_URL` only when a transfer ends: the URL the broker sends
  before the headers waits in the transfer, so the RequestServer read the URL asked for and saw no
  redirect, and slopshare.dev's document kept `https://slopshare.dev/` (its `site/icon.svg` and
  font 404 at the root). The fix, from the first header on as curl gives it, is
  `fix/libcurl-effective-url` (`32fce9971`, its check in `test/network-browser.mjs`; `950645621`
  repins 219 recipes, curl being under cmake, python and rust-sdk, so 39 images rebuild, rust-llvm
  and rust-build among them): it goes in with the round's rebuild. Until then, on Dolly, a fetch's
  headers and body wait in the RequestServer until its transfer ends (`notify_fetch_complete`):
  no streaming, a page reaches LibWeb whole.
- react.dev's images failed (the desktop agent's measurement with `d981e4157`): 35 requests with
  `If-Modified-Since`, LibWeb revalidating its cache on the first visit; not a CORS-safelisted
  header, so the page's fetch sends a preflight, which react.dev answers 204 without
  `Access-Control-Allow-*`, though its GET carries `*`. On Dolly the RequestServer sends a GET or
  HEAD with only the safelisted headers (Accept, Accept-Language, Content-Language, Range): none of
  LibWeb's `If-*`, `Cache-Control`, `Pragma` or `User-Agent` (which the broker drops anyway), and
  no revalidation of its own; the browser's HTTP cache, which the broker's fetch goes through,
  revalidates. The broker keeps a program's headers, for APIs that answer preflights.
- The address bar's blue progress line stayed after a load (upstream's GTK front end): GTK 4 hides
  an entry's progress only when its fraction changes to 0, and pulsing leaves it at 0, so
  `set_progress_fraction(0)` after the load did nothing; now 1, then 0.
- Fonts with gtk-runtime: both installed `/etc/fonts/fonts.conf`, the last one winning (with
  gtk-runtime's Ladybird stopped at its monospace `VERIFY`; with Ladybird's the desktop lost
  gtk-runtime's `conf.d` include and Iosevka Term fallback). The aliases are in
  `/etc/fonts/conf.d/60-ladybird.conf` now, and the package's `fonts.conf` is gtk-runtime's, byte
  for byte: a session without gtk-runtime has none, and without one Ladybird stops.
- Dark by default: Dolly has no desktop to say light or dark (no settings portal), so on Dolly the
  GTK front end sets libadwaita's `ADW_COLOR_SCHEME_PREFER_DARK` (`UI/Gtk/Application.cpp`); its
  view gives LibWeb the dark state, so pages see `prefers-color-scheme: dark`.

## After `2515bdc29` (25 November, 08:40 on)

- `--headless=text https://slopshare.dev` waited for ever (status 124, the sites list's first
  failure): upstream's headless mode prints once a load finishes at the URL it was given, and a
  redirected load finishes at its target (`/v0.1.8/`, which alone exits 0 in 3.4 s). It takes the
  view's URL too, which follows the redirect (`LibWebView/Application.cpp`).
- No `WM_CLASS` on X (the desktop agent): GTK 4 names an X window's class after `g_get_prgname()`,
  which `g_application_run` sets and the front end's `g_application_register` does not;
  `g_set_prgname("ladybird")` before `adw_init`.
- GTK 4 fades a focused entry's cursor in and out on every frame for 10 s after a key, and on
  Dolly each frame is a whole present to the page: after a key in the address bar, 18 33 36 27 32
  37 26 32 37 27 frames in each second, then none (`gtk-enable-animations=0` changes nothing);
  with `gtk-cursor-blink=false`, 13 in the first second, none after. The coordinator's decision:
  gdk4-dolly answers `gtk-cursor-blink` false (its own commit); the desktop's settings.ini the same
  on X; the deeper fix, display@0 taking only the changed region, is the owner's call.
- The site list (22 sites, `--headless=text`, both browsers, `2515bdc29`'s package): each loads
  its text in 0.6 to 4.6 s; react.dev stopped with `unreachable` in both; htmx.org in Chromium and
  svelte.dev in Firefox once each, svelte.dev at `VERIFICATION FAILED: m_ref_count > 0`
  (`AK/RefCounted.h`), a reference count shared by two of the browser's threads.
- Out of memory: the tab crashes in the list runs were the 6G scope's OOM killer (kernel log,
  anon-rss 5.9 GB), on the single-page HTML spec (the list has the multipage one) and on htmx.org.
  One run of the browser costs about 0.9 GB over a 1.3 GB session, given back when it ends.
- Scrolling (a 400-line page, Chromium): a wheel's notch reaches the next frame in 30 to 48 ms (one
  82), ten notches in a second make ten frames; all threads together are busy about 26 ms a notch.
- Idle CPU (the slot's scope, Chromium, the 10:11 package): the idle session 15 ms a second, with
  Ladybird idle on its page 22. The RequestServer's `curl_multi_perform` ran on a 2 ms timer for
  ever; it runs now only while a transfer is open (`transfer_added`, and a WebSocket's start).
- Ending: react.dev's text stopped at exactly 8192 bytes with `unreachable` (its stdio buffer
  written, the rest lost): the browser's teardown (the application's destructor, static
  destructors) ran under helper threads still running. On Dolly the front end's main flushes and
  `_exit`s once its event loop returns, as the end of a process of processes would.
- The zoom blank (the desktop agent, `2515bdc29`): every Ctrl+= blanks the web view about 3 s later
  (each case from a fresh load at 100%: the pointer away, away again, on the link, on it and off),
  in both browsers; a resize of the window does not. The blank is libadwaita's window ground
  (34,34,38), not the view's own fill (the page's colour, or (20,20,20)). A zoom sets the
  Compositor's viewport with `WindowResizingInProgress::Yes` (`Navigable::set_viewport_size`), so
  padded backing stores, then the 3 s shrink (`ContextState::schedule_backing_store_shrink`). Logged
  in a build with probes: that viewport is the page's in CSS pixels made device pixels again,
  rounded down, 1279x753 under the 1280x754 view; the shrink makes the stores that size, the frames
  stay 1280x754, and the GTK view built its texture at the frame's size over 1279-pixel rows, which
  GTK refuses (`gdk_memory_texture_builder_build: stride for plane 0 is 5116 bytes, but image width
  1280 requires a stride of 5120 bytes`): no texture, the window's ground. The pixels were right
  (the page's blue in the middle). The view clamps the texture to its bitmap now
  (`UI/Gtk/WebContentView.cpp`, upstream's front end, on X as on the page).
- The site list with `af2ac72b2`'s package: all 23 exit 0 with their text, 0.5 to 4.0 s each, in
  Chromium and Firefox.
- htmx.org's `unreachable` (the desktop agent, `2694564c6` on feature/ladybird-desktop): a page of 88
  one-pixel PNGs exhausts the kernel's 128 sockets, a pipe (a socketpair) for each request; the one
  refused fails between `curl_easy_init` and `curl_multi_add_handle`, and `~Request`'s
  `curl_multi_remove_handle` got `CURLM_BAD_EASY_HANDLE` from Dolly's libcurl (libcurl's answer
  for a handle in no multi handle is `CURLM_OK`), which a `VERIFY` turned into the trap. Reproduced
  here (`bin/many-images.mjs`): 20 and 44 images exit 0, 88 and 200 exit 126 in 0.4 s, while the
  server saw at most 6 requests open (the page's fetch takes 6 to a host). Dolly's libcurl answers
  `CURLM_OK` now (`4e1dbca8f` on fix/libcurl-effective-url), and a request's pipe is made with its
  response's headers, not at the start of its fetch: 88 images exit 0 in 1.4 s, 200 in 2.2 s.
- htmx.org's memory burst (the desktop agent): V8 optimizing five of LibWeb's generated bindings
  initializers at once, each SVG image a document with a window realm of its own. Before the change
  (Chromium, the desktop agent's probe and pages, `bin/htmx-memory.mjs`): imgonly peaks 5.45 and
  5.88 GB (lived, crashed), svga 4.97 and 5.14 GB, full 5.06 and 5.53 GB (crashed both). Octane's
  first six 651 to 770, a page that makes, reads and drops 20,000 elements through the bindings 216
  to 291 ms (`bin/bench-js-dom.mjs`, four runs). The generated bindings are built with `-Os`
  (`demos/ladybird/CMakeLists.txt`; the package 231 MB from 235): imgonly peaks 3.62 and 3.73 GB,
  svga 3.28 and 3.40, full 3.70 and 2.73, every tab lived; Octane 761 to 797, the DOM page 192 to
  277 ms, no cost to measure.
- Merged main (1d7156dc6) for the integration round: `ed241d003`.

## Where a tab's memory goes (25 November, 13:00, Chromium, `5436ab30e`'s package)

Measured from outside (`bin/memory-split.mjs`: the renderer's `/proc/PID/smaps` by mapping, each
WebAssembly memory a mapping of its own inside `[anon:v8-sandbox]`), a default session, Ladybird on a
one-screen page of text from another origin, 30 s after its start:

| | the session idle | Ladybird without its window | with its window | 10 s after it ended |
|---|---|---|---|---|
| the renderer | 690 to 694 MB | 1,906 | 2,047 to 2,056 | 1,010 to 1,149 |
| the kernel's memory (resident of 526 MB) | 439 | 439 | 440 | 440 |
| Ladybird's memory (resident of 8 GB) | | 630 | 693 to 698 | |
| the rest of V8's sandbox | 43 | 188 | 226 to 229 | 15 to 127 |
| `[anon:partition_alloc]` (Chrome's heap) | 45 to 54 | 345 | 351 to 363 | 303 to 325 |
| `[anon:v8]` | 8 | 126 | 148 to 152 | 78 to 96 |

- The program is 193 MB of WebAssembly: code 150.7 MB, data segments 29.6, exports 3.2 (read with
  `bin/wasm-sections.py` in a session). Its file, ICU's data (33.1 MB) and fonts (5.6 MB) sit in the
  kernel's files too: of the kernel's 440 MB, about 232 are Ladybird's package.
- Chrome's own share is about 0.5 GB while Ladybird runs and 0.3 GB after: the compiled module is
  held (`page/process-supervisor.mjs`, `heldModuleBytes`: a module of 16 MB and more is compiled
  and kept in a Worker of its own) with V8's copy of its bytes (partition_alloc, about the
  program's 193 MB) and its code (`[anon:v8]`, 78 to 152 MB); the sandbox's 190 MB more while it
  runs and given back after is most likely the bytes on their way to that Worker (not proven).
- Ladybird's memory: its window (GTK, the compositor's stores, the view's textures) is 63 to 68 MB
  of it; the browser without its window 630 MB, of which the data segments are 29.6 MB and ICU's
  data, if it is mapped (a mapping is a copy in Dolly), 33.1 MB. The other 570 MB (LibJS's and
  LibGC's heaps, LibWeb, Skia's caches, the helpers' stacks, the allocator's overhead) is not split
  yet: it needs counts from inside (the allocator's statistics, or allocations by caller).
- The largest that could shrink: the program held three times over, as the kernel's file, as V8's
  wire bytes and in the sandbox while it starts (about 0.4 to 0.6 GB together; the page's and
  kernel's, not Ladybird's), then the unsplit 570 MB inside Ladybird.

## Descriptors in the threads model: built (25 November, evening)

The change below is in `ladybird-dolly.patch`, with a closed helper's teardown and one pipe per
connection end (the Workers task). A buffer is an allocation; IPC passes a reference that the
receiver adopts, so no `/tmp` file and no descriptor. Shareable bitmaps go the same way, the
backing stores (`SharedImageBuffer`) among them. A decoded image's pixels count toward the
collector's next collection (`BitmapDecodedImageData`): a live page's images raise the threshold,
and new ones never counted, so a dead page's images waited for an unrelated collection.

Measured with that package, the crawl's sites 40 s each in one tab (`bin/crawl-count.mjs`):
- Chromium: all 16, git-scm.com last, where `e998013ce`'s package ran out of descriptors. Ladybird
  quit with Ctrl+Q, and its log names no descriptor error.
- Firefox: 13; Ladybird ended (status 126) at the 14th, typescriptlang.org, after bun.sh.
- Regular files can't be counted from outside a process here. The kernel's 64 pipes and 64 socket
  pairs are all free after Ladybird quits; counted while it runs, they would refuse it its own.

The window, headless and amy tests pass in both browsers.

## Descriptors in the threads model (sized 25 November)

The crawl (`bc741e51b`'s package) ran out of descriptors after about 13 minutes ("dup: No file
descriptors available", `ImageDecoderServerEndpoint.h`): the UI, WebContent, RequestServer and
ImageDecoder share one table of 1024 here, where upstream's four processes raise theirs to 8192.
What holds descriptors, by reading the patch:
- **An `AnonymousBuffer`** is a file in the kernel (`anon_create`: `mkstemp` and `unlink`), its
  descriptor held for the buffer's life, and each IPC message carrying it `dup`s one more for the
  receiver (`TransportSocket`, the descriptors in the payload), which the receiver's buffer then
  holds. A decoded image (ImageDecoder's bitmap, kept by WebContent's caches), a font's data, the
  backing stores: each live buffer one or two descriptors, growing with what the session keeps.
  Its file buys nothing between threads: the memory is one mapping already (`AnonymousBuffer.cpp`,
  one mapping per file, counted), and the file costs the kernel's memory as well.
- **A request's pipe** (a socketpair, two) lives while its body is read, since `5436ab30e` only
  from the response's headers on: bounded by the requests in flight.
- **An IPC connection** is a socketpair: about ten pairs for the helpers and their connections to
  one another, a constant.

The change worth making, so: on Dolly an `AnonymousBuffer` without a file, its memory an allocation
the buffer's reference count owns, passed through IPC as the buffer itself. Its size: Dolly
branches in `LibCore/AnonymousBuffer.cpp` (create without `anon_create`; the per-file mapping
registry goes), the two places a buffer crosses IPC as a descriptor (`LibIPC/Encoder.cpp` and
`Decoder.cpp` for `AnonymousBuffer`; `LibGfx/ShareableBitmap.cpp`'s encode and decode, the only
users of `create_from_anon_fd` and of a buffer's `fd()`), the reference handed over with the message
(a pointer and the size in place of the descriptor; a message never decoded keeps its buffer), about
100 lines of patch. Replacing the socketpairs between threads with an in-process transport is a new
`IPC::Transport` beside `TransportSocket` (its I/O threads, framing and descriptor passing, some 600
lines upstream) for about twenty descriptors that do not grow: not worth it now.

## Ladybird on Qt: built (25 November, night)

port/ladybird has merged feature/qt (the qtbase package) and the round, integrate/0.1.9b
(`cc766b7e9`): its kernel with 512 pipes and sockets, the time zone in the runtime, cmake with threads.
All images but five came from the round's dist.
- The browser is upstream's Qt front end (`LADYBIRD_GUI_FRAMEWORK=Qt`), linked with qtbase's two
  platforms. On the page it uses Qt's `dolly` platform; with `DISPLAY` set, it is a window on X.
- On Dolly, the Qt front end gets two changes: a dark palette (Qt's Fusion palette for a dark
  scheme, since Dolly's platform theme says neither light nor dark) and the same `_exit` after
  the event loop as GTK's.
- The GTK front end's patch hunks stay until the Qt one has passed every test.
- `prepare-ladybird-sources.py` gives OpenSSL's Configure its configuration by a relative name. It
  wrote the absolute path into its Makefile, so `deps.tar.gz`, and ladybird-deps with it, differed
  between checkouts.

The same build carries:
- LibGC's per-type allocators per thread (the Workers task).
- One thread, `TransportPoller`, that polls every IPC transport: no thread and no pipe per
  connection end.
- A document's Workers closing as it unloads.
- A helper's collection before its thread ends.
- `ladybird-fixes.patch` at `7ba528d9d`.

Measured with it, in Chromium and Firefox:
- The window, headless and amy tests pass.
- **Tab loop** (two more tabs opened, red pages typed, then closed): six cycles in both browsers,
  and Ctrl+Q quits.
- **Worker probe:** six loads in Firefox. In Chromium the fourth gave no answer within 60 s, and the
  fifth and sixth did; Ladybird lived.
- **The crawl's first 16 sites** (`bin/crawl-count.mjs`, 40 s each):
  - Chromium loads all 16, and Ctrl+Q quits; Ladybird's log names no descriptor error.
  - Firefox stops at the 14th, typescriptlang.org: "too much recursion", as at `4fc1f674f`, so
    `ladybird-fixes.patch`'s gap 10 (b) is not that one.
- **Threads** (Chromium, `page.workers()`): 13 at rest with one tab, against 25 the build before;
  18 with two tabs, 19 with three, 17 once both are closed, 19 with a video playing. The four more
  once the tabs are closed are LibThreading's pool, which starts its four threads the first time it
  is used (font loading, script fetching) and keeps them for the process.
- **The browser app's settings** (`Dollyfile-ladybird-browser`'s files):
  - It starts at slopshare.dev, dark, with the bookmarks bar holding the nine favorites.
  - The demos page's big play symbol fetches and plays its video: the clock runs and the pause
    symbol shows, but the picture stays black.
  - Ctrl+T's new tab stays empty when the home page is in the HTTP disk cache; with
    `--disable-http-disk-cache`, or with another first page, it shows.
  - The cause: RequestServer's Dolly change for a redirect the broker followed dropped the
    response's cache writer without closing its entry, so every later request of that URL waited
    for that writer. The fix (`remove_incomplete_entry`) is in the next build.

The next build (the cache fix and `ladybird-fixes.patch` at `4d536df33`) builds fixes 5 to 7 too.
The browser app's test (`ladybird-app-browser.mjs`, the `ladybird-browser` image) passes in Chromium
and Firefox:
- home, dark tab bar and toolbar;
- the bookmarks bar's nine labels, and a click on Dan Luu's;
- Ctrl+T showing the home page in the new tab, Ctrl+1 and Ctrl+2, Ctrl+W;
- a typed page, its link, Alt+Left and Alt+Right, zoom, three CORS sites;
- the demos page's play symbol fetching the video only when pressed (`preload="none"`), its frame
  showing at 00:01;
- Ctrl+Q leaving a shell.

Video (26 November, 01:40). The demos page's video showed its first frame, then went black, its
clock still running. LibMedia's `DisplayingVideoSink` drops a late frame while more are queued; where
decoding falls behind the clock, every frame is late and none is shown. On Dolly the newest late frame
is shown instead.
- Decoded frames are opaque (`RGBx8888`), so Skia draws them without blending.
- The media timeline's fill moves in steps of half a percent. A new width every frame restyled and
  laid out the page every frame.
- RequestServer no longer holds a response's headers and body until the transfer ends: the round's
  libcurl gives the URL a redirect led to from the first header on. A redirect the broker followed
  is still told as a 303.
- The app test now checks the video's picture: it changes 20 s and 40 s after the press, and is
  not black. It passes in Chromium and Firefox. So do the window test (slopshare.dev's relative
  URLs, the redirect fixture's two requests), the headless test and the amy test.
- The page's presents while that video plays (the desktop agent's `agents-video.mjs`, 40 s): about
  13.5 a second in Chromium and 6 in Firefox, with 27 of the page's Workers alive (22 before).
- A V8 profile of 10 s of that video (Chromium, `PROFILE=1 bin/agents-video.mjs`): the compositor's
  thread busy 7.7 s, 4.6 s of it in Skia's raster pipeline, which scales the 1920x1080 frame a pixel
  at a time in floats (`gather_8888`, `bilinear_*`, `accumulate`, `swap_rb`), and 0.6 s in the
  conversion to RGBA. On Dolly, a frame drawn smaller is now converted at the size it is drawn, a
  box of luma averaged for each pixel, in BGRx (`YUVData::to_bitmap_at_size`). Profiled again, it
  takes 0.4 s of 10 s, and the compositor's time goes to the 44 posters it scales again for every
  frame (`DrawScaledDecodedImageFrame`, mipmaps rebuilt each time), since it draws the whole page
  again for each video frame. The video's picture changes 8 times a second or more (sampled at 18).
- The next build drops `wasm-opt --fpcast-emu`, which GTK's GObject needed. Without it, every call
  through a pointer is direct instead of passing through a thunk, and the snapshot is 226 MB instead
  of 243. Results:
  - The crawl on the page (`ladybird-crawl.mjs`, 23 sites with their clicks, keys, zoom, a tab and a
    restart): Chromium 23 sites, no crash. Firefox ended at typescriptlang.org's load, as with the
    cast emulation; its second "crash", rust-lang.org, was the crawl typing the next address into
    the shell Ladybird had left. No new trap, so the removal stays.
  - Octane's first six (`bin/bench-js-dom.mjs`, Chromium, six runs): 759, 761, 736, 752, 753, 752,
    against 706, 739, 715, 535 and 731, 751, 698, 559 for builds with the emulation on 25
    November. The DOM page: 280, 208, 217, 249, 228, 223 ms, against 288, 209, 236, 279 and 281,
    213, 250, 269. Other builds and front ends, not an A/B.
  - No stack gain seen: Firefox's recursion at typescriptlang.org stays.
- The same build scales a poster once and keeps it beside its image (`scaled_image_for_frame`). The
  profile shows it scaling again every frame: the image cache counts each poster's whole bitmap
  against its 64 MB, and 44 of them evict each other with their scaled images. The next build counts
  only the scaled images, since without a GPU the cached image wraps the frame's own pixels.
- The video's decoding is not what limits it: FFmpeg's four threads spend about 0.7 s each of the
  10 s in its H.264 code (`hl_decode_mb_simple_8`, `put_h264_chroma_mc8_8_c`), and nine tenths of
  their samples in one function beside `emscripten_futex_wait` in the symbol map, waiting. FFmpeg
  9.0.2's WebAssembly SIMD code is HEVC's alone, so the ffmpeg package was left as it is.
- **Skia with Wasm SIMD.** On WebAssembly Skia's raster pipeline is scalar. Built with `-msimd128
  -DSK_CPU_SSE_LEVEL=41` and `dolly/sse` (`skia-dolly.patch`: Emscripten's SSE headers on Wasm SIMD,
  in `/usr/include/compat`, given the x86 macros where Skia includes them), it takes its SSE 4.1
  paths, 16-bit pipeline included. `SkOpts.cpp` has 13,877 SIMD instructions instead of 2,611. The
  app test passes in both browsers.
- With that build the posters were still scaled again, 4.4 s of 10 s: upstream's `VideoPaintable`
  makes a new `DecodedImageFrame` (a new id) for the poster at every paint, so each recording sent
  every poster to the compositor again as a new bitmap, which missed the cache. On Dolly,
  `HTMLVideoElement` keeps one frame for its poster. In the next build, with `--coalesce-locals`.
- With Skia on Wasm SIMD, one frame per poster and the image cache counting fixed (a1857fe71's
  packages, load about 11): the demos page's presents while its first video plays, every 2 s, 64 to 67
  in Chromium (about 33 a second, from 13.5) and 36 to 38, then 67, in Firefox (from 6). The video's
  picture changed 120 and 113 times in 10 s, as often as the probe samples it (17 a second). The
  profile: the compositor busy 2.5 s of 10, 1.1 s of it converting the frame
  (`YUVData::to_bitmap_at_size`), no poster scaled; FFmpeg's four threads all but idle
  (`emscripten_futex_wait`, the function the profile before named only by number); WebContent the
  busiest, about 5.4 s of 10 apart from its waits (layout's commit, the visual context tree, mimalloc).
- With the buffered ranges in half-percent steps and one synchronous check a frame (f7369734a):
  WebContent's work 1.5 s of 10 (5.4 before), layout 0.5 s (3.2). It still waited 3.2 s of 10 in
  synchronous calls to the compositor, 2.6 s of them taking async scroll offsets every frame
  (`Navigable::adopt_pending_async_scroll_offsets`); the next build asks only after the compositor
  has asked for a rendering update, which it does whenever it keeps offsets for WebContent.
- With WebContent asking for scroll offsets only when the compositor has some, and video frames
  passed by reference (1de256e11, load 5): 70 to 74 presents every 2 s in Chromium and 70 to 72 in
  Firefox, the video's own rate. Per 10 s: WebContent 0.74 s busy (4.7 s before, 7.9 s on
  b8be75569); the compositor 2.5 s, 1.18 s of it converting frames (`YUVData::to_bitmap_at_size`,
  3.4 ms a frame) and 0.4 s Skia's SSE 4.1 blits; Qt's thread 0.56 s (Qt's `blit` 0.2 s, `blitImage`
  0.09 s, `dolly_display_present` 0.06 s); the decoder thread 0.4 s (`get_decoded_frame` 0.19 s,
  `YUVData::create` 0.08 s); FFmpeg's threads about 1 s each. What is left to cut, largest first, for
  after the seed round: the frame's conversion (integer arithmetic, or LibGfx with Wasm SIMD as Skia
  has), Qt's two copies of the window (Qt's `blit` into the backing store, then the dolly plugin's
  copy into the display's frame), and `memset` of new YUV planes (Dolly's mmap zeroes them).
- **Next, on port/ladybird-next (written, not built: no image builds during the seed round):**
  - The frame's conversion in integers (`YUVData::to_bitmap_at_size`): 16.16 fixed point, each row's
    luma summed column by column once, each pixel then the sum of its box's columns. Measured outside
    the image (`build/ladybird-evidence/yuvbench`, emcc, Node's V8, a 1920x1080 4:2:0 frame at
    590x332): 2.40 ms a frame against 5.97 for the floats Ladybird has, at most 2 apart in a channel;
    1.63 ms with `-msimd128` (the floats gain nothing from it, 6.72). Expected in Ladybird: the
    compositor's 1.18 s of 10 to about 0.47 s, 0.3 s if LibGfx is built with Wasm SIMD as Skia is.
  - The dolly plugin copies only the rows that changed into display@0's buffer, which keeps the last
    frame presented (it copied the whole 1280x800 frame, 4 MB, for each present). For a playing video,
    whose box and timeline are the damage, most of the 0.085 s of 10 `QDollyScreen::present` took.
    The copies before it stay: Qt's paint of Ladybird's BGRx bitmap into the RGB32 backing store, and
    the plugin's compose into its RGBX frame, which swaps the channels.
  - All of Ladybird built with `-msimd128` (decided 26 November; Skia's build already asks the browser
    for Wasm SIMD), one line in `demos/ladybird/CMakeLists.txt` (`bin/edit-simd-flag.py`).
  - The order after the seed round: one build of the chain (qtbase, ladybird, ladybird-browser,
    ladybird-js, desktop) with the integer conversion and the plugin's rows, the conversion measured
    in the image; then the same with `-msimd128`, measured again, kept if the app, window and amy
    tests and the crawl pass in both browsers.
  - Later: one channel order from Ladybird's backing stores to display@0's frame (RGBX), which takes
    away Qt's swap in the plugin's compose.
- **On X** (the desktop image on 9066, Chromium, Ladybird maximized at a page whose box moves without
  end, 33 frames a second; `bin/x-profile.mjs`), per 8 s: the page's own thread 4.3 s (the kernel's
  calls, the display's paint); Xsdl 1.4 s, a third of it SDL converting the screen's channel order to
  the window's (`Blit_3or4_to_3or4__inversed_rgb`, 0.46 s), then `fbBlt` 0.21 s; Ladybird's Qt thread
  0.6 s (`QXcbBackingStoreImage::flushPixmap`, `blitImage`, the X socket's writes); its compositor
  0.5 s; WebContent 0.5 s of work and 1.6 s waiting on the compositor (the cut above). The cheapest
  cut left is Xsdl's: a screen surface in the window's channel order makes SDL's blit a copy.
- Firefox's "too much recursion" is LibJS's code generator nesting deeper than a Worker's native
  stack allows; measured, with the fix (`wasm-opt --coalesce-locals`), in
  `20261125-043819-ladybird-stable`.
- Firefox still ends Ladybird with "too much recursion" at typescriptlang.org, right after bun.sh
  (`FROM=12 SITES=14 bin/crawl-count.mjs firefox`, within a minute). Firefox's page console gives
  no stack for it.

## The plan for Ladybird on Qt (the owner, 25 November: "Just use Qt then?")

Upstream deleted the GTK front end on 2026-07-09 (`6d34270e28`); Qt's (`UI/Qt`) is its Linux front
end, with the bookmarks bar. A Qt 6 package is another agent's (qtbase built in Dolly, X11, and a
`dolly` platform plugin on display@0 for the page, as gdk4-dolly is GTK's); the GTK front end stays
what is served until Qt's works. Read at the pin:

- **What it needs of Qt:** `find_package(Qt6 REQUIRED COMPONENTS Core Widgets)` and links `Qt::Core
  Qt::Gui Qt::Widgets`; the classes it includes are Core, Gui and Widgets only (QSettings,
  QStandardPaths, QSocketNotifier, QClipboard, QDesktopServices, QFileDialog, QColorDialog among
  them), no Network or D-Bus. `WebContentViewLinux.cpp` (QVulkanWindow, the dmabuf path) is
  compiled only with `USE_VULKAN_DMABUF_IMAGES`, off here. vcpkg pins qtbase 6.10.0 (its FreeBSD
  features: gui, widgets, fontconfig, freetype, icu, png, jpeg, xcb, opengl, vulkan, dbus among
  them; the front end's own code needs gui, widgets, and fonts through fontconfig and freetype). CMake's `AUTOMOC`, `AUTORCC`
  and `AUTOUIC` (`ladybird.qrc`) need moc, rcc and uic as programs in Dolly, the Qt package's.
- **The switch:** `LADYBIRD_GUI_FRAMEWORK` (`Meta/CMake/gui_framework.cmake`), `Qt` the default
  off Apple; `demos/ladybird/CMakeLists.txt` sets `Gtk` now and takes `Qt`. A static Qt finds its
  platform plugin only if the program imports it: `qt_import_plugins(ladybird INCLUDE ...)` for
  the `dolly` and `xcb` plugins in that file, not in upstream's.
- **What LibWebView gives both front ends** (unchanged): the application (helper processes,
  settings, the bookmark store and its menus, history, autocomplete, the actions behind every
  menu), `ViewImplementation` (backing stores, the input queue, navigation), the WebContent
  client, the browser-process lock (`BrowserProcess`), headless mode.
- **What the patch keeps:** everything below the front end, since the helpers are threads whatever
  draws the window: `LibWebView/Process.cpp` (helper threads, fake pids), LibCore's per-thread
  event loop manager (Qt's `EventLoopManagerQt` is installed for the UI thread as GTK's was),
  LibIPC's descriptors in the payload, `AnonymousBuffer`'s one mapping per file, the RequestServer
  (the broker's redirects, safelisted headers, the poll only while a transfer runs, the late pipe
  for network fetches), Workers refused, `--headless=text` on a redirect, the `-Os` bindings.
- **What is GTK's and changes:**
  - `UI/Gtk/main.cpp`'s `fflush` and `_exit` after the event loop: the same in `UI/Qt/main.cpp`.
  - Dark by default (`ADW_COLOR_SCHEME_PREFER_DARK`): Qt reads the colour scheme from its platform
    theme (`QStyleHints::colorScheme`, then the palette's luma, `is_using_dark_system_theme`); the
    `dolly` plugin's theme can answer dark, or the patch sets `setColorScheme(Qt::ColorScheme::Dark)`
    on Dolly.
  - `WM_CLASS` (`g_set_prgname`): Qt's xcb plugin names the window's class after the application's
    name, which is `argv[0]`'s, so nothing should be needed (to check on X).
  - The zoom clamp (`UI/Gtk/WebContentView.cpp`): Qt's `paintEvent` wraps the whole bitmap in a
    `QImage` and draws the frame's rectangle of it, so a frame larger than its bitmap is clipped,
    not refused; nothing is needed.
  - The address bar's progress line (`LadybirdLocationEntry.cpp`) is GTK's alone.
  - The GTK settings schemas, `glib-compile-schemas`, libadwaita's resource exports and the GTK
    cast-emulation removal (`demos/ladybird/CMakeLists.txt`, `Dollyfile-ladybird`) go;
    `Dollyfile-ladybird-deps` builds on the Qt package instead of gtk-build and libadwaita.
- **Single instance:** GTK's went through D-Bus, which is absent; Qt's is LibWebView's
  `BrowserProcess`, a pid file and a local socket in the runtime directory (sockets@0). `_exit`
  leaves the pid file behind, and the next start asks whether that pid lives; a reused pid would
  send its URLs to a process that is not Ladybird. To check once it runs, with `--force-new-process`
  the fallback.
- **The Qt package** (the Qt agent, feature/qt `a852b32ee`..`10d741a9a`, 25 November): Qt 6.12.1's
  Core, Gui and Widgets with moc, rcc and uic, static libraries built in Dolly (11 minutes, 110 MB),
  drawing on the page through `demos/qt/qpa-dolly` and on X through xcb from one binary. Ladybird
  over it needs `find_package(Qt6)` from that package, a link with `-pthread -lbrotlidec
  -lbrotlicommon`, both platform plugins imported, and a CMake whose `cmake_autogen` may start a
  `std::thread` (that fix pending in the cmake recipe).
- **Order:** once qtbase is a package: Ladybird with `LADYBIRD_GUI_FRAMEWORK=Qt` over it, its window
  on the page and on X, the window test's steps (slopshare.dev dark, typing, links, zoom, the
  second start), the bookmarks bar with the seeded CORS sites; then Workers.

## Milestone 3: the window on the page (25 November, 06:22)

`GDK_BACKEND=dolly ladybird URL`, in a default session with the package (Chrome 06:22, Firefox
06:29): the GTK 4 front end on Dolly's display, libadwaita's header bar (back, forward, reload,
the address), the NetSurf page fetched through the broker, drawn as the headless screenshot draws
it (`logs/first-window-chromium.png`, `logs/first-window-firefox.png` in the evidence). The
browser's process peaks at 35 Workers (counted in `host/threads/threads.mjs`, measured and not
kept): over the old share of 32, under the page's 64, so one I/O thread for all transports is not
needed. It took, after the merge below, the limit (`8112ae063`) and libadwaita's resources kept
in the link (`-Wl,--export=adw_get_resource -Wl,--export=adw_stylesheet_get_resource`). Not
yet: a test of the window, the X window (`GDK_BACKEND=x11`), input, symbolic icons (librsvg's
loader), a second tab.

## Milestone 3, first attempt (25 November, 05:00 to 05:50)

GTK 4's `dolly` GDK backend (`feature/gdk4-dolly` 95f3c2ff0) merged: its recipes taken, all
repinned; gtk-build 8 minutes, libadwaita, ladybird-deps 8, the package 26 (234 MB). With it, on
Dolly: the event loop manager is per thread (`LibCore/EventLoopImplementation.cpp`), so the GTK
front end's is the UI thread's and the helpers keep LibCore's; GObject's cast emulation runs in
the package's `wasm-opt` step beside the spill; the package declares `clipboard@0` and carries
GTK's compiled settings schemas. Headless is unchanged (the test, above).

`GDK_BACKEND=dolly ladybird URL` in a default session starts the GTK front end and stops within a
second at `VERIFY(rc == 0)` after `pthread_create` (`LibThreading/Thread.cpp`): the threads host
gives a process at most 32 Workers (`host/threads/threads.mjs`), and in one process the browser
has the helpers, two IPC I/O threads per connection (both ends are in it) and GLib's and GTK's
threads. The coordinator's decision (05:45): the host's per-process share goes, one limit of 64
Workers in the page (`8112ae063`; the thread tests pass in both browsers, the image inputs are
unchanged). Before it, libadwaita's resources are missing (`/org/gnome/Adwaita/styles/gtk.css`,
`adw-tab-bar.ui`): its constructors register them only when the link keeps them, which
`gtk4-check` does with `-Wl,--export=adw_get_resource -Wl,--export=adw_stylesheet_get_resource`
(and librsvg's pixbuf loader for symbolic icons). So the window needs: those link options; fewer
threads (one I/O thread for all transports, or fewer connections), or a larger budget, which is
the threads host's, the owner's; then the drawing.

## Next (milestones 3 and 4)

- The window's test (`GDK_BACKEND=dolly`, then `=x11` on x11-desktop), its input, its icons.
- A second tab or a worker: LibWeb's process-wide plugins (`FontPlugin`, `EventLoopPlugin`,
  `ImageCodecPlugin`) per thread, or processes with a shared-memory contract.
- The comparison's other side: a Chromium browser in Dolly loading the same page.

## Milestone 2, as read before it was built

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

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): `ladybird-browser` and Ladybird on the desktop through Qt.
