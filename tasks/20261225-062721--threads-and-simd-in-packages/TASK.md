# Packages that could use threads or SIMD and do not: for the next round

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: packages,performance,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

From R5, 25 December, by reading the recipes at round/speed. **Nothing here is built or measured.** The coordinator's rule: a measured gain in Dolly, or no
recipe change. zlib shows why: every kernel alone gains, zlib itself gained nothing (`tasks/20261224-210336`).

| Package | Today | What it would take |
| --- | --- | --- |
| `xz` | `--disable-threads`; the threaded coders are left out of the build | Its recipe's reason, that a `-pthread` liblzma needs `threads@0` in every program that links it, is wrong: the program's own link decides (`tasks/20261224-022838-threaded-library-belief`). |
| ImageMagick | threads for its pixel caches only | Upstream runs its loops in parallel with OpenMP, which Dolly's compiler has no runtime for. So a runtime first, not a flag. |
| FFmpeg | pthreads on; `--disable-asm`, so no simd128 code | Upstream has some simd128 code (HEVC); whether 9.1's works with wasm64 is not checked. The rest depends on the compiler's own vectors: `-msimd128`, measured on a real film. |
| libjpeg-turbo | `WITH_SIMD=OFF`: upstream's is x86's and Arm's | `-msimd128` on the plain C, or its SSE2 or Neon intrinsics through `wasm-sse`. |
| OpenColorIO | `-pthread`; `OCIO_USE_SIMD=OFF` | SSE2 through `wasm-sse`, as `wasm-sse`'s users do. |

**Traps already met**
- `-msimd128` made a 64-bit multiplying loop 2.7 times slower with Dolly's `cc`: not for hashes, big integers, checksums of 64 bits.
- Workers that wait by spinning on `sched_yield` made Box3D slower with every thread, until `sched_yield` waits (R3's change in this round). See `09-threads-that-wait-by-spinning.md`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
