# DeckCraft

[DeckCraft](https://github.com/storytold/deckcraft) 0.20.0, a presentation app in Rust, built
inside Dolly by Cargo from its pinned sources, offline, as the `deckcraft` package: the desktop app
on the page and its command line. Its window is egui's on wgpu and winit, on the platforms Dolly
gives ArtCraft's apps ([craft](../craft/README.md)), which PhotoCraft, GridCraft and WordCraft draw
on too; its file dialogs are the `zenity` package's, and copy and paste the page's clipboard
(`clipboard@0`) ([task](../../tasks/20261204-211542-deckcraft/TASK.md)).

In Chrome and Firefox on an NVIDIA GPU (2026-12-04) the page shows DeckCraft with its sample,
Northern Lights, saved as PowerPoint, 2.4 to 3.6 s after it loads. Text typed into a slide, copied
to the browser's clipboard and pasted from it, is in the file Ctrl+S saves, which the shell's
`deckcraft-cli` reads once Ctrl+Alt+W has closed the window
([test](test/deckcraft-gpu-browser.mjs)). The slide show runs, and File › Open is zenity's
dialog. The sound of a slide's audio or video does not play: cpal, which DeckCraft plays it with,
has its null host on Dolly, with no output device ([craft](../craft/README.md)). A hyperlink opens
nothing, as Dolly gives programs no browser, and the update check finds no network. Cargo
compiles the package with upstream's release profile (opt-level 3, thin LTO) in 35 minutes in the
image build, at 8.4 GB, which checks that `deckcraft-cli` saves
the sample as PowerPoint and reads its title back.

On the desktop, DeckCraft is a tile in amy's Office category, after WordCraft, whose install
opens its window in IceWM's frame ([test](../desktop/test/desktop-category-apps-browser.mjs), in
Chrome on the GPU). The shell `deckcraft-aurora` leaves has `upload` and `download`, for
presentations from and to the computer.

DeckCraft chooses between X11 and Wayland at start through winit's X11 module;
[`deckcraft.patch`](config/deckcraft.patch) leaves that choice out on Dolly, whose winit chooses
the page or the X server `DISPLAY` names itself, and eframe's links, whose webbrowser crate would
call the page's JavaScript to open a link. Without the craft-fonts checkout, which its build takes
when given, DeckCraft has none of its own fonts: on opening the sample it says Arial and Inter are
not installed and shows their text in a similar font. On the page Ctrl+Alt+W closes DeckCraft's
window, as IceWM's chord does on the desktop.

## Images

- `deckcraft`: DeckCraft, the presentation app, and `deckcraft-cli`; it installs `zenity`.
- `deckcraft-aurora`: DeckCraft with its sample presentation open; quitting leaves a shell.

## Sources

[`prepare-deckcraft-sources.py`](prepare-deckcraft-sources.py) stages DeckCraft's archive and the
git dependencies its lock names ([`config/sources.json`](config/sources.json)) as
[craft](../craft/README.md) stages every ArtCraft app.
