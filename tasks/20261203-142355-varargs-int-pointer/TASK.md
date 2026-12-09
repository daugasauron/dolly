# A literal 0 passed for a variadic pointer reads four bytes of whatever follows on wasm64

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: toolchain,libc,arch-06

Found 3 December 2026 by round 1's demo suite (the tools demo's SQLite step): `sqlite3 FILE` on an
existing database trapped with "memory access out of bounds" in `sqlite3_db_config`, called from
the shell's `open_db` (the Wasm stack, read from the Worker's console in a browser probe). The
shell passes a literal `0` where the function reads an `int*` (`sqlite3_db_config(db, op, on, 0)`):
in WebAssembly's variadic ABI each argument sits at its own size and alignment, so the `int` takes
four bytes and the `int*` is read as eight at the next eight-byte boundary, past what the caller
wrote. On x86-64 the same call works, as each variadic argument takes an eight-byte slot and a
32-bit move clears the upper half. The bytes it reads are the caller's stack; Dolly's own libc
left other values there than Emscripten's did, so a latent fault became a trap. The SQLite recipe
casts those zeros (`demos/tools/Dollyfile-sqlite`, round 2).

The idiom is common in upstream C: `execl(path, arg, 0)`, `sqlite3_db_config`, `ioctl`/`fcntl` with
a 0 argument, sentinels of variadic lists. Each program that does it reads four stale bytes.

What would remove the class rather than one program's case: the caller pads its variadic buffer to
eight bytes and zeroes the padding (a change to the WebAssembly backend's call lowering, compatible
with every callee, which reads the same layout); a last `int` read as a pointer then reads zeros. It
does not cover an `int` followed by more arguments, whose layout differs from the pointer's anyway.
Rust's, Zig's and Mojo's LLVMs lower their own variadic calls and would keep the old padding.

Done when either the backend pads and zeroes (with a case that passes 0 for a pointer last), or the
class is judged rare enough and each program's case is fixed where found.

## A second case, 3 December 2026: `syscall` itself

oneTBB calls `syscall(SYS_futex, futex, FUTEX_WAIT_PRIVATE, comparand, nullptr, nullptr, 0)` with
`int` arguments; musl's `syscall` reads six `long`s, so the operation it sees is the operation
and the comparand together, and every wait with a nonzero comparand failed with ENOSYS (task
`blender-startup`: Blender's NumPy import hung on oneTBB's spinning workers). oneTBB is patched
(`onetbb-futex-long.patch`). For `syscall` the class has a fix where it is declared: musl's own
internal `__syscall` macros cast each argument to `long` (`__scc`); a `syscall(...)` macro of the
same form in Dolly's `<unistd.h>` would make every caller's arguments longs. It means carrying
`<unistd.h>` (upstream's is used as is) and comes with a C runtime change, so with a full rebuild.

## Measured, 3 December 2026, 18:05 JST: the catalog's `syscall` callers; the macro decided

Three read-only sweeps of round 2's 279 source archives (`dist/static`, streamed through `tar
--to-command`; the scripts and lists in the session's scratchpad, `syscall-*.sh`, `syscall-*.txt`):
- 543 lines call `syscall(SYS_…)` or `syscall(__NR_…)`. Nearly all sit behind `__linux__`
  (libc++'s atomic waits, Mesa's and OCaml's futexes, abseil, highway, Qt, boost.fiber, Wine,
  libuv, jemalloc) or behind a `HAVE_` the libc's own function answers first (expat and
  libsodium take `getrandom`, glib casts its futex arguments to `gsize`). Compiled on Dolly with
  ints: oneTBB's futex (patched), and glog's raw `write` in Blender (one int before a pointer).
- The port truncates a lone int as Linux does (its functions take `int` descriptors and flags),
  so an int padded before an eight-byte argument or last reads right. Two ints side by side do
  not: the second is read from the next slot (oneTBB's `op` and `comparand`).
- 2 declarations of `syscall` outside the toolchains' libcs: OpenBLAS's `common_linux.h`
  (only under `OS_LINUX`) and Qt's inotify fallback (only under `QT_LINUXBASE`); neither is
  compiled for Dolly. No member function or macro of that name but LLVM's libc's, which already
  defines `syscall(...)` as a macro (`llvm-libc-macros/linux/unistd-macros.h`): pad to six
  arguments, cast each to `long`, call a function that is not variadic.

Decision: round 3 gives Dolly's `<unistd.h>` that macro, llvm-libc's form, over a libc function
`__dolly_syscall(long, long, long, long, long, long, long)`; the variadic `syscall` stays for a
caller that takes its address. Every caller's arguments are then longs, whatever their types,
and oneTBB's patch goes (upstream unchanged). The case: a C program and a C++ one (`::syscall`)
passing two ints side by side (futex wait with a value that does not match: `EAGAIN`, not
`ENOSYS`). The variadic layout itself (a literal `0` read as a pointer, SQLite's case) is not
changed: that changes generated code, so not before the fixed point (task `arch-06`, round 3).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 3 December. No failing program depends on it now.
