# WordCraft built from source, as a demo image and an app on the desktop

- STATUS: OPEN
- PRIORITY: 300
- TAGS: port,demo,gpu,rust

WordCraft (https://github.com/storytold/wordcraft, ArtCraft's word processor in Rust, with a
headless CLI) as a demo image built inside Dolly from its pinned source, and as a tile in the
desktop's amy app list, as GridCraft is (tasks/20261203-180432-gridcraft).

## State (2026-12-04, 11:29)

Branch `port/wordcraft` (worktree `work/wordcraft`), from `round/seed-3` as its images were built
(54bd300f6). Done when WordCraft's image and its amy tile pass their browser tests on round 3's
images.

- WordCraft 0.19.1 (`5d658dc0`, its latest release tag) is GridCraft's and PhotoCraft's stack:
  egui 0.37 on wgpu 30.0.1, ArtCraft's egui fork at PhotoCraft's revision and its winit fork at
  both apps' revision, cc 1.6.0. Pinned in `demos/wordcraft/config/sources.json` with its git
  dependencies (craft-libs `93dac78c`, new; egui, winit, winprint.rs as the other apps pin them);
  staged by `demos/craft/craft_sources.py` (3 parts, 107 MB).
- One change to WordCraft (`config/wordcraft.patch`, 43 lines): on Unix other than macOS it
  depends on wl-clipboard-rs, x11rb, x11-dl and xkbcommon-dl and picks X11 or Wayland at start
  through `winit::platform::x11`. Dolly's target is Emscripten-like and Unix, so all of it was
  compiled, but WordCraft's own clipboard.rs already leaves those clipboard readers out on
  Emscripten. The patch leaves out the four crates and the display server's choice there too
  (Dolly's winit has no X11 module: it chooses the page or the X server DISPLAY names itself).
  Without it wayland-backend's server, which has an epoll or kqueue poller only, does not compile.
- A host type check (`cargo check` with the 0ad port's cross toolchain, Rust 1.98.1, whose std
  is of the target spec it embeds, `RUSTC_BOOTSTRAP=1 -Zjson-target-spec`, a stub `emcc` for
  ring's build script) passes for `wordcraft` and `wordcraft-cli` with the patch: a 1-minute loop
  instead of a 30-minute image build. Without craft-i18n and craft-fonts checkouts (both optional
  build inputs) the interface is English only and proofing has no language packs, as upstream's
  developer builds are.
- Images: `wordcraft` (package: `wordcraft`, `wordcraft-cli`; it installs `zenity`; its build
  checks that `wordcraft-cli` writes the sample document and reads its title back) and
  `wordcraft-handbook` (application: WordCraft's sample, The Open Studio Handbook, open from
  `~/Documents/handbook.docx`; the shell it leaves has `upload` and `download`). Listed in
  `config/domain-pages-images.txt` and the demos' GPU-window tests.
- Desktop: `wordcraft | WordCraft | !wordcraft` in amy's Office category after GridCraft, its
  icon from the pinned archive.

Left: build the images (round 3's zig-build snapshot is missing from this dist, asked), the
browser test (Chrome and Firefox) and the category test on a display.
