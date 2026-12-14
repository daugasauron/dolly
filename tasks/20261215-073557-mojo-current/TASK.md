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
