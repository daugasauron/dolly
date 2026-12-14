# A simple Dolly window system: windows as files (/dev/win), composed on the GPU, a replaceable window manager, X as one client

- STATUS: OPEN
- PRIORITY: 200
- TAGS: display,desktop,design,gpu

## State (15 December 2026)

Designed and prototyped on `feature/window-system` (lane B, night of 14 to 15 December), below:
- the kernel's `/dev/win`;
- two managers over it, a desktop's (`wm`) and a phone's (`phone-shell`), both programs on
  today's gpu@0, input@0 and touch@0;
- browser tests in Chrome and Firefox. `demos/windows/test/windows-browser.mjs` and
  `phone-shell-browser.mjs` each passed 10 of 10 alone per browser, 22:53-23:20 on 14 December
  (`work/evidence-2026-12-15/window-system/ten.log`, `ten/`).
- Screenshots: `shot-wm.png`, `shot-phone-home.png`, `shot-phone-app.png`,
  `shot-phone-switcher.png` there.
- Existing SDL programs run unchanged under both managers (15 December). SDL2's Dolly driver
  opens a window of `/dev/win` when `DOLLY_WINDOWS` is set, which `wm` and `phone-shell` set for
  what they start. `demos/windows/test/sdl-windows-browser.mjs` runs Dear ImGui's upstream SDL2
  example (`imgui-demo`), and in each case a click or tap folds the example's "Hello, world!"
  window:
  - two under `wm`, each closed by its close box;
  - one under the phone shell at the screen's size, closed from the switcher;
  - the X server (Xsdl, an SDL program) as one window under `wm`, the same example inside it as
    an X client (`imgui-x11`), the click passing through both. Its close box ends X: Xsdl
    takes a manager's close as SIGTERM.
  All three passed in Chrome and Firefox, 02:54-02:59 on 15 December (`sdl-imgui-*.png`,
  `sdl-x-under-wm-cpu.png` on the CPU path).
- After main's round 11o was merged in, `sdl-windows-browser.mjs`, `windows-browser.mjs` and
  `phone-shell-browser.mjs` passed 10 of 10 alone per browser, 60 of 60, 02:59-05:30 on 15
  December (`series.log`, `series/`).

Waiting for the owner: the files' shape is the contract to approve. Not merged. The kernel part
rebuilds no image (`scripts/core-impact.sh`: none).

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
winit (the Craft apps), Ghostty.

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

## The design, worked out (lane B, 15 December 2026)

One change from the sketch above: **the window manager composes**, not the page. The kernel keeps
what a window is, and a program, the manager, does everything else on today's contracts:
- placement, focus and decorations;
- composing the windows on gpu@0's surface;
- routing input@0's and touch@0's records.

Why:
- nothing new crosses the browser boundary: no page code, import, mailbox or message;
- composition is policy as much as placement (a desktop's frames, a phone's switcher), so it is
  replaced with the manager;
- the kernel part is small and in Wasm, outside the perimeter.

The cost is two copies more of the rows that change (the manager reads them and uploads them),
measured below.

**The files** (`kernel/windows.c`, about 330 lines):

| File | The window's program | The manager |
| --- | --- | --- |
| `/dev/win/new` | Opened: a new window N. The descriptor is its ctl, and the window lasts while one is open (exit and kill end it). | - |
| ctl (that descriptor) | Writes lines `title TEXT`, `size W H`, `damage X Y W H`; reads `N W H TITLE`. | - |
| `/dev/win/N/frame` | A regular file of W×H×4 bytes, RGBA rows top to bottom: writes the rows it drew. | Reads the rows named as damage. |
| `/dev/win/N/events` | A pipe: reads 128-byte input@0 records, the pointer in window pixels. | Writes them. |
| `/dev/win/N/ctl` | Opened by anyone: the state line once, as `/proc/processes`. | - |
| `/dev/win/wm` | - | One at a time. Reads `new N W H TITLE`, `ctl N W H TITLE`, `damage N X Y W H`, `gone N`, each window's changes merged until read, so it never overflows. A new manager is told of every window: a manager restarts without losing them. |

The events beyond input@0's own (`demos/windows/win.h`):
- the manager asks for a size with input@0's SURFACE record;
- CLOSE asks the window to close;
- FRAME: its last damage is on the screen, so an animating program draws its next frame then. It
  is Wayland's frame callback: pacing at the display's rate.
