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
- cher, nest and phone-shell import a window's surface once a picture, from a list of the changes since. Two sizes in between left both buffers in the list, and the first, of the size before, was asked for
  at the new size ("GPU surface size"). `surfaced` now holds the last handle of each image, and none of a window that has closed.

## Seen

`demos/cher/test/solo-resize-browser.mjs`: a page dragged through 80 sizes in steps of 0, 16, 60 and 120 ms, over a window that stands still and one that draws all the time.

The same steps with solo, whitney's library and the window compiled in the page from this branch, on the card, 25 December (Chrome load 27 to 47):

| | asked for a surface that was gone | picture right a second after each of the 8 drags |
| --- | --- | --- |
| before, solo, Chrome | 348 | 8 of 8 (the lasting black was not seen here) |
| after, solo, Chrome, 6 runs | 0 | 48 of 48 |
| after, solo, Firefox, 1 run | 0 | 8 of 8 |
| after, cher (its program unchanged), Chrome, 1 run | 0 | 8 of 8 |

## Left

- The test as it stands in the tree, on built images, both browsers: the images of cher-build, whitney and every program on whitney.
- `show_in_window` is gone, `InWindow` stands in its place, and what still calls the old one on other branches doesn't compile after a merge: `demos/sweep/sweep.mojo` (the house's branch `swarm/wm-3d`;
  agent 01 changes it there) and, in agent 10's tree, `demos/sweep/sweep.mojo`, `demos/sweep/sheets.mojo`, `demos/avalanche/avalanche.mojo`, `demos/explode/explode.mojo`,
  `demos/squeeze/squeeze.mojo` and `demos/twice/twice.mojo`.
- The black itself. Agent 02 built rise on the mend (25 December, Chrome on the card, one run each): 121 sizes, 73 surfaces refused before and none after; a drag of 121 sizes, one left, "GPU surface size".
  By the code that one is the managers' list above, mended after the run; not seen again in a browser yet. Every picture was right, in the run without the mend too: the black came once in 02's three runs before it.
- A fault of the test's own page, seen once: of nine runs alone, one ended "Clipped area is either empty or outside the resulting image" a second after its first fast drag, so the display had no
  size or was hidden then; why is not known. Looked for since in four runs of nothing but fast drags, 25 December: at least 202 drags (53, 52, 45 and 52; the third was cut off at five minutes),
  none with it. A copy of the test recorded the display's state in
  the last two; the test in the tree does not. The search ended there; the task stays open for it.
