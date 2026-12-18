# SDL2's renderer on whitney: every SDL_Renderer program on the new stack, sources unchanged

- STATUS: CLOSED
- PRIORITY: 380
- TAGS: sdl,whitney,aretha,mojo

## The owner (15 December 2026)

"With this style, we could rewrite some of the SDL2 mappings that exist currently for various programs to
target whitney directly through this contract?" Yes, through SDL itself: a renderer backend, not
per-program rewrites (AGENTS.md: unchanged upstream source plus target configuration).

The owner, 17 December 09:20: "I want nothing SDL related on cher." So this serves SDL programs in
the images that keep them, not cher; not being worked on now.

## Shape

- SDL_Renderer on whitney: textures as aretha images (resident on the GPU path), RenderCopy/Fill as draw
  list entries, RenderGeometry as aretha's triangles (tasks/20261215-132929-aretha-triangles), clips,
  damage from what changed; GPU or CPU+SIMD chosen at run time. One backend in the sdl2 recipe.
- Programs drawing their own pixels into an SDL surface keep the window's frame (direct scanout under
  solo). OpenGL programs (Xonotic, 0 A.D.) stay on gpu@0's GL path.
- First users: Dear ImGui's SDL renderer (imgui-demo, the deep hedger), then a 2D game. Measured against
  SDL's software renderer: frame time and damage-to-shown, both browsers.

Depends on: whitney v0 (tasks/*-whitney), aretha-triangles, the SDL driver on contract v0
(tasks/20261215-135440-minimal-desktop, phase 4); zero-copy with shared-gpu-surfaces.

## Closed (18 December 2026, 18:59)

Not done: SDL programs keep their software renderer over aretha's frame; whitney under SDL_Renderer is not planned.
