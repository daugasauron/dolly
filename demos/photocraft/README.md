# PhotoCraft

[PhotoCraft](https://github.com/storytold/photocraft) 0.20.1, an image editor in Rust, built
inside Dolly by Cargo from its pinned sources, offline, as the `photocraft` package: the desktop
app on the page and its command line. Its window is egui's on wgpu and winit, which here run on
platforms of Dolly's own, as Godot runs on its platform and RenderingDevice driver
([task](../../tasks/20261110-225500-photocraft/TASK.md)).

In Chrome on an NVIDIA GPU (2026-11-11) the page shows PhotoCraft 4 s after it loads, the Great
Wave (3859 by 2594) drawn by its GPU canvas on `gpu@0`; Ctrl+I inverts it, and quitting saves it
through zenity's dialog and PhotoCraft's JPEG options
([test](test/photocraft-gpu-browser.mjs)); a frame follows a move of the pointer over its menus
in 14 ms at the median, 16 at the 90th percentile (30 moves). Cargo compiles the package in 28 minutes in the image
build; its dialogs are the `zenity` package's ([craft](../craft/README.md)), which the same test
passed with in Chrome and Firefox on 2026-12-03. The update check finds no network, as Dolly gives
programs none.
Text copied outside the page pastes into the New Layer dialog's name, and the field's Ctrl+C
gives it back to the browser's clipboard (the same test, Chrome and Firefox, 2026-11-13). On a
touchscreen with no fine pointer a tap lands on the window's pixel under the finger, also once the
page's bar has come below the canvas and left the window less room
([test](test/photocraft-touch-browser.mjs), Chrome, 2026-11-18).

On the desktop, PhotoCraft is a tile in amy's Media category, whose install opens its window in
IceWM's frame ([test](../desktop/test/desktop-category-apps-browser.mjs)).

## Images

- `photocraft`: PhotoCraft, Hokusai's Great Wave and `photocraft-cli`; it installs `zenity`.
- `photocraft-photos`: PhotoCraft on the page with the Great Wave open; quitting leaves a shell.

## Platforms

PhotoCraft runs on the platforms Dolly gives ArtCraft's apps in winit and wgpu, with rfd's dialogs
as zenity and the page's clipboard ([craft](../craft/README.md)). Its own:

- File › Open is the browser's file picker (`upload@0`), as in PhotoCraft's own web build: the
  page keeps the file's name, so the document is `upload` with the extension its bytes show. Each
  file a save writes into Dolly is offered to the browser as well (`download@0`): the page shows
  its Save button ([`platform`](platform); the C calls are a crate of their own, as PhotoCraft
  keeps its one other `unsafe` crate).
- Without a WebGPU adapter PhotoCraft says it needs WebGPU and quits: its CPU renderer's window
  is a wgpu surface too, and Dolly's wgpu has the browser's WebGPU alone. Where its GPU renderer
  fails with an adapter, it starts itself again with `--safe-gpu` and waits for that second
  PhotoCraft, so the page's foreground job, which alone gets the display, lasts until it quits
  (`photocraft.patch`).

## Sources

[`prepare-photocraft-sources.py`](prepare-photocraft-sources.py) stages PhotoCraft's archive and
the git dependencies its lock names ([`config/sources.json`](config/sources.json)) as
[craft](../craft/README.md) stages every ArtCraft app, and the Great Wave beside them.
