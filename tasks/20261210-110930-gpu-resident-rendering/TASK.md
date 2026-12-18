# Investigation: GPU-resident rendering, every surface and small buffer on the GPU, composed there and presented without a CPU round trip, on reusable Mojo kernels

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: gpu,display,graphics,investigation,design

## State (15 December 2026)

Question 1 measured for the X desktop and question 3 prototyped as the window system (lane B,
below; `tasks/20261210-112750-window-system/TASK.md`). The rest is open: the kernel library, the
upstream GPU backends, the SDL game, the terminal and Ladybird measured alone.

## The owner (10 December 2026)

"I feel the GPU stuff in mojo is very well done, are there any parts in the current stack that would
make sense to rewrite in mojo? Im thinking the framebuffer stuff etc. Usually its like openGL or
whatever rendering triangles or something, but here its just pixels in a buffer, I feel mojo should
be really good at that stuff?" Then: "What I am thinking is more on the SDL layer/X server layer in
this case. Also there would be reusable mojo kernel libraries etc instead of replacing whole
programs, reflect on this". Then: "I agree with the analysis but I think it's not deep enough. I'm
sort of imagining all the rendering and all different small buffers to exist on the GPU only, and
then individually updating the GPU framebuffer that gets rendered without a CPU roundtrip. Does that
make sense? I want to fill this as some kind of investigation task. I just feel we're stuck with so
much old stuff because its simple and it works, and that mojo is a good way to solve those problems
in a modular way with reusable kernels etc."

## Today's path (to be measured, not assumed)

- Producers write pixels on the CPU, in Wasm: Ghostty's glyphs; the X server through fb and
  pixman; SDL's software renderer; cairo; Skia in Ladybird.
- A finished frame lands in one of display@0's two framebuffers in kernel memory.
- The page (`host/display/display.mjs`):
  - copies the whole frame out of shared memory into an ImageData;
  - sets the alpha byte of every pixel in a JS loop (about 2 million at 1080p);
  - calls `putImageData` on a 2D canvas.

  That happens every frame, with no damage regions.
- GPU programs (Godot, PhotoCraft, the office apps through wgpu, Mojo kernels) already render
  through gpu@0's packets on its own canvas. The 2D software stacks are the gap.

## The idea

All rendering state lives on the GPU: surfaces, windows, pixmaps, SDL textures, glyph atlases,
images, video frames. Programs send batched drawing commands (fill, copy, composite, glyph runs,
uploads of new image data only). The screen is composed on the GPU from the surfaces that changed,
and presented to the canvas directly, with no readback. This is what Chrome's compositor, Wayland
compositors and Core Animation do.

The pixel operations are a small, generic set, written once as reusable Mojo kernels and shared
by every layer that needs them, rather than replacing programs:
- fill, copy and blit with clipping, scale;
- format conversion, including YUV to RGB for video;
- Porter-Duff composite with masks (XRender, glyphs);
- gradients, blur and shadows.

## Questions to answer

1. **Where the time goes today,** measured per frame, split into producing pixels, copying,
   presenting, and the page's alpha loop and `putImageData`. On:
   - the X desktop with a GTK app;
   - an SDL game;
   - the terminal;
   - Ladybird.
2. **Which upstream GPU backends could already run on Dolly's WebGPU** (Dawn and wgpu are
   ported): Skia Graphite on Dawn (Ladybird), GTK 4's GSK renderers, SDL3's GPU API, Qt's RHI,
   Ghostty's own GPU renderers, glamor in the X server. Upstream first. Mojo kernels are for the
   layers that have no suitable GPU path: the X server's core and Render, SDL2's renderer, pixman
   and cairo users, ffmpeg's swscale.
