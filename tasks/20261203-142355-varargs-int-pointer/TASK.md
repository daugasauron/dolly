# A literal 0 passed for a variadic pointer reads four bytes of whatever follows on wasm64

- STATUS: OPEN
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
