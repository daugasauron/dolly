# WordCraft

[WordCraft](https://github.com/storytold/wordcraft) 0.19.1, a word processor in Rust, built inside
Dolly by Cargo from its pinned sources, offline, as the `wordcraft` package: the desktop app on the
page and its command line. Its window is egui's on wgpu and winit, on the platforms Dolly gives
ArtCraft's apps ([craft](../craft/README.md)), which PhotoCraft and GridCraft draw on too; its file
dialogs are the `zenity` package's, and copy and paste the page's clipboard (`clipboard@0`)
([task](../../tasks/20261204-112900-wordcraft/TASK.md)).

WordCraft's own clipboard code leaves its Wayland and X11 readers out on Emscripten targets, which
Dolly's is; [`wordcraft.patch`](config/wordcraft.patch) leaves out the crates they read with there
too, and its choice between X11 and Wayland at start, since Dolly's winit chooses the page or the X
server `DISPLAY` names itself. It leaves out eframe's links there as well: their webbrowser crate
would call the page's JavaScript to open a link, and Dolly gives its programs no browser. Without
the craft-i18n and craft-fonts checkouts, which its build takes when given, the interface is
English only. On the page Ctrl+Alt+W closes WordCraft's window, as IceWM's chord does on the
desktop.

## Images

- `wordcraft`: WordCraft, the word processor, and `wordcraft-cli`; it installs `zenity`.
- `wordcraft-handbook`: WordCraft with its sample document open; quitting leaves a shell.

## Sources

[`prepare-wordcraft-sources.py`](prepare-wordcraft-sources.py) stages WordCraft's archive and the
git dependencies its lock names ([`config/sources.json`](config/sources.json)) as
[craft](../craft/README.md) stages every ArtCraft app.
