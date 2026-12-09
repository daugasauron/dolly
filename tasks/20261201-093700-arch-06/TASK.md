# The Emscripten musl adapter, a bootstrap by AGENTS.md, grows: 49 to 69 syscall entry points since v0.1.0

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: audit,libc,architecture,0.1.11

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, layers).

## What it is

AGENTS.md, Interface layers: "The process contract sits below libc. Its current Emscripten musl
adapter is a bootstrap implementation, not the stable interface."

The contract below libc is stable and Dolly's own: one `call` import, 51 operations, the
operation enum byte-identical from v0.1.5 to v0.1.9
(`work/audit-1201-evidence/core/q3-ops-per-tag.tsv`). The adapter above it (`process/`) is the
part every demo-found libc defect lands in, and it grows
(`work/audit-1201-evidence/arch/adapter-shape.txt`, names counted by grep):

| tag | lines | `__syscall_*` names | `emscripten_*` names |
|---|---|---|---|
| v0.1.0 | 3,625 | 49 | 11 |
| v0.1.5 | 4,461 | 69 | 14 |
| v0.1.8 | 4,362 | 69 | 36 |
| v0.1.9 | 4,435 | 69 | 37 |

The compiler's triple is `wasm64-unknown-emscripten` (`programs/compiler.cpp:719`; a recorded
decision, task target-identity: it changes only with the libc), the staged headers rename
`__EMSCRIPTEN__` to `__dolly__` (`docs/sources.md:30-33`), and Rust and Zig target emscripten.
Errno numbers are WASI's and signal numbers Linux's. No task plans the adapter's replacement.

Six of the twelve seed-affecting commits of 0.1.9 are changes in this layer (GLib's passwd
entry, `SA_NOCLDSTOP`, `AT_EMPTY_PATH`, a read-only shared mapping, lazy thread stacks, EINTR on
non-blocking I/O): see `tasks/20261201-093700-growth-01`.

## The question

Is the adapter still a bootstrap with an exit (a libc built for the process contract directly),
or is Emscripten's musl the libc and AGENTS.md should say so? If it stays, its surface (the 69
entry points and what each returns for the unsupported) is in practice the POSIX interface
programs meet, and it has no inspectable contract of its own: `include/dolly/process.h` is
hashed, the adapter's behaviour is not listed anywhere.

## What would settle it

The owner's statement of direction. If permanent: a generated table of the libc entry points and
their unsupported results, checked like the ABI is. If a bootstrap: a task that names what
replaces it and what measures that it is time.

## The owner, 1 December 2026

"Why are you against the permanent fix that would replace emscriptem musl? That seems the proper
way to do it?" The integrator had recommended keeping Emscripten's musl and calling it the libc,
weighing the cost (new compiler targets, every image rebuilt); by the project's rules cost is not
the measure. Direction: a libc of Dolly's own on the process contract replaces the adapter.

## State, 2 December 2026: steps 1 to 4 done, 5 to 9 in part, on `feature/libc`

The design is `work/libc-evidence/DESIGN.md` (outside git): upstream musl 1.2.6 with one header
hunk and a port directory `libc/` laid over it; musl's system calls resolved at compile time to
one function each over the process contract, which does not change; the contract's error and
signal numbers; musl's generic 64-bit layouts; later the triple `wasm64-unknown-dolly` and the
seed carrying the libc as source. The baseline is `work/libc-evidence/libc-test/SUMMARY.md`.
Logs and measurements are in `work/libc-evidence/impl/` (outside git).

Done, each step committed after its check:

- Step 1, `d89730472`: `libc/prepare.sh` lays `libc/musl/` over the pinned release
  (`config/source-pins.sh`, `config/upstreams.json`) and applies `libc/setjmp.patch`;
  `libc/build-host.sh` builds `libc.a`, `crt1.o` and `libdolly-runtime.a` from clean with the
  container's clang (the port's files `-Wall -Werror`, musl's as upstream wrote them) and compiles
  `libc/test/abi.c`: the 76 error numbers and 12 signals are the contract's, the layouts musl's
  generic 64-bit ones. `arch/dolly/syscalls.def` is the table; `read.o` references
  `__dolly_sys_read` only.
- Step 2, `74cafa340`: the gate, startup (`__main_void` first, as wasi-libc does), dlmalloc 2.8.6
  under musl's lock (`lite_malloc` without its brk/mmap bump allocator), setjmp
  (`src/setjmp/dolly/`), and the file, descriptor, directory, terminal, identity, clock and child
  system calls (`src/dolly/`).
- Step 3, `28eab7b42`: signals as `rt_sig*`, `tkill` and `setitimer` over the gate's state.
- Step 4, `550984569`: `libc/test/libc-test.mjs`.
- Step 5, `1369c6835`: mappings, `execve`, `waitid`, `posix_spawn` over SPAWN (musl's `popen`,
  `system`, `posix_spawnp` stock), `socket` EAFNOSUPPORT without sockets@0, `pthread_cancel`
  ENOTSUP; `<dolly/runtime.h>`'s API as `libc/runtime.c`. `c0d4c60ac`: a record lock a parent
  holds is refused to its child, as a case.
