# CMake builds of threaded programs come out unthreaded without -pthread

- STATUS: OPEN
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

## Fix (not made: it rebuilds every image FROM cmake-build)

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