3. **The design of a GPU-resident display, as one generic contract** (AGENTS.md, "Changing the
   core"):
   - surfaces as gpu@0 resources, shared between processes through kernel-mediated handles,
     like dma-buf, so an X server or compositor can compose clients' surfaces;
   - presenting a GPU texture as display@0's frame, joining the two canvases;
   - damage regions;
   - a software fallback where there is no adapter;
   - quotas for every new resource kind;
   - what the page must validate after complete Wasm compromise.
4. **The Mojo kernel library:**
   - the primitive set and its C interface;
   - WGSL as the shipped artifact, dispatched by a small C library over gpu@0, so Mojo's runtime
     never links into Xorg or SDL;
   - one kernel source for the GPU and the CPU fallback, if Mojo's CPU code serves;
   - batching, so per-operation cost is amortized: a gpu@0 wait costs 0.15-0.3 ms in Chrome and
     about 1 ms in Firefox (firefox-gpu-slower);
   - packaging as a package, not the seed.
5. **The hard parts:**
   - thousands of tiny operations per frame;
   - readbacks (XGetImage, SDL_RenderReadPixels, screenshots) and software fallbacks causing a
     download, compute, upload ping-pong;
   - allocating many small surfaces (atlases, sub-allocation) within WebGPU's limits;
   - Firefox's slower shader compiler (pipeline caching);
   - blending precision in tests.
6. **A prototype that measures it.** For example, an SDL render driver on the kernel library with
   textures resident on the GPU and presented directly, on one SDL game, against today's path; and
   a throughput microbenchmark of batched primitives.

## Measured (lane B, 15 December 2026)

Xvfb `:154`, Chrome 156 and Firefox 159.0.1, RTX 5070, medians. Evidence:
`work/evidence-2026-12-15/window-system/` (`x-desktop.mjs`, `bench.c`, `measure-ws.mjs`).

**Today's path, the X desktop at 1600×900** (Ghostty typed into, a window dragged):
- The page's paint of each frame, from an instrumented `display.mjs` served in its place:

  | Part | Chrome | Firefox |
  | --- | ---: | ---: |
  | Copy out of shared memory | 0.60 ms | 0.50 ms |
  | The alpha pass | 0.96 ms | 0.78 ms |
  | `putImageData` | 0.37 ms | 0.42 ms |

  About 2 ms of the runtime Worker's time a frame, 2.5-2.7 ms at the 95th percentile, whatever
  changed. Typing ran at 38-39 frames/s, a drag at 43-50.
- A program's `present` of a whole frame (display@0's copies into the kernel) took 1.0 ms.
- Copies of the whole frame (5.76 MB): SDL's surface into the display library's buffer, the
  buffer into packets, the packets into the kernel's mailbox, the mailbox into the framebuffer,
  the framebuffer into an ImageData, `putImageData`. Six a frame, plus the alpha pass, for a key's
  glyph.
- Not measured: what the producers take (the X server's fb and pixman, GTK, Ghostty's glyphs), an
  SDL game, the terminal alone, Ladybird.

**The window system's path** (frames as files, composed on gpu@0 by a program):
- Only the rows that change move: the program's `pwrite`, the manager's `pread`, gpu@0's
  `WRITE_BUFFER`. One render pass per rectangle composes them, on the GPU. The page copies
  nothing.
- 16 changed rows are on the screen at the next display frame in both browsers: 16.9-17.0 ms
  from damage to the manager's FRAME, 57-60 frames/s.
- A whole 1600×900 frame each frame: Chrome 24-25 ms (42-45 frames/s), Firefox 16.9 ms (59.5).
  Chrome's `writeBuffer` of 5.76 MB a frame is the difference. Programs that redraw everything
  are where GPU-resident surfaces pay: a window naming a texture of its program's gpu@0 scope.
  That is one lookup in the GPU Worker, which holds every scope on one device.

**What this says:**
- Composition on the GPU from damaged rows already removes the page's per-frame cost (about 2 ms
  of copies and alpha) and the five whole-frame copies.
- Moving the producers' drawing itself to the GPU (the kernel library, upstream GPU backends) is
  the next gain, and matters for programs that change most of their pixels each frame.
- The compositor needs no new contract: storage buffers, one pipeline, a render pass a rectangle.
  Mojo kernels are not needed for it.

## Wayland as the surface protocol (the owner, 10 December 2026)

"Speaking of wayland, a while ago I chose X11 over wayland. Now at this point what would the
benefits of wayland actually be? ... Does it make sense to port as a comparison?"

- **Why X11 was chosen** (sockets-module, 7 October): an X server needs only a byte stream and
  `poll`. Wayland also needs:
  - descriptor passing over sockets (SCM_RIGHTS);
  - memory that two processes both see (wl_shm), where Dolly's `mmap` copies and each process
    has its own Wasm memory (docs/process-model.md);
  - `epoll`, `timerfd` and `eventfd`.
- **Wayland's model is the model this investigation describes:** clients render into their own
  buffers, the compositor composes them with damage regions and frame callbacks, and the server
  draws nothing. Its linux-dmabuf protocol shares GPU buffers by handle, which needs no shared CPU
  memory: gpu@0 surfaces shared through kernel handles would be exactly that.
