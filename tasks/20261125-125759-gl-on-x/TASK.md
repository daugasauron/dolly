# gpu@0 programs in X windows: Xonotic, 0 A.D. and Blender through the read-back path Godot and PhotoCraft already take

- STATUS: OPEN
- PRIORITY: 232
- TAGS: feature,x11,gpu,desktop,0.1.9

The owner (2026-11-25) named for the desktop's package manager Media: photocraft, godot, blender
and Games: xonotic, 0AD, listed only if they work nicely on X (`20261125-124327-amy-categories`).
Asked why OpenGL can't draw in X: the question's premise, and this task's first title, were wrong.

## What the programs draw with (read from their READMEs, 2026-11-25)

None of them uses OpenGL in Dolly. All draw with WebGPU on `gpu@0`:

- Godot: Dolly's WebGPU driver (`demos/godot`).
- PhotoCraft: wgpu with a custom `BROWSER_WEBGPU` backend (`demos/photocraft`).
- Blender: a WebGPU backend of its GPU module (`demos/blender/webgpu`); its window is on the page.
- Xonotic: DarkPlaces' software-rasterizer interface drawn on gpu@0 (`demos/xonotic/dpgpurast.c`),
  with SDL's window; without a WebGPU adapter, the engine's own rasterizer into SDL's window.
- 0 A.D.: upstream's backend over gpu@0, shaders in WGSL, SDL's window.

gpu@0 presents to the page's one canvas. On X a program's frames must reach its X window instead,
and that path exists: `x11-window` (`demos/x11`), through which Godot and PhotoCraft open X windows.
Their frames are drawn on gpu@0 into a texture, read back and put in the window with `XPutImage`
(no GLX, DRI or MIT-SHM in Xsdl). PhotoCraft's X test passes (2026-11-13).

Mesa (softpipe, EGL surfaceless) is GTK's and Ghostty's, not these programs'.

## The gap

- Xonotic and 0 A.D. get an X window from SDL's x11 driver (`sdl2-x11`), but their gpu@0 surface
  still presents to the page. SDL's x11 window needs the same read-back present: the frame into a
  texture, read back, put into the window. Do it once, where SDL meets gpu@0 or in `x11-window`,
  not per game.
- Blender's window has no X path; its platform layer would take `x11-window` as Godot's does.
- Godot on the IceWM desktop: check it, since it already has the path.
- Measure each in a window and fullscreen, in Chromium and Firefox. While fullscreen, a window could
  present straight to the page with no read-back (`20261125-124327-fullscreen`): measure the gain.

## Measured before

`tasks/20261112-223154-x11-apps` recorded a run of `demos/godot/test/godot-x11-browser.mjs` on real
adapters (its build of 10:28): Lantern Drift, a 1280x720 viewport in a maximized window on
x11-desktop's 1600x900 screen. The X server showed 30.8 frames a second of it in Chrome and 53.6
in Firefox. Readback and put were not measured apart.

## Godot on the IceWM desktop (desktop agent, 2026-11-26)

Run on real adapters under a private Xvfb (Chrome on Vulkan, the installed Firefox), with the
script `build/ladybird-desktop-evidence/bin/godot-desktop.mjs` of feature/ladybird-desktop.
`amy install godot-editor lantern-drift` in Ghostty; nena enables gpu@0.
- **Lantern Drift**, `--resolution 1280x720`, in an IceWM window: it drew 6 s after the command.
  The frames the page presented each second, which are the read-back present's rate (each frame
  drawn on gpu@0 into a texture, read back, and put with XPutImage through x11-window):

  | | window, 1280x720 | fullscreen, 1600x900 |
  |---|---|---|
  | Chrome | 40 | 37.6 |
  | Firefox | 52 | 51.4 |

- **Godot's editor** on its project (`godot-editor -e --path`): it drew 47 s after the command and
  idles at 41 (Chrome) and 52 (Firefox) frames a second. Ctrl+Alt+Shift+F makes it fullscreen.
- No page errors. Screenshots: `build/desktop-evidence/godot-*.png` in that tree.
- So Godot is not page-only. The category view lists Godot (Media) and Lantern Drift (Games);
  their tiles start them by themselves.

## Done when

Xonotic, 0 A.D., Godot's editor and Blender run in an X window on the desktop, in Chromium and
Firefox, at a measured frame rate, and the category view lists the ones that work nicely.
