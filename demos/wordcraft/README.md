# WordCraft

[WordCraft](https://github.com/storytold/wordcraft) 0.19.1, a word processor in Rust, built inside
Dolly by Cargo from its pinned sources, offline, as the `wordcraft` package: the desktop app on the
page and its command line. Its window is egui's on wgpu and winit, on the platforms Dolly gives
ArtCraft's apps ([craft](../craft/README.md)), which PhotoCraft and GridCraft draw on too; its file
dialogs are the `zenity` package's, and copy and paste the page's clipboard (`clipboard@0`)
([task](../../tasks/20261204-112900-wordcraft/TASK.md)).

In Chrome and Firefox on an NVIDIA GPU (2026-12-04) the page shows WordCraft with its sample, The
Open Studio Handbook, 1.5 to 2.2 s after it loads, and an offer of the sample's missing fonts,
which Escape closes. Text typed into the document, copied to the browser's clipboard and pasted
from it, is in the file Ctrl+S saves, which the shell's `wordcraft-cli` reads once Ctrl+Alt+W has
closed the window ([test](test/wordcraft-gpu-browser.mjs)). A hyperlink opens nothing, as Dolly
gives programs no browser; the update check finds no network; and local recovery is off, as
Rust's std on Dolly does not lock files yet (task std-flock). Cargo compiles the package with
upstream's release profile (opt-level 3, thin LTO), one crate at a time, in 31 minutes in the image
build, at 6.7 GB (two at a time passed a build slot's 9 GB), which checks that `wordcraft-cli` writes the sample and reads its
title back.

On the desktop, WordCraft is a tile in amy's Office category, after GridCraft, whose install
opens its window in IceWM's frame ([test](../desktop/test/desktop-category-apps-browser.mjs), in
Chrome on the GPU). The shell `wordcraft-handbook` leaves has `upload` and `download`, for
documents from and to the computer.

WordCraft's own clipboard code leaves its Wayland and X11 readers out on Emscripten targets, which
Dolly's is; [`wordcraft.patch`](config/wordcraft.patch) leaves out the crates they read with there
too, and its choice between X11 and Wayland at start, since Dolly's winit chooses the page or the X
server `DISPLAY` names itself. It leaves out eframe's links there as well: their webbrowser crate
would call the page's JavaScript to open a link, and Dolly gives its programs no browser. Without
the craft-i18n and craft-fonts checkouts, which its build takes when given, the interface is
English only. Its links to ArtCraft's Discord, which Dolly could not open, are off: the title bar's button by
its own setting (Options), the others by the patch. On the page Ctrl+Alt+W closes WordCraft's window, as IceWM's chord does on the
desktop.

## Images

- `wordcraft`: WordCraft, the word processor, and `wordcraft-cli`; it installs `zenity`.
- `wordcraft-handbook`: WordCraft with its sample document open; quitting leaves a shell.

## Sources

[`prepare-wordcraft-sources.py`](prepare-wordcraft-sources.py) stages WordCraft's archive and the
git dependencies its lock names ([`config/sources.json`](config/sources.json)) as
[craft](../craft/README.md) stages every ArtCraft app.
