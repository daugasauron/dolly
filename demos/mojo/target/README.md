# Mojo programs in Dolly

What a Mojo program needs to run here, up to GPU kernels through
`DeviceContext`. The compiler itself is [the demo around this](../README.md).
Everything is against the tag `mojo/v1.2.0` of `github.com/modular/modular`.

```mermaid
flowchart LR
  program["program.mojo"] -- "mojo build, target wasm64-unknown-dolly" --> object["program.o"]
  kernel["a kernel function"] -- "compile_info, target wasm32-unknown-webgpu" --> wgsl["WGSL text"]
  wgsl -- "a constant of" --> object
  object -- "mojo build runs cc program.o -lmojo-gpu -lmojo-rt -ldolly-gpu" --> exe["Dolly executable"]
  exe -- "gpu@0" --> webgpu["the page's WebGPU device"]
```

## Key files

- [`patches/compiler.patch`](patches/compiler.patch): the two targets.
  `wasm64-unknown-dolly` is a program: an object for Dolly's linker, generated
  as `wasm64-unknown-emscripten`, the triple of Dolly's libc archives, as `cc`
  does. `wasm32-unknown-webgpu` is a kernel: its "assembly" is WGSL.
- [`patches/stdlib.patch`](patches/stdlib.patch): the standard library's
  bindings to Dolly's libc, and for WebGPU the kernel-side names
  (`thread_idx`, `block_idx`, `block_dim`, `grid_dim`, `global_idx`) and
  what a kernel prints.
