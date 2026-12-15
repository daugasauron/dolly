# whitney: Dolly's native renderer, the layer apps target instead of SDL or Qt

- STATUS: OPEN
- PRIORITY: 560
- TAGS: mojo,aretha,window-system,building-block

## The owner (15 December 2026)

"I was thinking to rewrite a new renderer similar to qt/sdl in the similar style as aretha, so apps can
target the dolly native renderer instead of those." Named whitney by the owner. It coexists with what
exists: display.c stays the kernel's terminal, SDL apps keep working through SDL's driver.

## What it is

A Mojo library with a C ABI, in aretha's style (one CPU+SIMD path and one GPU path, chosen at run time):
1. Window and events: a /dev/win window (title, size, kind) or the full page through the display lease
   or gpu@0's present when no manager runs; events (keys, text, pointer, touch, resize, close, Back);
   present with damage.
2. 2D drawing: a draw list (rectangles, scaled images, alpha, glyph runs, clips; triangles once
   aretha-triangles lands) handed to aretha.
3. Text: font loading and a glyph atlas of masks resident on the GPU (shaping later).
No widgets: a toolkit or ImGui sits on top as its own library.

First user: the Mojo terminal (tasks/20261215-132930-mojo-terminal). Window surfaces become shared GPU
surfaces when tasks/20261215-132928-shared-gpu-surfaces exists.