- **To compare, as part of question 3:**
  - (a) Wayland with GPU surfaces by handle, wl_shm only as a copy-on-commit fallback, X clients
    through Xwayland;
  - (b) X11 kept, with Composite and a Dolly GPU driver (an EXA- or glamor-like path on the
    kernels);
  - (c) a Dolly-native surface contract reached through toolkits' own backends (SDL, GTK, Skia).
- **For each:**
  - the core changes it needs, and what they rebuild;
  - which compositor or server would carry it (weston, a wlroots one such as cage, a smithay
    one, or Xorg);
  - which apps it serves without changes.
- **A port as a prototype only if the comparison favors (a).** Then the smallest compositor that
  shows GPU surfaces end to end.

## A simple Dolly window system, the owner's direction (10 December 2026)

"Are there other alternatives? How hard is it to build a new one? I'm leaning towards the GPU model,
but I want to keep things SIMPLE. It feels like wayland have added so much stuff. Each app has a
buffer of pixels, there are some windows with open/close/minimize, some generic taskbar and thats
it? The focus for me is simplicity in the unix spirit."

**Other systems, for reference:**
- Plan 9's rio and /dev/draw: windows are files, served by a small file server. The closest to the
  Unix spirit.
- SerenityOS's WindowServer: shared bitmaps and a small protocol (Ladybird's own heritage).
- Haiku's app_server.
- Arcan: powerful, not simple.
- DirectFB: dead.
- Wayland compositors (weston, cage, sway, smithay's) and X11.

**What Dolly already has:**
- display@0 shows one program at a time (the display lease).
- Dolly-owned backends draw to it from GTK 4, Qt (Ladybird), SDL2, Godot, Blender (GHOST), Wine,
  winit (the Craft apps), Ghostty and the X server itself.
- So the step to a window system is from one lease to many windows. Apps don't change; their Dolly
  backends do.

**The sketch: windows as files (rio-like), mechanism separate from policy:**
- Opening `/dev/win/new` gives a window directory `/dev/win/N/`:
  - `ctl`: write `title …`, `size W H`, `close`, `minimize`, `raise`; read the state;
  - `frame`: write a frame of pixels with optional damage rectangles, or name a gpu@0 texture the
    window shows (GPU-resident apps render straight into it);
  - `events`: read keys, pointer in window coordinates, focus, resize and close requests;
  - popups and menus as child windows placed relative to their parent (GTK menus, tooltips).
- Any program in any language uses plain file I/O. There is no protocol library.
- **Mechanism (the kernel and the page):** the windows, their z-order, composing visible windows on
  the GPU with decorations, presenting, and routing input to the focused window.
- **Policy (a small guest program, the window manager):** the taskbar, placement, focus and
  minimize, by writing `ctl` files. It is replaceable, as a Unix window manager is.
- **The compositor's work is the kernel library's first use:** scale, composite, decorations,
  shadows.
- **The X server becomes one client:** one window that shows its whole screen, so IceWM and every
  X app keep working inside it. Rootless later, if wanted.

**Left out on purpose:**
- drag and drop between apps;
- several outputs, fractional scaling;
- client-side decorations (decorations are the compositor's, uniform);
- subsurfaces other than popups;
- any capture protocol: the userspace is one trust domain.

**What irreducibly remains for real toolkits,** and is kept minimal: popups, resize negotiation,
focus, the clipboard (clipboard@0 exists) and IME text (input@0 has it).

**How hard, to be checked by the investigation:**
- A prototype of a few days: the windows as files, page-side composition, decorations, a taskbar,
  and two or three apps through their backends.
- A migration of weeks: every backend, GPU textures as window contents, the X server as a client.
- A core change: display@0's contract and the kernel's files. display.h is installed by the base
  toolchains, so about 295 images rebuild. It is designed once, with the owner deciding its shape,
  and lands in one batch.

The comparison in question 3 weighs this, as (c) made concrete, against Wayland (a) and X11 kept
(b).

## Done when

- The measurements, the survey, the design with the contracts it would change and what each
  rebuilds, the kernel library's shape, and the prototype's numbers are written here.
- A recommendation follows: what to build, in which batch, and what not to.
- The owner decides. The API's shape is the owner's decision (AGENTS.md).

## Closed (18 December 2026, 18:59)

Not done: the investigation is written; its next step is gpu-newest-frame and shared surfaces, which are under way.
