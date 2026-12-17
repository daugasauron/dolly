# aretha: textured triangles, for ImGui and toolkit-style renderers

- STATUS: OPEN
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