- SHOWN 0 or 1: a program may stop drawing while hidden, and a hidden window gets no FRAME;
- BACK: a phone's back gesture;
- INSETS: the left, top, right and bottom edges the manager covers (a gesture bar, an on-screen
  keyboard).

**Copies.** Today the X desktop copies the whole 1600×900 frame (5.76 MB) about six times a frame,
whatever changed:
- SDL's surface into the display library's buffer;
- that buffer into 1 MiB packets;
- the packets into the kernel's mailbox;
- the mailbox into the framebuffer;
- the framebuffer into an ImageData, then an alpha pass;
- `putImageData` into the canvas.

Through `/dev/win` only the changed rows move:
- the program's `pwrite` into the frame file (packet, file);
- the manager's `pread` (file, packet);
- gpu@0's `WRITE_BUFFER` (packet, `queue.writeBuffer`).

The GPU composes, and the page copies nothing.

**Measured** (Xvfb `:154`, Chrome 156 and Firefox 159.0.1, RTX 5070; medians; evidence in
`work/evidence-2026-12-15/window-system/`).

The X desktop today, the page's paint of each 1600×900 frame (`x-desktop.mjs`, an instrumented
display.mjs served in its place):

| Measure | Chrome | Firefox |
| --- | ---: | ---: |
| Copy out of shared memory | 0.60 ms | 0.50 ms |
| The alpha pass | 0.96 ms | 0.78 ms |
| `putImageData` | 0.37 ms | 0.42 ms |
| Paint, 95th percentile | 2.5 ms | 2.7 ms |
| Frames/s typing in Ghostty, a key every 20 ms | 38 | 39 |
| Frames/s dragging a window | 43 | 50 |

What a program waits for a frame (`bench.c`):

| Path | Chrome | Firefox |
| --- | ---: | ---: |
| display@0, a full 1600×900 `present` (the copies into the kernel) | 1.0 ms, 59 frames/s paced | 1.0 ms, 59 frames/s |
| `/dev/win`, a full 1600×900 frame until FRAME | 24-25 ms, 42-45 frames/s | 16.9 ms, 59.5 frames/s |
| `/dev/win`, 16 rows (a line of text) until FRAME | 16.9 ms, 57 frames/s | 17.0 ms, 59.6 frames/s |
| `/dev/win`, the test windows' animation (damage to FRAME), p95 | 16.5 ms, 22-24 ms | 16.9 ms, 20-22 ms |

- A line of text is shown at the next display frame in both browsers.
- A whole new frame each frame is slower in Chrome (its `writeBuffer` of 5.76 MB a frame).
  Programs that redraw everything (games, video) want GPU textures as window contents (below).

**The desktop manager** (`demos/windows/wm.c`, over `compose.c`, the composition both managers
share):
- cascaded windows, a title bar with minimize and close boxes, a taskbar;
- a press focuses and raises a window, then goes to it; the title bar drags it;
- keys go to the focused window, the pointer to the window under it, or to the one it was pressed
  in until release.

