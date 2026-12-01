# The Emscripten musl adapter, a bootstrap by AGENTS.md, grows: 49 to 69 syscall entry points since v0.1.0

- STATUS: OPEN
- PRIORITY: 180
- TAGS: audit,libc,architecture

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
  ENOTSUP; `<dolly/runtime.h>`'s API as `libc/runtime.c`.
- Step 6 in part, `d00d226b1`: today's answers where musl's stock call would say ENOSYS (groups,
  chroot, extended attributes, mlock, times, clock_settime, this process's CPU clock id), and
  `ftw` replaced (musl calls the callback through the wrong type, which WebAssembly traps on).
- Step 8, `329055125`: threads over threads@0 (today's `pthreads.c` on musl's `struct pthread`,
  `src/thread/dolly/`), futex over atomic wait and notify, robust mutexes; without `-pthread`
  `pthread_create` refuses with ENOTSUP. One libc for both. `551fca1bd`: a threaded link's
  allocator is mimalloc 3.4.1 (pinned as `LIBC_MIMALLOC`, Dolly's primitives in
  `libc/mimalloc/prim.c`), by the measurement below; `sbrk` moves the break both allocators share.
- Step 7 in part, `f930fbacb`: `libc/interface.txt` (1,670 names), which the build checks; the
  libc compiled with default visibility, its internals hidden.
- Step 9 in part, `d709bd03e`: `dlopen`, `dlsym`, `dlclose` over dso@0's client or refused with
  ENOSYS, today's `dladdr`.

Measured:

- `libc/test/session.mjs`: fourteen cases (files, directories, descriptors, identity, memory,
  signals, stdio, time, processes, mappings, names, refusals, threads, loading) pass on the new
  libc and, built by v0.1.9's `cc`, on today's, in one session of `127.0.0.1:9045/v0.1.9/system/`,
  in Chromium (`session-7.log`; `loading` in `session-9a.log`) and, all but `loading`, in Firefox
  (`session-7-firefox.log`); target-identity passes on a
  five-byte file; pipes run between the two libcs; Ctrl+C ends a new-libc program with 130;
  `abort` ends by SIGABRT (134) after its handler, both ways.
- libc-test in Chromium, upstream flags: after step 4, 95 of 146 non-math (baseline 91) and 198
  of 199 math (190); after step 5, **98 and 198, and every program that passes on today's libc
  passes** (`results-new-libc-step5-chromium.txt`). With `-pthread` after step 8: **109 of 146
  (the baseline's `-pthread` run: 102)** and 198, again losing nothing
  (`results-new-libc-pthread-chromium.txt`). Every difference and remaining failure with its
  cause: `work/libc-evidence/libc-test/NEW-LIBC.md`. libc-test was not run in Firefox.
- Real programs built on the host against the new libc and run beside the release's: Slop from
  `programs/slop.c` gives the release's slop's output on a script of pipelines, substitutions,
  traps and sleeps, and Ctrl+C ends it with 130 (`slop-1.log`); `dollyfile` answers as the
  release's (`dollyfile-1.log`); 43 sbase tools built by sbase's own Makefile give the release's
  output on a script of 12 lines using all of them (`sbase-1.log`); Git 2.55.0 and zlib, built
  with the git image's flags and `-pthread`, give the release's Git's output (and commit hashes) on
  init, add, commit, diff, log, status, branch, checkout, cat-file, a local clone, gc, fsck,
  rev-list, grep and stash (`git-2.log`, with mimalloc). The scripts that ran them are in
  `work/libc-impl-scratch/` (not committed).
- The allocator under threads (`allocator-1.log`, 200,000 allocations a thread): one thread 13 to
  15 ms on the new libc's dlmalloc, 10 to 12 on today's mimalloc; four threads **206 to 216 ms
  against 12 to 18**. dlmalloc under one lock does not serve threaded programs, as DESIGN.md 2.3
  anticipated; with mimalloc in the threaded link, 12 to 15 ms against 11 to 13
  (`allocator-2.log`).
- The slice's done-point 5 held at the slice's end: nothing under `process/`, `kernel/`, `host/`,
  `programs/`, `scripts/build.sh` or `abi/` changed (still true); `test:source` 477/477,
  `test:artifacts` 27/27, `test/core-browser.mjs` in Chromium and Firefox passed.

Found on the way: today's libc traps (memory out of bounds) on `malloc(SIZE_MAX / 2)`, the new one
returns NULL; sigaction's int flags reach `rt_sigaction` sign-extended (SA_RESETHAND is bit 31);
clang hides every symbol by default on WebAssembly, so the libc is compiled with
`-fvisibility=default` as `cc` compiles programs; `execve` of `/proc/self/exe` fails on both
libcs; `fmaf` (upstream's, with `#pragma STDC FENV_ACCESS ON`, which Emscripten's copy leaves out)
is half an ulp off in four subnormal round-to-nearest cases; `strptime`, `strtold` and regex
back-references fail on upstream musl 1.2.6's own code, so DESIGN.md's expectation for
`strptime` does not hold; the `socket` test needs real UDP and TCP and passes with no refusal.

Left, in order:

- Step 5: a record lock between a parent and its child, and an AF_UNIX pair in an image with
  sockets@0, as cases; pty calls need nothing (pty@0's client defines them first).
- Step 6: `/etc/passwd` and `/etc/group` in the base image (step 11); until then `getpwuid` finds
  no user in v0.1.9's image, where today's libc made one up. musl's `getprotobyname` has its own
  table where today's said ENOSYS (kept).
- Step 7: `omit.txt` waits for the owner's answer to DESIGN.md 4.3; the names only today's libc
  has (dlmalloc's `mallinfo` family, `strlwr`, `strupr`, the `strto*_l` four, `dysize`,
  `sysctlbyname`, which Zig's C output references) are not added.
- Step 8: cancellation and `pthread_kill` still refuse, as today; priority-inheritance mutexes
  are ENOSYS.
- Step 9: the `DOLLY_LIBC_ABI` stamp and dso@0's refusal of a module whose stamp differs (a
  change of dso@0's contract and a runtime rebuild); the client path of `dlopen` in an image with
  dso@0 and a module `cc.sh` cannot build yet; git and CPython cross-built.
- Steps 10 to 13: the compiler (a Dolly OS in LLVM, the C++ runtimes from LLVM's tree), the seed
  (`sources.list` and the generated headers in `prepare.sh` belong there), the catalog round and
  the compiler's fixed point. Rust and Zig keep Emscripten's name in their own sources until
  `20261201-145926-arch-06-01` and `20261201-145926-arch-06-02`.

For the owner (DESIGN.md 4): the standard ABI instead of Emscripten's layouts; a Dolly OS as a
patch on LLVM; leaving out headers for Linux facilities Dolly lacks; Rust and Zig after the libc.

## Done when

No Emscripten archive or header is in the seed outside the kernel, `process/` is gone, every
image is built on the libc the seed's compiler built from `libc/`, libc-test passes at the
baseline or better with every failure explained, and the compiler reproduces itself on it.
