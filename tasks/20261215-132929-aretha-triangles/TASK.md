# aretha: textured triangles, for ImGui and toolkit-style renderers

- STATUS: CLOSED
- PRIORITY: 400
- TAGS: aretha,mojo,gpu

The owner, 15 December: "The triangles renderer seems reasonable as well. Most of it should come
from the shared mojo library." ImGui and toolkits render textured, coloured triangles with clipping;
aretha has rectangles, images and masks. Add a triangle list (vertices with position, uv, colour;
indices; textures; clip rectangles) to aretha's draw list: a render pipeline on the GPU path and a SIMD
rasterizer on the CPU path, from shared code where it pays. First user: Dear ImGui's renderer on
aretha, against its SDL renderer.

## State (17 December 2026, 05:59)

Built, in round/seed-10 (round 16's third run): aretha's TRIANGLE draw (demos/aretha/aretha/
triangles.mojo, shared by cpu.mojo and gpu.mojo; 0b2760237, d18f276a1 for a triangle with no area).
Its first user passes: Dear ImGui on whitney (demos/whitney/test/imgui-browser.mjs), Chrome and
Firefox, 17 December 02:19, on aretha@0's kernel; the CPU path. Left: the same test on the GPU path,
and ImGui on aretha against its SDL renderer, measured; then close on round 16's verdict.
17 December: imgui-whitney runs its triangles on the GPU path in cher on 9157 (feature/cher-day
6bcaa1f17), and against the SDL renderer's imgui-demo the drag shows 54.8 frames a second in Firefox
against 33 (tasks/20261216-235134-cher-native-feel); the browser test on the GPU path is still to run.

## The design (lane B, approved 15 December)

- The GPU path rasterizes in a compute kernel, not a render pipeline:
  - Mojo's `DeviceContext` launches compute kernels only, so gpu@0 gets no new surface;
  - the triangles are binned by tile, as aretha's other draws.
- Its edge functions, interpolation and clipping are shared with the CPU path's SIMD rasterizer,
  written over a SIMD width: the owner's "most of it from the shared mojo library" and aretha's
  two-path rule.
- UI triangle counts (ImGui's thousands) suit it. A render pipeline only if the measurements say so.


## Done (lane B, 15 December evening, feature/aretha)

- `aretha/triangles.mojo`: a triangle's coverage and shading, written once for a SIMD width. A
  pixel is the triangle's where its centre is inside, by the top-left rule. Positions are fixed
  point (an eighth of a pixel, from the triangle's top left), so the edges' sums are exact in 32
  bits, which WebGPU's integers are. The colour is the vertices' interpolated, times the texture's
  nearest pixel, over what is under it.
- A TRIANGLE draw lies in the triangle's bounds, so binning, clips and the opaque floors are the
  other draws'. The CPU path draws it a vector at a time (`cpu.triangle`); the GPU kernel decodes it
  from a buffer of the frame's triangles and calls the same functions for its one pixel.
- `test/triangles.mojo`, on the CPU: a translucent quad of two triangles covers each pixel once
  (the shared diagonal too), a textured quad shows its image exactly, and a clip is kept. The GPU
  path's check waits for CUDA, after round 11p's GPU stage.
- First user, through whitney's C ABI (whitney.h, libwhitney.a): Dear ImGui's backend
  (`demos/whitney/imgui/`), ImGui's draw data as triangles and its textures as images, under upstream's
  example's windows (`test/imgui-browser.mjs`: drawn in Chrome and Firefox, 60 frames a second).
- Against the same windows on SDL2's SDL_Renderer (SDL's software renderer), both under solo on the
  CPU path, a frame made, drawn and presented (evidence `whitney/`):

| | whitney (aretha's triangles) | SDL_Renderer |
| --- | --- | --- |
| Chrome | 9.71 ms | 10.31 ms |
| Firefox | 11.57 ms | 11.86 ms |

  On par. The GPU path (the window a shared surface) is to be measured once a GPU browser may run.

## Closed (18 December 2026, 18:59)

Done: aretha draws textured triangles (aretha/draws.mojo), on which whitney's ImGui backend and its text are drawn.
