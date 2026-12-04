# DeckCraft

[DeckCraft](https://github.com/storytold/deckcraft) 0.20.0, a presentation app in Rust, built
inside Dolly by Cargo from its pinned sources, offline, as the `deckcraft` package: the desktop app
on the page and its command line. Its window is egui's on wgpu and winit, on the platforms Dolly
gives ArtCraft's apps ([craft](../craft/README.md)), which PhotoCraft, GridCraft and WordCraft draw
on too; its file dialogs are the `zenity` package's, and copy and paste the page's clipboard
(`clipboard@0`).

Not built yet.

## Images

- `deckcraft`: DeckCraft, the presentation app, and `deckcraft-cli`; it installs `zenity`.
- `deckcraft-aurora`: DeckCraft with its sample presentation open; quitting leaves a shell.

## Sources

[`prepare-deckcraft-sources.py`](prepare-deckcraft-sources.py) stages DeckCraft's archive and the
git dependencies its lock names ([`config/sources.json`](config/sources.json)) as
[craft](../craft/README.md) stages every ArtCraft app.
