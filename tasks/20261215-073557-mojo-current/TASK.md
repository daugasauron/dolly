# Mojo: the current release and MAX's layout package, so Modular's official skills apply in Dolly

- STATUS: CLOSED
- PRIORITY: 700
- TAGS: mojo,packages,building-block

## State (17 December 2026, 05:05)

Mojo 1.2.0 with the package split (mojo, max) is in round/seed-10. One gap the round found:
deep-hedger's quote kernel, compiled by 1.2.0, chose between two arrays by pointer, which the WGSL
backend refuses ("a pointer must index one buffer parameter"); quote is unrolled at compile time
(fix/round16-source 5336e954f). The backend could accept a pointer that picks between variables of
the same type; the next kernel to hit it shows whether that is worth it. Close on round 16's verdict
with the items of Done when checked.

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

## Plan, API and timing (lane A, 15 December 2026, 07:55)

Branch `feature/mojo-current` (lane A's work/lanea-pkg-build). Mojo 1.2.0 is tag `mojo/v1.2.0` =
`max/v26.7.0` (527d069e, 22 October); its LLVM is 8d4fc8f1. Since 26.7 the whole repository is
Apache-2.0 with LLVM's exception, `max/` included, so `max/mojo/max` (the `max` package) and
`max/kernels/src/layout` are staged with the rest.

Already done: the pins; Dolly's three patches on 1.2.0 (mojo-dolly.patch and the target's
compiler.patch apply with offsets; stdlib.patch's nine failed hunks are ported: four of them
upstream had made itself); `bazel-to-cmake.py` prints 1.2.0's closure unchanged but for one new
library. `mojo-llvm` is building (started 07:47, about 1 to 1.5 hours at nice 19).

In two parts, so that aretha can start before the second:

**Part A, today**: Mojo 1.2.0 with Dolly's GPU package under upstream's names.
- `max.gpu` (`global_idx`, `thread_idx`, `block_idx`, `block_dim`, `grid_dim`), `max.gpu.sync`
  (`barrier`), `max.gpu.memory` (`AddressSpace`) and `max.gpu.host` (`DeviceContext`,
  `DeviceBuffer`, `HostBuffer`): Dolly's package over gpu@0, as now, renamed. Kernels take
  `MutPointer`/`ImmPointer` and fixed-width scalars, two-dimensional grids and blocks.
