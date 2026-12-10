# A simple Dolly window system: windows as files (/dev/win), composed on the GPU, a replaceable window manager, X as one client

- STATUS: OPEN
- PRIORITY: 200
- TAGS: display,desktop,design,gpu

## State (10 December 2026)

Open, not started. No release tag: the owner, "there is no rush with 0.1.11".

## The owner (10 December 2026)

"I want to keep things SIMPLE. It feels like wayland have added so much stuff. Each app has a buffer
of pixels, there are some windows with open/close/minimize, some generic taskbar and thats it? The
focus for me is simplicity in the unix spirit." After the sketch below: "Add it as a task, there is
no rush with 0.1.11. I like the idea you presented."

Background, the alternatives weighed (Plan 9's rio, SerenityOS's WindowServer, Wayland, X11) and
the GPU-resident model are in tasks/20261210-110930-gpu-resident-rendering/TASK.md.

## The design

**Windows are files (as Plan 9's rio).** Opening `/dev/win/new` gives a window directory
`/dev/win/N/`:
- `ctl`: write `title …`, `size W H`, `close`, `minimize`, `raise`; read the state.
- `frame`: write a frame of pixels with optional damage rectangles, or name a gpu@0 texture the
  window shows, so GPU apps render straight into it.
- `events`: read keys, the pointer in window coordinates, focus, and resize and close requests.
- Popups and menus: child windows placed relative to their parent.

Any program in any language uses plain file I/O. There is no protocol library.

**Mechanism apart from policy:**
- **The kernel and the page (mechanism):** the windows, their z-order, composing the visible ones on
  the GPU with decorations, presenting without a CPU round trip, and routing input to the focused
  window. Composition is the Mojo kernel library's first use (scale, composite, decorations,
  shadows: gpu-resident-rendering).
- **A small guest program, the window manager (policy):** the taskbar, placement, focus and
  minimize, by writing `ctl` files. It is replaceable.

**Apps don't change.** Their Dolly backends do, from holding the display lease to opening windows.
Those backends draw to display@0 today: GTK 4, Qt (Ladybird), SDL2, Godot, Blender (GHOST), Wine,
winit (the Craft apps, newera), Ghostty.

**The X server becomes one client:** one window showing its whole screen, so IceWM and every X
app keep working inside it.

**Left out on purpose:**
- drag and drop between apps;
- several outputs, fractional scaling;
- client-side decorations;
- subsurfaces other than popups;
- any capture protocol: the userspace is one trust domain.

**Kept minimal, because real toolkits need them:** popups, resize negotiation, focus, the
clipboard (clipboard@0) and IME text (input@0).

## Rules it lives under

- **A core change** (AGENTS.md, "Changing the core"):
  - display@0's contract and the kernel's `/dev/win`;
  - display.h reaches about 295 images through the base toolchains, so it is designed once and
    lands in one batch;
  - the contract's shape is the owner's decision.
- **The browser boundary:** composition and input routing on the page stay short and reviewable
  (docs/browser-boundary.md). Every window, texture and frame counts in quotas, and the page
  validates everything after complete Wasm compromise.

## Plan

1. **Design note:** the files and their formats, the display@0 contract change, quotas, what the
   page validates, the window manager's interface. For the owner to approve.
2. **Prototype (days):**
   - the windows as files;
   - page-side composition on WebGPU with decorations;
   - a taskbar window manager;
   - two or three apps through their backends, for example a GTK app, an SDL game, and Ghostty
     as a window;
   - measured against today's single-lease path.
3. **Migration (weeks):**
   - every backend;
   - GPU textures as window contents (with gpu-resident-rendering);
   - the X server as a client;
   - the desktop image moved over;
   - then one round.

## Done when

- Apps open, close, minimize and raise windows.
- A taskbar lists them.
- Each window's frames are composed on the GPU and presented with no CPU round trip.
- The X desktop runs inside one window.
- Browser tests pass 10 of 10 alone per browser.
- docs/display.md describes it.
