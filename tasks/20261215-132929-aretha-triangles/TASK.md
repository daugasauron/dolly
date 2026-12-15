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
