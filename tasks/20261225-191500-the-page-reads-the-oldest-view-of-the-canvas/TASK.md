# On a busy page a GPU program's picture can stay black or stand still

- STATUS: OPEN
- PRIORITY: 170
- TAGS: gpu

**What a visitor sees.** On a slow or busy device a program that draws with the GPU stays black, or its picture stands still, though it draws
on and answers. It stays so until the canvas goes out of view and comes back (another program, another tab size) or the page is loaded again.
v0.1.11 has the fault (`host/gpu/gpu.mjs`, line 90 there); the next version mends it.

**Why.** The page tells the GPU Worker whether its canvas is displayed, and the Worker presents no frame while it is not (f1c34dafb, 16 December
2026). An IntersectionObserver can give several changes in one call, oldest first, and the page read the first. "Out of view, in view"
together was read as out of view.

**Mended.** The page reads the newest change, `host/gpu/gpu.mjs`. The canvas's ResizeObserver is read the same way, for one form in both; there it
was no fault, since a browser gives that one entry for each element. No other observer in `page/` or `host/` reads its entries. Page side only: no image
is built again, and no authority changes (`docs/browser-boundary.md` stays as it is).

**The test** (`test/gpu-render-browser.mjs`): while a program presents, the canvas is hidden and displayed again, and the browser's own two reports are
held back and given to the page in one call; the presents must go on.

**cher in Firefox.** Its desktop came up black once in 23 runs on a busy PC, with no error. Very likely this: with two reports in one call
cher's page showed one colour and presented none of its frames, in both browsers and still after a resize; with the newest report read it drew
(666 colours in Firefox, 664 in Chrome). The red run kept no frame counts, so it isn't proven.

| 25 December, one run each on the card | the oldest report read | the newest read |
| --- | --- | --- |
| Chrome 156 | red: no 30 presents in 20 s after the two reports | green, the whole test |
| Firefox 162 | red: the same | green, the whole test |
