# dolly-window

A window for a program that draws itself, as an engine's own platform does (GHOST in Blender, a display
server in Godot): frames of pixels go in, input@0's records come out ([`dolly-window.h`](dolly-window.h)).

- `dolly-window`: a static library, `-ldolly-window`.

Where a manager started the program (`DOLLY_WINDOWS`) the window is one of cher's, through
[tina](../tina/README.md); else it is on the X server `DISPLAY` names, through
[`x11-window`](../x11/README.md); with neither, `dolly_window_place` is NULL and the program has the page.

- A frame may come from another thread than the one that reads records.
- The window takes each frame's own size: one drawn before the last change of size is shown as it is, until
  the program answers the record with one of the new size.
- In cher's window a frame waits until the one before is on the screen, a tenth of a second at most.
- A frame drawn on `gpu@0` comes read back (`dolly_gpu_window_frame`, [`host/gpu/gpu.h`](../../host/gpu/gpu.h)).
- One finger: the first is the pointer, further ones are left out.
- cher's window knows no screen size: it gives its own.

## Test

`node demos/dolly-window/test/dolly-window-browser.mjs`: two windows side by side in cher, drawn by threads of
their own; twenty sizes in a row, the clipboard between them, the held pointer, closing.
