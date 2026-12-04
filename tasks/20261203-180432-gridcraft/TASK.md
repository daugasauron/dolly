# GridCraft built from source, as a demo image and an app on the desktop

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: port,demo,gpu,rust

GridCraft (https://github.com/storytold/gridcraft, ArtCraft's spreadsheet in Rust, XLSX its own
format, with a headless CLI) as a demo image built inside Dolly from its pinned source, and as a
tile in the desktop's amy app list, as PhotoCraft is.

## State (2026-12-03, 22:41)

Branches `port/gridcraft` and `port/gridcraft-std` (worktree `work/gridcraft`), from
`round/seed-2`, merged into `round/seed-3`. Done when GridCraft's image and its amy tile pass
their browser tests on round 3's images (owner, 3 December): see Closed.

- GridCraft 0.20.0 (`fc9fd456`) builds in Dolly unchanged: its stack is PhotoCraft's (egui 0.37 on
  wgpu 30.0.1, ArtCraft's winit fork at the same revision, raw-window-handle, rfd, arboard), so
  PhotoCraft's platforms, crate patches and staging moved to `demos/craft`, which both apps use
  (`craft_sources.py`; a crate patch is `CRATE-VERSION.patch` for one version or `CRATE.patch`
  for any). GridCraft's lock differs in cc (1.6.0, `cc-1.6.0.patch` ported from 1.5.1's), and its
  member manifests name git revisions too, which the staging now rewrites in every manifest of the
  app. The archive leaves out the crates' test snapshots (`.snap`, paths too long for ustar), as
  Codex's and Ladybird's do; PhotoCraft's parts changed with it.
- cc 1.6 starts the compiler with an environment of its own, so Rust's std (no posix_spawn for a
  program found on a changed PATH) forked and failed with ENOSYS (52) in ring's build script.
  Dolly's std now searches the command's own PATH and posix_spawns what it finds (dddb9fc06,
  tasks/20261203-181600-std-spawn-path), so the craft apps' Cargo configuration names no compiler
  of its own (branch `port/gridcraft-std`, which goes with that fix).
- zenity is a package of its own (`demos/craft/Dollyfile-zenity`), compiled in GridCraft's
  workspace, which `photocraft` and `gridcraft` install: before, PhotoCraft's package carried
  `/usr/bin/zenity`, and a second package with it would have taken it away from the first on
  `amy remove`. GridCraft's Save As (F12) opens zenity's dialog.
- A second workbook (Ctrl+N), a native window of its own on a desktop, opens as a window inside
  GridCraft's on the page: the winit platform refuses a second window, and egui embeds it.
