# The palette's yellow turns blue for a while, back after a click (several demos)

## Firefox's own bug (17 December 2026, 19:18)

The owner, 18:53: "the yellow/blue flicker thing happens A LOT in firefox. There is a bug somewhere."
Firefox 159 added a red/blue swap to its shared DMABuf blit (GLBlitHelper::Blit(DMABufSurface*),
bug 2070629), which other paths through it show as swapped colours on Linux: bugs 2087301 (fixed in
161), 2089043 and 2092687 (160.0.1). Firefox's WebGPU canvas presents through DMABuf on Linux (its
SharedTexture swapchain), and this machine's Firefox is the snap at 159.0.1; the snap's stable
channel is at 162.0.1 (16 December). Dolly's side checked: cher's use in Firefox on the readback
path, colours right throughout (build/dc-probe/cher-use.mjs in laneb-win). An RGBA canvas (which
keeps Firefox off the SharedTexture path) was tried: this Firefox crashed with it, reverted
(b71a139f0). Next: Firefox updated (the owner's: `sudo snap refresh firefox` with it closed), then
the owner looks again. Firefox refreshed at 20:31 (snap 162.0.1, revision 9372), the owner using cher in it since:
their verdict on the swap is the check.

## The owner, 17 December 08:50: still there in Firefox

"The blue/yellow thing is still there in firefox and it's a bit annoying tbh." (after trying cher)

A lead (17 December 09:46): Firefox presents a WebGPU canvas by one of two paths, chosen by
`dom.webgpu.allow-present-without-readback` (default true: the direct path, which the owner's
Firefox takes). On Xvfb the direct path shows nothing; with the pref false (presenting through a
readback) cher's canvas shows correctly. If the swap is the direct path's for an inactive window,
the owner setting the pref to false in about:config (and reloading) makes the blue go away; that
is the cheapest test of the lead, and only the owner's display can run it.

## The owner, 16 December 20:20: it happens when the browser's window loses the focus

"I relized the blue things that I mentioned earlier seems to be when the browser window I'm running dolly
in looses focus" (and it goes back to yellow after a click: the focus back). Checked the same evening
(work/flicker-2026-12-16/blue4.mjs, blue5.mjs, blue6.sh, unfocus.py), the terminal try-it on :154:
- Dolly's own blur handling (input.mjs's window blur: input-focus false, FOCUS 0 to the lessee),
  dispatched in Chrome (rgba8unorm) and Firefox (bgra8unorm): no blue. Nothing in Dolly draws
  differently without focus (the Mojo terminal ignores FOCUS; the page's CSS has no focus rule there).
- A real blur, Chrome started by hand (no automation, so no focus emulation), X's focus taken away
  (XSetInputFocus None; the tab strip shows the window inactive): no blue, focused, blurred or after.
- Firefox started by hand: its WebGPU canvas shows black under Xvfb in its default present mode, so
  its own blur path cannot be read here. A canvas forced to bgra8unorm in Chrome, with resizes: no blue.
The owner's screenshots (~/Screenshots, 16 December 19:57 and 21:09, the terminal try-it in Firefox
on Ubuntu): the whole canvas swapped, prompt and cursor alike; "only seems to happen in firefox";
Firefox prefers bgra8unorm. The owner: not a focus; parked.
So the swap is most likely the browser's compositing of an inactive window (an rgba/bgra mix-up on
one path), which needs the owner's browser to see. Next: which browser and version, and whether the
whole canvas swaps or one part.

- STATUS: CLOSED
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

## Closed (18 December 2026, 18:59)

Done: the owner, 18 December about 19:00: "yellow turns blue got fixed in firefox upgrade." Firefox 159's red/blue swap in its DMABuf blit; the snap's 162.0.1 (17 December) has Mozilla's fix.
