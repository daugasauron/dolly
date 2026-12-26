# ArtCraft's apps

[PhotoCraft](../photocraft/README.md), [GridCraft](../gridcraft/README.md),
[WordCraft](../wordcraft/README.md) and [DeckCraft](../deckcraft/README.md), ArtCraft's image
editor, spreadsheet, word processor and presentation app, share one stack: egui on wgpu and winit,
from ArtCraft's forks, and its craft-libs. Here are what Dolly adds to it for them, and the
staging that prepares an app's sources for an offline Cargo build in Dolly.

## Images

- `zenity`: the file and message dialogs the apps run, as rfd does.

## Platforms

- winit ([`platform/winit`](platform/winit), selected by `winit.patch`): one window, the page's
  canvas, through the `display@0` and `input@0` leases. Records name keys as a browser's
  KeyboardEvent does, so the web platform's key tables read them; composed and pasted text is
  committed as an input method's. A thread of the window's own waits for each record, so the
  loop waits on one condition for records, other threads' events and its deadline. While the
  window has the page its Ctrl+C is Copy, not the terminal's interrupt key (`ISIG` off). The system's
  appearance it reports is dark, as Dolly's terminal is: an app that follows it opens dark. Where
  `DISPLAY` names an X server (the `desktop` image), the window is one of its windows instead, through
  [`x11-window`](../x11/README.md), whose records are `input@0`'s: the window manager moves,
  resizes and closes it.
- wgpu ([`platform/wgpu`](platform/wgpu), installed in its `backend/dolly` by `wgpu.patch`): the
  browser's WebGPU through `gpu@0`'s explicit records, which keep WebGPU's object model as wgpu's
  API does, as a custom backend that `Instance::new` takes for `BROWSER_WEBGPU`. Creations and queue
  writes go to the scope's packet as they are made; a command buffer's records, and the objects
  they name, wait until it is submitted, and SUBMIT presents the surface it drew on. Shaders are
  WGSL; there are no automatic pipeline layouts, mapped writes are writes from a copy on unmap, and
  WebGPU's validation errors arrive with the next WAIT (`docs/gpu.md`). An X window's surface
  is a texture of its own: at each present it is copied to a buffer, read back and put in the
  window, which sends the X server what changed.
- raw-window-handle names the window between them (`raw-window-handle.patch`).
- rfd's dialogs are the `zenity` command, as its Linux backend's are without a desktop portal
  (`rfd.patch`; `rfd-0.18.0.patch` also puts 0.18's web cfgs back on wasm32, as 0.17's were,
  since Dolly's target is of the `wasm` family too); [`zenity`](zenity) is an egui program on the same platforms, which takes the page
  from the program that runs it and gives it back when it exits. It is a package of its own, which
  every app installs, compiled in GridCraft's workspace (7 minutes in the image build).
- Copy and paste are the page's clipboard (`clipboard@0`, [input](../../docs/display.md)):
  arboard holds it for the process (`arboard.patch`), so egui's Ctrl+C and Ctrl+X reach the
  browser's clipboard and its Ctrl+V reads what the user pasted. In an X window they are X's
  CLIPBOARD selection, through `x11-window`, which the desktop's `x11-clipboard` joins with the
  page's: between the apps, Ghostty and the browser alike. `open` uses a Unix desktop's
  openers, which Dolly does not have (`open-*.patch`).
- `blocking` runs its tasks on threads of its own, as Dolly has them (`blocking.patch`): its
  WASM case, which assumes none, panicked, and the panic aborts the app, in zbus's D-Bus
  connection, which WordCraft opens at start to follow the desktop's animation setting.
- cpal, with which DeckCraft plays the sound of a slide's media, has its null host on Dolly
  (`cpal-0.16.0.patch`): its Emscripten host is Web Audio through wasm-bindgen, the page's
  JavaScript, which Dolly gives programs none of. DeckCraft finds no audio output device; no cpal
  host plays through `audio@0` yet.
- On the page, which has no window manager, Ctrl+Alt+W asks the window to close, as IceWM's
  chord does on the desktop, and so does the browser's Back, a phone's way.

## What a save would lose

Before GridCraft, WordCraft or DeckCraft saves over the file it opened, for the first time, it opens that
file again, writes it to memory unchanged and compares the two ([`kept.rs`](kept.rs)): grouped drawings in
a workbook, the date and number on a presentation's notes pages. Where this file would lose something it
asks: save a copy, save over it, do not save. `gridcraft-cli`, `wordcraft-cli` and `deckcraft-cli convert`
say it on stderr ([test](test/kept-gpu-browser.mjs), on the GPU, in Chrome and Firefox).

## Sources

[`craft_sources.py`](craft_sources.py) stages an app's archive, the git dependencies its lock
names (the app's `config/sources.json`), each referenced as a path in its checkout, and every crate
vendored, with Dolly's platforms in ArtCraft's winit fork where the lock names it, else in
crates.io's winit, and Dolly's target patched into the
crates that lack it
([`config/patches`](config/patches): `CRATE-VERSION.patch` for that version, else `CRATE.patch`;
ring's and rustix's are the [Rust demo's](../rust/README.md)).
