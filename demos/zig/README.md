# Zig with LLVM

Zig 0.17 with its LLVM backend, built inside Dolly the way upstream's CMake
build makes zig2, against LLVM, Clang and LLD 22 (the `llvm22` package of
[the LLVM demo](../llvm/README.md)). The `zig` package of the core has only the
C backend; this one is the compiler upstream ships, with `zig build`
(task `tasks/20261014-234000-zig-llvm`).

[`zig-0.17.0-dolly-llvm.patch`](zig-0.17.0-dolly-llvm.patch), over the core's
(`config/zig-0.17.0-dolly-native.patch`, which starts processes with
`posix_spawn`, Dolly having no `fork`), hands an Emscripten program's link to `cc`, which
adds the libc and the process records; takes the host's CPU as the one the
compiler was built for (Zig's fallback has no atomics, and a Dolly program
shares its memory); reads `/proc/self/exe`; and lets the tools Zig compiles
for itself (`zig build`'s maker among them) read `ZIG_LIBC`, which names the
libc's directories, as `zig build-exe` does; and lets Zig 0.17's maker compile
for a host that is single-threaded (Zig's default on WebAssembly) and has no
file watcher, as Dolly is: upstream's maker calls its servers and watcher where
such a host has none. LLVM gives Emscripten's triple names only Emscripten's libc
has, and the patch keeps Zig's code and the C it compiles from them: `printf`,
`fprintf` and `sprintf` are not rewritten to the `iprintf` and `__small_printf`
families, and `@returnAddress()` is 0, as in release builds, not a call to
`emscripten_return_address`. Zig 0.17 links libc for Emscripten by itself.

Zig builds for `wasm64-emscripten`, where C sees `__dolly__`: an exception kept by
choice, as for Rust ([Rust](../rust/README.md#limits)). Zig's standard library has no
Dolly target; the `.emscripten` cases the patches add say what Dolly's libc, musl,
answers (Linux's `getdents`, for one).

zig2 is built with every command (`dev = .full`): upstream builds the full
compiler with zig2, and here zig2 is the compiler. A program for Dolly is
`NAME.wasm`. Zig 0.17 compiles the program behind `zig build`, `init`, `fetch`
and `libc` (its maker) in ReleaseSafe, and `translate-c`'s in ReleaseFast, the
first time each runs, into the global cache: upstream's first-time setup, which
the package does when it is built and keeps in `~/.cache/zig`. A session's
first `zig build` of a one-program project then takes 17 s in Chromium and 18
in Firefox instead of 96 and 102 (2026-11-05). zig1 makes the compiler's C in
about 20 minutes, `cc` compiles it in 8 in a 9 GB slot (6 GB is not enough, for
`zig-llvm` either), and `llvm22` builds in 75.

## Images

- `zig-llvm-build`: build-only; zig1 compiles the compiler to C and `cc` compiles that.
- `zig-llvm`: `zig` with its LLVM backend, in place of the core's `zig`.

`zig-llvm` and the core's `zig` both install `/usr/bin/zig` and `/usr/lib/zig`; the later install
replaces the other's files. Its LLVM libraries are linked in, so it brings no LLVM, and it brings
`cc` for its links.

## Test

`node demos/zig/test/zig-llvm-browser.mjs` installs `zig-llvm` into a default
session: `zig build-exe` builds a program that starts a child, and `zig build`
builds it from a `build.zig`.