One process orders the press, the focus change and the keys after them, so the first key after a
focus-changing click cannot reach the old window (x11-lost-keys' fault inside X).

**A phone shell over the same files** (the owner, 15 December: "something similar to X11 but for
phones, where the app takes fullscreen and you can use familiar swipe patterns to switch between
apps"). `demos/windows/phone-shell.c`, the same apps, unchanged:
- one app at a time, at the screen's size (SURFACE), with the gesture bar's INSETS;
- a home screen of tiles that start programs; a switcher of every app, scaled live from its
  buffer, with no capture contract: the frames are files;
- in the switcher both apps are SHOWN and draw; elsewhere only the app in front does.
- The shell holds touch@0. Gestures that start at an edge are its own:
  - up from the bottom edge: a short swipe goes home, a long one to the switcher;
  - along the bottom edge: the app used before;
  - in from a side: BACK to the app.
- Other fingers reach the app as pointer records. An app that reads fingers would ask for touch@0
  records instead, with a ctl line (not built).
- A turn or resize of the page is input@0's SURFACE: every app gets the new size.

**Polled, and on the CPU** (later on 15 December):
- **Waiting in poll.** A module may answer a file of its own in /dev (`dolly_kernel_module.device_file`).
  `/dev/input` and `/dev/touch` give the records of the lease their opener holds, from a
  descriptor `poll` waits on. Both managers now wait on them and `/dev/win/wm` together.
  - Kernel only, no image rebuilds: Gap 1 (b) below, built.
  - Measured idle CPU (`idle-cpu.mjs`): the browser's processes over 20 idle seconds, wm with one
    window that drew once. No difference was measurable: Chrome 0.24-0.30 s reading input every
    4 ms against 0.20-0.26 s in poll; Firefox 0.34 against 0.31-0.37.
  - So the gain is not CPU. It is the up to 4 ms a window's change waited while the manager slept
    in input@0's read, and one wait instead of two.
- **Composing on the CPU.** Where gpu@0 has no adapter (`ENODEV`), `compose.c` draws the same
  rectangles into the display lease's frames. Both tests run both ways in both browsers.

**On an emulated phone** (Android 17, its Chrome 145, KVM, three-button navigation: the touch lab's
AVD run read-only; `work/evidence-2026-12-15/phone-emulator/`):
- Setup:
  - the default image from lane B's tree (adb reverse);
  - `nena enable gpu touch http`;
  - the binaries compiled in a desktop session;
  - fingers through Android's input manager (`input touchscreen`).
- Chrome on this emulator gives no WebGPU adapter, so this was the CPU path.
- Results:
  - **The apps and gestures work** (`phone-1-home.png` to `phone-7-…png`):
    - home tiles with their labels;
    - a tile starts its app full screen, with SURFACE and INSETS 0 0 0 48;
    - a short swipe up goes home, a long one to the switcher;
    - a card brings its app back; a card swiped up closes it;
    - a left-edge swipe reached the app as BACK, and the page stayed;
    - both apps closed and the shell ended 0.
  - **Touch to frame**: from a gesture's last touch event in the page to the frame it brought,
    5-180 ms, median 15 ms (14 transitions, `checks.mjs`).
  - **The on-screen keyboard shrinks the canvas**, as the page's
    `interactive-widget=resizes-content` asks: 1079×2063 to 1079×1215 device pixels (innerHeight
    786 to 498 CSS pixels). A lease holder gets that as SURFACE.
- **Found, and what became of it** (each a test in `phone-shell-browser.mjs`, which passed in both
  browsers, both ways):
  1. **Keyboard.** While the shell held touch@0, the page's bar showed only touch@0's buttons, so
     nothing opened the keyboard for an app.
     - Now the page shows its Keyboard beside a holder's buttons. A holder that shows none (a
       game) still gets no bar.
     - The shell shows one button, Back.
     - Page side: `host/input/input.mjs`.
  2. **Back.** On a phone with gesture navigation Android takes side-edge swipes as its own Back,
     and Chrome lets a page exclude no edge. This emulator aborts when gesture navigation is on, so
     it was not tried.
     - Now the browser's Back reaches the lease holder as the key BrowserBack, once for each press
       on the page. The press adds one history entry, which Back takes again; it goes when the
       lease ends.
     - The shell makes it the app's back.
     - Page side: `host/input/input.mjs`.
  3. **The corner notes covered the bar.** On the phone, "No GPU …"'s link lay over the bar's
     buttons, so a tap on Back opened the link.
     - Now the notes sit in the frame's cell, above the bar: `page/browser.mjs`, one CSS line.
     - The indicators, gpu-indicator, phone and touch tests pass.
  4. **SURFACE alternates** at each app switch on the phone: the canvas's box goes from 411 to
     412 CSS pixels and back within 150 ms (8 times in a minute, `checks4.mjs`), each a refit of
     the apps.
     - Earlier runs had three Dolly tabs open, one per `am start`, which made it worse.
     - Cause not found. Open.
  5. **Memory.** The CPU path no longer keeps a copy of each window: it reads the rows from the
     frame file into the frame it composes, so the manager's share of a full-screen window is gone.
     The failure stays, though:
     - under the shell on the emulated phone, an app's first frame of 8.5 MB fails to allocate
       (ENOMEM), with one tab and one app;
     - the same binary run alone allocated it, and a lone process allocated 1.5 GB in 64 MB steps.
     So the window system's copies are not the cause. Open: its own task, with these scripts.

**Changes for the owner's decision** (feature/window-system):

| Change | Where | Rebuilds |
| --- | --- | --- |
| `/dev/win`: windows as files | `kernel/windows.c`, the open hook in `kernel/process-kernel.c` | none (kernel only) |
| `/dev/input`, `/dev/touch`: a lease's records from a descriptor `poll` waits on; a module may answer a file of its own in /dev | `dolly_kernel_module.device_file`, `host/input/kernel.c`, `host/touch/kernel.c` | none (kernel only) |
| Keyboard beside a touch holder's buttons | `host/input/input.mjs` | none (page) |
| The browser's Back as the lease holder's BrowserBack, once a press | `host/input/input.mjs` | none (page) |
| The page's corner notes above the bar | `page/browser.mjs` | none (page) |
| The managers, the composition, the tests | `demos/windows/` | none: no image reads them yet |

**How the rest fits:**
- **display@0's lease stays** for one program that owns the screen (a game, Godot's editor). A
  manager takes it too, for the screen's size and to rest the terminal. A program sees a manager
  by its environment, as X programs see `DISPLAY`, and opens a window, or else takes the lease:
  one build, chosen at start (the owner, 23 November).
