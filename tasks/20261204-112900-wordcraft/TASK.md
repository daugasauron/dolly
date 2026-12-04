# WordCraft built from source, as a demo image and an app on the desktop

- STATUS: OPEN
- PRIORITY: 300
- TAGS: port,demo,gpu,rust

WordCraft (https://github.com/storytold/wordcraft, ArtCraft's word processor in Rust, with a
headless CLI) as a demo image built inside Dolly from its pinned source, and as a tile in the
desktop's amy app list, as GridCraft is (tasks/20261203-180432-gridcraft).

## State (2026-12-04, 14:22)

Branch `port/wordcraft` (worktree `work/wordcraft`), from `round/seed-3` as its images were built
(54bd300f6). Done when WordCraft's image and its amy tile pass their browser tests on round 3's
images.

- WordCraft 0.19.1 (`5d658dc0`, its latest release tag) is GridCraft's and PhotoCraft's stack:
  egui 0.37 on wgpu 30.0.1, ArtCraft's egui fork at PhotoCraft's revision and its winit fork at
  both apps' revision, cc 1.6.0. Pinned in `demos/wordcraft/config/sources.json` with its git
  dependencies (craft-libs `93dac78c`, new; egui, winit, winprint.rs as the other apps pin them);
  staged by `demos/craft/craft_sources.py` (3 parts, 107 MB).
- One change to WordCraft (`config/wordcraft.patch`, 62 lines, with the links below): on Unix other than macOS it
  depends on wl-clipboard-rs, x11rb, x11-dl and xkbcommon-dl and picks X11 or Wayland at start
  through `winit::platform::x11`. Dolly's target is Emscripten-like and Unix, so all of it was
  compiled, but WordCraft's own clipboard.rs already leaves those clipboard readers out on
  Emscripten. The patch leaves out the four crates and the display server's choice there too
  (Dolly's winit has no X11 module: it chooses the page or the X server DISPLAY names itself).
  Without it wayland-backend's server, which polls only with epoll or kqueue, does not compile.
- A host type check (`cargo check` with the 0ad port's cross toolchain, Rust 1.98.1, whose std
  is of the target spec it embeds, `RUSTC_BOOTSTRAP=1 -Zjson-target-spec`, a stub `emcc` for
  ring's build script) passes for `wordcraft` and `wordcraft-cli` with the patch: a 1-minute loop
  instead of an image build. Without craft-i18n and craft-fonts checkouts (both optional build
  inputs) the interface is English only and proofing has no language packs, as upstream's
  developer builds are.
- Quitting on the page: WordCraft, as Word on Linux, quits only when its window is asked to close
  (File › Close leaves the window; Ctrl+Q is Word's reset-paragraph; its Quit shortcut is
  macOS's). On the page no window manager asks, so `wordcraft-handbook` never returned to its
  shell. Dolly's winit platform (`demos/craft/platform/winit`) now takes the desktop's close
  chord, Ctrl+Alt+W with no other modifier, as the window's close request on the page (IceWM
  keeps it on the desktop). It is an input of every craft app's staging, so zenity, gridcraft
  and photocraft rebuild with it.
- The link: the first build compiled every crate and failed to link the app. WordCraft's link
  passed 3078 exports (web-sys's 1703 and js-sys's 1318 bindings), 252 KB of arguments; rustc
  1.98 compares arguments and environment with `sysconf(_SC_ARG_MAX)`, 131072 in musl, and above
  it writes a response file (@FILE), which dolly-rust-link does not read: it passed it to cc,
  which refused `-fwasm-exceptions` in it (main's `fix/rust-link-response` makes dolly-rust-link
  read response files, round 5). A shim that read the file for it (7b5d5b10e) got the link to
  cc, which refused the binding's import `__wbindgen_placeholder__.__wbindgen_object_drop_ref`,
  as Dolly gives programs no JavaScript. Both came from eframe's `links` feature: its webbrowser
  crate opens a link through web-sys on `target_family = "wasm"`, which made web-sys, js-sys and
  wasm-bindgen crates the binary uses, so their exports were linked. GridCraft has no `links`
  and links winit's web dependencies as unused crates. `wordcraft.patch` leaves `links` out on
  Emscripten: on the host the link's arguments are then 73,699 bytes, with no response file, and
  the shim went again. A link in WordCraft opens nothing on Dolly, which gives programs no
  browser.
- Images: `wordcraft` (package: `wordcraft`, `wordcraft-cli`; it installs `zenity`; its build
  checks that `wordcraft-cli` writes the sample document and reads its title back) and
  `wordcraft-handbook` (application: WordCraft's sample, The Open Studio Handbook, open from
  `~/Documents/handbook.docx`; the shell it leaves has `upload` and `download`). Listed in
  `config/domain-pages-images.txt` and the demos' GPU-window tests.
- Desktop: `wordcraft | WordCraft | !wordcraft` in amy's Office category after GridCraft, its
  icon from the pinned archive.
- This tree's dist lacked the snapshots of zig-build, ghostty-build and rust-llvm (their metadata
  were there): rebuilt, each byte for byte round 3's (zig-build `fec59e4e…` in 946 s,
  ghostty-build `a84b0b0b…` in 206 s, rust-llvm `516d22b9…` in 2539 s), so the rest of the
  closure was reused. zenity rebuilt with the chord in 746 s (17 MB).

Left: build 4 (wordcraft, wordcraft-handbook, amy-categories, desktop), the image's test in
Chrome and Firefox, the desktop tile test, then gridcraft rebuilt and its test.
