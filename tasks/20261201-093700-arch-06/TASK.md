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

## State, 2 December 2026: designed, not implemented

The design is `work/libc-evidence/DESIGN.md` (outside git, on the machine that wrote it): upstream
musl 1.2.6 with one header hunk changed and a port directory `libc/` laid over it; musl's system
calls resolved at compile time to one function each over the 51 operations, the contract
unchanged; the ABI the WebAssembly standard one with musl's generic layouts and the contract's
error numbers; the triple `wasm64-unknown-dolly`; the seed carrying the libc as source, built
inside Dolly by the seed's compiler.

Measured for it (`work/libc-evidence/experiment/`): all 1,349 of musl's objects compile for
wasm64 with an 11-file architecture directory and no source change; a program on it runs in a
session of the served v0.1.9 beside that release's programs; v0.1.9's own `cc` and `make` build
the libc inside a session in 47.5 s; dlmalloc 2.8.6 serves as musl's allocator there. The
baseline is `work/libc-evidence/libc-test/SUMMARY.md`: 91 of 146 non-math programs pass on
today's libc (102 with `-pthread`), 190 of 199 math programs.

Left, in the design's order: steps 1 to 4 (the port, the gate and file calls, signals, libc-test
against it in a served session; no image is rebuilt), 5 to 9 (mappings, processes, sockets,
threads, dynamic loading, the interface lists, real programs cross-built), 10 (the compiler: a
Dolly OS in LLVM, the C++ runtimes from LLVM's own tree), 11 (the seed), 12 and 13 (two rounds:
the catalog, then the compiler's fixed point). Rust and Zig keep Emscripten's name in their own
sources until `20261201-145926-arch-06-01` and `20261201-145926-arch-06-02`.

For the owner (DESIGN.md 4): the standard ABI instead of Emscripten's layouts; a Dolly OS as a
patch on LLVM; leaving out headers for Linux facilities Dolly lacks; Rust and Zig after the libc.

## Done when

No Emscripten archive or header is in the seed outside the kernel, `process/` is gone, every
image is built on the libc the seed's compiler built from `libc/`, libc-test passes at the
baseline or better with every failure explained, and the compiler reproduces itself on it.