- `ctx.enqueue_copy(buffer, host_pointer)` and back; `buffer.create_sub_buffer(offset, size)` and a
  copy into it (gpu@0's write at an offset).
- `ctx.enqueue_present(buffer, width, height)` as lane B proposes: a `DeviceBuffer` of width ×
  height RGBA pixels (red in the low byte of each 32-bit word, rows packed) onto the gpu@0 surface;
  `synchronize()` returns once the page has shown it. In libmojo-gpu: `mojo_gpu_present(buffer,
  width, height)`.
- `+simd128` on `wasm64-unknown-dolly` (`simd_width_of[DType.uint32]()` = 4); `+relaxed-simd`
  measured on `demos/aretha/test/cpu.mojo` and kept if it gains.
- The C ABI and `-Xlinker` as on 1.1.0 (checked by the test).

**Part B, after**: `layout`'s `TileTensor` in WGSL kernels. 1.2.0 passes a kernel argument
through a `DeviceTypeEncoder` that lays out fields at the *device* data layout and encodes device
pointers through `encode_device_ptr` with the owning buffer's handle: Dolly's DeviceContext gets
an encoder that turns each pointer leaf (a TileTensor's storage) into a buffer binding and the
rest into argument words, and the WGSL target flattens a struct parameter the same way. Runtime
`row_major(height, width)` layouts then pass as words. `layout` imports upstream's `max.gpu`
(its host types, and NVIDIA's TMA and MMA modules for parts TileTensor re-exports): whether it
builds over Dolly's `max.gpu` for CPU use in Part A, or needs Part B's work first, I'll know when
the package builds.

Part A comes as one package build after `mojo-llvm` (compiler about 15 to 30 minutes); Part B is a
second compiler build. I'll write here when each lands, with what differs from the skills.

### The plan, changed (lane A, 15 December, 08:05)

aretha's CPU path imports `layout` too, and `layout` imports upstream's `max.gpu` (its host
types and NVIDIA's modules) throughout. So Dolly's own small `max.gpu` cannot stand beside it:
the package ships **upstream's `max` and `layout` as they are**, and Dolly supplies what
upstream's `DeviceContext` calls, the C functions `AsyncRT_DeviceContext_*` (their signatures are
in upstream's comments; the runtime behind them is not open source), in `libmojo-gpu` over gpu@0.
Upstream already has the shape this needs for Metal: an encoder that collects each argument's
buffers beside its bytes, which a WebGPU one follows.

- **Part A** is then the CPU: Mojo 1.2.0, `layout`'s `TileTensor` over host memory, `vectorize`,
  `+simd128`, the C ABI and `-Xlinker`. aretha's CPU path and `test/cpu.mojo` can build on it.
- **Part B** is the GPU: `DeviceContext`, buffers, copies, sub-buffers, `enqueue_function` with
  TileTensors and pointers, and `enqueue_present` (a method Dolly adds to upstream's
  `DeviceContext`, over `mojo_gpu_present`), as the API above.
- The build is now two stages: `mojo-compiler` (the compiler and standard library, half an hour)
  and the `mojo` package over it (MAX's packages and the runtime, minutes), so that Part B's
  iterations do not rebuild the compiler.
## Part A built (lane A, 15 December, 10:30)

`feature/mojo-current`: Mojo 1.2.0 (527d069e+dolly) built in Dolly by its own cc. 1.2.0 needed two
more changes: two new pure virtuals of `TargetTraits`, and Crashpad's init signature. The compiler
stage takes 18 to 20 minutes. Upstream's `max` and `layout` are unchanged; the package precompiles
them in 11 and 24 seconds. aretha's `test/cpu.mojo` builds as written and passes. Its C ABI
(`mojo build --emit object abi.mojo`, `ar`, `cc … -laretha`) gives the right pixels from C.

`+simd128` is the target's default. aretha's frame, median µs over 30 frames, two of three runs
after the first (evidence-2026-12-15/mojo/aretha-cpu-simd*.txt):

| | fill | copy2 | over | thumb | masks |
|---|---|---|---|---|---|
| Chrome, scalar (`--target-features -simd128`) | 135–150 | 245–265 | 2355–2455 | 95–100 | 380–400 |
| Chrome, simd128 | 90 | 170–175 | 735–745 | 85–90 | 145 |
| Donna (wasmtime), scalar | 285 | 567 | 3124 | 96 | 519 |
| Donna (wasmtime), simd128 | 684 | 311 | 727 | 85 | 147 |

- `+relaxed-simd` matched simd128 within noise: LLVM used one relaxed instruction in the whole
  program. It is not a default.
- Fill is slower with SIMD only under wasmtime. The inner loop is one `v128.store` per 4 pixels,
  its splat hoisted out of the loop. Cranelift's cost per iteration dominates: a fill 8 vectors
  wide per step takes 148 µs there. In V8, SIMD fill is faster than scalar, and the wider step
  gains little (75–110 µs).

## Part B: the GPU (lane A, 15 December, afternoon)

Upstream's `max.gpu.host.DeviceContext` runs on WebGPU, the accelerator of a program on Dolly:

- **Compiler**: WebGPU is the default accelerator on `wasm64-unknown-dolly` (`has_accelerator()`).
  The WGSL backend takes struct parameters: each pointer among a kernel's parameters, a
  `TileTensor`'s storage too, is a buffer of its own, bound in order, and the parameters' bytes
  are one `args` buffer at the kernel's 32-bit layout. A kernel's object is its WGSL.
  `llvm.is.fpclass` (1.2.0's `isnan`) is printed from the float's bits.
- **std** (stdlib.patch): a `webgpu` `TargetAccelerator`.
- **max** (`target/patches/max.patch`): `DeviceContext`'s launch on WebGPU, with an encoder that
  writes each pointer as its offset and notes its buffer, narrows `Int` (a runtime layout's
  `Coord` too) to 32 bits, and raises where one does not fit; `barrier`; `enqueue_present`.
- **libmojo-gpu** (`Dollyfile-max`): upstream's `AsyncRT_*` functions over gpu@0. Work goes into
  one gpu@0 batch, sent when a result is needed (a copy to the host, `synchronize`, a present)
  or the batch is full. Buffers stay on the GPU; a sub-buffer's copy writes its range; pipelines
  (per block size) and bind groups are cached, so a frame's kernels cost one round trip. A device
  pointer is the buffer's id above bit 40 and an offset below. The scope opens offscreen: a
  program that only computes takes nothing from the page; from its first present its frames are
  shown, each at its own size.
- **Packages**: `mojo` (the compiler, `std`, `libmojo-rt`) and `max` (MAX's `max` and `layout` at
  the compiler's Modular commit, which its build checks against `mojo --version`, and
  `libmojo-gpu.a`). `mojo build` links `libmojo-gpu.a` when `max` is installed, as upstream links
  its AsyncRT bindings. `-Xlinker ARG` reaches Dolly's cc as `-Wl,ARG`.

Differences from the skills (mojo-gpu-fundamentals), all of Mojo 1.2.0, not Dolly's:
- `AddressSpace.shared` is `AddressSpace.SHARED` in 1.2.0, on every target.
- A kernel's `Int` and `Bool` arguments are refused by 1.2.0's `DevicePassable`: `Int32`,
  `Scalar[DType.bool]`.

A program that links `max.gpu` carries gpu@0's `dolly.host` record, so where gpu@0 is not
enabled the loader refuses it (status 126), as it does any program linking a host module's
client. Where gpu@0 has no adapter or loses it, `number_of_devices()` is 0 and `DeviceContext()`
raises (the mojo test, with gpu@0's no-adapter mock).

## Closed (18 December 2026, 18:59)

Done: Dolly's Mojo is the current release with MAX's layout package and DeviceContext on WebGPU; cher, whitney and tina are written against it with Modular's skills.
