# gpu-window keeps 1280 by 720 under a manager that resizes it (the owner's F3 in the cher try-it)

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: sdl2,gpu,cher,demos

## The owner, 17 December 09:20

"I want nothing SDL related on cher": gpu-window leaves the cher image; the defect stays gpu-window's
under any manager that resizes it (cher-phone, solo), and its fix is written on feature/aretha-sdl.

## Found (17 December 2026, 05:16)

In the cher try-it (16 December, 21:57), F3's gpu-window stays about 60 px short of the screen under
wm's full layout. Not SDL's driver and not cher: wm sends the window a RESIZE to the screen below
the bar (demos/cher/desk.mojo `fit`), and SDL's driver turns it into SDL_WINDOWEVENT_RESIZED
(demos/sdl2/SDL_dollyvideo.c:318). demos/sdl2/gpu-window.c opens its gpu@0 surface at the constants
WIDTH and HEIGHT (1280, 720), records every render pass at them, and its loop takes only SDL_QUIT.

## Fix

On SDL_WINDOWEVENT_SIZE_CHANGED, gpu-window closes its scope and opens one at the new size
(`dolly_gpu_close`, `dolly_gpu_open(w, h)`; gpu.h has no resize) and records its passes at that
size. To check under aretha, where the window shows the scope's surface: that the reopened scope's
surface is the window's (its `surface` number) and the first frame after a resize is not black.
Rebuilds gpu-window and the images that install it (cher, cher-phone). Verify under wm (layout full,
F3) and solo on round 16's images, and gpu-window's own tests.

## Written (17 December 2026, 05:58)

feature/aretha-sdl f7755a396: on SDL_WINDOWEVENT_SIZE_CHANGED gpu-window closes its scope and opens one at
the new size, and records and reports at it (the X desktop test's 1280x720 stays: nothing resizes it
there). Compiles (gcc -Wall -Wextra). Unverified: the surface under aretha and the first frame after a
resize, on round 16's images.

## Closed (18 December 2026, 18:59)

Carried by feature/tina-library (gpu-window's resize, f7755a396), unverified until its round (tasks/20261216-232328-tina-library).
