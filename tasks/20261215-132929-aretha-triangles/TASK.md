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

## The design (lane B, approved 15 December)

- The GPU path rasterizes in a compute kernel, not a render pipeline:
  - Mojo's `DeviceContext` launches compute kernels only, so gpu@0 gets no new surface;
  - the triangles are binned by tile, as aretha's other draws.
- Its edge functions, interpolation and clipping are shared with the CPU path's SIMD rasterizer,
  written over a SIMD width: the owner's "most of it from the shared mojo library" and aretha's
  two-path rule.
- UI triangle counts (ImGui's thousands) suit it. A render pipeline only if the measurements say so.

