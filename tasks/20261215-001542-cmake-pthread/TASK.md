# CMake builds of threaded programs come out unthreaded without -pthread

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: bug,cmake,toolchain,packages,0.1.11

## Found (lane A, 15 December 2026, porting DuckDB)

Dolly's cc makes a program threaded (it records threads@0 and links the thread runtime) only when
it links with `-pthread`. CMake's FindThreads first checks whether `pthread_create` links without
any flag; in Dolly it does (the libc holds the symbols), so `CMAKE_HAVE_LIBC_PTHREAD` is true,
`Threads::Threads` carries no flag, and every project that links it builds an unthreaded
executable. It runs, but its `pthread_create` fails, and the program falls back however it does:
DuckDB built so started no worker thread and, unthreaded, its memory was the 19.5 MB it starts with,
of which it took 80% as its limit, so its first join ran out of memory. Nothing in the build says
so. DuckDB's recipe passes `-pthread` itself (demos/duckdb/Dollyfile-duckdb). Every port of a
threaded CMake project meets the same trap.

## Fix (made on fix/cmake-pthread; it rebuilds every image FROM cmake-build: the next core round)

In demos/cmake/Dolly.cmake, CMake's platform file for Dolly: `set(CMAKE_HAVE_LIBC_PTHREAD FALSE)`
(cached) and `set(THREADS_PREFER_PTHREAD_FLAG ON)`, so FindThreads takes `-pthread` and
`Threads::Threads` adds it to every program that links threads. Impact: the cmake package and so
cmake-build and every image built FROM it; packages whose executables link `Threads::Threads`
become threaded and record threads@0, so an image that installs one must give threads@0 (default
does). Verify on the packages FROM cmake-build that link Threads (`grep -l Threads` in their
sources) and their tests, then batch.

## Done when

A CMake project that links `Threads::Threads` builds a threaded program in Dolly without flags of
its own, and DuckDB's recipe drops its `-pthread`.

## State (17 December 2026, 05:10)

fix/cmake-pthread (off main): demos/cmake/Dolly.cmake sets the two variables; cmake-browser.mjs
builds a project that links `Threads::Threads` with no flag of its own and runs it (its thread
must start: THREAD-OK), the session given threads@0. Checked on today's cmake-build (round 11q's,
work/cmake-pthread with work/serve-11q's images, evidence-2026-12-16/cmake-threads.log), Chrome and
Firefox: with the installed platform file the project builds and its thread does not start; with
the branch's Dolly.cmake copied over it in the session, THREAD-OK. Left, for the batch: the cmake
package and what is FROM cmake-build rebuilt with it, cmake-browser passing as a whole, and DuckDB's
recipe dropping its `-pthread` (on the round's version of the recipe, which also drops a shim).

## Not in the round of 18 December (19:43)

Left out of tonight's core round: the packages FROM cmake-build that link Threads were not rebuilt
and tested with it (some may become threaded and need threads@0 where their images do not give it),
and a round that fails on it would leave main without a stable verdict by morning. The branch waits
for that check and the next batch.

## The check's scope (21:26)

Of the 55 recipes on cmake-build, the CMake files of these use Threads (find_package(Threads) or
Threads::Threads), read from their source archives (work/evidence-2026-12-18/threads-scan.*):
- already giving threads@0: onetbb, spirv-wgsl, openexr, duckdb, transcribe, opentelemetry-cpp,
  glslang, openimageio, opencolorio, and the LLVM builds (llvm-tablegen, llvm22-tablegen, mojo-llvm,
  rust-llvm);
- not giving it: llama-cpp, openal, yaml-cpp, libxml2, openblas, openjph, libwebp, nvim (eigen is
  headers only). With the fix their builds take -pthread where their CMake asks for Threads: each is
  built, the host set of what it installs read (and of the images installing it), and its tests run,
  before the batch.
fix/cmake-pthread has main merged in (185c530e3), its pins consistent.

## In the batch's round (19 December, 14:24)

round/20's images stage: binaryen failed at sealing, "/usr/bin/wasm-opt uses threads@0: add REQUIRES
HOST threads@0". wasm-opt is threaded now (binaryen's CMake asks for Threads), and binaryen is built
on tools-build, not cmake-build, so the scan above missed it: the scope is every recipe whose CMake
asks for Threads, whatever its build image. Fix after the stage ends (no recipe changes under a
running build): binaryen's REQUIRES HOST threads@0, and the same for every other recipe the stage
reports so; then its users (d8, blender-deps, ladybird-js, glib, quickjs, ladybird, zsh, gtk-build,
ladybird-whitney USE it at build time) built again.
The scan widened to every recipe whose steps run CMake, on any build image (night-1201's staged
sources, 14:25): without threads@0 and with Threads in their CMake: the eight above, and llvm22,
binaryen, wabt, eigen (headers), fmt and minizip-ng (libraries, which sealing skips: the program
that links them records). The stage's failures decide which recipes declare threads@0.
The stage's end (17:40): binaryen and nvim were the two that record threads@0 now; the other twelve
of the scan built (llvm22, llama-cpp, openblas, libwebp, openjph, wabt, yaml-cpp, libxml2, openal,
eigen, fmt, minizip-ng). Both declare it on fix/round20-pass2 (7b5b3d447, 95d4eb128), in round/20's
second pass from 17:43.

20 December, 20:25: DuckDB's recipe without its own -pthread (d6efb06f7, in round 21): CMake's
FindThreads finds threads ("Found Threads: TRUE") and /usr/bin/duckdb is threaded (it exports
dolly_thread_start). Closes once round 21 passes with DuckDB's test in its suites.

## Closed (21 December 2026, 12:40)

Round 21 passed on 1dc5e597f (round 21e), with demos/duckdb/test/duckdb-browser.mjs in its suites
(Chromium and Firefox, exit 0) on the image built without DuckDB's own -pthread; merged into main
(d60369363).
