# OpenBLAS uses one thread and a general kernel

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: python,performance,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** NumPy, SciPy and anything on OpenBLAS multiply matrices through one routine. Dolly's build has it for one thread and with OpenBLAS's general WebAssembly kernel, so a product runs at 19 GFLOP/s (f32), a seventh or less of what this processor's threads do in the same tab with a plain vector loop.

**Measured** (1024 by 1024 matrices, load 40)

| | f32 product | f64 product |
| --- | --- | --- |
| native, OpenBLAS with AVX-512, one thread | 266 GFLOP/s | 120 GFLOP/s |
| Dolly, Firefox, one thread | 18.8 | 13.2 |
| Dolly, all threads asked for | 19.1 | 13.4 |
| for comparison: SIMD128 multiply-adds in Dolly, one thread | 47 to 74 | |
| the same, all threads | 137 to 194 | |

The native figure uses vectors four times as wide, which no browser offers; the fair goal is the last two rows.

Again: `./hardware blas` built with `-DBLAS -lopenblas` (`swarm/hardware`).

**Where.** `demos/python/Dollyfile-openblas`: built for target `WASM128_GENERIC` without threads. This is a package, not the core.

**What it would unlock.** NumPy's linear algebra, least squares, PCA and the like: guess, 3 times from a better kernel and as much again from threads.

**Ways to do it**
1. A second, threaded library beside the first, for programs that ask for it, and kernels of 8 by 4 and 4 by 4 in SIMD128. Written on `swarm/fast-blas` (1eab7e530): OpenBLAS's own CBLAS tests pass natively with these kernels; the image was stopped at three quarters of its build, so nothing is known of its speed in Dolly. Costs the package and what is built on it: SciPy and NumPy's images. With `nproc` at 4 it would use 4 threads.
2. Relaxed SIMD's multiply-add: `./hardware core` shows no gain over separate multiply and add here (67 against 47 in Firefox, 70 against 74 in Chrome), so not worth it.

**How to know it's done.** The CBLAS tests pass inside Dolly, one thread reaches 40 GFLOP/s f32 on this PC, and four threads at least 2.5 times that on a quiet machine.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
