# Rust's std on Dolly waits through the libc's futex itself, so no Rust artifact needs a shim

- STATUS: OPEN
- PRIORITY: 160
- TAGS: arch-06,rust,libc,round-2

Rust's standard library for the Emscripten OS waits and wakes through Emscripten's
`emscripten_futex_wait` and `emscripten_futex_wake` (library/std/src/sys/pal/unix/futex.rs).
Dolly's libc has the futex system call instead; `demos/rust/toolchain/futex.c` gives std the two
names, and the rustc linker adapter (`demos/rust/rust-linker.c`) adds that object to every program
and library rustc links. A Rust static library is an archive rustc writes without linking, so it
lacks the names, and every C or C++ program that links one needs the object by hand: round 1 did
that for SpiderMonkey's `libjsrust.a` (81c1b1e9a) and Ladybird's `liblibjs_rust.a` (both
executables' link flags).

The fix where the gap is: `demos/rust/toolchain/std.patch` makes std's futex for this target call
the libc's `syscall(SYS_futex, …)` (the libc crate already binds it), so std carries no Emscripten
name; then the adapter's object, `futex.c`, and the two recipes' additions go. It changes std, so
it is a new Rust seed: built inside Dolly by rust-build in round 2's compiler stage, or by
`demos/rust/build-rust-toolchain.sh` once.

Done when no recipe or the adapter adds a futex object, a C program links a Rust static library
that waits (a std Mutex under contention) and runs, and round 2's Rust images build.
