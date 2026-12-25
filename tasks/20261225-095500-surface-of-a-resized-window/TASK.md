# A resized window's surface was asked for after the window had let it go

- STATUS: OPEN
- PRIORITY: 80
- TAGS: cher,tina,0.1.12

## What was wrong

A window that draws into its own buffer on the GPU said its new size at once and its new buffer only with its next frame, and let the old buffer go in between. Until then the window's state was
the new size with a buffer that was gone. The manager (solo, cher, nest, phone-shell) asked for it: "record 0 (opcode 55): Invalid GPU resource handle" in the console, or "GPU surface size", and cher
showed the empty frame file, black, until the window had drawn. Agent 02 saw a slow window stay black for 1.5 s after a drag under cher (25 December).

## The mend

- tina's `InWindow` (shown.mojo, in place of `show_in_window`): the size and the surface go in one write, with the first frame at that size, so the manager shows the picture before until the next is
  there. The buffer before is kept for one frame more, as the manager may still be importing it. whitney's windows and nest use it. A window on the CPU says its size at once, as before.
- solo asks for a surface once, when it is named, not for the same one at another size, and keeps showing the last picture meanwhile.

## Seen

`demos/cher/test/solo-resize-browser.mjs`: a page dragged through 80 sizes in steps of 0, 16, 60 and 120 ms, over a window that stands still and one that draws all the time.
