# Mojo: the current release and MAX's layout package, so Modular's official skills apply in Dolly

- STATUS: OPEN
- PRIORITY: 700
- TAGS: mojo,packages,building-block

## Why

The owner (15 December 2026) asked that Mojo work follow Modular's official skills
(github.com/modular/skills, installed at ~/.claude/skills: mojo-syntax, mojo-gpu-fundamentals). They
target the latest Mojo; Dolly's mojo package is tag mojo/v1.1.0, and v1.2.0 is out. The skills' GPU
code uses MAX's `layout` package (`TileTensor`, `row_major`) and `max.gpu` imports; Dolly ships the
v1.1.0 standard library and its own `gpu` package (demos/mojo/target/gpu), with no `layout`, so
kernels take `MutPointer`/`ImmPointer` (lane B, window-system's Mojo design, 15 December).

## Done when

- The mojo package on the current Mojo release, its Dolly patches carried over, the mojo test
  passing 10 of 10 alone per browser.
- `layout` (TileTensor and friends) available to Dolly programs if its sources are open, with the
  GPU path through gpu@0; the skills' examples (vector add, tiled matmul) build and run in Dolly as
  written, or each difference listed here.
- Dolly's `gpu` package under the name the skills import, or the difference recorded.
- The window-system compose library moved to TileTensor if that is simpler.

## The owner (15 December 2026, later)

"Yes this plan is exactly what I imagine. SIMD is incredibly important. Name it aretha. Include the
max package to get TileTensor and upgrade to latest stable mojo. This is the highest priority project
for now."

So: the latest stable Mojo with MAX's packages (`layout`, `max.gpu`) is the foundation of aretha,
Dolly's display library in Mojo (window-system task), and this is the highest-priority project.
WebAssembly SIMD (+simd128, and relaxed SIMD if it measures well) on Dolly's Mojo CPU target is part
of it.

## What aretha uses (lane B, 15 December 2026)

aretha (`demos/aretha` on feature/aretha) is written against Mojo 1.2.0 with MAX 26.7.0, the current
stable releases on PyPI. Its tests pass natively (CPU and CUDA). In Dolly it needs:

1. **The skills' names**: `max.gpu` (`global_idx`), `max.gpu.host` (`DeviceContext`), and `layout`
   (`TileTensor`, `ImmTileTensor`, `MutTileTensor`, `TensorLayout`, `Coord`, `row_major`).
2. **TileTensor in a WGSL kernel**, over a `DeviceBuffer` with a runtime `row_major(height, width)`
   layout:
   - `t[row, column]` read and stored, through `rebind[t.ElementType]`;
   - `t.dim[i]()`;
   - `enqueue_function[kernel[LT, …]]` with tensors of any origin and `Int32`/`UInt32` scalars,
     grid and block in two dimensions (16 by 16).
3. **Copies**:
   - `ctx.enqueue_copy(buffer, host_pointer)` and back, whole buffers;
   - a range of rows: upstream's `DeviceBuffer.create_sub_buffer(offset, size)` then
     `enqueue_copy`, which gpu@0's write at an offset carries. A window's damaged rows go up so.
4. **Present**, Dolly's own, since upstream has none: the composed screen, a `DeviceBuffer` of
   width × height RGBA pixels, onto the page's canvas. Proposed:
   - `ctx.enqueue_present(buffer, width, height)`;
   - `synchronize()` returns once the page has shown it, which paces the managers' frames.
5. **CPU SIMD**: `simd_width_of[DType.uint32]()` is 4 on wasm64-unknown-dolly with `+simd128`.
   `vectorize` and TileTensor's `load[width]`/`store[width]` emit Wasm SIMD.
   `std.memory.unsafe_memcpy` becomes `memory.copy`.
6. **C ABI**:
   - `@export("…") def … abi("C")`, built with `mojo build --emit object`, archived, and linked by
     cc with the Mojo runtime (worked on v1.1.0 with `-lmojo-rt`);
   - a Mojo program links Dolly's C clients with `-Xlinker -ldolly-display` (v1.1.0 has
     `-Xlinker`).

The benchmark for scalar against `+simd128` and `+relaxed-simd`: `demos/aretha/test/cpu.mojo`, a
frame of 1600 by 1000 (a fill, two windows copied, one over, a thumbnail, twenty rows of glyphs).
The same frame in C, with and without `-msimd128`, is in the window-system task.
