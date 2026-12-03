# GridCraft built from source, as a demo image and an app on the desktop

- STATUS: OPEN
- PRIORITY: 300
- TAGS: port,demo,gpu,rust

GridCraft (https://github.com/storytold/gridcraft, ArtCraft's spreadsheet in Rust, XLSX its own
format, with a headless CLI) as a demo image built inside Dolly from its pinned source, and as a
tile in the desktop's amy app list, as PhotoCraft is.

## State (2026-12-03)

Done on branch `port/gridcraft` (worktree `work/gridcraft`, from `round/seed-2`), built on round
2's images (`work/night-1201`, snapshots hardlinked), not merged:

- GridCraft 0.20.0 (`fc9fd456`) builds in Dolly unchanged: its stack is PhotoCraft's (egui 0.37 on
  wgpu 30.0.1, ArtCraft's winit fork at the same revision, raw-window-handle, rfd, arboard), so
  PhotoCraft's platforms, crate patches and staging moved to `demos/craft`, which both apps use
  (`craft_sources.py`; a crate patch is `CRATE-VERSION.patch` for one version or `CRATE.patch`
  for any). GridCraft's lock differs in cc (1.6.0, `cc-1.6.0.patch` ported from 1.5.1's), and its
  member manifests name git revisions too, which the staging now rewrites in every manifest of the
  app. The archive leaves out the crates' test snapshots (`.snap`, paths too long for ustar), as
  Codex's and Ladybird's do; PhotoCraft's parts changed with it.
- cc 1.6 starts the compiler with an environment of its own, so Rust's std (no posix_spawn for a
  program found on a changed PATH) forked and failed with ENOSYS (52) in ring's build script. The
  craft apps' Cargo configuration names the compiler and archiver by path (`CC`, `AR`, forced over
  the image's names); the std fix is tasks/20261203-181600-std-spawn-path.
- zenity is a package of its own (`demos/craft/Dollyfile-zenity`), compiled in GridCraft's
  workspace, which `photocraft` and `gridcraft` install: before, PhotoCraft's package carried
  `/usr/bin/zenity`, and a second package with it would have taken it away from the first on
  `amy remove`. GridCraft's Save As (F12) opens zenity's dialog.
- A second workbook (Ctrl+N), a native window of its own on a desktop, opens as a window inside
  GridCraft's on the page: the winit platform refuses a second window, and egui embeds it.
- Images: `gridcraft` (package: `gridcraft`, `gridcraft-cli`; its build checks that
  `gridcraft-cli` computes the Sales sample's first total, 217420) and `gridcraft-sales`
  (application: the Quarterly Sales Dashboard open from `~/Documents/sales.xlsx`, a shell after).
  Listed in `config/domain-pages-images.txt`; `demos/gridcraft/test/gridcraft-gpu-browser.mjs` in
  `demos/run-browser-tests.mjs`'s GPU-window list.
- Desktop: `gridcraft | GridCraft | !gridcraft` first in amy's Office category, its icon
  (`ai.storyteller.gridcraft.png`, 128 px) from the pinned archive, its upstream row. On the
  desktop image (built on round 2's images), its tile's install opened GridCraft's window in
  IceWM's frame 6.4 s after the press, fullscreen and back, and Ctrl+Alt+W closed it:
  `desktop-category-apps-browser.mjs gridcraft` with Chrome on the GPU (`webgpu: "window"`), as
  its suite's headless Chrome has no WebGPU, which GridCraft's renderer needs, as PhotoCraft's
  does. So the suite does not list it.

Measured (2026-12-03, Chrome and the installed Firefox on the NVIDIA GPU, Xvfb, while round 2
built beside it): the page shows GridCraft 2.1 s (Chrome) and 2.8 s (Firefox) after it loads.
The test types 50000 into C5 (North's Q1, 48200) and `=G5*2` into B19, saves with Ctrl+S and quits
by the title bar's close button; `gridcraft-cli` then reads G5 = 219220 and B19 = 438440 from the
saved workbook and `gridcraft-cli check` finds its 23 stored formula values the ones they compute:
passed in both. `photocraft-gpu-browser.mjs` passed in both with the zenity package. Builds:
zenity 7.3 min (17 MB snapshot), gridcraft 41.8 min of which Cargo 40.3 (91 MB), gridcraft-sales
1.8 min (122 MB), photocraft 40.4 min (204 MB); under the round's load, so slower than alone.

Left open:

- Firefox's screenshots of the WebGPU canvas are black under Playwright here (PhotoCraft's too);
  the Firefox evidence is the test's values.
