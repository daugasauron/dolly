# aretha

Dolly's display library in Mojo: pixels put together for a screen (windows, their decorations
and text, thumbnails). A frame is a list of fills, images and masks ([`aretha/draws.mojo`](aretha/draws.mojo))
drawn over its damaged rectangles only by [`aretha/compositor.mojo`](aretha/compositor.mojo) on
[tina](../tina)'s device, whichever it is (an accelerator, or the CPU where there is none): its
images, masks and screen kept there, and a frame one kernel ([`aretha/compose.mojo`](aretha/compose.mojo))
over the damage's pieces, composed from tina's pixel functions; the same code a thread a pixel or a
SIMD vector at a time. The screen stays between frames, and its rows move within it (a scroll)
without being drawn again. Triangles, as a user interface's renderer draws them (Dear ImGui's:
positions, texture points, colours), are draws too, tina's. An image is in memory, a file of rows
(a window's frame) or another program's buffer on the device (a window's surface).

Its first users are the window managers of [`demos/cher`](../cher). The design and the
measurements are in `tasks/20261210-112750-window-system`; the Mojo it needs (the current
release with MAX's `layout` and `max.gpu`, WebAssembly SIMD, a present to the page) is
`tasks/20261215-073557-mojo-current`.

Tests (natively, `mojo run -I . -I ../tina test/X.mojo`): [`test/operations.mojo`](test/operations.mojo)
checks each draw on the CPU against a scalar reference and times them;
[`test/compositor.mojo`](test/compositor.mojo) compares a damaged frame with a whole one;
[`test/devices.mojo`](test/devices.mojo) draws the same frames on the program's device and the CPU,
compares every pixel and times them; [`test/glyphs.mojo`](test/glyphs.mojo) does so for a terminal's
200 by 60 cells from a glyph atlas, [`test/triangles.mojo`](test/triangles.mojo) for triangles.
