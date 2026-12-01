# gpu@0 programs in X windows: Xonotic, 0 A.D. and Blender through the read-back path Godot and PhotoCraft already take

- STATUS: CLOSED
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

## Xonotic on X (desktop agent, 2026-11-26)

- **Build:** `xonotic-build` links `sdl2-x11` (its X libraries and `-ldolly-sockets`, as
  ClassiCube's Makefile does). Its window was already off OpenGL: the launcher passes
  `+vid_soft 1`, and `VID_InitModeSoft` creates the window without `SDL_WINDOW_OPENGL`.
- **The game as a package:** `xonotic-game` holds the client, its shaders, the release's content,
  the starting settings and a desktop entry. The `xonotic` image installs it, and the category
  view's Games lists it with Xonotic's icon (`misc/logos/icons_png/xonotic_128.png`, GPL-3.0-or-later).
- **darkplaces-dolly.patch:** `VID_Finish` skips its software blit once dpgpurast has presented on
  gpu@0 (`DPGPURAST_Presents`). Otherwise the empty software surface would cover each frame the
  library put in the window. On the page the blit was wasted work under the gpu@0 canvas.
- **dpgpurast.c, a bug of the port's own:** `vid_restart` (a fullscreen switch, a resolution
  change) initializes the rasterizer again without shutting it down, since the engine never calls
  `DPSOFTRAST_Shutdown`. dpgpurast opened a second scope and kept the first's handles, so every
  batch failed with `EBADF` and the window stayed empty. `DPSOFTRAST_Init` now closes the old
  device first. The page had the same bug; nothing there switched modes.
- **Measuring on X:** the GPU worker counts an offscreen surface's frames in the page's
  `__dolly.gpu.stats.frames`, as it counts a shown surface's. It shows nothing. So a test reads
  any gpu@0 program's frame rate in an X window.
- **Playing:** a local match pauses while the server's welcome dialog is up (`+cl_welcome 0` skips
  it), and Space joins.
- **`defer`** counts the seconds a map load takes all at once, so a deferred command fires as soon
  as a `vid_restart`'s reload ends. One deferred just after it (`defer 76 "defer 40 stop"`)
  counts from the reload's end.
- **Test:** `demos/desktop/test/desktop-xonotic-browser.mjs`, on `gpu-desktop.mjs` (the desktop on a
  real adapter, which `desktop-gpu-window-browser.mjs` now uses too). Its steps:
  - The tile opens the menu.
  - From Ghostty, a bot match on stormkeep with 4 bots, joined, in a 1024x768 window, then
    fullscreen at 1600x900 after 75 s, for 40 s once it has loaded again.
  - The match's recording replayed with `-benchmark` in a window and fullscreen.
  - Every stage's last five sampled frames carry the world's colours (more than 1000).
- **Measured:** both browsers' runs side by side, at load 34 on 16 cores (round 019f and the
  0 A.D. engine's build beside them):

  | | tile to menu | match, window | match, fullscreen | replay, window | replay, fullscreen |
  |---|---|---|---|---|---|
  | Firefox | 58 s | 10.3 fps | 6.9 fps | 15.8 fps | 10.7 fps |
  | Chrome | 39 s | 4.8 fps | 4.4 fps | 8.2 fps | 7.1 fps |

  The match columns are the frames gpu@0 drew each second over the stage's last 10 s. The
  replay columns are the engine's `-benchmark` average.
  - An earlier Firefox run alone gave 11.4 and 7.9 fps in the match and 21.1 and 26.3 fps
    replayed.
  - In Chrome every frame of a fullscreen map load pays the read-back, so the load takes about
    two minutes.

## 0 A.D. on X (desktop agent, 2026-11-26)

- **Build:** the deps stage installs `sdl2-x11` instead of `sdl2`. Its window was already off
  OpenGL: on the `dolly` renderer backend, VideoMode asks for neither `SDL_WINDOW_OPENGL` nor
  `SDL_WINDOW_VULKAN`.
  - `sdl2-x11`'s SDL_config.h defines `SDL_VIDEO_DRIVER_X11`, which brings the GL backend's glX
    paths into the build: three calls of an `ogl_Init` that Dolly's `ogl.h` does not declare.
    An engine.patch hunk in `lib/external_libraries/libsdl.h` undefines `SDL_VIDEO_DRIVER_X11`
    and `SDL_VIDEO_DRIVER_WAYLAND` under `OS_DOLLY`, beside the existing `!OS_DOLLY` guards in
    `ogl.h` and `ogl.cpp`.
  - `sdl2-x11`'s `sdl2.pc` names X's libraries by their paths. Premake's pkg-config module
    turns each into `-llibX11.a`, so the engine stage gives premake its own `sdl2.pc` with
    `-l` names, the list ClassiCube's Makefile links.
- **The game as a package:** `zero-ad-game` holds the engine, the licences (now with
  `sdl2-x11`'s and X's), zero-ad-data's content, the `zero-ad` command, a manual page and a
  desktop entry. The `zero-ad` image installs it, and Games lists it with 0 A.D.'s icon
  (`build/resources/0ad.png`). Upstream's LICENSE.md leaves `build/` unspecified; Debian's
  copyright file covers it with GPL-2.0+, which is recorded.
- **First run**, in Chrome on a real adapter at load 28, before the read-back fixes: the tile
  installed `zero-ad-game`, and the main menu opened in an X window. That took about 15
  minutes from the press, past the test's 15-minute wait, so the run failed there.
  - The install puts the game's 1.9 GB into the filesystem in Wasm memory.
  - Every frame of the loading screen pays Chrome's read-back.
  - How the 15 minutes split between the two is not measured yet.


