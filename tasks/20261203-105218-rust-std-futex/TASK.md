# Rust's std on Dolly waits through the libc's futex itself, so no Rust artifact needs a shim

- STATUS: CLOSED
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

Two steps, as the seed's own std builds rust-sdk's programs:

1. Built and checked (0955b13a5, branch `feature/rust-std-futex`, for round 2): `std.patch` gives
   std for this target a `futex_call` over the libc's `syscall(SYS_futex, …)`. `std.patch` keys
   rust-build's source (`prepare.inputs`), so it rebuilds rust-build and every Rust image: it
   waits for round 2's full rebuild, whose compiler stage then pins a seed with it (reverted from
   round 1's branch). Checked on the host build of std (`build-sdk.sh`'s way, 10 s)
   and on Donna on round 1's `default`: a C program linking a Rust static library of it, without
   the object, runs four threads contending for a Mutex (80000), a Condvar's 200 ms wait that
   times out, and `notify_all` waking a waiter, as the same library on today's std with the
   object does (scratch: `stdfutex/` in the session's scratchpad).
2. After round 2's compiler stage pins that seed: remove `toolchain/futex.c`, its rows in rust-sdk,
   `build-sdk.sh`, `prepare-sources.sh` and `pin-seed.mjs`, the adapter's object
   (`rust-linker.c`), SpiderMonkey's `ar rs` and Ladybird's two linker flags, and the README line.

Done when no recipe or the adapter adds a futex object, a C program links a Rust static library
that waits (a std Mutex under contention) and runs, and round 2's Rust images build.

## Step 2, 3 December 2026, 19:26 JST: the shim goes, for round 3

On `fix/round3-a`: `toolchain/futex.c` and its object are gone from rust-sdk, `build-sdk.sh`,
`prepare-sources.sh` and `pin-seed.mjs`; the linker adapter adds nothing (`rust-linker.c`, which
builds); SpiderMonkey's archive and Ladybird's two executables take no object. Round 3 builds
every Rust image on the Rust seed round 2's compiler stage pins, whose std waits through the
libc's `syscall(SYS_futex, …)` (`a69d027c5` in round 2). Done when round 3's Rust images,
SpiderMonkey and Ladybird build and their tests pass.

## Closed (2026-12-04, 08:04)

Round 3 built every Rust image without the futex shim on round 2's Rust seed (rust-build 421 MB,
SpiderMonkey, Ladybird 222 MB, GridCraft among them; `round-seed3a-images-1.log`), and its demo
suite passed `rust-browser.mjs`, Rust's `amy-browser.mjs`, Ladybird's five tests and JavaScript's
three in Chromium and Firefox (`round-seed3-demos.log`).
