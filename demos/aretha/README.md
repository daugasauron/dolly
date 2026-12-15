# aretha

Dolly's display library in Mojo: pixels put together for a screen (windows, their decorations
and text, thumbnails). Each operation is written once over `width` pixels
([`aretha/pixels.mojo`](aretha/pixels.mojo)) and run by a launcher: on the CPU a SIMD vector at
a time in one thread ([`aretha/cpu.mojo`](aretha/cpu.mojo)), on the GPU one pixel a thread
through `DeviceContext` ([`aretha/gpu.mojo`](aretha/gpu.mojo)). Images are `TileTensor`s of
32-bit RGBA pixels. C calls the CPU's operations through [`abi.mojo`](abi.mojo)
([`aretha.h`](aretha.h)). [`aretha/compositor.mojo`](aretha/compositor.mojo) draws a list of fills,
images and masks over damaged rectangles only; an image is in memory or a file of rows (a window).

Its first users are the window managers of [`demos/windows`](../windows). The design and the
measurements are in `tasks/20261210-112750-window-system`; the Mojo it needs (the current
release with MAX's `layout` and `max.gpu`, WebAssembly SIMD, a present to the page) is
`tasks/20261215-073557-mojo-current`.

Test: [`test/cpu.mojo`](test/cpu.mojo) checks the CPU's operations and times a frame;
[`test/gpu.mojo`](test/gpu.mojo) draws the same frame on the GPU and compares every pixel;
[`test/compositor.mojo`](test/compositor.mojo) compares a damaged frame with a whole one.