- **SDL2** (done): its Dolly driver writes the changed rows to the window's frame file and reads
  its events, the records it already decodes, plus CLOSE, SHOWN and BACK (SDL's window close,
  shown/hidden and `AC_BACK`). Under a manager it has no one-window limit. The pointer's shape
  and relative mode stay the manager's.
- **The X server** is one window showing its screen (Xsdl over SDL, done): IceWM and every X app
  inside it.
- **GTK 4, Qt, Godot, Wine, winit**: their Dolly backends change the same way, each from lease to
  window.
- **The terminal**: the resident Ghostty stays the boot terminal. A terminal window is a program
  (libghostty-vt drawing into a frame file).
- **GPU programs** read their frames back today (an offscreen surface) to put them in an X
  window: the CPU round trip. The same readback can be written to a frame file at once. Without
  it, one gpu@0 addition: a window names a texture of its program's scope, and the manager's
  scope samples it. It is one device in one Worker, so this is a lookup. It grants nothing, since
  scopes are the userspace's, and its bytes are counted already. That is the GPU-resident step
  (gpu-resident-rendering), and a page change.

**The perimeter:** unchanged.
- The window table is kernel memory, assumed compromised like the rest.
- The managers' packets are any program's, bounded and checked by gpu@0.
- Windows count in kernel memory (`ENOSPC`, `ENOMEM`), their buffers in gpu@0's bytes.

**Gaps found, candidates for the core batch:**
1. **input@0's and touch@0's leases are no descriptors.**
   - Today a manager cannot wait on them and on `/dev/win/wm` at once, so it reads input every 4 ms
     while idle: a wakeup and a call each time, and up to 4 ms before a window's damage is seen.
   - Choice (a): a pollable descriptor from each lease, a new operation in `input.h` and `touch.h`.
     Those headers are in the seed and the modules' ABI digests change: every image, one round.
   - Choice (b), proposed: the lease holder opens `/dev/input` (and `/dev/touch`) and reads the
     same records from a descriptor that `poll` waits on. Kernel only (host/input/kernel.c,
     host/touch/kernel.c, the open hook): no image rebuilds.
2. **The on-screen keyboard.**
   - No inset is needed. The page's viewport is `interactive-widget=resizes-content`, so the
     keyboard shrinks the canvas, and the manager gets input@0's SURFACE and fits the app above it.
     This is read from the code and not yet seen on a phone (the emulator's next run).
   - An app cannot ask for the keyboard. Browsers open it only from a user's tap, which is the
     page's Keyboard button today. No core change can do better.
3. **Titles**: the managers draw no text yet. IosevkaTerm with stb_truetype, as the display
   library draws it, is the way, in the managers (no core change).

**Next, in order:**
1. The owner approves the files.
2. The desktop image's X under `wm`: its init starts Xsdl and its clients itself.
3. GTK 4's and Qt's backends.
4. Gap 1 (b) with the kernel part, in one core batch.
5. docs/display.md.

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