- Images: `gridcraft` (package: `gridcraft`, `gridcraft-cli`; its build checks that
  `gridcraft-cli` computes the Sales sample's first total, 217420) and `gridcraft-sales`
  (application: the Quarterly Sales Dashboard open from `~/Documents/sales.xlsx`; the shell it
  leaves has `upload` and `download`, which offered the saved workbook to the browser). Listed in
  `config/domain-pages-images.txt`; `demos/gridcraft/test/gridcraft-gpu-browser.mjs` in
  `demos/run-browser-tests.mjs`'s GPU-window list.
- The test: 50000 into C5 (North's Q1, 48200), `=G5*2` into B19; C5:D6 copied reaches the
  browser's clipboard as `$50,000\t$51,340\n$39,150\t$37,980\n`, the browser's `7 8 / 9 10`
  pastes into B22:C23 and `=SUM(B22:C23)` into B24; Ctrl+S, the title bar's close button, then
  `gridcraft-cli` reads G5 = 219220, B19 = 438440, B24 = 34 and `gridcraft-cli check` finds the
  stored formula values the ones they compute. It also reads the page's pixels: an empty cell
  white, the table's header dark blue. Ctrl+Q is Quick Analysis, as in Excel. Keys typed all in
  one frame (Playwright's default, no delay) lose a formula's first letters to the list of
  functions it opens; 30 ms apart they do not, so the test types so (not checked whether GridCraft
  does the same natively).
- Desktop: `gridcraft | GridCraft | !gridcraft` first in amy's Office category, its icon
  (`ai.storyteller.gridcraft.png`, 128 px) from the pinned archive, its upstream row.
  `desktop-category-apps-browser.mjs`, run on a display (`run-browser-tests.mjs --display`), now
  checks the applications that draw on gpu@0, PhotoCraft and GridCraft, in Chrome on the GPU
  (headless Chrome has no WebGPU); headless, the others as before; on a display in Firefox it
  says it is skipped (77), as the headless Firefox there has no WebGPU either.
- Firefox's black WebGPU frames (screenshots of PhotoCraft's too, and `seesGpuBox` in
  `demos/desktop/test/gpu-desktop.mjs` since 27 November): the installed Firefox (159.0.1) hands
  WebGPU's frames to its compositor without reading them back, and on Xvfb, a display without a
  GPU, the compositor shows none of them: the X screen itself (ffmpeg x11grab) is black where the
  canvas is, for a canvas cleared on the page and one in a Worker (`transferControlToOffscreen`,
  as gpu@0's) alike. With `dom.webgpu.allow-present-without-readback` false both show, on the X
  screen and in Playwright's screenshots. Not Dolly's; GridCraft's test sets the pref, so its
  Firefox run reads its frames (screenshot `build/gridcraft-sales-firefox.png`). Setting it in
  `launchInstalledFirefox` for every Firefox GPU test, and dropping `seesGpuBox`, would let them
  read frames too, but changes what each measures (frames read back): left to a round that runs
  them all.

Verified (Xvfb :151, NVIDIA GPU, Chrome and the installed Firefox):

- On round 2's final images (`round/seed-2` c93a0b3e0 with `port/gridcraft` merged, snapshots
  hardlinked from `work/night-1201`): the test passed in Chrome (shown 1.6 s after loading) and
  Firefox (3.1 s); the category test opened PhotoCraft (6.6 s from the press) and GridCraft
  (3.3 s) from their tiles, fullscreen and back, closed with Ctrl+Alt+W, in Chrome.
- `port/gridcraft-std` (no `CC`/`AR`) with fix/round3-a's std.patch alone, on round 2's images:
  rust-build rebuilt (26.5 min), zenity (5 min), gridcraft (22.4 min; ring's build script, which
  failed before, passed), and the test passed in Chrome and Firefox.
- Builds beside the round's: zenity 5 to 7 min (17 MB snapshot), gridcraft 22 to 42 min (91 MB),
  gridcraft-sales 1.5 min (122 MB), photocraft 40 min (204 MB).

## Closed (2026-12-04, 05:40)

On round 3's images (`round/seed-3` 9c1a6b7dd, packaged in `work/night-1201`, snapshots and packs
hardlinked into `work/gridcraft` at that commit; Xvfb :151, NVIDIA GPU):

- gridcraft (91 MB, 32 min) built with no compiler named by path: ring's build script, through
  cc 1.6, passed on round 3's rust-build, and the build's check (`gridcraft-cli` computes 217420)
  passed; zenity (17 MB, 7.5 min), photocraft (204 MB), gridcraft-sales (122 MB), desktop and
  amy-categories packaged.
- `demos/gridcraft/test/gridcraft-gpu-browser.mjs` passed in Chrome (shown 2.2 s after loading)
  and the installed Firefox (3.3 s): edits, copy and paste, formulas, the saved workbook's values
  read back and checked, the page's pixels.
- `demos/desktop/test/desktop-category-apps-browser.mjs` on the display: PhotoCraft (8.5 s from
  the press) and GridCraft (4.7 s) opened from their tiles, fullscreen and back, and closed with
  Ctrl+Alt+W, in Chrome; in Firefox it skips (77), as designed. Its tiles are placed from
  `dist/dolly-images.json`, so a tree that serves some of the catalog's packages registers just
  those (`generate-routes.mjs` for the images served): amy-gui lists only the packages it can
  install, and with the whole catalog registered the first run's click missed PhotoCraft's tile.
