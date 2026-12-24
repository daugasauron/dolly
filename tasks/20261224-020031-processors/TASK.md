# Every program is told there are four processors

- STATUS: OPEN
- PRIORITY: 230
- TAGS: threads,performance,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A program that spreads its work asks how many processors there are (`sysconf(_SC_NPROCESSORS_ONLN)`, `sched_getaffinity`, `nproc`) and starts that many threads. In Dolly the answer is always 4: on this PC with 16 threads three quarters of the machine stay idle unless somebody passes `-j` or `-threads`, and on a phone with two fast cores it may be too many.

**Measured** (24 December, load 25 to 45, so the figures for all threads are low; Dolly's from one run each).

| | native, 16 told | Dolly, Chrome, 4 told | Dolly, Firefox, 4 told, up to 32 tried |
| --- | --- | --- | --- |
| scalar f64 bodies, one thread | 24.7 M/s | 19.9 | 22.0 |
| the same, all threads | 74.5 | 39.7 (4 threads) | 86.5 (32 threads) |
| f32 vectors, all threads | 936 GFLOP/s (AVX-512) | 137 (4 threads) | 194 (32 threads) |
| memory read, all threads | 188 GB/s | 47.7 (4 threads) | 151 (12 threads) |

The Workers do run beside each other past four: memory bandwidth is three times as high with 12 threads. The browser and the counts differ between the last two columns, so it isn't a clean 4 against 16. A real program: Blender's Cycles, one small picture in Chrome, best of three, load 38 to 52: 11.6 s with 1 thread, 6.5 with 4, 4.5 with 8, 5.6 with 16. The runs of one count differ by up to 2.8 times (8 threads: 4.5, 6.1 and 12.7 s), so more than "8 can beat 4 even on a busy machine" doesn't follow. A compile and an x264 encoding were tried too, but neither trial did its work (the encoder isn't in that image), so there are no figures for them.

Again: `demos/hardware` on `swarm/hardware`, `./hardware core memory`, `-j N` sets the threads.

**Where.** `libc/musl/src/dolly/futex.c` line 148, `__dolly_sys_sched_getaffinity`: the mask is the constant `0x0f`. `programs/commands/nproc.c`: prints `4`. Its comment says why: "the browser's core count is never exposed". So the constant protects a decision, not a limit: `threads@0` allows a process 32 Workers.

**What it would unlock.** Every threaded program that asks: ffmpeg, Blender, LLVM, `make -j$(nproc)`, Ninja, OpenMP and OpenBLAS programs, Godot's worker pool. Up to four times on a PC like this where the work divides.

**Ways to do it**
1. The page passes `navigator.hardwareConcurrency` once at the kernel's start; the kernel prints it as a line of `/proc/memory`; libc and `nproc` read that file. No new import for programs. It needs a fourth argument of `dolly_memory_configure` (the supervisor contract), a kernel, and libc, so the seed: all images rebuilt. Written, never compiled: `swarm/fast-processors` (d97f097c3).
2. The same without the seed: an environment variable that the images set and `nproc` prints. It reaches only programs that look at it (`OMP_NUM_THREADS`, `MAKEFLAGS`), not `sysconf`.

It tells a program one number more about the machine. A web page can read the same number, but a program that is let onto the network could send it on; that is the decision to take. Sixteen threads also want more parked Workers than the present 8 (`page/process-supervisor.mjs` line 51), and memory: a tab on a phone may not hold 16 stacks.

**How to know it's done.** `nproc` prints the browser's number in Chrome and Firefox; a C program's `sysconf` gives the same; `ffmpeg` without `-threads` encodes a clip at least twice as fast as with `-threads 4` on a quiet 16-thread PC.


**Decided by the owner, 25 December 2026:** "the sstem should be able to see how many processors the host has not hardcode to 4." Everywhere, no fixed four; it goes into 20261225-052317-unlock-round.
