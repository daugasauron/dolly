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

## State, 1 December 2026: the owner

"Why are you against the permanent fix that would replace emscriptem musl? That seems the proper
way to do it?" The integrator had recommended keeping Emscripten's musl and calling it the libc,
weighing the cost (new compiler targets, every image rebuilt); by the project's rules cost is not
the measure. Direction: a libc of Dolly's own on the process contract replaces the adapter. First
the table of what the adapter does today (growth-01's libc test run), which becomes the new
libc's acceptance list; then a design (Fable) and an implementation (Opus).
