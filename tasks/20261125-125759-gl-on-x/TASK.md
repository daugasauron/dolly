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

## The SDL programs: where the read-back present would go (desktop agent, 2026-11-26)

- Xonotic (`dpgpurast.c`) and 0 A.D. open gpu@0's surface and draw their frame's last pass into it.
  gpu@0 shows one surface on the page; a covered one draws into a texture of its own
  (`docs/gpu.md`). `CAPTURE_FRAME` copies a rectangle of the caller's surface into its
  buffer, which a readback returns 64 KiB per call. Godot and PhotoCraft read back their own
  texture instead and hand the pixels to `x11-window`.
- One place for every program that presents to a surface: the gpu@0 client library
  (`host/gpu/client.c`, libdolly-gpu).
  - Where the program's window is an X window, its surface draws offscreen. At each present the
    library captures it, reads it back and hands the pixels to whoever registered for them.
  - SDL's x11 driver registers at window creation and puts them into its window
    (XPutImage), as its window surface does. The programs stay as they are.
  - The cost to expect is what Lantern Drift shows above: 40 frames a second in Chrome, 52 in
    Firefox, at 1280x720.
- Not started. It needs Xonotic's and 0 A.D.'s rebuilds (0 A.D. is a 9 GB build) to test.

## The read-back present, built (desktop agent, 2026-11-26)

The contract change was approved by the integrator, 2026-11-26.
- gpu@0 `OPEN_OFFSCREEN`: `OPEN` grows to 48 bytes, u32 width,height,flags,reserved. With the
  flag, and width and height 0, the scope's surface is never shown. Its frames draw into a texture
  of its own (as a covered surface's do), and each `SUBMIT` that presents copies the frame into a
  buffer the host keeps. `READ` of handle 0 returns that frame 64 KiB a call, and is refused
  (`EINVAL`) without the flag or before a frame. The texture and the kept frame count in the
  scope's quota. Recorded in `host/gpu/dolly-gpu-0.wat`, `docs/gpu.md` and the gpu@0 row of
  `docs/browser-boundary.md`. The kernel's admission is unchanged: it sees width 0, so no shown
  surface.
- libdolly-gpu (`host/gpu/client.c`, `gpu.h`): `dolly_gpu_window_frame`, a weak function.
  - Where a program defines it and it answers yes, `dolly_gpu_open` opens offscreen.
  - Each batch that presents a surface frame is followed by its read-back, which goes to that
    function. The read-back uses requests of the library's own and leaves the program's packet
    and reply alone.
  - A program without the function opens and draws as before.
- SDL (`demos/sdl2/SDL_dollyvideo.c`, in both builds) defines it. It answers yes under another
  video driver than Dolly's (X11's), and puts each frame in the first window through the
  window's surface.
- gpu.h's bytes are in gpu@0's ABI digest, so every gpu@0 program needs a rebuild to run against
  this host (the seed round).
- **Tests:**
  - `test/gpu-render-browser.mjs` with `test/fixtures/gpu-offscreen.c` covers: READ 0 refused
    without an offscreen surface and before a frame; a red frame read back to the hook in the
    surface's byte order; and 2 x 64 x 256 bytes more in INFO's allocated bytes. It passes in
    Chrome (NVIDIA, Vulkan) and Firefox, with gpu-render.c, a program without the hook, as
    before.
  - `demos/desktop/test/desktop-gpu-window-browser.mjs`: `gpu-window` (`demos/sdl2`, a
    render pass clearing a 1280x720 surface to a colour that changes each frame), installed on
    the desktop, shows its frames in an X window, then alone on the page.
- **Measured** on real adapters under a private Xvfb, 1280x720, a batch holding a render, the
  read-back (57 READs of 64 KiB) and SDL's put:

  | | ms a frame on X | in its batch | frames the X server showed each second | ms a frame on the page |
  |---|---|---|---|---|
  | Chrome | 58.3 | 58.2 | 44.8 | 16.7 (vsync) |
  | Firefox | 18.0 | 17.9 | 52.0 | 16.9 (vsync) |

  So the read-back and the put cost about 40 ms a frame in Chrome and at most 18 ms in Firefox
  (the page's frames are paced by vsync; X's are not). The X server shows more frames than the
  program draws, because Xsdl presents a large image in pieces (`20261125-023911-xsdl-partial-present`).
- **Left:**
  - Xonotic and 0 A.D. link `sdl2`, Dolly's driver alone, so they do not take this path yet.
    For it they must link `sdl2-x11` (X's libraries, sockets@0), and their windows must not ask
    for OpenGL. Their builds are the seed round's.
  - Chrome's read-back is slower than Firefox's; its 57 READ round trips are a place to look.

## Done when

Xonotic, 0 A.D., Godot's editor and Blender run in an X window on the desktop, in Chromium and
Firefox, at a measured frame rate, and the category view lists the ones that work nicely.