- [`patches/max.patch`](patches/max.patch): upstream's `max` on WebGPU:
  `DeviceContext`'s launch of a kernel, whose arguments' pointers (a
  `TileTensor`'s too) become buffer bindings, and Dolly's `enqueue_present`.
- [`../Dollyfile-mojo`](../Dollyfile-mojo): besides the compiler,
  `libmojo-rt.a`, the compiler runtime over libc.
- [`../Dollyfile-max`](../Dollyfile-max): upstream's packages `max`
  (`max/mojo/max`) and `layout` (`max/kernels/src/layout`, `TileTensor`),
  precompiled into `max.mojoc` and `layout.mojoc` beside `std.mojoc`, and
  `libmojo-gpu.a`, the C functions upstream's `DeviceContext` calls
  (`AsyncRT_*`) over `gpu@0`. The runtimes' sources are the recipes' `FILE`
  bodies.
- [`test/fixtures/`](test/fixtures): the programs and kernels that
  [Mojo's tests](../test) compile and run.

## Build and test

In a session with the `mojo` package ([Mojo](../README.md)) `mojo build program.mojo` does all
of it, and its test compiles these fixtures there.

## A program

- The driver takes `--target-triple wasm64-unknown-dolly`, which the
  compiler built in Dolly has as its default; the CPU and the
  features are then those of every object `cc` makes, and Wasm tail calls,
  which coroutines need and every browser with 64-bit memories has.
  The driver links by running `cc ARCHIVE COMPILER-RT -lm`: in Dolly that is
  Dolly's `cc` with `libmojo-rt.a` as the CompilerRT.
- `CompilationTarget.is_dolly()` is the standard library's name for the
  platform; it is neither `is_linux()` nor `is_macos()`. Files, paths,
  time, `subprocess.run` and `Process.run` work; Dolly has no FIFO, hard
  link or password database, and `dlopen` is not ported. Of the 261 programs
  of upstream's own test suite 224 do what upstream expects
  ([the task](../../../tasks/20261012-130814-mojo-programs/TASK.md) has the
  table).
- The runtime is one thread: a task runs when something waits for it, and
  `parallelism_level()` is 1. Nothing public in the standard library of this
  tag starts parallel work (`parallelize` is in `max`). Python
  interoperation is absent, so a program that uses it does not link.
- `mojo run`, the REPL and `mojo debug` execute through LLVM's JIT, which
  Wasm cannot have: code is a module the browser instantiates, not memory a
  process writes. In Dolly they fail saying so; `mojo build` and running the
  result is what there is.

## A kernel

```mojo
from max.gpu import global_idx
from max.gpu.host import DeviceContext
from layout import ImmTileTensor, MutTileTensor, TileTensor, row_major

comptime layout = row_major[1024]()

def add(a: ImmTileTensor[DType.float32, type_of(layout), ImmUntrackedOrigin],
        b: ImmTileTensor[DType.float32, type_of(layout), ImmUntrackedOrigin],
        c: MutTileTensor[DType.float32, type_of(layout), MutUntrackedOrigin], n: Int32):
    var i = global_idx.x
    if i < Int(n):
        c[i] = a[i] + b[i]

ctx.enqueue_function[add](TileTensor(a, layout).as_imm(), TileTensor(b, layout).as_imm(),
                          TileTensor(c, layout), Int32(1024), grid_dim=4, block_dim=256)
```

`DeviceContext` is upstream's (`max.gpu.host`), on WebGPU, the accelerator a
program on Dolly has: `has_accelerator()` is true and `DeviceContext()` opens
the page's device through `gpu@0`. The C functions it calls (`AsyncRT_*`,
whose runtime upstream does not publish) are `libmojo-gpu.a` of the package
`max` ([`../Dollyfile-max`](../Dollyfile-max)). Dolly adds
`enqueue_present(buffer, width, height)`, which shows a buffer of RGBA pixels
(red in each word's low byte, rows packed) on the page as a frame of that size.
Upstream's two GPU hellos (`gpu_hello.mojo` and `hello_writing.mojo` of its
documentation) and the vector add and tiled matmul of Modular's GPU skill run
as written, but for one name 1.2.0 spells `AddressSpace.SHARED`.

- Work is recorded and sent to the page when a result is needed: a copy to
  the host, `synchronize()` or a present. Buffers stay on the GPU; a copy into
  a sub-buffer writes only its range. A kernel's shader and pipelines are made
  once a program; a launch costs about 4 µs to enqueue.
- `synchronize()` after a present waits about two page frames in Chrome
  (its canvas's work completes late); a program paced by the page's frames
  presents and waits for the frame instead, and runs at the page's rate.
- A device pointer is a buffer's id and an offset; on the host it points
  nowhere, so reading one traps.
- A device with no adapter, or lost, counts no devices, and `DeviceContext()`
  raises. A program that links `max.gpu` needs `gpu@0` in its session, as any
  program that links a host module's client does.
- A kernel is compiled as 32-bit code, so its `Int` is 32 bits wide, like
  WGSL's integers. Its arguments are fixed-width scalars (1.2.0 refuses `Int`
  and `Bool` as arguments), pointers and structs of them such as a
  `TileTensor`, whose runtime shape and strides are narrowed to 32 bits; one
  that does not fit raises when enqueued.
- Each pointer among the arguments, a `TileTensor`'s storage too, is a storage
  buffer, and the pointer an offset into it. The arguments' bytes travel in
  one more buffer. A buffer is 32-bit words; one the kernel stores a `Bool`,
  8 or 16 bits into has atomic words, so that four threads can store into one.
- `Atomic[T].fetch_add`, `max`, `min` and `compare_exchange` on a pointer
  into a buffer work for `UInt32`, `Int32` and `Float32`: WGSL's atomic
  where it has one, else a loop around its compare and exchange.
- `stack_allocation[N, T, address_space=AddressSpace.SHARED]()` (or
  `layout`'s, a `TileTensor`) is memory of the block's threads, and
  `barrier()` of `max.gpu.sync` waits until each of
  them has reached a barrier or returned. WGSL wants its barrier in uniform
  control flow, which a kernel's is not: a thread at a barrier notes where it
  goes on and stops, and all meet at one WGSL barrier. So a barrier may stand
  in any branch or loop, and a thread that has returned holds nobody up;
  each thread's n-th wait is the same meeting, whatever line it waits at.
  A block had 16 KiB of shared memory where measured, and not 64.
- `block_dim` is the WebGPU workgroup size, set when the pipeline is created:
  at most 256 threads on a default device. `grid_dim` is the workgroup
  count. A block the device does not admit raises when enqueued, as does a
  kernel with more buffers than it binds (10 where measured, the scalar
  arguments being one of them and what it prints another).
- Any branch or loop compiles, to WGSL's ifs and loops: a graphics card ran
  the same kernels 12 to 40 times slower where the text was a switch over
  block numbers in a loop. Calls are inlined; a local array of a fixed size is a WGSL
  array, and a struct, an `Optional` or a tuple is its scalars. The text
  must fit `gpu@0`'s 128 KiB for a shader, or `enqueue_function` raises: a
  dozen math functions are 13 KB, and the largest of the fixtures is the
  one that prints, 42 KB.
- `print` in a kernel is formatted there and becomes a record of one more
  buffer, 64 KiB, which the runtime writes out once the kernel has run,
  thread after thread; `enqueue_function` then waits for it. A float is
  printed by the formatter upstream has for Apple's GPUs, to six decimals.
  A print of two floats and five integers is 90 KB of WGSL, which a GPU
  compiles in 3 to 7 seconds and software in 20.
- `Int64` and `UInt64` are two words each, in buffers, values and
  arguments: arithmetic, division a bit at a time, shifts, comparisons and
  conversions; no 64-bit atomic.
- The compiler refuses, naming the instruction: `Float64`, `Float16`, SIMD
  vectors, pointers stored in memory or chosen between two buffers,
  recursion, and the libm functions WGSL lacks (`log10`, `cbrt`, `expm1`,
  `erfc`, gamma and Bessel functions).
- Floating point is the device's. Where measured, an infinity or a NaN from
  a buffer, a sum or a division compares and propagates as on the host, a
  subnormal result is zero, a value times two constants whose product
  overflows was 0.0 on the NVIDIA driver and infinite in software, and a
  `UInt32` of more than 24 bits became the nearest `Float32` on the GPU and
  the next one up in software.
- A failed `assert` or an `abort` prints its message and ends that
  invocation; the others go on, since WGSL has no trap.
- WebGPU forbids one buffer bound twice as writable, so enqueueing a kernel
  with the same `DeviceBuffer` for two parameters raises.
- A failure of `gpu@0` raises with its errno's text from the call that sends
  the work it was in (a copy to the host, `synchronize()` or a present); the
  page's GPU indicator has WebGPU's message.
