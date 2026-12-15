# aretha

Dolly's display library in Mojo: pixels put together for a screen (windows, their decorations
and text, thumbnails). A frame is a list of fills, images and masks ([`aretha/draws.mojo`](aretha/draws.mojo))
drawn over its damaged rectangles only by [`aretha/compositor.mojo`](aretha/compositor.mojo), on one
of two paths with one interface, chosen when it is made (the CPU's when there is no GPU):
- the CPU, a SIMD vector at a time in one thread ([`aretha/cpu.mojo`](aretha/cpu.mojo));
- the GPU, its images, masks and screen resident there and a frame one dispatch, a pixel a thread
  ([`aretha/gpu.mojo`](aretha/gpu.mojo)).

Both use the same pixel functions, written once over `width` pixels ([`aretha/pixels.mojo`](aretha/pixels.mojo)).
The screen stays between frames, and its rows move within it (a scroll) without being drawn again.
Triangles, as a user interface's renderer draws them (Dear ImGui's: positions, texture points,
colours), are draws too ([`aretha/triangles.mojo`](aretha/triangles.mojo)): their coverage (the
top-left rule, fixed point) and shading are written once for both paths.
An image is in memory or a file of rows (a window's frame). C calls the CPU's operations through
[`abi.mojo`](abi.mojo) ([`aretha.h`](aretha.h)).

Its first users are the window managers of [`demos/cher`](../cher). The design and the
measurements are in `tasks/20261210-112750-window-system`; the Mojo it needs (the current
release with MAX's `layout` and `max.gpu`, WebAssembly SIMD, a present to the page) is
`tasks/20261215-073557-mojo-current`.

Test: [`test/cpu.mojo`](test/cpu.mojo) checks the CPU's operations and times a frame;
[`test/compositor.mojo`](test/compositor.mojo) compares a damaged frame with a whole one;
[`test/gpu.mojo`](test/gpu.mojo) draws the same frames on both paths, compares every pixel and times
them; [`test/glyphs.mojo`](test/glyphs.mojo) does so for a terminal's 200 by 60 cells from a glyph atlas.
