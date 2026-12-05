# GridCraft

[GridCraft](https://github.com/storytold/gridcraft) 0.20.0, a spreadsheet in Rust whose own format
is XLSX, built inside Dolly by Cargo from its pinned sources, offline, as the `gridcraft` package:
the desktop app on the page and its command line. Its window is egui's on wgpu and winit, on the
platforms Dolly gives ArtCraft's apps ([craft](../craft/README.md)), which PhotoCraft draws on
too; its file dialogs are the `zenity` package's, and copy and paste the page's clipboard
(`clipboard@0`). GridCraft's own sources build unchanged
([task](../../tasks/20261203-180432-gridcraft/TASK.md)).

In Chrome and Firefox on an NVIDIA GPU (2026-12-03) the page shows GridCraft's Quarterly Sales
Dashboard, its charts, sparklines and data bars, 2 to 3 s after it loads. A quarter typed into a
cell changes its row's total and the sheet's, a formula typed into an empty cell computes, Ctrl+S
saves the workbook, and once its window's close button has quit it the shell's `gridcraft-cli`
reads the values it saved and finds each the one its formula computes
([test](test/gridcraft-gpu-browser.mjs)). Ctrl+Q is Quick Analysis, as in Excel. Cargo compiles
the package with upstream's release profile (opt-level 3, thin LTO), one crate at a time, in 29
minutes in the image build, at 7.7 GB (two at a time passed a build slot's 9 GB); the image build
checks that
`gridcraft-cli` computes a sheet. The update check finds no network, as Dolly gives programs none.

On the desktop, GridCraft is a tile in amy's Office category, whose install opens its window in
IceWM's frame ([test](../desktop/test/desktop-category-apps-browser.mjs), in Chrome on the GPU).
The shell `gridcraft-sales` leaves has `upload` and `download`, for workbooks from and to the
computer.

## Images

- `gridcraft`: GridCraft, the spreadsheet, and `gridcraft-cli`; it installs `zenity`.
- `gridcraft-sales`: GridCraft with its Quarterly Sales Dashboard open; quitting leaves a shell.

## Sources

[`prepare-gridcraft-sources.py`](prepare-gridcraft-sources.py) stages GridCraft's archive and the
git dependencies its lock names ([`config/sources.json`](config/sources.json)) as
[craft](../craft/README.md) stages every ArtCraft app, with `zenity` in its workspace.
