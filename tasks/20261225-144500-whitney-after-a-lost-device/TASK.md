# A program drawn on the graphics device ends when the browser takes the device away

- STATUS: OPEN
- PRIORITY: 220
- TAGS: cher,whitney,gpu,phone

## State (25 December 2026)

`next/cher-again`: cher's session starts cher again, three times in a minute at most, then the recovery shell. Not built into an image yet;
`demos/cher/test/cher-again-browser.mjs` runs on the first `cher` image that has it. Left: the programs' own windows.

## The finding

A browser may take a page's graphics device at any time, a phone's in the background as a rule. gpu@0 answers "No such device" then,
which Mojo programs do not catch. With cher8's image in headless Chrome, frames to a texture of the test's own, the device destroyed:

- cher ends at its next drawing; an idle one after up to 13 s, one that is touched at once.
- The programs run on, and the kernel tells the next cher of every window. The bar, drawn without the device, is there again.
- The terminal's window is black: its surface was a buffer of the lost device. At its next drawing the terminal ends, and its shell.

The session's own lines, tried in that image: a picture again 3.4 and 4.1 s after a loss with a touch (load 58), 13.3 s without; the
closing sentence and the recovery shell after the fourth end in a minute.

## To do

Programs keep their text and state in ordinary memory; what is gone is on the device: the screen, the images, the font's sheet, the kernels.
`demos/whitney/whitney/window.mojo` and aretha's `Compositor` hold all of it for every whitney program, so they can make it anew in one
place and ask the program for one whole frame, as after a resize. An image given once has to be given again. cher could do the same and not end.

Done when the terminal's text is there again after a lost device, in cher and alone, and a program that is not drawing meets the loss
without waiting for a key.
