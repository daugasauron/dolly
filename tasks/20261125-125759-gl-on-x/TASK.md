# GL on X: OpenGL programs (Godot, Blender, Xonotic, 0 A.D.) draw into X windows on the desktop, through gpu@0

- STATUS: OPEN
- PRIORITY: 232
- TAGS: feature,x11,gpu,mesa,desktop,0.1.9

The owner (2026-11-25) named for the desktop's package manager Media: photocraft, godot, blender
and Games: xonotic, 0AD, listed only if they work nicely on X (`20261125-124327-amy-categories`).
Of these only PhotoCraft draws through X today.

## Found (desktop agent, 2026-11-25 night)

- Xonotic and 0 A.D. draw with OpenGL through gpu@0 onto the page. SDL's x11 driver (sdl2-x11)
  gives them an X window, but no GL in it: Xsdl has no GLX, and Dolly's Mesa is built with
  `-Dglx=disabled -Dplatforms=` (EGL on the surfaceless platform only).
- Ways seen: Mesa's xlib software GLX (softpipe into XPutImage: slow for 3D); or GL rendered
  offscreen through gpu@0 and each frame copied into the window.

## Direction (integrator)

One mechanism for every GL program, not one per program: in Mesa, the X11 platforms (GLX and EGL
on X11) over the gpu@0 driver, with a swap that reads the frame back and puts it into the window
(the software path's put-image, MIT-SHM where Xsdl has it). No new browser authority: the frame
crosses from gpu@0 to Wasm as a readback already does. Measure the frame rate at the window's size
in both browsers. Fullscreen (`20261125-124327-fullscreen`) may later let a fullscreen GL window go
straight to the page.

## Done when

Xonotic and Godot's editor run in an X window on the desktop, in Chromium and Firefox, at a
measured frame rate, and the category view lists the ones that work nicely.
