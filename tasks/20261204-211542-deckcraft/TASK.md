# DeckCraft built from source, as a demo image and an app on the desktop

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: port,demo,gpu,rust

DeckCraft (https://github.com/storytold/deckcraft, ArtCraft's presentation app in Rust, with a
headless CLI) as a demo image built inside Dolly from its pinned source, and as a tile in the
desktop's amy app list after WordCraft, as WordCraft is (tasks/20261204-112900-wordcraft). The
owner asked for it on 4 December 2026.

## What was done

Branch `port/deckcraft` (worktree `work/deckcraft`), from `port/wordcraft` (a48c43cbb), on round
3's images and WordCraft's (54bd300f6's, image inputs `9836232d…`).

- DeckCraft 0.20.0 (`99f845c6`, its latest release tag) is GridCraft's stack at GridCraft's
  revisions: craft-libs `8fa4db64`, vectorcraft `6b3a6b87`, ArtCraft's egui fork `b9770908` and
  winit fork `a517b384`. Pinned in `demos/deckcraft/config/sources.json`, staged by
  `demos/craft/craft_sources.py` (4 parts, 128 MB; 773 locked packages, 103 of them in neither
  GridCraft's nor WordCraft's lock, among them cpal, rav1e and symphonia).
- `deckcraft.patch` (DeckCraft, 60 lines): on Unix other than macOS DeckCraft picks X11 or
  Wayland at start and, for X11, calls `winit::platform::x11`, which Dolly's winit does not have
  (it chooses the page or the X server `DISPLAY` names itself); the patch leaves that choice out
  on Emscripten targets, which Dolly's is. It also enables eframe's `links` everywhere but
  Emscripten, as WordCraft's patch does, so webbrowser and its web-sys calls stay out of the
  binary. A host link of `deckcraft` for Dolly's target (stub emcc) passes 70,484 bytes of
  arguments, under musl's `ARG_MAX`.
- `cpal-0.16.0.patch` (demos/craft, 150 lines; every `target_os = "emscripten"` in cpal becomes
  `all(target_os = "emscripten", target_arch = "wasm32")`): DeckCraft plays a slide's media
  through cpal, whose Emscripten host is Web Audio through wasm-bindgen. It did not compile for
  wasm64 (`BufferSize: FromWasmAbi`), and would import the page's JavaScript. On Dolly cpal now
  has its null host: no output device, so media plays without sound. A cpal host on `audio@0`
  (queued PCM) would give it sound; not written.
- The host type check (`cargo check -Zjson-target-spec` with the 0ad port's cross toolchain in
  `.cache/0ad/toolchain`, Rust 1.98.1, its std of the embedded target spec, and a stub emcc)
  passes for `deckcraft` and `deckcraft-cli`; it found both problems above in 2 minutes each.
- DeckCraft's AutoRecover locks its folder with `File::try_lock` (`crates/engine/src/recovery.rs`),
  which fails on Dolly until std's file locks reach programs (tasks/20261204-082249-std-flock,
  round 6); it logs a warning and goes on (read in the code, not seen in a session).
- Images: `deckcraft` (98 MB; package: `deckcraft`, `deckcraft-cli`; it installs `zenity`; its
  build saves the sample as PowerPoint with `deckcraft-cli run --sample` and finds its title with
  `deckcraft-cli info`; 1662 s, Cargo 26 min 18 s at `-j 2` beside round 5, peak 8.1 GiB) and
  `deckcraft-aurora` (129 MB, 59 s; application: the sample, Northern Lights, open from
  `~/Documents/aurora.pptx`; the shell it leaves has `upload` and `download`). Listed in
  `config/domain-pages-images.txt` and the demos' GPU-window tests.
- Desktop: `deckcraft | DeckCraft | !deckcraft` in amy's Office category after WordCraft, its
  icon from the pinned archive (amy-categories and desktop rebuilt).
- Seen in sessions, not in the test: the slide show (F5) runs and advances; Ctrl+O opens zenity's
  file dialog and Escape returns to DeckCraft; DeckCraft says Arial and Inter are not installed
  (no craft-fonts checkout in the build) and the update check fails, as there is no network.

## Closed (2026-12-04, 22:09)

On round 3's images with this branch's changes (`work/deckcraft/dist`; Xvfb :148, NVIDIA GPU,
Chrome and the installed Firefox):

- `demos/deckcraft/test/deckcraft-gpu-browser.mjs` passed in Chrome (shown 2.4 s after loading,
  76 frames) and Firefox (3.6 s, 75 frames): a click on the title slide's subtitle edits it, a
  paragraph typed after it copied to the browser's clipboard, the browser's text pasted after it,
  Ctrl+S, Ctrl+Alt+W to the shell, and `deckcraft-cli convert` to an outline finds the title and
  both paragraphs in the saved PowerPoint file (`build/deckcraft/test-1.log`).
- `demos/desktop/test/desktop-category-apps-browser.mjs gridcraft wordcraft deckcraft` on the
  display: each opened from its tile (GridCraft 5.8 s, WordCraft 5.1 s, DeckCraft 3.3 s from the
  press), fullscreen and back, closed with Ctrl+Alt+W, in Chrome (`build/deckcraft/desktop-2.log`).
- `npm run test:source`: 480 passed.
