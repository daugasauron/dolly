# A real denoiser for Blender's renders in Dolly (OpenImageDenoise, or the same network on Mojo/MAX)

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: building-block,blender,gpu,mojo

## Why

The home planner's renders are grainy (the owner, 15 December: "still way too grainy"). Measured
by the planner on the lamp-lit room at 1280×506 against a 512-sample denoised reference: 32 samples
plus an edge-aware blur leave grain 0.34 (PSNR 37.0); 64 samples 0.16 (40.2, ~2 min in the browser,
now the default); 128 samples 0.08 (43.2, ~4 min, `quality=final`). Blender's own answer is
OpenImageDenoise, a U-Net denoiser that gets close to the reference from few samples; Dolly's
Blender (blender_lite) has WITH_OPENIMAGEDENOISE off.

## Two routes

1. OpenImageDenoise 2.x for Dolly on the CPU: its kernels are ISPC, whose WebAssembly target is
   wasm32 only (wasm-i32x4), so ISPC needs a wasm64 target first (LLVM has wasm64); oneTBB is built;
   then Blender with the flag. A generic building block: Blender's renders and compositor, and any
   program linking OIDN.
2. The same network (OIDN's published weights) run by MAX on WebGPU, the GPU path the owner wants
   for everything (tasks mojo-current, window-system's aretha): inference on the page's GPU, with
   the CPU+SIMD path as fallback, shaped as aretha is.

Measure both against the numbers above: quality at 16 to 32 samples, time per frame, size.

The owner, 15 December: keep it as a low-priority task.

## Closed (18 December 2026, 18:59)

Not done: low priority by the owner's word; reopen when Blender's renders are a focus.
