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

## State, 2 December 2026: the slice done (DESIGN.md steps 1 to 4), on `feature/libc`

The design is `work/libc-evidence/DESIGN.md` (outside git): upstream musl 1.2.6 with one header
hunk and a port directory `libc/` laid over it; musl's system calls resolved at compile time to
one function each over the process contract, which does not change; the contract's error and
signal numbers; musl's generic 64-bit layouts; later the triple `wasm64-unknown-dolly` and the
seed carrying the libc as source. The baseline is `work/libc-evidence/libc-test/SUMMARY.md`.

Done, each step committed after its check (logs in `work/libc-evidence/impl/`, outside git):

- Step 1, `d89730472`: `libc/prepare.sh` lays `libc/musl/` over the pinned release
  (`config/source-pins.sh`, `config/upstreams.json`) and applies `libc/setjmp.patch`;
  `libc/build-host.sh` builds `libc.a` and `crt1.o` from clean with the container's clang (the
  port's files `-Wall -Werror`, musl's as upstream wrote them) and compiles `libc/test/abi.c`: the
  76 error numbers and 12 signals are the contract's, the layouts musl's generic 64-bit ones.
  `arch/dolly/syscalls.def` is the table; `read.o` references `__dolly_sys_read` only.
- Step 2, `74cafa340`: the gate, startup (`__main_void` first, as wasi-libc does), dlmalloc 2.8.6
  under musl's lock (and `lite_malloc` without its brk/mmap bump allocator), setjmp
  (`src/setjmp/dolly/`), and the file, descriptor, directory, terminal, identity, clock and child
  system calls (`src/dolly/`).
- Step 3, `28eab7b42`: signals as `rt_sig*`, `tkill` and `setitimer` over the gate's state; musl's
  `sigaction`, `raise`, `abort`, `alarm`, `pause` are stock.
- Step 4, `550984569`: `libc/test/libc-test.mjs`.

Measured (done-points of DESIGN.md 3, all five hold):

1. Clean host build, no warning from the port's files (`build-host.log`).
2. `libc/test/abi.c` compiles.
3. `libc/test/session.mjs` builds each case of `libc/test/cases/` on the host against the new libc
   and with v0.1.9's `cc` in a session of `127.0.0.1:9045/v0.1.9/system/`, and runs both: files,
   directories, descriptors, identity, memory, signals, stdio, time pass both ways;
   target-identity passes on a five-byte file; today's `cat` pipes into a new-libc program and
   back; Ctrl+C ends a new-libc program with 130; `abort` ends by SIGABRT (134) after its handler,
   both ways (`session-4.log`).
4. libc-test (Chromium): **95 of 146 non-math pass (baseline 91), 198 of 199 math (190)**;
   `work/libc-evidence/libc-test/results-new-libc-chromium.txt`, and every difference and every
   remaining failure with its cause in `work/libc-evidence/libc-test/NEW-LIBC.md`. Lost: `popen`,
   `spawn`, `execle-env` (step 5). Not run in Firefox.
5. Nothing under `process/`, `kernel/`, `host/`, `programs/`, `scripts/build.sh` or `abi/`
   changed; `npm test`'s parts pass: `test:source` 477/477, `test:artifacts` 27/27,
   `test/core-browser.mjs` in Chromium and Firefox.

Found on the way: today's libc traps (memory out of bounds) on `malloc(SIZE_MAX / 2)`, the new one
returns NULL; sigaction's int flags reach `rt_sigaction` sign-extended (SA_RESETHAND is bit 31);
`execve` of `/proc/self/exe` fails on both libcs; `fmaf` (upstream's, with
`#pragma STDC FENV_ACCESS ON`, which Emscripten's copy leaves out) is half an ulp off in four
subnormal round-to-nearest cases; `strptime`, `strtold` and regex back-references fail on
upstream musl 1.2.6's own code, so DESIGN.md's expectation for `strptime` does not hold; the
`socket` test needs real UDP and TCP and passes with no refusal.

Left, in the design's order: steps 5 to 9 (mappings, processes, sockets, ptys; stock or override
per function, with `/etc/passwd`; the interface lists; threads; dynamic loading, the libc ABI stamp
and real programs cross-built), 10 (the compiler: a Dolly OS in LLVM, the C++ runtimes from LLVM's
own tree), 11 (the seed; `sources.list` and the generated headers in `prepare.sh` belong there),
12 and 13 (the catalog round, then the compiler's fixed point). Rust and Zig keep Emscripten's
name in their own sources until `20261201-145926-arch-06-01` and `20261201-145926-arch-06-02`.

For the owner (DESIGN.md 4): the standard ABI instead of Emscripten's layouts; a Dolly OS as a
patch on LLVM; leaving out headers for Linux facilities Dolly lacks; Rust and Zig after the libc.

## Done when

No Emscripten archive or header is in the seed outside the kernel, `process/` is gone, every
image is built on the libc the seed's compiler built from `libc/`, libc-test passes at the
baseline or better with every failure explained, and the compiler reproduces itself on it.