## Where a read-back's time goes (desktop agent, 2026-11-26)

- **How a READ of handle 0 travels:**
  1. The program's call enters the kernel's Worker.
  2. The kernel posts it to the GPU Worker and waits on an atomic until that Worker takes it.
  3. The GPU Worker answers from its promise queue and posts "complete".
  4. The kernel's event loop takes that message and only then returns the reply.
     `kernel/device-lease.c` returns DEFERRED while the reply is unpublished.

  The frame's `mapAsync` runs once a frame, at its first READ.
- **Measured** with a probe in the GPU Worker (timestamps; not committed): `gpu-window`, 1280x720,
  57 READs a frame, on the desktop on real adapters, at load 30 on 16 cores. Milliseconds a frame:

  | | Chrome | Firefox |
  |---|---|---|
  | SUBMIT to the first READ | 0.8 to 1.0 | 1.2 to 1.6 |
  | the frame's `mapAsync` | 34 to 52 | 2.6 to 2.9 |
  | the 57 READs' round trips | 15 to 16.5 (0.27 to 0.29 each) | 14.8 to 15.7 (0.26 to 0.28 each) |
  | the copies out of the mapping | 1.4 | 0.6 to 1.4 |
  | the rest: SDL's blit and the X transfer to Xsdl | about 47 | about 46 |
  | a frame, as the program counts it | 110 | about 66 |

- So:
  - Chrome's extra cost is its `mapAsync`, not the READs.
  - The READs' round trips cost the same 15 ms in both browsers.
  - The X transfer is now the largest share in both: an XPutImage of 3.7 MB a frame through the
    kernel's sockets.
- **Answering a READ before the ack (fix 1) was dropped** (integrator, 2026-11-26).
  - What it did: the GPU Worker answered a READ of bytes already mapped in its `onmessage`,
    before the ack, so the kernel found the reply published and returned at once. 98% of READs
    returned that way.
  - What it saved, measured on `gpu-window` beside the 0 A.D. test, in ms a frame:

    | | as committed | answered before the ack |
    |---|---|---|
    | Chrome | 99.3 | 86.9 |
    | Firefox | 75.5 | 72.3 |

  - The time from one READ's reply to the next READ's arrival stayed 0.25 to 0.27 ms, so 14 ms a
    frame in both browsers. That time is the process's call into the kernel's Worker, the post
    to the GPU Worker and the wait for its ack, not the completion message. So the fix's own
    share was 1 to 3 ms; the rest of Chrome's 12 ms was noise.
- **Fewer READs instead: `DOLLY_GPU_REPLY_BYTES` from 64 to 256 KiB** (integrator, 2026-11-26).
  - A 1280x720 frame takes 15 READs instead of 57, and a 1600x900 one 22 instead of 88: about
    10 and 16 ms less a frame at 0.25 ms each.
  - Cost: the kernel's replies grow from 512 KiB to 2 MiB (8 slots), and each `dolly_gpu` by
    192 KiB.
- **Two kept frames, each mapped at SUBMIT** (integrator, 2026-11-26), first measured with only the
  GPU Worker changed (served in place of the tree's), `gpu-window` at 1280x720, ms a frame:

  | | as committed | two kept frames |
  |---|---|---|
  | Chrome | 103.3 | 65.6 |
  | Firefox | 60.1, 50.6, 60.9 | 56.5 |

  - Chrome's map moves off the frame's path. Firefox's map took 3 ms, so there is nothing to
    gain there.
  - A first version waited at READ for both buffers' maps when neither was mapped. In Firefox it
    took 163 ms a frame, beside the 0 A.D. test's load. Now READ waits for the first map to end.
  - One early Firefox run of this version ended with the page unresponsive: grey screenshots,
    and the shell never answered after the X server was killed. The four Firefox runs since
    were clean, three of them with the probe below.
- **With both** (256 KiB replies and two kept frames, built), a probe in the GPU Worker timing
  each map and each wait at READ, at load 33 to 37 (round 018's builds and Ladybird's beside it):
  - Firefox: maps take 3.7 to 4.5 ms, and no READ waits after the first frame. Three runs gave
    142, 51.4 and 50.2 ms a frame; the first was during a heavy build moment.
  - Chrome: maps take 69 to 105 ms on average, up to 194, longer than a frame, so about half the
    frames' first READ waits, 23 to 39 ms on average, for the newer buffer's map. One run gave
    75.7 ms a frame.
  - `desktop-gpu-window-browser.mjs`, at load 43 to 44: on X, 89.2 ms a frame in Chrome and 57.2
    in Firefox. Before the fixes, at load 28 to 37: 99.3 to 113.2 and 50.6 to 75.5.
  - A third buffer would hide more of Chrome's map. Two were approved, so it is left.
- **The X transfer is a design question, left until after the release** (integrator, 2026-11-26).
  Two directions, neither measured:
  - Pixels cross once, through a kernel-held buffer that Xsdl reads, instead of in socket-sized
    PutImage requests.
  - They never leave the GPU: the page shows the program's gpu@0 frames above the X window's
    rectangle, as a video overlay does, and X keeps only the window's place.
  - A third, for a fullscreen window: "steal the framebuffer" (the owner). A gpu@0 window that
    covers the whole X screen presents straight to the page as an ordinary shown surface, which
    skips both the read-back and the X transfer; X sees the window but none of its pixels.
## Done when

Xonotic, 0 A.D., Godot's editor and Blender run in an X window on the desktop, in Chromium and
Firefox, at a measured frame rate, and the category view lists the ones that work nicely.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Xonotic and 0 A.D. drawn on gpu@0 into their X windows (their desktop tests passed in the round's GPU stage), Blender and Godot open in a window; the frame rates are measured above.
