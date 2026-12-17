# One core on DeviceContext, its device code in tina: the GPU, the CPU with SIMD, any accelerator; aretha on it

- STATUS: OPEN
- PRIORITY: 647
- TAGS: aretha,whitney,mojo,gpu,simd,performance

## The owner (17 December 2026, 09:52), on reading Fable's plan (tasks/20261216-122005-ladybird-on-whitney/plan.md)

"I just read through the fable plan, sounds good. I want it implemented. One comment, I want all the
device specific code (GPU) to use DeviceContext from mojo, so the same core can run either on GPU or
on CPU with heavy SIMD use. And in the future it should be possible to add separate accelerators by
just implementing the devicecontext."

Then (09:53): "I was thinking this kind of code goes into tina, and then aretha uses it from
there." So the device code (choosing the device, its buffers and images, launching a kernel, a
surface, a present, the kernels' shared pieces) is tina's, the library's (tina already holds the
leases and is meant for compute kernels with a CPU+SIMD and a GPU path); aretha's compose is a user
of tina's device layer, as whitney is of aretha.

And the rule (09:55): "Actually, I want to make that a rule, nothing in aretha, whitney or cher
should assume anything about the accelerator or DeviceContext." So `DeviceContext`, `DeviceBuffer`,
gpu@0's surfaces and presents, a kernel's launch and anything that names a device or an accelerator
appear in tina alone; aretha, whitney and cher import no `max.gpu` module and ask tina for what they
need in terms of their own (an image, a screen, a frame drawn, shown); `grep -rn
'DeviceContext\|DeviceBuffer\|max.gpu\|enqueue_\|on_gpu' demos/aretha demos/whitney demos/cher`
finds nothing.

This supersedes the rule of 15 December ("one CPU + simd path and one GPU path ... separate
implementations based on the available devices"): aretha has one compositor core, launched through
`DeviceContext` on whatever device it gives; the CPU is such a device, not a second code path; an
accelerator is a `DeviceContext` implementation and nothing else.

Earlier, 15 Dec 01:31: "I want performance and hardware acceleration to be priority one in this
experiment. I think mojo gives a lot of flexibility here." (on aretha's first CPU numbers, and the
fill: "The fill must have some better solution? Does it even make sense to include it in this
comparison?")

## Measured (17 December 10:35, natively: work/mojo-native, Mojo 1.2.0, MAX 26.7, RTX 5070)

Probes in probes/ beside this file.
- kernel-launch.mojo: a kernel launched with `ctx.enqueue_function` runs on `DeviceContext()` (the
  GPU, "cuda" here); on `DeviceContext(api="cpu")` buffers are made and filled, but the launch
  raises "Unimplemented" (max/gpu/host/_device_context_extras.mojo:163). So a GPU-style kernel
  (global_idx, thread_idx) cannot be launched on MAX's CPU device.
- elementwise.mojo: one function `twice[width](idx: Coord)`, launched with MAX's
  `elementwise[8, target=...](func, Coord(N), ctx)` (`from max.algorithm import elementwise`), runs
  on both: the GPU as a kernel, the CPU device vectorized (8 lanes). 4M floats: GPU 1.3-1.7 ms, CPU
  2.4-2.7 ms (11.5 ms the first, cold), the same values.
So the one core is possible today in MAX's own terms: compute written as functions of an index and
a SIMD width, launched through a `DeviceContext` by `elementwise` (or the like), never as a
GPU-only kernel. Next: the same probe inside Dolly (Dolly's MAX, wasm64, its runtime one thread):
whether its CPU device and `elementwise[target="cpu"]` exist there, and on gpu@0.

## Today (laneb-win 6bcaa1f17)

`demos/aretha/aretha/compositor.mojo` has two paths: `_draw_gpu` (aretha/gpu.mojo's `Resident` on
`max.gpu.host.DeviceContext`, WGSL on Dolly's gpu@0) and `_draw_cpu` (aretha/cpu.mojo, SIMD on the
host, its own code). `Compositor.__init__` picks the GPU when `DeviceContext.number_of_devices() > 0`.

## Steps

1. Measure first, natively (work/mojo-native: Mojo 1.2.0, MAX 26.7): does `DeviceContext` give a CPU
   device whose `enqueue_function` runs a kernel written once for the GPU, and how fast is aretha's
   compose kernel there against today's `_draw_cpu` (same draws, 1600x900, the damage of a drag)?
   Then the same question inside Dolly (Dolly's MAX, wasm64, simd128, one thread): what Dolly's
   build of MAX has of a CPU device, and what it needs.
2. The design from the measures, the device layer in tina (demos/tina/tina/, beside leases.mojo)
   and aretha on it: one kernel source for the compose (bins, draws, triangles,
   masks), its launch through a `DeviceContext`; images, masks and the screen as `DeviceBuffer`s on
   any device; the CPU device's kernel vectorized (SIMD) and its damage-only work kept. Where the CPU
   device cannot do something the GPU's does (a present, a surface import), say what and where it
   lives (the device's own, not the core's).
3. Implement: tina's device layer first (with a test natively on both devices), then aretha on it;
   aretha/gpu.mojo's device code moves to tina; `_draw_cpu` and cpu.mojo's separate path go once the CPU device matches or
   beats them on the drag's damage. whitney and cher change only where aretha's API does.
4. Steps 3 (whitney-bitmap) and later of the plan are written on this core: the BGRA image and its
   upload are the device's, the same code on GPU and CPU.

## Verify

- natively: the desk and compositor tests (demos/cher/test/cher-desk.mojo, aretha's tests) pass on
  the CPU device and on this machine's GPU, pixel for pixel equal;
- in Dolly: cher's and whitney's browser tests on gpu@0 and without an adapter (the CPU device);
- the harness (tasks/20261217-003101-feel-harness) on both, no worse than today's two paths.

## Done when

The grep above finds nothing; aretha has no second implementation of a draw for the CPU; choosing GPU or CPU is choosing a
`DeviceContext`; the numbers above are in this task.
