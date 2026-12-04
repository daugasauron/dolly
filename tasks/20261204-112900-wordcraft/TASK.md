# WordCraft built from source, as a demo image and an app on the desktop

- STATUS: OPEN
- PRIORITY: 300
- TAGS: port,demo,gpu,rust

WordCraft (https://github.com/storytold/wordcraft, ArtCraft's word processor in Rust, with a
headless CLI) as a demo image built inside Dolly from its pinned source, and as a tile in the
desktop's amy app list, as GridCraft is (tasks/20261203-180432-gridcraft).

## State (2026-12-04, 17:22)

Branch `port/wordcraft` (worktree `work/wordcraft`), from `round/seed-3` as its images were built
(54bd300f6). Done when WordCraft's image and its amy tile pass their browser tests on round 3's
images: they do (below); left is GridCraft's test once more on its rebuild with the last platform
change, and PhotoCraft's, which round 5 rebuilds.

- WordCraft 0.19.1 (`5d658dc0`, its latest release tag) is GridCraft's and PhotoCraft's stack:
  egui 0.37 on wgpu 30.0.1, ArtCraft's egui fork at PhotoCraft's revision and its winit fork at
  both apps' revision, cc 1.6.0. Pinned in `demos/wordcraft/config/sources.json` with its git
  dependencies (craft-libs `93dac78c`, new; egui, winit, winprint.rs as the other apps pin them);
  staged by `demos/craft/craft_sources.py` (3 parts, 107 MB).
- One change to WordCraft (`config/wordcraft.patch`, 62 lines): on Unix other than macOS it
  depends on wl-clipboard-rs, x11rb, x11-dl and xkbcommon-dl and picks X11 or Wayland at start
  through `winit::platform::x11`. Dolly's target is Emscripten-like and Unix, so all of it was
  compiled, but WordCraft's own clipboard.rs already leaves those clipboard readers out on
  Emscripten. The patch leaves out the four crates and the display server's choice there too
  (Dolly's winit has no X11 module: it chooses the page or the X server DISPLAY names itself);
  without it wayland-backend's server, which polls only with epoll or kqueue, does not compile.
  It also enables eframe's `links` everywhere but Emscripten: its webbrowser crate opens a link
  through web-sys on `target_family = "wasm"`, which made web-sys, js-sys and wasm-bindgen crates
  the binary uses. Their 3078 binding exports made the link's arguments 252 KB, over musl's
  `ARG_MAX` (131072), so rustc wrote them to a response file, which dolly-rust-link does not read
  (main's `fix/rust-link-response` makes it read them, round 5); past that, cc refused their
  imports of the page's JavaScript. GridCraft has no `links` and links winit's web dependencies as
  unused crates. Without `links` the link's arguments are 73,699 bytes (measured on the host). A
  hyperlink in WordCraft opens nothing on Dolly, which gives programs no browser.
- A host type check (`cargo check` with the 0ad port's cross toolchain, Rust 1.98.1, whose std
  is of the target spec it embeds, `RUSTC_BOOTSTRAP=1 -Zjson-target-spec`, a stub `emcc` for
  ring's build script) passes for `wordcraft` and `wordcraft-cli`: a 1-minute loop instead of an
  image build. Without craft-i18n and craft-fonts checkouts (both optional build inputs) the
  interface is English only and proofing has no language packs, as upstream's developer builds.
- Three changes to the craft platforms and crates (`demos/craft`), each rebuilding zenity,
  GridCraft and PhotoCraft too:
  - The close chord: WordCraft, as Word on Linux, quits only when its window is asked to close
    (File › Close leaves the window; Ctrl+Q is Word's reset-paragraph; its Quit shortcut is
    macOS's). On the page no window manager asks, so `wordcraft-handbook` never returned to its
    shell. Dolly's winit platform takes the desktop's close chord, Ctrl+Alt+W with no other
    modifier, as the window's close request on the page (IceWM keeps it on the desktop).
  - `blocking.patch`: WordCraft aborted at start (panic = abort) with "cannot spawn a blocking
    task on WASM", from zbus's D-Bus connection for the desktop's animation setting. blocking's
    WASM case assumes no threads; Dolly has them, so it applies to WASM other than Emscripten's.
  - The focused window: no key edited the document, though the search box took typing. A debug
    build showed egui's memory giving the canvas the focus while its response said none: egui
    gives widgets keys only in a focused window, and the platform sent `WindowEvent::Focused`
    only for input@0's focus records, which come when the page's focus changes. A program started
    on a focused page never got one, though `Window::has_focus` said true. The window now opens
    with `Focused(true)`. GridCraft's cells and text boxes read egui's memory, so its typing
    worked without it.
- `File::try_lock` fails, so WordCraft's local recovery is off (its status bar says "recovery
  copy is in use or cannot be locked") and its preferences save without their lock: Rust's std
  calls flock only on the systems it lists, not Emscripten's, though Dolly's kernel has it
  (tasks/20261204-082249-std-flock, `fix/std-flock`; programs get it with round 5's Rust seed,
  so recovery turns on in round 6). WordCraft needs no change for it.
- Images: `wordcraft` (163 MB; package: `wordcraft`, `wordcraft-cli`; it installs `zenity`; its
  build checks that `wordcraft-cli` writes the sample document and reads its title back; Cargo
  13 to 28 minutes beside round 4) and `wordcraft-handbook` (194 MB, 35 to 57 s; application:
  WordCraft's sample, The Open Studio Handbook, open from `~/Documents/handbook.docx`; the shell
  it leaves has `upload` and `download`). Listed in `config/domain-pages-images.txt` and the
  demos' GPU-window tests.
- Desktop: `wordcraft | WordCraft | !wordcraft` in amy's Office category after GridCraft, its
  icon from the pinned archive (amy-categories, desktop rebuilt).
- This tree's dist lacked the snapshots of zig-build, ghostty-build and rust-llvm (their metadata
  were there): rebuilt, each byte for byte round 3's (zig-build `fec59e4e…` in 946 s,
  ghostty-build `a84b0b0b…` in 206 s, rust-llvm `516d22b9…` in 2539 s), so the rest of the
  closure was reused.

Verified (Xvfb :152, NVIDIA GPU, Chrome and the installed Firefox), on cf8bf5f39's images:

- `demos/wordcraft/test/wordcraft-gpu-browser.mjs` passed in Chrome (shown 1.5 s after loading,
  193 frames) and Firefox (2.2 s, 207 frames): Escape closes the missing-fonts offer, a paragraph
  typed at the end, copied to the browser's clipboard, the browser's text pasted after it, Ctrl+S,
  Ctrl+Alt+W to the shell, and `wordcraft-cli text` finds the title and both paragraphs in the
  saved file; the page's white.
- `demos/desktop/test/desktop-category-apps-browser.mjs wordcraft` on the display: WordCraft
  opened from its tile (5.5 s from the press), fullscreen and back, closed with Ctrl+Alt+W, in
  Chrome (Firefox skips it, 77, as designed).
- GridCraft on the build with the chord and blocking's patch (before the focus change): its test
  passed in Chrome (2.9 s) and Firefox (2.5 s), and its tile test in Chrome (5.7 s).

Left: GridCraft's test and tile test on its rebuild with the focused window (building), and
PhotoCraft's test after round 5 rebuilds it.