- Step 6 in part, `d00d226b1`: today's answers where musl's stock call would say ENOSYS (groups,
  chroot, extended attributes, mlock, times, clock_settime, this process's CPU clock id), and
  `ftw` replaced (musl calls the callback through the wrong type, which WebAssembly traps on).
  `e8842882e`: `sysinfo` reports the memory the process has (musl's `sysconf(_SC_PHYS_PAGES)`
  gave 0 where today's gives 257 pages), `getloadavg` refuses as today's. `e01575c08`: `sleep`
  rounds what is left up, as today's (musl truncates; `process-signals` checks it).
- Step 7 in part, `f930fbacb`: `libc/interface.txt` (1,670 names), which the build checks; the
  libc compiled with default visibility, its internals hidden.
- Step 8, `329055125`: threads over threads@0 (today's `pthreads.c` on musl's `struct pthread`,
  `src/thread/dolly/`), futex over atomic wait and notify, robust mutexes; without `-pthread`
  `pthread_create` refuses with ENOTSUP; cancellation refuses with ENOTSUP, as today's and as
  designed; priority-inheritance mutexes are ENOSYS. One libc for both.
  `7e710db2c`: test/'s thread programs, run as new-libc programs as step 8 asks, found what the
  cases had not: built without `-pthread`, `process-serial-threads` hung where today's libc
  answers as one thread (EDEADLK for a relock or a write lock under one's own read lock, EAGAIN
  for a barrier of two); musl's one wait (`src/thread/dolly/__timedwait.c`) now sleeps to a
  deadline or answers EDEADLK in a program without threads, and `pthread_barrier_init` EAGAIN.
  `pthread_getaffinity_np` says ENOSYS again (`threads-pthread` asserts it), and `pthread_kill`
  checks the signal and sends to the calling thread as `raise`. `551fca1bd`: a threaded link's
  allocator is mimalloc 3.4.1 (pinned as `LIBC_MIMALLOC`, Dolly's primitives in
  `libc/mimalloc/prim.c`), by the measurement below; `sbrk` moves the break both allocators share.
  `d03089c98`: mimalloc defines only the malloc family a program replaces (its own override also
  defined `strdup`, `memalign`, C++'s `new`, which pulled it into a program with its own malloc:
  libc-test's `flockfile-list` stopped linking with `-pthread`); `eb545647a`: and sets errno as
  POSIX asks, which mimalloc's calls do not (`search_hsearch`).
- Step 9 in part, `d709bd03e`: `dlopen`, `dlsym`, `dlclose` over dso@0's client or refused with
  ENOSYS, today's `dladdr`. `a58a3b3aa`: `cc.sh -shared` and `-rdynamic` link as v0.1.9's `cc`
  does, the host exporting `interface.txt`; the `modules` case loads a module that shares the
  program's errno, environment, heap, `FILE`, function table and constructors. `fdec00a4c`:
  `modules-threads` (a module placed in the Worker of a thread started before the load) and
  `sockets` (sockets@0's client from source: a pair, and a listener a spawned child connects to).
  `318b11636`: `DOLLY_LIBC_ABI`, the SHA-256 of the installed `bits/*.h`, `syscalls.def` and the
  target (DESIGN.md names the first two; the triple decides `long double`'s alignment, and step 10
  changes it), in `usr/lib/dolly/libc/ABI`; `cc.sh` stamps it as `dolly.libc` into programs and
  modules; the supervisor reads a program's stamp and dso@0 refuses a library whose stamp differs.
  dso@0's imports and exports do not change, so neither its digest nor the image inputs do: no
  catalog rebuild. The supervisor first read the stamp after giving up the program's bytes and
  refused every stamped program; `test/process-browser.mjs` now runs a stamped program and fails
  without the fix. `e043df772`: the host modules' clients (`host/*/module.json`, less the
  runtime's and the requested ones) built on the new libc into `libdolly-hosts.a`, which `cc.sh`
  links as v0.1.9's `cc` links each client archive; all fifteen compile unchanged.

Measured:

- `libc/test/session.mjs`: seventeen cases (files, directories, descriptors, identity, memory,
  signals, stdio, time, processes, mappings, names, refusals, threads, loading, modules,
  modules-threads, sockets) pass on the new libc and, built by v0.1.9's `cc`, on today's, in a
  session of `127.0.0.1:9045/v0.1.9/llvm-tablegen/` (an image with `cc`, threads@0, dso@0 and
  sockets@0): all 64 checks in Chromium (`session-6d.log`) and, at the last libc commit, in Firefox
  (`session-final-firefox.log`); target-identity passes on a five-byte file; pipes run between the two
  libcs; Ctrl+C ends a new-libc program with 130; `abort` ends by SIGABRT (134)
  after its handler, both ways; test/'s thread programs (`threads-pthread` with `--main-exit` and
  Ctrl+C on `--busy`, `threads-quota`, `threads-grown`, `thread-churn`, `process-serial-threads`)
  pass on the new libc, and on today's in the same session (`threads-fixtures-2.log`).
- The core tests' C programs as new-libc programs, in the same session, each run by its case
  file's own steps (`work/libc-impl-scratch/run-case-file.mjs`): `toolchain.json` 18 of 18
  (`toolchain-fixtures-1.log`: process-check with its HTTP client, fs-check, io-stress,
  env-driver, pipes, poll, mmap, fd exhaustion, cwd, self-exe), `sockets.json` 12 of 12
  (`sockets-fixtures-1.log`, SIGPIPE's 141 and the quota's trap included), `fs-growth.json` 5 of 5
  (`fs-growth-fixtures-1.log`: files of 2, 3 and over 6 GiB, and the refusals past them); of
  `process.json`
  (`process-fixtures-1.log`), descriptors, locks, full-read, jump, serial-threads, sigchld,
  dispositions and exec pass; `process-signals` passes with its one line on `sigtimedwait`
  changed (`signals/changed.c`): today's libc refuses it (ENOTSUP), the new one implements it as
  DESIGN.md lists, checked apart (`sigwait.c`: a pending signal, a timeout, an alarm, `sigwait`);
  `process-lifecycle` fails only on the user and groups (below). Of `test/dso-browser.mjs`,
  `dso-check` exits through its module, and loads it with `dso-library.c`'s five lines on
  today's answers changed (`dso/library.c`): `getprotobyname` finds musl's table, `socket`
  without sockets@0 is EAFNOSUPPORT (step 5), `pthread_condattr_init` and `sem_init` work in a
  program without threads, where today's said ENOSYS.
- The stamp, in a session of this checkout's runtime (`npm run dev -- llvm-tablegen`): the
  `modules` case loads a new-libc module into a new-libc program and today's into today's, and
  dso@0 refuses both mixed pairs (`cross-stamp-3.log`). `test/process-browser.mjs` and
  `test/dso-browser.mjs` pass in Chromium and Firefox; `test:source` 477/477.
- libc-test, upstream flags: after step 4, 95 of 146 non-math (baseline 91) and 198 of 199 math
  (190); after step 5, **98 and 198, and every program that passes on today's libc passes**
  (`results-new-libc-step5-chromium.txt`), and in Firefox after step 8 the same status for all 345
  programs (`results-new-libc-firefox.txt`). With `-pthread` after step 8: **109 of 146 (the
  baseline's `-pthread` run: 102)** and 198, again losing nothing
  (`results-new-libc-pthread-chromium.txt`). After step 8's single-thread waits, 98 and 198 again,
  in 67 s of running instead of 246: the eight programs that waited for threads a program without
  `-pthread` cannot have now fail at once (`results-new-libc-step8b-chromium.txt`; the same for
  every program at the night's last libc commit, `results-new-libc-final-chromium.txt`). With `-pthread`
  on mimalloc after `eb545647a`: **108 of 146 (baseline 102)** and 198, no baseline pass lost
  (`results-new-libc-pthread-step8d-chromium.txt`); against the dlmalloc run only
  `syscall-sign-extend` differs (see below).
  Every difference and remaining failure with its cause:
  `work/libc-evidence/libc-test/NEW-LIBC.md`.
- Real programs built on the host against the new libc and run beside the release's: Slop from
  `programs/slop.c` gives the release's slop's output on a script of pipelines, substitutions,
  traps and sleeps, and Ctrl+C ends it with 130 (`slop-1.log`); `dollyfile` answers as the
  release's (`dollyfile-1.log`); 43 sbase tools built by sbase's own Makefile give the release's
  output on a script of 12 lines using all of them (`sbase-1.log`); One True Awk (`awk-1.log`) and
  GNU make 4.4.1 with `-j2`, a recursive make and a failing rule (`make-1.log`) give the release's
  output; Git 2.55.0 and zlib, built with the git image's flags and `-pthread`, give the release's
  Git's output (and commit hashes) on init, add, commit, diff, log, status, branch, checkout,
  cat-file, a local clone, gc, fsck, rev-list, grep and stash (`git-2.log`); Lua 5.1.5 linked as
  `Dollyfile-lua` links it (`-rdynamic`, `LUA_USE_DLOPEN`), with a C module that `require` loads
  through `dlopen`, gives the output of the same built in the session by its `cc` (`lua-1.log`).
  The scripts that ran them are in `work/libc-impl-scratch/` (not committed).
- The allocator under threads (`allocator-1.log`, 200,000 allocations a thread): one thread 13 to
  15 ms on the new libc's dlmalloc, 10 to 12 on today's mimalloc; four threads **206 to 216 ms
  against 12 to 18**. dlmalloc under one lock does not serve threaded programs, as DESIGN.md 2.3
  anticipated; with mimalloc in the threaded link, 12 to 15 ms against 11 to 13
  (`allocator-2.log`), and with only its malloc family, 12 to 19 against 11 to 15
  (`allocator-3.log`).
- Step 10's first part, drafted and measured on the host, not committed: a Dolly OS in LLVM
  (DESIGN.md 2.4, 4.1 and 4.2), `work/libc-evidence/impl/llvm-dolly-os.patch` on the LLVM pin (33
  lines in 5 files: `Triple::Dolly` and its row in `TripleName.def`, CMake name `Generic`;
  `DollyTargetInfo` in `OSTargets.h`; its two cases in `Targets.cpp`; `isOSDolly()` beside
  `isOSEmscripten()` at the thread-local model). Clang and lld built with it on the host
  (`llvm-host-build-2.log`; lld's Mach-O part wants `libunwind/include/mach-o/
  compact_unwind_encoding.h`, which the sparse checkout lacks, copied from the Emscripten image for
  this build only). Measured (`llvm-dolly-os-probe.log`): `wasm64-unknown-dolly` defines
  `__dolly__`, `__unix__`, `__unix`, `unix` and with `-pthread` `_REENTRANT`, not `__EMSCRIPTEN__`;
  `long double` and `max_align_t` align to 16 (Emscripten: 8); a module reads a thread-local
  defined outside it through `GOT@TLS`, as on Emscripten, where an unknown OS reads it at an
  offset from its own `__tls_base`. The libc built by that clang for the Dolly OS, with no
  `-D__dolly__`, `-D__unix__` or `-U__EMSCRIPTEN__` and without `emscripten-triple.c`
  (`libc-dolly-os.log`), exports `interface.txt` less the seven `iprintf` names; every case built
  the same way passes all 57 checks beside v0.1.9's `cc` (`session-dolly-os.log`); libc-test built
  so gives every one of the 345 programs the status of the step 5 run, 98 of 146 and 198 of 199
  (`results-new-libc-dolly-os-chromium.txt`). libc++, libc++abi and libunwind's WebAssembly
  unwinder from the LLVM pin's tree, built by that clang for the Dolly OS against the new libc
  (`work/libc-impl-scratch/cxx/build.sh`, all 76 units), link and run: `cpp-check.cpp`
  (`PROCESS-CXX23-OK`), `threads-cpp.cpp` (`std::thread`, conditions, mutexes, exceptions, TLS
  destructors), a module catching its own, an `int` and `std::out_of_range`, and `dso-threads`
  with its C++ module in a threaded host (`DSO-THREADS-OK`: thread-locals per thread, a catch in
  the module, an FFI closure, in threads started before the load), and the core's `dso-cpp-check`
  with `dso-cpp-library.cpp` (`cxx-run-2.log`). Three things
  linking and running found, beyond the design's one libc++ line: libc++abi defines
  `__cxa_thread_atexit` for Linux and Fuchsia only (a second line, `|| defined(__dolly__)`);
  built with threads, libunwind's `__wasm_lpad_context` is a real thread-local, and a module's
  typed catch works only when the process exports its thread wrapper `_ZTW19__wasm_lpad_context`,
  which dso@0 already looks for (`cxx/lpad-wrapper.c`, three lines; without it every typed catch
  in a module falls to `catch (...)`); `Unwind-wasm.c` wants `NDEBUG`. A host of modules exports
  the C++ runtime's names, as today's provider list does. Scripts: `work/libc-impl-scratch/llvm-host/` and
  `cxx/`, copied to `work/libc-evidence/impl/step10/`. An
  earlier try with the container's unpatched clang and `-D` macros passed the cases of that hour
  too (`session-dolly-triple.log`).
- The slice's done-point 5 held at the slice's end (nothing under `process/`, `kernel/`, `host/`,
  `programs/`, `scripts/build.sh` or `abi/` changed; `test:source` 477/477, `test:artifacts` 27/27,
  `test/core-browser.mjs` in Chromium and Firefox). Since then only `318b11636` touches the runtime
  (`page/process-supervisor.mjs`, `page/process-abi.mjs`, `host/dso/process.mjs`); after it
  `test:source` 477/477, `test:artifacts` 27/27 and `test/core-browser.mjs` in Chromium and
  Firefox pass (`core-browser-2.log`).

Found on the way: today's libc traps (memory out of bounds) on `malloc(SIZE_MAX / 2)`, the new one
returns NULL; sigaction's int flags reach `rt_sigaction` sign-extended (SA_RESETHAND is bit 31);
clang hides every symbol by default on WebAssembly, so the libc is compiled with
`-fvisibility=default` as `cc` compiles programs; `execve` of `/proc/self/exe` fails on both
libcs; `fmaf` (upstream's, with `#pragma STDC FENV_ACCESS ON`, which Emscripten's copy leaves out)
is half an ulp off in four subnormal round-to-nearest cases; `strptime`, `strtold` and regex
back-references fail on upstream musl 1.2.6's own code, so DESIGN.md's expectation for
`strptime` does not hold; the `socket` test needs real UDP and TCP and passes with no refusal; a
module linked without `--max-memory` has a 16 GiB ceiling, which dso@0 refuses; LLVM's object
writer exports every `__attribute__((used))` symbol on Emscripten only, which the patch does not
extend to Dolly (what a program exports, `cc` names; the one such symbol in the core,
`__dolly_dso_allocate`, `cc` exports by name); the processor count is 4 on the new libc with or
without `-pthread`, on today's 4 with and 1 without; on wasm64 a variadic `int` fills 4 bytes of
an 8-byte slot and leaves the rest as the stack held, which musl's `syscall()`, reading each
argument as a `long`, takes in (libc-test's `syscall-sign-extend` passes or fails by it).

Left, in order:

- Step 6: `/etc/passwd` and `/etc/group` in the base image (step 11); until then `getpwuid` finds
  no user in v0.1.9's image, where today's libc made one up from `HOME`, and `getgrent` sets
  ENOENT. `process-lifecycle` checks the one user's home is `HOME`: the file must say the home
  every image sets, or the libc keep making the user up. musl's `getprotobyname` has its own
  table where today's said ENOSYS (kept).
- Step 7 is done (below). The public names only today's libcs have, measured against both of
  v0.1.9's: dlmalloc's extras (`mallinfo`, `mallopt`, `malloc_trim`, `pvalloc`, the
  `malloc_footprint` four, `independent_calloc`, `independent_comalloc`, `bulk_free`,
  `realloc_in_place`), `strlwr`, `strupr`, the `strto*_l` four, `dysize`, newlib's integer-only
  `vfiprintf`, `vsiprintf`, `vsniprintf`, and `sysctlbyname`. None is added: upstream musl has
  none, and a port finds them missing as on Alpine. `sysctlbyname` waits for step 12: Zig's C
  output references it on the Emscripten triple, which Zig keeps until
  `20261201-145926-arch-06-02`; it gets a refusal then if Zig's programs still link it.
- Step 9: CPython with an extension module. Its source is configured by `emconfigure` for the
  Emscripten host (`demos/python/prepare-cpython.sh`); on the new libc it is configured for Dolly,
  which is the python demo's part of step 12 rather than a check of the libc. Lua stood in as the
  real program that loads C modules. C++ modules wait for the C++ runtimes of step 10.
- Steps 10 to 13: the compiler (the patch above into `demos/llvm` and the LLVM images,
  `programs/compiler.cpp`, the C++ runtimes from LLVM's tree), the seed
  (`sources.list` and the generated headers in `prepare.sh` belong there), the catalog round and
  the compiler's fixed point. Step 11 also changes, with the libc, the core fixtures that state
  today's answers where the new libc's differ by design: `process-signals.c` (`sigtimedwait`),
  `dso-library.c` (the five lines above); the pty programs (`pty.json`) were not run, as no v0.1.9
  image declares pty@0 and has `cc`. Rust and Zig keep Emscripten's name in their own sources
  until `20261201-145926-arch-06-01` and `20261201-145926-arch-06-02`.

For the owner (DESIGN.md 4): the standard ABI instead of Emscripten's layouts; a Dolly OS as a
patch on LLVM; leaving out headers for Linux facilities Dolly lacks; Rust and Zig after the libc.

## Done when

No Emscripten archive or header is in the seed outside the kernel, `process/` is gone, every
image is built on the libc the seed's compiler built from `libc/`, libc-test passes at the
baseline or better with every failure explained, and the compiler reproduces itself on it.

## State, 2 December 2026, 08:05 JST: step 7's `omit.txt` (the owner's decision 4.3)

The owner answered all of DESIGN.md section 4 this morning (`tasks/20261201-211443-owner-decisions`
on main): the standard ABI (option A), the Dolly OS patch, `omit.txt`, Rust and Zig later.

- `libc/omit.txt`, which `libc/prepare.sh` copies beside musl's Makefile and
  `arch/dolly/arch.mak` filters out of the installed headers and the built sources: the 22
  headers today's sysroot does not ship (Emscripten's choice, measured against musl's
  `include/`) and the sources of 91 functions of Linux facilities whose system call is not in
  `syscalls.def` and that neither of today's two libcs defines (measured with `llvm-nm` against
  v0.1.9's process sysroot, `libc-ww.a` and `threads/libc-mt.a` with their adapters): inotify,
  fanotify, eventfd, timerfd, signalfd, AIO, mount, ptrace, personality, sendfile, splice,
  swap, reboot, modules, namespaces, capabilities, POSIX message queues, System V message queues
  and semaphores, POSIX timers, `wordexp` and `daemon` (they fork), `dl_iterate_phdr`, and more,
  each family with its reason in the file.
- Kept, though first omitted: `prctl` (pthread_setname_np calls it), `getauxval` (sysconf reads
  `__getauxval`; its header is left out), named semaphores (today's threaded libc defines
  `sem_open`). Kept because their system call is implemented: `fallocate`, `renameat2`,
  `prlimit`, `sysinfo`, `settimeofday`.
- Checked: `libc.a`'s symbols that nothing in it defines are the same set before and after
  (compiler runtime, linker, host modules' functions); no installed header includes a left-out
  one; `libc/interface.txt` loses those 91 names; the libc ABI digest does not change (only
  `bits/` counts).
- libc-test (`build/libc-test-omit2.txt`, Chromium): 98 of 146 and 198 of 199 as before; the
  four programs that built and failed with ENOSYS or at `fork` (`ipc_msg`, `ipc_sem`, `wordexp`,
  `daemon-failure`) do not build, as on today's libc. A first run with named semaphores left out
  lost `regression/sem_close-unmap` (97), which is how today's threaded libc was found to have
  them.

## State, 2 December 2026, 13:25 JST: steps 10 and 11 on `feature/libc-seed`

- **The pre-round builds `llvm-cc` at `21bca0e8b`** (the driver, the bootstrap, the pre-round
  form of `Dollyfile-llvm-cc`, `pin-seed-compiler.mjs` archiving the bootstrap beside the
  compiler). Its recipe pins of changed sources (`compiler.cpp`, `bootstrap.c`, llvm-build's
  `COPY` pin, which `8d9e63cec` left stale: 7 `test:source` failures, all that one message) are
  for `update-recipe-pins.mjs`. In the pre-round the new compiler is only checked for its macros
  and a unit with no headers: it cannot be compared with the seed's (another triple) and cannot
  link (that image has no Dolly libc). At that commit `build.sh` is still today's, and a runtime
  built there holds the new bootstrap, linked by emcc as today's (measured: it satisfies the
  contract); with no `/usr/src/libc` in that seed it goes on to the engine (`21bca0e8b` over
  `0004b68b3`, which would have stopped every root build). From round 1 it requires the source
  (`247e0df56`).
- `c54d8795c`: the seed's C runtime as source and one list (`libc/prepare.sh`'s `build.list`),
  which the bootstrap runs in Dolly and `libc/build-host.sh` on the host.
- Verified without images, the driver built natively against the patched host LLVM (paths moved
  under a scratch root, `work/libc-seed-scratch/native/`): the list builds libc, builtins and
  clients (1,457 runs); the session cases built by it, 64 of 64 beside v0.1.9
  (`seed-session-native-4.log`); libc++, libc++abi and libunwind from the pin's tree with
  `libc/libcxx-dolly.patch`: `cpp-check`, `threads-cpp`, `dso-cpp-check`, `dso-threads`, a
  module's typed catches (`seed-cxx-native-1.log`); the host tools' build, 64 of 64
  (`seed-session-host-1.log`).
- Found: a link that puts the program before `crt1.o` gives its first address-taken function
  table index 1, which is `SIG_IGN`: a signal handler there is ignored (the session's signal and
  alarm cases failed so). `cc` now links `crt1.o` first, as Clang does. musl's `stdio_impl.h` asks
  for protected visibility under `__PIC__`: the libc is compiled `-fno-pic`, as musl builds
  `libc.a`. libc++'s filesystem calls `copy_file_range` on musl, which `omit.txt` had left out:
  kept (ENOSYS, on which libc++ copies another way). Dolly's `cc` assembles no `.S`: the two
  port files are module assembly in C.

## State, 2 December 2026, 13:35 JST: the seed switch written, checked as far as no image

On `feature/libc-seed` after `21bca0e8b` (the pre-round) and `c54d8795c` (the list):

- `64c5c6e68`: `scripts/build.sh` compiles no `process/` and takes no Emscripten archive or
  header for programs; the seed is the compiler, the bootstrap, Clang's resource headers, the
  libc's installed headers and the modules' at `/usr/include`, the C runtime's source at
  `/usr/src/libc` and `libc.abi`, `libc.symbols` and the modules' exports in
  `/usr/lib/dolly/process`. `Dollyfile-system-build` writes `/etc/passwd`
  (`dolly::0:0::/home/dolly:/bin/slop`, today's synthesized user) and an empty `/etc/group`
  (today: no groups), builds libc++, libc++abi and libunwind from the LLVM pin's tree as measured
  on the host, and keeps musl's, compiler-rt's and mimalloc's notices instead of Emscripten's.
  Deleted: `process/`, `host/threads/{seed.sh,pthreads.c,pthreads-start.S}`,
  `scripts/prepare-process-sysroot.sh`, `scripts/prepare-compiler-rt.sh`,
  `config/process-libc-provider.symbols`, `config/libc-setjmp-dolly.patch`, the manifests'
  `seed` and `ccSysroot`. Docs: `docs/sources.md` (a section on the seed), AGENTS.md's interface
  layers and bootstrapping direction, architecture, process model, licences, `host/README.md`.
- `e061721e7`: `llvm-cc`'s round-1 form (the comparisons and links back, the macro check kept).
- `d6f1bb16f`: `process-signals.c` and `dso-library.c` state the new libc's answers (measured on
  1 December).
- `7207046c3`: `restamp-seed-compiler.mjs` restamps the bootstrap too.
- Checked: `npm run build:runtime` with a local seed archive (the pinned compiler and a bootstrap
  linked by the native driver, not committed, the pin restored after): the seed builds, 4,077
  files, 113 MB (`seed-build-runtime-1.log`; this tree's `dist/dolly.data` and `dolly.wasm` are
  that build's). `test:artifacts` 24 of 28 (`seed-test-artifacts-1.log`): the seed's tests pass
  (only the two executables, no archive or object, the headers the libc's and the modules',
  each seed module's client in `build.list`); three fail on the stale recipe pin and one reads
  `dist/`'s old `system-build` snapshot, which has no `libc.a` until the round. `test:source`
  460 of 479 (`seed-test-source-3.log`): every failure a stale recipe or document pin.
- The kernel plugin: its C (`programs/ghostty/display.c`) calls the kernel's libc only through
  `FILE` streams; `fstat`, `readv` and the other calls of the contract are Zig's code, with Zig's
  own Emscripten layouts, which match the kernel's libc. So it compiles against the headers
  programs do, with no contract change: the native driver links `display.c` in kernel-plugin
  mode with v0.1.9's `libghostty-vt.a` and the new builtins, and its contract check passes. Not
  loaded by a kernel. When step 12 moves Zig's `.emscripten` layouts to the new libc's, the
  plugin's Zig half would call the kernel's `fstat` with the new `struct stat`: the plugin's Zig
  needs the kernel's layouts, not the programs'.
- Also checked: a second `build:runtime` at 13:40, after a change to `prepare.sh`, gave the same
  runtime and image-input digests (`seed-build-runtime-2.log`), one checkout only. With the native
  driver, 93 of the 105 C sources of `test/fixtures/` and `programs/commands/` compile and link
  (the packaged clients installed as their packages install them); the other 12 need headers or
  libraries a package or the kernel tree holds (curl, zlib, `fs-record.h`) or are modules. The
  bootstrap's code run natively (its paths moved under the root) built the libc and linked the
  engine. `core` keeps `/etc/passwd` and `/etc/group` (`d24b91dea`): an image of packages holds
  only what they declare.
- libc-test on the libc `build-host.sh` built from the list (Dolly's triple, static code,
  `copy_file_range` kept, the `iprintf` family gone): 98 of 146 and 198 of 199, every program
  the status of last night's final run but the four `omit.txt` stopped building this morning
  (`seed-libc-test-1.txt`). The session cases built by the native driver pass in Firefox too, 64
  of 64 (`seed-session-native-firefox-1.log`), and so do the five C++ programs
  (`seed-cxx-native-firefox-1.log`).
- Not checked without images: the bootstrap and the driver running inside Dolly (the list's 1,457
  runs serially took 24 s natively; in Dolly unmeasured), `system-build`'s C++ make in Dolly,
  every image on the new seed, the core browser suite, the reproducibility of two checkouts.
  Zig's programs (core `zig`, `zig-build`, `ghostty-build`) target `wasm64-emscripten` with
  today's layouts and will meet the new libc in round 1 (step 12, task `arch-06-02`).

## State, 2 December 2026: step 12's design, and the owner on the Rust seed

Fable's design for Zig's and Rust's layouts on Dolly's libc is `work/libc-evidence/STEP12.md`:
seven blockers of round 1 measured (Z1-Z5 for Zig, in the core; R1, R2 for Rust), each but R2
with a fix measured on the host and in v0.1.9 sessions. R2, the Rust seed of the old libc, which
nothing inside the sandbox can replace before round 1: the owner (2 December) agreed to the
recommendation, a Rust seed cross-built once on the host with Dolly's own `cc` (as the first seed
was), recorded as a one-round bootstrap exception in `docs/sources.md` and `demos/rust/README.md`;
round 1 in two parts: tonight the core, C, C++ and Zig on the new libc, then the Rust half on the
cross-built seed.

## State, 2 December 2026, 16:43 JST: step 12, layouts

On `feature/libc-layouts`, from `integrate/seed-1` at `38f6c9f64`: STEP12.md's sections 2.1 to
2.4 and 2.7 (`work/libc-evidence/STEP12.md`), the `iprintf` item its section 4 left open, and two
things the checks found. Logs `work/libc-evidence/impl/step12-*`; scratch
`work/libc-seed-scratch/step12impl/`. Every check used the committed files: patches applied to
the pristine sources with `--fuzz=0`, recipe lines read out of the committed Dollyfiles.

- `79967bdbd` Zig (Z1-Z5): the design's `config/zig-0.17.0-dolly-native.patch`;
  `-D_PLATFORM_WASI_TYPES_H` out of `zig-build`, `zig-llvm-build` and `janis`; Ghostty's two
  return-address defines out; `compiler.cpp`'s plugin comment. Checked: Zig's declarations
  against the libc leave the design's residue and no `Stat`, `Sigaction`, `sigset_t`, `timeval`
  or `*_t` line (`step12-zig-probe.log`); upstream's stage 1 (wasm2c, native) emits `zig2.c` and
  `compiler_rt.c` with the design's SHA-256s and the recipe's three `cc` lines by the native
  driver build the design's `zig` byte for byte, and the same through the release Zig
  (`step12-zig-build.log`); that `zig`, which the design did not run, compiles `layouts.zig` and
  `compiler_rt.zig` in a v0.1.9 session to the host Zig's C, numbers aside
  (`step12-session-zig.log`, `step12-zig-host-emit.txt`); `zig-build`'s WAMR line builds the
  design's `zig1` (`step12-zig1-recipe-line.log`; with the macro, 67 errors), `zig-llvm-build`'s
  builds from its staged `wamr.tar`, and all 28 of janis's interpreter units compile with its
  `WAMRFLAGS` (27 fail with the macro, `step12-janis-*.log`); the plugin, from the recipe's
  Makefile without the defines, is the design's `libdisplay.so` byte for byte, 23 imports, the
  file v0.1.9's kernel ran with kitty graphics (`step12-ghostty-build.log`); uucode's generator
  is the design's, and Ghostty's other two, built as the Makefile builds them, write the native
  generators' files byte for byte in a v0.1.9 session (`step12-session-ghostty-tables-2.log`);
  `f128.zig` fails only the `c_longdouble` structure's assertion, by design
  (`step12-zig-f128.log`); a Zig and a C program print the same layouts in a v0.1.9 session
  (`step12-session-layouts.log`).
- `93bf92e25` Rust (R1): the design's `libc` patches; `toolchain/futex.c`, compiled by
  `rust-sdk` and added by `rust-linker.c` to every link; the two futex names and `__trap` out of
  the host's export list. Checked: both patches apply to the crates.io archives; the probe fails
  only `cpu_set_t`'s alignment and no function type, for 0.2.186 and 0.2.185
  (`step12-rust-probe.log`); the committed `rust-linker.c`, built for the host with a
  `dolly_spawn` that runs the native driver (`step12impl/rust/shim/`), links a program, a library
  linked as a procedural macro and a C host linked as `rustc` is (`step12-rust-build-2.log`), and
  in v0.1.9 sessions the program prints the design's lines and the host loads the library through
  dso@0 (`step12-session-rust-*.log`); the adapter compiles for Dolly by `rust-sdk`'s line.
  The host's `rustc` passes `--target=` to its linker only because the host's linker flavour
  differs from the target's (`rustc_codegen_ssa` `back/link.rs:3813`); `rustc` in Dolly does not.
- `8e6a4286e` rustix, found by compiling every staged crate whose Emscripten code names a type
  the patch changes, with std from source on the new `libc` patch (`step12-crates-check-*.log`):
  rustix's `major` and `minor` cast `dev_t` to Emscripten's 32 bits and fail to compile on the
  64-bit one, in the five versions the catalog locks (Cargo, fd, protox, rustc, Codex,
  PhotoCraft); nix 0.30.1 and 0.31.3, socket2 0.6.4 and filetime compile; on the old patch all
  compile. `config/patches/rustix.patch` (two lines) applies to all five and each compiles with
  it; each project's staging applies it (staging protox and fd checked, `step12-stage-rust-1.log`).
- `72b1b38bf` the adapter's `--wrap=dl*` and `toolchain/dlopen.c` go: Dolly's libc's `dlopen`
  family is dso@0's client. A C host linked by the adapter without them, and one by the native
  driver, load the Rust library in a v0.1.9 session (`step12-session-rust-host2.log`,
  `-nowrap.log`).
- `78aa22edc` Mojo: `_c_stat` is musl's 128-byte `struct stat`; the patch applies to the pinned
  modular. Not compiled (no Mojo on the host).
- `bbeb3be56` Zig with LLVM, the `iprintf` item: LLVM gives Emscripten's triple the rewrite of
  `printf`, `fprintf` and `sprintf` to the `iprintf` and `__small_printf` families and lowers a
  return address to `emscripten_return_address`; Dolly's libc has neither. Fixed in the demo's
  Zig patch, not the libc (its `emscripten-triple.c` went at step 10 by design, and its public
  names are the owner's list) nor the recipes (they cannot reach the C Ghostty's `build.zig`
  compiles): `codegen/llvm.zig` gives every function on the target `no-builtin-printf`,
  `-fprintf`, `-sprintf`; `Compilation.zig` passes Clang the three `-fno-builtin-` flags;
  `target.zig` makes `@returnAddress()` 0 there, as in Zig's release builds. Measured with the
  host Zig 0.17.0's LLVM 22 (`step12-llvm-names.log`): all six names from Zig code in every
  release mode and from C, the call in Debug; none with the flags, nor from Zig's IR with the
  attributes. The compiler with the hunks passes the host Zig's analysis for its target, and a
  planted error in each hunk fails it (`step12-zig-llvm-check.log`). Not built: Zig with LLVM.
- `test:source`: 461 of 480 at `72b1b38bf`; all 19 failures are stale pins
  (`Dollyfile-ghostty-build`'s, 18, and `Dollyfile-dolly-docs:8`), for `update-recipe-pins.mjs`
  (`step12-test-source-2.log`).

Written, not checked, round 1's: `zig.tar`'s and the recipes' pins; Dolly's `cc` compiling
`zig2.c` inside Dolly; `ghostty-build` with Zig inside Dolly and the core browser suite on its
plugin; janis, zig-llvm, amy-gui, system-monitor and ghostty-gtk built; Mojo's `_c_stat`
compiled; part two: `rust-sdk`'s lines and the adapter inside Dolly, `rustc` loading a
procedural macro, and the crates no check here reached (only those whose Emscripten code names
a changed type were compiled; Codex's nix and socket2 need its own edits to compile at all).

Notes for R2, the Rust seed cross-built on the host (not started; read from `6a610431`, the last
commit with the first seed's scripts, and today's recipes):

- The order stays `build-rust-toolchain.sh`'s: `toolchain/prepare.sh` (in the tree today), the
  target JSON with `panic-strategy` `abort` for the seed, `build-llvm.sh`, `build.sh`
  (`cargo rustc -p rustc-main --features llvm -- -Zno-link --emit=obj -Ccodegen-units=1`),
  `build-sdk.sh` (std, panic_abort and proc_macro from source, `-C relocation-model=pic -C
  embed-bitcode=yes`, no debug assertions), `package.py`, `build-cargo.sh`, `link.sh`; with
  `env.sh`'s compiler identity, which today's `env.sh` still has.
- Where the scripts name Emscripten, and what takes its place: `cc.sh` and `cxx.sh` (emcc and em++
  in the container, `-m64 -fPIC -matomics -mbulk-memory`, C++ with `-fwasm-exceptions
  -sSUPPORT_LONGJMP=wasm -sWASM_LEGACY_EXCEPTIONS=0`) become the native driver
  (`work/libc-seed-scratch/arch05/compiler --dolly-toolchain-mode=c`, and `c++`) with `-fPIC`,
  the target's flags being its defaults; `ar.sh` the host LLVM's `llvm-ar`; `build-llvm.sh`'s
  `emcmake` (threads off) CMake with the native driver and `rust-llvm`'s own `Dolly.cmake`
  (threads on, `-pthread -fPIC`, the same host and target triples), with the native
  `llvm-tblgen` and `llvm-config-host` as before; `link.sh`'s `wasm-ld` over the process
  sysroot, the container's C++ runtime, `--wrap=dl*` (gone, `72b1b38bf`) and `dolly-abi.mjs
  stamp-process` one link through the adapter, as `rust-build` links `rustc` inside Dolly
  (`cargo rustc ... -C link-arg=-rdynamic -C link-arg=-Wl,--initial-memory=33554432`,
  `Dollyfile-rust-build:53`). `rust-linker.c` built for the host with a `dolly_spawn` that runs
  the native driver is `work/libc-seed-scratch/step12impl/rust/sdk/bin/dolly-rust-link` (source
  `shim/`): it linked today's program, library and C host, the driver adding the new libc,
  libc++, the dso client and the stamp. The host's `rustc` gives its linker
  `--target=wasm64-unknown-emscripten`, which the shim drops.
- Cargo: `build-cargo.sh` made one relocatable object (`wasm-ld -r`) for the archive; the seed
  now carries `/usr/bin/cargo` linked (`pin-seed.mjs`), so it is linked on the host too, libgit2
  and SQLite by Cargo's build scripts (`CC_wasm64_emscripten_probe` the native driver,
  `CRATE_CC_NO_DEFAULTS=1`), zlib and libcurl for Dolly, which have no host build today,
  compiled by the native driver from their pins.
- The crates: `toolchain/prepare.sh` patches `libc` (both versions) and `jobserver` in
  `build/rustc-port`; the compiler's `rustix` 1.1.2 needs `config/patches/rustix.patch` there
  too (`prepare-rustc-sources.py` applies it for `rust-build`), and Cargo's 1.1.4 as
  `prepare-rust-sources.py` does.
- The archive: `pin-seed.mjs`'s layout (`/opt/rust-sdk` less what `rust-sdk` makes, and
  `/usr/bin/cargo`), pinned by `scripts/seed-archive.mjs` as `DOLLY_RUST_SEED`. The bootstrap
  exception goes in `docs/sources.md` and `demos/rust/README.md`, whose "built with the kernel,
  outside" about the libc is already out of date.
- Disk: the design names several GB for `rust-llvm` on the host; `/home` had 23 GB free today.

## State, 2-3 December 2026, 17:55 JST: R2, the Rust seed

On `feature/rust-seed`, from `integrate/seed-1` at `7252e59d0`. Logs
`work/libc-evidence/impl/r2-*`; scratch `work/libc-seed-scratch/r2/`; the build's trees in
`work/capture/build/rustc-port/`.

The seed: `DOLLY_RUST_SEED` `a0b7b998…` (`ac68450a4`), in the root `.cache` (`work/capture/.cache`
links it). It has the last seed's file list (rustc-real, 25 libraries, `target.json`, the
target, licences, `src/libc`, `/usr/bin/cargo`); the one difference among the named files is the
target's `panic-strategy`, `abort` as the first seed's (rust-build builds its unwinding library
itself). `rustc-real` (146 MB, rustc and rustdoc) and `cargo` (32 MB) carry the libc's stamp
`d5a7182f…` and satisfy the process contract (two imports); `seed-archive.mjs stage` takes the
archive (`r2-check-archive.log`).

`demos/rust/build-rust-toolchain.sh` makes it: run whole from the steps' first outputs
(`HOST_LLVM` set, sources prepared), it took 17 minutes beside the round and gave the same
archive byte for byte as the steps run one by one before (`r2-full.log`). Its steps:

- `toolchain/native-cc.sh` (`ff6aa8ada`): Dolly's `cc` for the host, `programs/compiler.cpp`
  against step 12's host LLVM (`HOST_LLVM`; the script builds that LLVM when it is unset, a path
  not run), its root's libc from `build.list` and the C++ runtimes from `Dollyfile-system-build`'s
  FILE blocks. Its `libc.a`, `libc++.a`, `libunwind.a`, builtins, `crt1.o`, `threads.o` and dso
  client are byte for byte step 12's `arch05/root` (`r2-native-cc.log`); `libc++abi.a` differs
  by a source path (`cxa_demangle.cpp`'s), `libmimalloc.a` by `__TIME__`: the libc's mimalloc
  names the time it was compiled at, so the script sets `SOURCE_DATE_EPOCH=0`.
- `toolchain/prepare.sh`, `prepare-rustc-sources.py`, `prepare-rust-sources.py cargo`, as for
  the images (`r2-prepare.log`, `r2-rustc-sources.log`, `r2-cargo-sources.log`).
- `toolchain/build-sdk.sh` (`c05188ed9`, `f46f50d50`): the target, `rust-linker.c` for the host
  (`toolchain/host-spawn.c` runs the native driver), std, panic_abort, proc_macro and test with
  rust-build's Cargo configuration (`r2-sdk.log`). Of the 1,094 names the libraries leave
  undefined, only the allocator shim's five and the linker's five are defined nowhere among
  them, the futex object and the sysroot (`r2-std-undefined.log`).
- `toolchain/build-llvm.sh` (`41467434e`): `rust-llvm.tar.gz` with `llvm-host-triple.patch`,
  `Dollyfile-rust-llvm`'s `Dolly.cmake` and components, by the native driver (CMake's system
  `Dolly`; Make, since with Ninja LLVM adds colour options the driver refuses); tablegen and
  `llvm-config` for the host. 64 libraries in about 10 minutes, 143 MB; `llvm-config` lists each
  library of rustc_llvm's components (`r2-llvm.log`).
- `toolchain/build.sh` (`f46f50d50`): `rustc-main` as rust-build's `compiler.slop` (1 min 44 s),
  then rust-build's driver of rustc and rustdoc (21 s), which here also searches the host's
  procedural macros of rustc's crates (`r2-rustc.log`).
- `toolchain/build-cargo.sh` (`ac68450a4`): Cargo from the cargo image's sources, libgit2 and
  SQLite by their crates with the native driver, zlib and libcurl as their recipes build them
  from staging's sources (1 min 12 s, `r2-cargo.log`).
- `toolchain/package.sh`: licences, `src/libc`, `pin-seed.mjs DIRECTORY` (`r2-package.log`).

Measured with the seed:

- The host's Rust built against its library step 12's `hello` and library and rust-build's
  check macro as a procedural-macro library (`r2-tests-build.log`, `r2/build-tests.sh`); each
  carries the stamp, the programs the contract's two imports, the libraries no Emscripten
  import. In a v0.1.9 `rust-tools` session (`r2-session-tests.log`) `hello` prints step 12's lines
  up to its panic, which aborts (status 134), and C hosts linked as rustc is load the library
  (`five 5`, `missing -1`) and the macro (its `__rustc_proc_macro_decls_…__` found).
- The seed's `rustc-real` in the same session (`r2-session-rustc*.log`): `--version --verbose`
  (LLVM 22.1.8), `rustdoc --version` by its link name, and a `no_std` library using the macro
  (`twice::twice!(21)`) compiled to an rlib, `-Z unpretty=expanded` showing `(21) + (21)`: the
  macro loaded into the seed's rustc through dso@0 and ran. v0.1.9's dso@0 compares no libc
  stamps; the round's does, and both files have the same.
- The seed's `cargo` there (`r2-session-cargo.log`, the archive unpacked with `rustc.sh` as
  rust-sdk installs it): `--version --verbose` (`cargo 1.98.1 (797e8a9bc 2026-08-05)`, libgit2
  vendored, libcurl Dolly Fetch), `cargo new --lib`, and `cargo check --offline` of that crate
  through the seed's rustc and library.

Not run: rust-build; the round's `cc` linking against the seed's library; the stamp check of
the round's dso@0; a Cargo build that links (v0.1.9 has no `cc` of the new libc). The trees
the steps leave (`seed`, `native`, `rust-llvm`) are removed; the prepared sources stay.

For round 1's Rust half: `.cache/dolly-rust-seed-a0b7b998….tar.gz` must be in the round tree's
`.cache` (a link to the root's), or staging fetches the pinned URL, which no release carries;
staging rust-sdk changes `Dollyfile-rust-sdk`'s `SOURCE` row to the archive's SHA-256, which
`update-recipe-pins.mjs --sources` writes. The session checks above can run on the round's
runtime once an image with `upload@0`, `dso@0` and `threads@0` is built (in the first half:
`python-data`), with `LIBC_ORIGIN` and `LIBC_ROUTE` naming it, for example
`node work/libc-seed-scratch/r2/session.mjs work/libc-seed-scratch/r2/rustc.tar.gz 'cp twice.so twice.wasm && env RUSTC_BOOTSTRAP=1 ./rustc-real --sysroot sdk --target sdk/wasm64-emscripten-probe.json -Z unstable-options --edition 2024 --crate-type lib --extern twice=twice.wasm -Z unpretty=expanded uses-twice.rs'`:
that one passes the round's dso@0 stamp check.

Seen on the way, not for this task: `build.list` compiles mimalloc's `options.c`, which names
`__DATE__` and `__TIME__`; on the host the driver took them from the clock until
`SOURCE_DATE_EPOCH` was set. In Dolly too: the `libmimalloc.a` in round 1's
`dolly-system-build-system.snapshot` (`work/night-1201/dist`, read 17:55) holds `Dec  2 2026`
and `08:12:15` (`r2/snapshot-strings.mjs`), so each build of the libc, and every threaded
program, differs by the time it was built; `96d9d2827` fixed this for the Emscripten seed by
setting `SOURCE_DATE_EPOCH`, which the bootstrap does not.

## State, 2-3 December 2026, 22:05 JST: round 1, CPython's spin

On `fix/python-spin`, from `round/seed-1` at `2f839d2d0`. Logs `work/libc-evidence/impl/py-*`;
scratch `work/libc-seed-scratch/py/`. Sessions ran on round 1's runtime and images
(`work/night-1201/dist`, read through links in `py/serve/`, served by `py/serve.mjs` on 9081):
`cmake-build` (cc, make, threads@0, http@0) and `libc-test` (cc, make, threads@0, dso@0);
`py/run.mjs` drives them.

The cause: musl's `pthread_getattr_np` on the main thread. musl finds the main thread's stack by
growing a page mapping below it with `mremap` until the call fails with other than `ENOMEM`;
Dolly's `mremap` always fails with `ENOMEM` (`src/dolly/mmap.c`: a mapping neither moves nor
grows), so the loop does not end. CPython 3.14 calls it as it starts: `Python/ceval.c`,
`hardware_stack_limits`, under `HAVE_PTHREAD_GETATTR_NP` and `!defined(__linux__)`. On v0.1.9
the call was Emscripten's libc's, which returned (the same step took about a second).

Evidence:

- A program calling `pthread_getattr_np(pthread_self())` on a created thread and then on the
  main thread, built by the round's `cc -pthread`: the thread's returns at once; the main
  thread's had not returned after 5 s, when a watchdog thread ended the program
  (`py-getattr-1.log`, `py-getattr-2.log`).
- CPython built in a `cmake-build` session as the python recipe builds it (`py/build-python.sh`,
  `py/cpython.mjs`, `py-cpython-2.log`): the recipe's `-O0` outliers, then its `make` with the
  same variables, `-j4`, from the round's `cpython.tar.gz` with the recipe's Dolly sources, less
  `_ctypes`, `_sqlite3`, `_bz2` and `_lzma` (taken out of `MODOBJS`, `LOCALMODLIBS` and
  `Modules/config.c`: the image has no libffi, SQLite, bzip2 or xz). `./Programs/_freeze_module
  getpath ./Modules/getpath.py ...` on the round's libc ran until `timeout 40` ended it (124).
  A Chrome trace with V8's sampling profiler over those 40 s (`py-freeze-profile.txt`): of the
  program's Worker's 251,013 samples, 48.8 % in `pthread_getattr_np`, 48.7 % in `__mremap` and
  2.5 % in `_Py_InitializeRecursionLimits` (where `hardware_stack_limits` is inlined), under
  `_PyThreadState_Attach`, `_PyEval_InitGIL`, `init_interp_create_gil`, `pyinit_config`,
  `Py_InitializeFromConfig`, `main`.

The fix (`91f3a444e`): `libc/musl/src/thread/dolly/pthread_getattr_np.c` replaces musl's. A
created thread's stack is the one `pthread_create` gave it, as before; the main thread's runs
from the linker's `__stack_low` to `__stack_high` (8 MiB, cc's `-z stack-size`). Checked by
compiling the port's file with the native compiler (`arch05/compiler`, the port's flags with
`-Wall -Werror`) and linking it ahead of the round's `libc.a` (`LIBS`); musl's `make -n` over
the port compiles it in place of `src/thread/pthread_getattr_np.c`, so `prepare.sh`'s
`build.list` takes it:

- the test program reports stack `0x11a50` + 8,388,608 holding main's frame (`py-getattr-2.log`);
- `libc/test/cases/threads.c`, which now checks that the reported stack holds the caller's frame
  on the main thread and on each worker, hangs without the fix (`timeout`'s 124) and passes with
  it (`py-threads-case-1.log`);
- `_freeze_module` relinked with it froze `getpath` at once (46,422 bytes of `getpath.h`), and
  the recipe's `make ... python` then ran every freeze of the build, made `libpython3.14.a` and
  linked `python` (`py-cpython-2.log`); `python` did not run there: linked `-rdynamic`, it
  records dso@0, which `cmake-build` does not give;
- in `libc-test` (`py/python-start.mjs`, `py-python-start-*.log`), which has no http@0, the same
  build without `_dolly_http` (which records it), installed as the recipe installs it
  (`/usr/lib/python3.14`, `/usr/bin/python`): `python --version` prints `Python 3.14.7`; the
  interpreter initializes and stops in `site` at `import _dolly_http`, the module left out
  (`-3.log`); with `-S`: `sys.platform` `dolly`, a thread started and joined, `os.listdir`, and
  the recipe's `python -m sysconfig --generate-posix-vars` writes
  `_sysconfigdata__dolly_dolly_0_wasm64.py` (`-4.log`).

Found on the way, fixed (`2dd4f3236`): sessions of round 1's images often end at once, "Dolly
process 100 failed: unreachable" in `strings_size` (22 of the 33 page loads in the `py-*` logs;
`run.mjs` loads the page again until the shell is up). `src/dolly/start.c` read the argument and
environment sizes and strings with the raw import; the kernel fails each call of a running
process with EINTR while a signal is pending, until the process takes it through the gate
(`dolly_process_call`, INTERRUPT_POLL); a terminal's resize sends SIGWINCH to every process
holding the terminal, and the session's first process holds it from its start. `start.c` now
calls through the gate. A parent that sends SIGWINCH to its child from `posix_spawn` until
`waitpid` reaps it lost 100 of 100 children with the round's `start.o` and none with the fixed
one linked ahead (`py-startsignal-3.log`). That the sessions' signal is the resize's SIGWINCH is
inferred from the kernel (`dolly_pty_resize` raises it to every holder of the terminal, and
`strings_size` fails only on a call that does not return its size), not observed. Browser tests
that open sessions of this libc's images would fail the same way.

Seen in both builds, v0.1.9's `python-data-build` on 9045 and the session's
(`py-v019-python.log`, `py-python-start-4.log`), so not this libc's: `repr` of a list nested
200,000 deep ends the process with the browser's "Maximum call stack size exceeded" instead of a
RecursionError (CPython's C recursion limit counts the 8 MiB stack in memory; the browser's own
stack is smaller), and `time.thread_time()` raises `OSError` EINVAL (`timemodule.c` reads
`CLOCK_THREAD_CPUTIME_ID`, which `src/dolly/time.c` refuses).

Configure's answers in `pyconfig.h` (the round's `dist/static/python/cpython.tar.gz`) that are
not Dolly's libc's. None causes the spin; none is changed here, since checking a change needs
`prepare-cpython.sh`, which runs git in `.cache`:

- `HAVE_ALIGNED_REQUIRED 1`: configure's default when cross compiling (its run test cannot
  run); WebAssembly loads unaligned words. It makes `Include/pyhash.h` hash `str` and `bytes`
  with FNV instead of SipHash-1-3 (`sys.hash_info.algorithm` is `fnv` in both builds above).
  `ac_cv_aligned_required=no` would state it.
- `ALIGNOF_MAX_ALIGN_T 8`: Dolly's is 16 (long double's alignment; `py/sizes.c`'s static
  assertions compile with the native compiler, as do pyconfig's other sizes). Read only by
  `_testlimitedcapi`, which is not built.
- `HAVE_BROKEN_SEM_GETVALUE 1`: configure's cross-compiling default; musl's `sem_getvalue`
  works. Read only by `_multiprocessing`, not built (`n/a`).
- `host_prefix=/` and `host_exec_prefix=/` (the Makefile's; configure's Emscripten case, where
  the files are at `/`), compiled into `Modules/getpath.o` as `PREFIX` and `EXEC_PREFIX`. Dolly's
  python lives in `/usr`: getpath finds it by its landmarks from `/usr/bin/python`, and falls
  back to `/lib/python3.14` only where that search fails (a `python` run from the build tree
  before the install did, `py-python-start-2.log`). configure keeps a `host_prefix` it is given;
  outside Emscripten it takes `${prefix}`.
- `HAVE_UUID_UUID_H 1`: Emscripten's sysroot has `<uuid/uuid.h>`, Dolly's libc not. `_uuid` is
  `missing`, not built.
- Functions in Dolly's libc (`libc/interface.txt`) that configure found missing and
  `config.site-dolly` does not state: `copy_file_range`, `futimes`, `lutimes`, `getgrouplist`,
  `initgroups`, `getspent`, `getspnam`, `getrandom`, `pthread_getname_np`,
  `pthread_setname_np`, `sched_setaffinity`, `sched_setparam`, `sched_setscheduler`,
  `sched_get_priority_max`, `sched_rr_get_interval`, `sem_open`, `sem_timedwait`,
  `sem_getvalue`, `sem_unlink`, `sigrelse`, `tzname`. CPython takes its fallbacks (no
  `os.getrandom`, no `os.sched_*`, no POSIX semaphores, its locks on mutex and condition).

Not done: the python image itself (it needs the libc built in Dolly: `npm run build:runtime`
puts `libc/prepare.sh`'s tree in `dolly.data`, which the image build ID covers, and
system-build compiles it); CPython's modules that need libffi, SQLite, bzip2 or xz; the deep
`repr` with the RecursionError it should give (see above).

## State, 2-3 December 2026, 23:45 JST: vfork

On `feature/vfork` from `sweep/libc-recipes` (`333b54872`), in `work/capture`; the design is
Fable's, `work/libc-evidence/VFORK.md`. Logs `work/libc-evidence/impl/vfork-*`; scratch (the
session runner, the scratch image's recipe, the payload) `work/libc-seed-scratch/vfork/impl/`.

Done, each committed after its check:

- `88ee0ad5d`: `vfork()` as VFORK.md sections 1 to 3: `<unistd.h>`'s macro over `setjmp`
  (`libc/setjmp.patch`, its second hunk), `src/process/dolly/vfork.c`, the hooks in `src/dolly/`
  and `openpty.c`, the signal shadow in `gate.c`; `DOLLY_PROCESS_SPAWN_EXITED` (72) in
  `include/dolly/process.h` and `kernel/process-kernel.c` (`spawn_exited_packet`), no change in
  `page/` but the generated constants; `docs/process-model.md`; `libc/interface.txt` gains
  `__dolly_vfork` and `__dolly_vfork_enter`. `fork()` stays ENOSYS, and so do a vfork in the
  child, in a process with more than one thread, and the function `vfork` (an address taken).
  Where the code departs from VFORK.md, for what implementing found:
  - `exit()` in the child is `_exit()` (`src/exit/dolly/exit.c`, musl's with one line): musl's
    `exit` takes a lock holding the thread's id, which the parent's own `exit` would later find
    held by itself and trap on (neatvi and dte `exit` after a failed exec); the atexit
    functions, destructors and stdio buffers are the parent's.
  - A wait with a mask in the child (`ppoll`, `pselect`, `sigsuspend`) sets the shadow's mask:
    those restore through `__dolly_signal_mask`, which in the child is the shadow's, and would
    have left the parent's real mask at the wait's.
  - `FIOCLEX`/`FIONCLEX` go through `fcntl(F_SETFD)`: one hook. `dup2` onto a copy libc keeps
    is EBUSY, as the design's table says. A descriptor the child makes is noted before an
    error path of `openat` or `pipe2` closes it.
- `4b5ea2067`: the recipes, each fork child read: sbase's `tar` (`-Dfork=vfork`, upstream's
  `tar.c`; `sbase-tar-spawn.patch` gone; as upstream, tar no longer waits for its filter),
  neatvi (`cmd.c`, `lsp.c`), dte (`fork-exec.c`; its `LINES` and `COLUMNS` land in the
  editor's environment). Not QuickJS: `js_os_exec`'s child sets the local `file`, which the
  parent frees after the child. Toybox's package (grep and sed, no program started) and Emacs
  (its pty path needs `HAVE_PTYS`, off in the port) are unchanged.
- `cc8f2b7b9`: every recipe repinned (`process.h` is system-build's SOURCE).
- `4ba2b5d53`: `tasks/20261202-232116-setjmp-cxx-destructor`, the C++ finding, measured again.
- `ce66491dc`: this section, and the operation's raw check in the lifecycle fixture.

Evidence:

- `libc/build-host.sh`: the port with `-Werror`, the interface (`vfork-libc-1.log` to `-3`).
- v0.1.9's session on 9045, `node libc/test/session.mjs` with every case
  (`vfork-session-12.log`; `-1` for vfork and threads alone): every case passes on both libcs,
  `threads.c`'s refusal among them, and so do the process checks after them; `vfork.c`'s exec
  paths pass and its 13 checks of children that exit without exec fail, that kernel having no
  `SPAWN_EXITED`.
- This tree's runtime and a scratch image (its recipe in `impl/scratch-demo/`, never
  committed: system-build with `console@0` and `threads@0`; `display@0` needs the Ghostty
  library, whose closure is the Zig build), driven through `console@0` (`run2.mjs`): built by the
  seed's `cc` against the libc its bootstrap built, `vfork.c` passes every check at `-O2` and
  `-O0` (the exits without exec, `waitpid(-1)`, `waitid`, SIGCHLD once, an ignored SIGCHLD
  leaving no child, EAGAIN at the process limit among them), and so do `processes`,
  `signals`, `descriptors`, `files`, `directories`, `identity`, `stdio`, `refusals`
  (`vfork-session-6.log`). The recipes' programs, built there with their recipes' flags, in
  Chrome and Firefox (`vfork-session-7.log`, `-8`): `tar -czf`, `-tzf`, `-xzf` through a
  filter on PATH, and a filter that is not there (the child says so and `_exit`s; tar ends by
  SIGPIPE, as upstream); neatvi's `r !echo`, a `%!` filter, and `r !` before `/bin/sh` exists
  (the child's `exit(1)`, then the editor leaves with 0); dte's `pipe-from` of `echo` and of a
  program that is not there.
- Autoconf's own `AC_FUNC_FORK` program, as make-4.4.1's pinned `configure` writes it (its
  default includes, `-g -O2`), built and run in that session: exit 0, configure's "checking
  for working vfork... yes" (`vfork-session-11.log`).
- `test/fixtures/process-lifecycle.c` checks the operation raw, where the kernel's others are
  checked (an exit signal its status does not carry is EINVAL; an ended child is waited for
  with its status). There, as `console@0` starts it, the fixture stops earlier, at its
  `dolly_spawn` (EPERM to a program outside the shell's tree); the same lines alone pass
  (`vfork-session-13.log`). The fixture's own run is `test/process-browser.mjs`'s, on the
  round's `system`.
- Toybox's own vfork path (`XVFORK()`, `xpopen_setup`), as far as checked: upstream 0.8.15's
  `xargs`, `find`, `time` and `timeout`, its headers generated as `prepare-toybox.sh` does with
  those four added to the configuration, built in that session (a check, not a recipe change;
  `vfork-session-9.log`, Chrome). `xargs`, `xargs -n1`, `find -exec ... ;` and `+` and `time`
  run their programs. For a program that is not there the child sets `toys.exitval` to 127 in
  memory the parent shares, so `find` exits 127, as on a NOMMU system. `timeout` starts its
  program and then traps when SIGCHLD arrives: its handler takes two arguments and is
  installed with `SA_SIGINFO`, which the gate calls with three (a WebAssembly signature
  mismatch in toybox's C, not vfork's); it would then read the child's status from the
  `siginfo`, which the gate does not fill (VFORK.md section 4).

The runtime was built with the seed's compiler restamped for the new contract into scratch
(`restamp.mjs`, `build-runtime.sh`: `scripts/build.sh` with the seed's path replaced), since
`scripts/restamp-seed-compiler.mjs` writes `.cache` and the pin; nothing of that is
committed. The round does it as `docs/sources.md` says, rebuilds the Rust seed (`process.h`),
and every image. Until a release has `SPAWN_EXITED`, `node libc/test/session.mjs` on its
default route reports the vfork case failed (its exits without exec).

Not done, or not emulated (VFORK.md): `raise` in the child pends for the parent; a parent's
descriptor that had `DOLLY_PROCESS_FD_KEEP_LOCKS` comes back without it; the child's
`getpid` is the parent's. Seen on the way, not changed: sbase's `libutil/human.c` warns that
`%ju` wants `unsigned long long` for a `uintmax_t` that is `unsigned long`: clang's
`intmax_t` for the target and musl's differ in spelling (both 64 bits).

The idea, not tonight: toybox's `xargs`, `find`, `time` and `timeout` start programs by
`XVFORK()` (NOMMU), which now works unchanged (above); they could replace the core's own
`programs/commands/xargs.c`, `find.c`, `time.c` and `timeout.c` (1,181 lines) once their
options are compared. Toybox's source and its generated headers would then be the core's,
which never depends on `demos/`: the move is the core's, not the toybox demo's.

## State, 3 December 2026, 13:00 JST: round 1 done and on main; round 2 prepared

Round 1 (`round/seed-1` in `work/night-1201`, merged into `main` as `c4217000b`): the whole
catalog on Dolly's own libc, built by the host-built seed (527eadfd, Rust 7f251486), but for two
closures. Lua's (`lua`, `nvim`, `dollyfile-studio`) needs `cc -rdynamic` to export
`libdolly-runtime.a` (68da682d7), which reaches images only with the next seed; CMake's libuv
`dso` check fails on the same. Blender's (`blender` and three flyovers) does not start
(task `blender-startup`). Lint, `test:source` and the browser suite pass in Chrome and Firefox,
but `npm` (it builds Lua) and the catalog check (the seven left out). The demo suite fails
Lua's, Neovim's, Blender's and CMake's `dso` for those reasons, and Janis's kill test, fixed for
round 2 (`console.log` now flushes: musl buffers a pipe whole).

What round 1 needed, by class (each fixed where it arises, the commits on `fix/round1-a` and
`fix/round1-b`):
- libc++ 24 no longer includes what upstream sources leaned on (`<algorithm>`, `<ctime>`,
  `<vector>`, `<cstdlib>`, `<charconv>`, `<iterator>`): oneTBB, GTK's CSS, Godot's xatlas,
  Blender, IceWM, Geany, Mojo, the deep hedger.
- `int64_t` is `long`, as musl's generic 64-bit ABI has it; the compiler's C types follow
  (`llvm-dolly-os.patch`), and OpenImageIO's and Mojo's hunks for Emscripten's spelling went.
- Emscripten-era answers: OCaml's `xlocale.h`, CPython's `ac_cv_aligned_required`, toybox's
  `syscall`, x86emu's slot type; the configure-outside class is `pkg-04`.
- Rust static libraries carry std's Emscripten futex names: SpiderMonkey and Ladybird link the
  shim; std itself waits through the libc for round 2 (task `rust-std-futex`).
- x86 SIMD headers for Box3D, Xonotic and Ladybird's Skia: the `wasm-sse` package.
- The libc: `pthread_getattr_np` of the main thread, and the crt's arguments through the gate.
- Tests: `openpty` succeeds everywhere, `cc` stamps `dolly.libc`, builds from the seed alone
  compile the C runtime first (deadlines; task `seed-runtime-once`), the npm list.

The compiler stage pinned the seeds round 1 built inside Dolly (`699eb52d7`): the compiler
95f059eb (llvm-cc), Rust 7129612f (rust-build), Go 08acfea7. Round 2, `round/seed-2` from
`main`: `feature/limits` (16 GiB memories, sizes past 4 GiB, one restamp), Rust's std over the
libc's futex, the bootstrap's runtime four compiles at once, the setjmp destructor fix in the
compiler, Blender's diagnostics, Janis's flush; `pkg-04` (configure inside) when its agent is done.
A pre-flight in `work/capture` at round 2's commit: `build:runtime` stopped at the seed's stamp,
one `restamp-seed-compiler.mjs` gave seed 86a98b5a for the new process and kernel-plugin
contracts, and the runtime built; `default` and `system` build on it (result below).

## State, 3 December 2026, 16:45 JST: round 2, images pass 1

Round 2 (`round/seed-2` in `work/night-1201`, `round-seed2.sh`) runs on the seeds round 1
built. It stopped twice before its images: the Go and Rust seeds carry the contract stamp too
(`c65f6d291` restamps them; a contract change needs all three), and `sbase-tar-wait.patch` had no
upstream entry. Pass 1 packaged 142 images without a failure but `blender-deps`: with configure
inside Dolly CPython builds `_hmac` (Emscripten's configure left it out), whose HACL archive the
`python` package did not keep, so a program that embeds Python no longer links. The fix
(`2e43ca467` on `fix/round3-a`) changes `python`, on which 160 images build, so it goes in
round 3, which rebuilds them anyway; round 2 continues without Blender's closure
(`ROUND_EXCLUDE=blender-deps`), and its demo suite's Python embedding check fails for the same
reason. oneTBB's futex calls (`c33305de5`, task `blender-startup`) go in round 2.

## Plan, 3 December 2026, 18:10 JST: round 3 changes the seed's inputs for the last time

From the review of 3 December (`work/review-arch-06-2026-12-03.md`): every round so far changed
what the seed is built from, so none could show the fixed point. Round 3 takes everything that
needs a full rebuild anyway; round 4 changes nothing, and its seeds must be round 3's bytes. For
that, round 3 must not change the code the compiler generates: then the compiler round 2 built
and the one round 3 builds, both from round 3's sources, compile the same bytes. A change to
generated code (the variadic layout below) costs a further round, so it waits.

Rule for round 3: nothing goes in that the engine has not built. Each item's closure is built in
`work/capture` first (as Blender's was on 3 December); a change to the libc or the compiler is
built there as round 2's pre-flight was (`build:runtime`, then `default` and `system`, then the
closures of the recipes it touches).

In round 3 (`fix/round3-a` and the items' branches):
1. `python` keeps `libHacl_HMAC.a` (`2e43ca467`); Blender's closure back in the round, its
   diagnostic branch gone (`704dd9c4a`). Task `blender-startup` closes on its rows.
2. Rust's std waits through the libc only: the futex object and its rows go (task
   `rust-std-futex` step 2), on the Rust seed round 2's compiler stage pins.
3. make configured inside Dolly (`pkg-04`, option (a)): `system-build` compiles sbase's tools,
   awk and `chmod` with `cc` rows before make; `prepare-make.sh` goes.
4. `<unistd.h>`'s `syscall(...)` macro, llvm-libc's form (task `varargs-int-pointer`, measured
   18:05); oneTBB's patch goes.
5. What configuring inside found in the core (task `configure-core-gaps`):
   - `prctl` and `getauxval` leave the public interface (the libc keeps its own uses:
     `sysconf`'s `__getauxval`, the thread names' `prctl` call), as their headers already did, so a
     configure finds neither; zsh's and OCaml's stated answers go.
   - `cc -S` and `cc -print-search-dirs` (libffi's visibility check).
   - sbase `grep` matches past a NUL; CPython's float-word answer goes.
   - `futimens(AT_FDCWD, NULL)` fails with `EBADF`; setting times leaves the change time current.
   - `nanosleep`'s large arguments (gnulib's case first, to see which).
   - `cc -s` with `--dolly-cast-emulation`.
   Each with a case in `libc/test/cases/` or the toolchain's.
6. The setjmp destructor case in `libc/test/cases/` (the fix is in round 2's compiler).
7. vfork where a recipe's patch rewrites `fork` as `posix_spawn` and the child only sets up and
   execs: IceWM (20 lines, two places), Geany, Lean, the X server's `popen`; each kept only if
   the shorter patch passes its checks in `capture`.
8. The C runtime once a seed (task `seed-runtime-once`), if its design leaves the image inputs as
   they are (then it need not wait for a round); otherwise in round 3.

Not before the fixed point: `pkg-02` steps 3 to 5 (they change the seed's inputs again); an
eight-byte slot for every variadic argument (it changes generated code, and Rust's, Zig's and
Mojo's LLVMs lower their own calls; SQLite's cast stays meanwhile); Rust and Zig naming
Emscripten (`arch-06-01`, `-02`, owner decision 4).

Round 4: the catalog on round 3's seeds with no input changed. Done when its compiler stage's
seeds are the bytes round 3's compiler stage pinned, which is also arch-06's "the compiler
reproduces itself". Order: round 2 finishes its suites and compiler stage; round 3's items are
built in `capture` meanwhile; round 3; round 4.

## State, 3 December 2026, 19:24 JST: round 3's items, and its pre-flight

On `fix/round3-a` (the driver's tests on `fix/round4-a`):
- 1 (Python's HMAC archive, Blender's diagnostics): done.
- 3 make configured inside: `system-build` builds sbase's commands with sbase's Makefile and the
  POSIX make sbase carries (under `-Dfork=vfork`, its shell Slop), awk, `chmod` and `sh`, then
  runs make's `configure` and `build.sh` (`f5758b9fe`, `74dc836e4`, `2c522f93b`).
- 4 the `syscall` macro, oneTBB's patch gone; 5 the core gaps (task `configure-core-gaps`); 6 the
  setjmp case (`test/cases/cpp.json`, from round 3's compiler).
- 7 vfork: `wordexp` is back in the libc, its shell started by vfork (`f9f2d42f9`); IceWM's two
  children start by vfork and it takes libc's `wordexp` (patch 340 lines to 174, `f8d13e222`).
  Geany (GLib's spawn), Lean and the X server keep their `posix_spawn`: each process has threads,
  and the libc refuses vfork beside another thread.
- The driver's `-S`, `-print-search-dirs` and `-s` after cast emulation (`4ae1d38eb`) reach
  images in round 4: the seed carries the compiler the previous round built, the C runtime
  from the tree (`scripts/build.sh`). They do not change generated code.
- Open: 2 (Rust's futex shim, after round 2's compiler stage), 8 (`seed-runtime-once`).

Pre-flight in `work/capture` on a scratch merge of `round/seed-2` with `fix/round3-a` at
`f3e74eb19` (`preflight3.sh`): `build:runtime`, then `system-build`'s chain to `default` and
`system`, 31 images, built in 33 minutes (exit 0) after one fix (sbase's make's shell, which
`/bin/sh` is not yet). In Chromium on that `system`: `toolchain.json`'s steps pass (`syscall-ints`
in C and C++, `gnulib-checks`) but the three that compile `cpp-check.cpp`, which needs the
`libdolly-upload` headers the core test installs (not in that catalog); `cpp-browser.mjs` passes.
`wordexp` and IceWM's children were checked there too (their commits).

## State, 3 December 2026, 23:19 JST: round 2 done but its last suite; round 3 ready

Round 2 (`round/seed-2`, `work/night-1201`): pass 1 (`dolly-round-seed2c`, 14:50 to 21:56) built
324 of 330 images; Blender's closure (`blender-deps`, Python's HMAC archive, fixed in round 3)
and `donna` (task `donna-unbounded-sizes`, not a focus) failed. `fix/round2-a` merged
(`b7970e518`), the restart without those two closures (`dolly-round-seed2d`) kept every image,
and its compiler stage pinned round 3's seeds (`1aa489929`: compiler c0b82483, Rust 51d96625,
Go 79635968). Lint and `test:source` pass. `test:artifacts` failed on a snapshot past 2 GiB
(the test read it whole), CPython's prepared configuration (moot since configure runs inside),
and the six images left out; the browser suite on `gnu-config`'s coverage and the composed
dependency's 120 s in Firefox. Each test is fixed on `fix/round3-a`. The demo suite passes what
round 1's failed (Lua's `-rdynamic` reached Neovim, CMake and the studio's closure; Janis's
flush), and fails only Python's embedding (HMAC), Blender and Donna, at 52 of 81.

Round 3 (`round/seed-3` = `round/seed-2` + `fix/round3-a` + `port/gridcraft` +
`port/gridcraft-std`): the ctime fix in the kernel, libc-test's recipe (606 of 690, task
`libc-test`), the tests above. Pre-flight in `capture` at `953ecbffe` on round 2's seeds, which
no build had used: `build:runtime` without a restamp, `default`, `system` and `libc-test` built
(15 min), `toolchain.json`'s steps pass but `cpp-check`'s three (headers outside that catalog),
libc-test equal to `expected.txt`. Round 3 starts when round 2's demo suite ends (its LLVM,
Rust, Zig and OCaml tests check round 3's seeds), `ROUND_EXCLUDE=donna`, four builds at once.
Round 4 (`round-seed4.sh`) refuses a restamp and logs whether its seeds are round 3's bytes.

Round 2's demo suite ended at 00:04 (4 December): 77 of 81 pass, the seeds round 3 builds from
among them (`llvm`, `rust`'s three, `zig-llvm`), and `studio`, `cmake` and `neovim` with Lua's
`-rdynamic`. It fails Python's embedding, Blender and Donna (above) and OCaml's fixpoint, whose
session never installed `gnu-config`, which its recipe uses since configure runs inside
(`614425e0d`, a test change that waits for round 4). Round 3 started at 00:04
(`dolly-round-seed3a`, `round/seed-3` at `c698ecba8`).

## State, 4 December 2026, 06:17 JST: after the fixed point, four branches

Round 3's first pass (`dolly-round-seed3a`, to 06:19) built 331 of 332 images: zsh's link failed
in `wasm-opt --fpcast-emu`, since 4ae1d38eb dropped zsh's `LDFLAGS=` with the driver fix it waits
for, and round 3 builds with round 2's compiler. `fix/round3-b` (`7f96b203d`) restores it for
rounds 3 and 4, merged (`54bd300f6`) and restarted as `dolly-round-seed3b` at 06:22; its removal
waits on `fix/zsh-strip` for after the fixed point. Round 4 starts by itself when round 3's
compiler stage and suites end (`start-round4.sh`: `fix/round3-a`, `fix/round4-a` and GridCraft's
closed task, tests and tasks only). GridCraft passes its browser tests on round 3's images (task
`gridcraft`).

For after round 4, each verified in `capture` on round 3's inputs, in this order:
- `fix/dso-a`: the loader's JavaScript, no image (task `libc-test`: thread-locals in the loading
  thread, a reopened library, `dlopen(NULL)`'s scope and `main`).
- `fix/libc-gaps-a`: priority-inheritance mutexes in the libc's futex, and dso@0's contract
  comment (its digest changes, so every program that links the client rebuilds).
- `fix/dlopen-search`: libc's `dlopen` searches a name without a slash as musl's dynamic linker
  does, and `cc` keeps `-rpath` in a program (task `libc-test`).
- `fix/zsh-strip`: zsh's recipe without its `LDFLAGS=` workaround.

The libc halves need a round (round 5); the driver's `-rpath` reaches images in the round after
it, since a round builds with the compiler the previous one pinned. Round 5 changes the compiler,
so round 6 is the fixed point again, and it checks the run path (`fix/round6-a`: `dso-browser.mjs`
and `tls_get_new-dtv` with threads).

## State, 4 December 2026, 08:25 JST: round 3's suites, round 4 started

Round 3 (`round/seed-3`; images at `54bd300f6`, compiler stage `c5769e3c6`): 332 images (Donna
left out); lint, `test:source` and the browser suite pass; `test:artifacts` fails only on Donna's
absence; the demo suite passes 77 of 81 files (22 skipped: they need a GPU window). Its failures:
- `desktop-browser.mjs`, both browsers: Ladybird started a second time from IceWM opened no
  window. IceWM's patch (`f8d13e222`) made a program's start a vfork child, which still cleared
  IceWM's static `signalMask`; under vfork that is IceWM's own memory, so its main loop kept
  SIGCHLD blocked and reaped nothing. Ladybird's pid file then named a zombie, `kill(pid, 0)`
  answered, and the second start handed its URL to it. The libc's vfork is right (the same C
  reproduction behaves so on glibc). Fixed in IceWM's patch (`fix/ladybird-relaunch`, `6ee3cf2ea`),
  a demo recipe outside every seed's closure, so round 4 takes it.
- `desktop-fullscreen-browser.mjs`, Firefox only: it passed alone on round 3's images twice; the
  note shows for 4 s from fullscreen's start, which a slow repaint under the suite's load misses.
- Donna (left out) and OCaml's fixpoint (`614425e0d`, in round 4).

Round 4 started at 08:22 (`dolly-round-seed4a`, `round/seed-4` `fe7f61d1e`: `fix/round3-a`,
`fix/round4-a`, `port/gridcraft-std` and `fix/ladybird-relaunch` on round 3). The audit of this
morning (`work/audit-musl-2026-12-04/REPORT.md`) set the day's order: round 4 (the fixed point),
then `round/seed-4`, `fix/dso-a` (the loader's JavaScript) and `fix/tidy-a` (libc's interface
checked both ways in every round; three finished tasks closed) on main; round 5 overnight from
main with `fix/dlopen-search` (holding `fix/libc-gaps-a`), `fix/zsh-strip` and `fix/round5-a` (no
thread stack cap of the libc's own); round 6, the fixed point again, on 5 December.

## State, 4 December 2026, 10:26 JST: round 4 restarted; what still starts a program without vfork

Round 4 restarted at 09:22 as `dolly-round-seed4b`, from `1a14b9e47` (its seed stage's commit). At
09:20 a deletion through `work/growth/dist`, a symlink to `night-1201/dist`, removed the round's
whole `dist` (117 of its images). The image metadata and `build/verified-snapshots.json` went
with it, so the restart reuses nothing it cannot read. `work/disk.sh` now refuses a tree whose
`dist` or `build` resolves into another tree.

The audit (item 3.21) asked which patches still start a program without the libc's vfork. Ten
add `posix_spawn`. Each keeps it for a reason, and none waits on the libc:
- Zig's and Rust's own process code: `config/zig-0.17.0-dolly-native.patch`,
  `demos/ghostty-gtk/ghostty-dolly.patch` (Zig's `Command`), `demos/rust/toolchain/std.patch` and
  the two `libc-0.2.*.patch`. vfork is `<unistd.h>`'s macro over `setjmp`, and taking the function's
  address is refused, so only C and C++ can call it. Rust's std starts by `posix_spawn` upstream.
- `demos/zsh/zsh-dolly.patch`: zsh's forked child runs shell code (`entersubsh`, redirections in
  the shell's tables) that writes the shell's globals and heap. Under vfork those would be the
  parent's own.
- `demos/lean/lean-dolly.patch` and `demos/gtk-apps/geany-dolly.patch`: their processes have
  threads, and the libc refuses vfork in a process with more than one thread. So does the X server.
- `demos/python/cpython-dolly.patch`: subprocess runs through `_dolly_subprocess` (71 lines) and
  `_dolly_process.spawn`, not `_posixsubprocess`. Upstream's vfork path (`VFORK_USABLE`, Linux only
  upstream) would remove that adapter. However, a Python program with a thread could then start no
  program, since vfork is refused and `fork` is ENOSYS. This needs a design first: vfork in a
  threaded process, or `posix_spawn` as the fallback.
- `demos/chromium/gn-dolly.patch`: on `port/chromium` only.
Emacs and Mojo's stdlib name `posix_spawn` as their upstreams do.

## State, 9 December 2026

The libc shipped in v0.1.10: round 10o (`b08125a3f`) built the catalog on it with the compiler it
built, to a fixed point, and passed `libc-test-browser.mjs`. Left for the done-when: the new libc's
libc-test results against the 1 December baseline, each failure explained, recorded here. In
0.1.11.

## Closed, 9 December 2026

The libc shipped in v0.1.10: round 10o (`b08125a3f`) built the catalog on it to a fixed point and
passed `libc-test-browser.mjs` in both browsers, whose results must equal `expected.txt` (206.9 s
Chromium, 214.2 s Firefox, `work/night-1201/build/round/suites.log`). Against the 1 December baseline:
98 of 146 non-math (91) and 198 of 199 math (190), 108 with `-pthread` (102), no baseline pass lost
(above). Explaining each remaining failure was not done; dropped in the triage of 9 December.
