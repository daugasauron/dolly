# The palette's yellow turns blue for a while, back after a click (several demos)

- STATUS: OPEN
- PRIORITY: 450
- TAGS: display,gpu,colour,owner

The owner, 16 December 2026: "Sometimes the yellow color turns blue for a bit, and then goes back to
yellow after a click. I think ive seen similar behavior in other demo images as well." Clearest in the
terminal try-it (9157/terminal/: the Mojo terminal under solo on gpu@0).

Lead: the palette's yellow #e5c07b with red and blue swapped is #7bc0e5, a light blue. So a frame drawn
as RGBA and shown as BGRA (or the reverse) on some path the page takes for a while, until a click's
redraw goes the normal way. The owner's Chrome on a real display may prefer another canvas format
(navigator.gpu.getPreferredCanvasFormat()) than Xvfb's test Chrome.

Not reproduced (work/flicker-2026-12-16/blue.mjs, blue2.mjs; Chrome 156, Xvfb :150 with a GPU): a click,
double and triple clicks, Ctrl+A, a drag (the terminal's own selection, yellow, as meant), a tab switch
and back, a resize, fullscreen and back: no blue pixel in any.

Next: the owner's screenshot and browser when it happens; meanwhile, list every path that writes pixels
into a canvas the page shows (gpu@0's present copy, the display's 2D canvas, scanout into display buffers,
the first frame after the canvas is shown) with the byte order each assumes, and check them against
both canvas formats.

Checked (16 December, 08:15): every test Chrome here prefers rgba8unorm (headed Vulkan and headless), so
no test ran a BGRA canvas. Forcing gpu@0's canvas to bgra8unorm (the GPU Worker's script intercepted in the
browser, work/flicker-2026-12-16/blue3.mjs) still draws the terminal yellow: the present path handles both
orders. The swap is not a plain format mismatch on the terminal's path. Waiting for the owner's screenshot
(which demo, which browser, what came before).

Code read (08:30): the page reads its palette as 0xRRGGBB (host/display/display.mjs, red high) and
display.c converts that order right (rgb_of), painting RGBA ImageData: display.c's terminals are
consistent. The Mojo terminal keeps its own colours as RGBA words, red in the low byte (ACCENT
0xFF5CD4F2 is #f2d45c), and reads no page palette yet. Read in the other order, the accent is exactly
#5cd4f2, the blue: so /dev/theme (the core round's contract) must name its byte order, and whoever
reads it in Mojo must convert, with a test that a themed yellow stays yellow.
