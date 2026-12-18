# One core on DeviceContext, its device code in tina: the GPU, the CPU with SIMD, any accelerator; aretha on it

- STATUS: CLOSED
- PRIORITY: 700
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

## Measured (17 December 10:20, natively: work/mojo-native, Mojo 1.2.0, MAX 26.7, RTX 5070)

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
GPU-only kernel. Inside Dolly (10:21-10:26, work/laneb-win's images on 9157's tree, a session with the max package,
Chrome with the RTX 5070 on Xvfb; probes/run-in-dolly.mjs, copied under the tree's build/ to run):
- `elementwise` on Dolly's GPU device: Dolly's mojo crashes compiling it ("INTERNAL ELABORATOR ERROR"
  in max::algorithm::backend::gpu::elementwise::_GridStrideKernel, then "process failed:
  unreachable").
- `elementwise` on the CPU device: compiles, does not link: Dolly's Mojo runtime lacks
  `AsyncRT_DeviceContext_enqueueHostFunctionRange` (MAX's CPU device launches through it) and the
  Tracy and profiler hooks (`KGEN_CompilerRT_Tracy*`, `_RangeEnd`, `_ExternalProfilerAnnotationPop`).
- probes/each.mojo, the launch done by the device layer itself, works: one function
  `twice[width](i, a, c)`, launched on a GPU-like `DeviceContext` as a kernel through
  `enqueue_function` (as aretha's kernels already are on gpu@0) and on the CPU by `vectorize[8]`:
  correct on both; 1M floats CPU 565 us (native 236), GPU 62 ms for a first, cold launch (its WGSL
  made then; native 87 us).
  (On the way, a probe mistake worth keeping in mind: Mojo destroys a buffer after its last use, the
  `unsafe_ptr()` call, so work done through the pointer afterwards read freed memory; Dolly's gpu@0
  refused the kernel's pointer, "not into a live device buffer", and the CPU read a freed list.)

Decision (mine, within the owner's rule): tina's device layer launches the core itself, through
`DeviceContext` for every device that launches kernels (the GPU on gpu@0 today, an accelerator
tomorrow) and by `vectorize` (SIMD) on the CPU; the core is written as functions of an index and a
SIMD width. MAX's `elementwise` is not used until Dolly's MAX compiles and runs it (two gaps above,
in demos/mojo: the GPU elaborator crash and the CPU device's runtime functions), which is a change
to the max package (everything built on it rebuilds) and waits. Next: tina/device.mojo (the
device, its buffers, the launch), its native test on both devices, then aretha's compose on it.

Two routes to "the CPU is a DeviceContext", weighed (11:30):
- Now: tina launches the core itself: on a kernel-launching `DeviceContext` (gpu@0, an accelerator)
  through `enqueue_function` of a kernel of tina's that calls the core with SIMD width 1 per index;
  on the CPU with `vectorize`. aretha's compose becomes `compose[width](index, ...)` over
  TileTensors, which run on host memory as well. `DevicePassable` for a struct of tensors (so one
  launcher takes any core's inputs) needs `device_type`, `_to_device_type(self, mut encoder, target)`
  and `get_type_name()` (std.builtin.device_passable); gpu@0's encoder maps pointers onto live
  buffers, so tina's launcher takes the tensors themselves, by arity, rather than a hand-encoded struct.
- Later (a batch with the max package): a CPU device in Dolly's own `DeviceContext` (its C in
  demos/mojo/Dollyfile-max implements 24 `AsyncRT_DeviceContext_*` for gpu@0 alone; the CPU device
  is a stub in Dollyfile-mojo's runtime, parallelism 1), with
  `AsyncRT_DeviceContext_enqueueHostFunctionRange` and the Tracy/profiler stubs, and the compiler's
  crash on elementwise's kernel fixed: then MAX's `elementwise` serves both devices and tina's
  launcher becomes it, aretha unchanged. That is the owner's words to the letter ("implementing
  the devicecontext"); it rebuilds max and what is built on it, so it waits for a batch.

## The owner on the shape (17 December 11:34)

"I want the kernels to be able to run on both CPU and GPU, depending on what device context launch
them or how it's compiled, the main goal is that it's the same codebase. By doing that, the only
thing other programs that depend on tina should need to do is like 'ctx = DeviceContext()',
ctx.submit_kernel(some_tina_rendering_kernel, ...)' this is very simplified pseudo code".
So: one codebase of kernels, compiled for the GPU or the CPU (SIMD), the device chosen by the
context that launches them; a program's whole device code is making a context and submitting tina's
kernels. What it takes (my answer, 11:35): kernels written as "the work of `width` elements at an
index" (GPU: width 1 per thread; CPU: width 8-16, SIMD), launched by one submit of tina's; in Dolly
tina's submit launches them itself until Dolly's DeviceContext has a CPU device (above). Open to
the owner: whether the rendering kernels (aretha's compose) live in tina ("tina rendering kernel"),
and that a program holding an opaque context fits "assume nothing about the accelerator".

## The owner decides (17 December 11:38)

"1. Yes move all the kernels that are 'library grade' and reusable into tina. Arethas job is to
compose the kernels for the specific job that needs to be done. ... 2. Yes." So:
- tina holds the library-grade, reusable kernels (fill, image copy and scaling, alpha over, glyph
  coverage, triangle raster and shading, pixel formats such as BGRA, row moves, copies), written
  once for the GPU and the CPU, and the one way to submit them to a context;
- aretha composes them for its job (draw lists, bins, damage, the frame), submitting through tina;
- a program makes the context (`DeviceContext()`: the GPU where there is one, else the CPU) and
  passes it down; aretha, whitney and cher hold it and never ask which device it is.

The owner on the plan (11:40): "Yes this is exactly what I mean. Refactoring to this style is
priority one." It goes ahead of the Ladybird plan's remaining steps.

## What "max" is here (the owner asked, 17 December 11:30: "What do you need max for? I was thinking it would be mainly mojo.")

Not MAX the inference engine: since Mojo 1.2.0 Modular ships Mojo's GPU programming library in a
package named `max` (`max.gpu`: DeviceContext, DeviceBuffer, kernel launch, thread indices) beside
`layout` (TileTensor), no longer in Mojo's std. Dolly's max package (demos/mojo/Dollyfile-max) is
those two precompiled for Dolly's Mojo, libmojo-gpu.a (Dolly's C for what DeviceContext calls,
`AsyncRT_*`, over gpu@0) and Dolly's patch (launch on WebGPU, `enqueue_present`). The rule's
DeviceContext is max's by definition; the CPU path uses std alone. Under the rule every `from max`
and `from layout` of aretha, whitney and cher moves into tina.

## Today (laneb-win 6bcaa1f17)

`demos/aretha/aretha/compositor.mojo` has two paths: `_draw_gpu` (aretha/gpu.mojo's `Resident` on
`max.gpu.host.DeviceContext`, WGSL on Dolly's gpu@0) and `_draw_cpu` (aretha/cpu.mojo, SIMD on the
host, its own code). `Compositor.__init__` picks the GPU when `DeviceContext.number_of_devices() > 0`.

## State (17 December 2026, 11:49), feature/cher-day (work/laneb-win)

- Step 1, natively done: demos/tina/tina/device.mojo (4b49eb790): `submit[kernel](ctx, columns, rows,
  args...)`, one to eight arguments (a variadic pack in a kernel's function type is refused or hangs
  Mojo 1.2.0's compiler, so overloads by count), a kernel `def k[width: Int](x: Int, y: Int, ...)`,
  on a kernel-launching context a 16x16-thread grid at width 1, on the CPU's a SIMD loop along
  each row (`CPU_WIDTH` = 4 vectors); `default_context()` (the GPU where there is one, else
  `DeviceContext(api="cpu")`); `on_cpu(ctx)`. Not re-exported by tina's __init__: a program that
  computes imports tina.device (so tina's other users need no max). demos/tina/test/device.mojo: the
  same kernel on cuda and on the CPU over 70x5 (narrower calls at each row's end), equal; a kernel
  of eight arguments. Natively in 4.4 s.
- Dolly's `DeviceContext` gets a CPU device (843734440, 67ae266cc; demos/mojo/Dollyfile-max's C):
  `DeviceContext(api="cpu")` made, buffers in the program's memory (its host buffers), nothing to
  wait for, `cpu` its api, host-unified, a kernel's load refused with a message pointing at tina's
  submit. Syntax-checked with the host's gcc; building max and cher's set (unit cher-max-build), then
  test/device.mojo inside Dolly on gpu@0 and the CPU.

Steps 1 to 3 natively (12:20, laneb-win 9fef11ac7, d4f7cb0a6):
- tina: `Device` (device.mojo: the accelerator or `Device(cpu=True)`; buffers, write, write_file
  (pread straight into a CPU buffer), read, read_rect, copy, move (a scratch on an accelerator,
  memmove on the CPU), fill, surfaces, present, `submit[kernel, lanes]` (a call's points inside an
  aligned group of `lanes`, a tile's row)); pixels.mojo (moved from aretha, with Rect, intersect,
  merged, and lane loads, gathers and stores: masked intrinsics for SIMD widths, a branch at width
  1); triangles.mojo (moved); shown.mojo (`OnDisplay` from cher/screen.mojo and `show_in_window`
  from whitney/window.mojo: present or surface where the device's buffers are shared, else rows).
- aretha: compose.mojo, the frame's one kernel over the damage's pieces, composed from tina's pixel
  functions; compositor.mojo one path (images, masks, screen on the device, rows taken up when a
  frame draws an image); cpu.mojo and gpu.mojo deleted; tests by device (operations.mojo replaces
  cpu.mojo, devices.mojo gpu.mojo).
- cher, whitney, the terminal: no device branch; prints say the device's name. The rule's grep
  (DeviceContext, DeviceBuffer, max.gpu, enqueue_, on_gpu, layout) over aretha, whitney and cher finds
  nothing.
- Natively everything passes, frames equal on cuda and the CPU: tina device, aretha's five,
  whitney text, cher desk and phone desk. Times (pinned, machine loaded by the round): a whole frame
  CPU 804 us (345 before), cuda 168 (222); glyphs whole CPU 5121 (7927), cuda 811 (1312); a line CPU
  166 (203), cuda 122 (174); triangles CPU 2493 (7686), cuda 542 (903); whitney text whole CPU 3659,
  cuda 816. The CPU's large plain fills and copies are slower: a full-screen fill 500 us against a
  plain kernel's 50; measured, the cost is each call's chain of dependent loads (piece, bin, draw
  words) for 16 pixels, not the SIMD, the stores (masked stores cost nothing here) or the reductions.
  A per-call floor search removed (the bins already start at each tile's floor): 580 to 500 us.
- The owner (12:00): "The important part with these kernels is that they are written in such a way
  that the mojo compiler can optimize and merge them, that should work right?" Answered: inside one
  kernel yes (tina's functions are inline and generic over width, aretha's compose calls them, one
  body per device; `submit` adds nothing, a plain fill through it runs at memory speed); two submits
  are two passes, which the compiler does not merge, so aretha composes by calling tina's
  functions inside its kernel.
- In Dolly (12:35, laneb-win c6d6f11dc; cher's set rebuilt on it, served on 9157): tina's
  test/device.mojo built in a session and run without an adapter: "checks passed on cpu" (the GPU
  launch compiled to WGSL too; build/dc-probe/run-device.mjs, a copy in probes/); headless, both
  browsers pass: whitney from C, imgui on whitney, the Mojo terminal, cher's workspaces on the CPU.
  Left for after the round's GPU stage: the same with an adapter (device test on gpu@0, cher-browser,
  surface, phone-shell, spaces, nest, workspaces, sdl-cher) and the feel harness.
- With an adapter (13:05-13:24, laneb-win df30e2a9c, Xvfb :160 with the RTX 5070, the machine quiet
  after the round; build/dc-probe/gpu-checks.sh, log beside it): in Chrome and Firefox, tina's
  device test "checks passed on webgpu and the CPU"; aretha's devices, glyphs and triangles built in
  a session and run on WebGPU, every frame equal to the CPU's; cher-browser, workspaces, surface,
  phone-shell (each with and without an adapter where the test has both), spaces, nest and
  sdl-cher all pass. Times on WebGPU include a pixel read back to wait for the frame (a round trip
  through the page): whole frame Chrome 2765 us, Firefox 4500; glyph screen 4390 / 5940; triangles
  3880 / 5660.
- The CPU in WebAssembly (12:50, laneb-win 365aa6cd9; aretha's tests built and run in a session
  without an adapter, Chrome, build/dc-probe/run-aretha.mjs; the old path's the same way from
  67ae266cc's files, run-old.mjs): the first one core was 7.5 times slower than the old CPU path on a
  whole frame (4855 us against 650). WebAssembly has no masked loads or stores (LLVM makes each lane
  a branch) and checks every memory64 access, and the kernel re-read its piece, bin and draw words
  every row of 16 pixels. Now a call draws its columns of a piece in each of its 16 rows, a draw
  after another (one grid row; on an accelerator a thread a column of a piece), coverage is scalar
  spans with lane masks only at edges, a call's 16 coverage bytes are one load (16 bytes of margin
  around the masks), and tina's loads and stores are whole where every lane is inside. Wasm, old
  against now: whole frame 650 / 945 us, glyph screen 3540 / 9245, a glyph line 125 / 305, fill 100 /
  280, two windows copied 175 / 565. Natively the CPU now beats the old path (whole frame 345 / 333,
  glyphs 7927 / 2001, triangles 7686 / 1558; whitney text 1556 us); cuda unchanged (whole frame 184,
  glyphs 827) but triangles 896 us (542 with a thread a pixel, 903 before the refactor). Left in wasm:
  a glyph (10 pixels) costs a whole call of 16 lanes, and a call's draw words are still one chain.

Baseline before the refactor (11:55, natively, x86 with the RTX 5070, laneb-win 67ae266cc; aretha's
five tests, `mojo run -I . -I ../tina test/X.mojo` from demos/aretha, all pass): cpu ops (median us)
fill 63, copy2 168, over 168, thumb 61, masks 30; glyphs whole redrawn CPU 7927 / GPU 1312 us, a line
CPU 203 / GPU 174 us; a frame whole damaged CPU 345 / GPU 222 us, a row damaged CPU 1 / GPU 19 us;
8000 triangles CPU 7686 / GPU 903 us. Today the CPU path draws draw by draw over each damaged
rectangle (cpu.mojo, a row's memcpy for fills) and the GPU path pixel by pixel through each tile's
list (gpu.mojo); the one core is the pixel-by-pixel one, its SIMD lanes along a tile's row on the
CPU, and these numbers say what that costs the CPU.

## Steps (the plan, 17 December 11:40, after the owner's decisions)

Today aretha has two codebases chosen at start: the GPU kernel in aretha/gpu.mojo (`_compose_kernel`,
launched through `DeviceContext`) and separate SIMD code in aretha/cpu.mojo; only the per-pixel math
is shared (pixels.mojo, triangles.mojo, generic over the SIMD width). Device code (buffers, uploads,
surfaces, present) is aretha's (gpu.mojo `Resident`), and cher's solo.mojo uses `DeviceContext`.

1. tina's device layer, demos/tina/tina/device.mojo: `submit(ctx, kernel, count, buffers...)`, a
   kernel being "the work of `width` elements at an index" (GPU: one thread an index, width 1; CPU:
   a SIMD loop, width 8-16); buffers that live on either device; inside Dolly, submit launches a
   kernel through `enqueue_function` on a GPU context and runs the loop on the CPU (probes/each.mojo
   shows both), until Dolly's `DeviceContext` has a CPU device (above). A native test runs the same
   kernel on both devices and compares the results; the same inside Dolly.
2. The library-grade kernels into tina, each written once: fill, image copy and scaling, alpha
   over, glyph coverage, triangle raster and shading, pixel formats (BGRA, for Ladybird), row moves
   (scrolls), copies.
3. aretha composes them: its draw lists, bins, damage and frame stay aretha's; its compose is built
   from tina's kernels and submitted through tina; aretha/cpu.mojo's separate path goes; surfaces,
   uploads and present move into tina; cher's solo.mojo goes through tina.
4. Verify (below), then the Ladybird plan continues on it (whitney's package, the BGRA bitmap on
   tina's kernels, the frontend).

## Verify

- natively: the desk and compositor tests (demos/cher/test/cher-desk.mojo, aretha's tests) pass on
  the CPU device and on this machine's GPU, pixel for pixel equal;
- in Dolly: cher's and whitney's browser tests on gpu@0 and without an adapter (the CPU device);
- the harness (tasks/20261217-003101-feel-harness) on both, no worse than today's two paths.

## Done when

The grep above finds nothing; aretha has no second implementation of a draw for the CPU; choosing GPU or CPU is choosing a
`DeviceContext`; the numbers above are in this task.

## Closed (18 December 2026, 18:59)

Not done as written: the rule holds (device code only in tina, 17 December) but the grep and the GPU/CPU figures of its done-when were not taken again.
