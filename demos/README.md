# Demos

Applications built on the core runtime and userspace. Each directory keeps its
`Dollyfile-*` recipes, sources, `prepare-sources.sh` hook, tests and
README. Demos may use each other; the core never uses a demo.

- [chromium](chromium/README.md): an attempt at Chromium, a component at a time: GN so far.
- [classicube](classicube/README.md): ClassiCube, a block world.
- [closed-source-agent](closed-source-agent/README.md): Claude Code, downloaded from npm into the session after a notice.
- [cmake](cmake/README.md): CMake and libuv, a base for C/C++ ports.
- [blender](blender/README.md): Blender 5.3 headless, built inside Dolly by its own CMake: `blender -b` with its Python and Cycles on the CPU, as a package.
- [codex](codex/README.md): the Codex CLI built from Rust source inside Dolly.
- [craft](craft/README.md): what ArtCraft's apps, PhotoCraft and GridCraft, share: Dolly's platforms in winit and wgpu, zenity, and the staging of their sources.
- [deckcraft](deckcraft/README.md): DeckCraft, a presentation app in Rust built inside Dolly by Cargo, drawn on `gpu@0` or in a window on the desktop, as a package.
- [deep-hedger](deep-hedger/README.md): an option-pricing model fitted to a live option chain in Mojo kernels on WebGPU, behind an ImGui program; its theory.
- [desktop](desktop/README.md): a desktop on the X server that looks like Dolly's terminal: IceWM, Ghostty, dmenu and amy-gui, a window over `amy` in Zig and Dear ImGui.
- [donna](donna/README.md): Donna, the host of Dolly's interface on wasmtime, built inside Dolly by Cargo: a nested Dolly session in a GTK window on the desktop, as a package.
- [duckdb](duckdb/README.md): DuckDB, `duckdb`, SQL straight over CSV, JSON and Parquet files, built inside Dolly by its own CMake project, as a package.
- [emacs](emacs/README.md): GNU Emacs for the terminal, as a package.
- [ffmpeg](ffmpeg/README.md): FFmpeg, `ffmpeg` and `ffprobe` with its libraries, built inside Dolly by its own configure, as a package.
- [gamedev](gamedev/README.md): raylib, Box3D and Lua 5.5, as packages.
- [ghostty-gtk](ghostty-gtk/README.md): Ghostty's GTK application on Dolly's X server: its window, its OpenGL renderer on Mesa and a shell.
- [go](go/README.md): Go's toolchain, ported as `GOOS=dolly GOARCH=wasm64`, rebuilt inside Dolly from its seed; gofmt and esbuild.
- [godot](godot/README.md): Godot 4.7 and its editor, built inside Dolly by SCons: its renderers on `gpu@0` through Dolly's WebGPU driver, the Project Manager's too, its sound on `audio@0`.
- [gridcraft](gridcraft/README.md): GridCraft, a spreadsheet in Rust built inside Dolly by Cargo, drawn on `gpu@0` or in a window on the desktop, as a package.
- [gpui](gpui/README.md): GPUI, the Zed editor's interface library, on whitney: a platform for its programs, without X.
- [home-planner](home-planner/README.md): plan a home with an agent in one window, the plan and its 3D view in Godot on `gpu@0`, Pi on the left; drag, raise and draw on both.
- [gtk](gtk/README.md): the libraries GTK is built on, GLib and PCRE2, as packages; GObject programs pass through Binaryen's cast emulation.
- [imagemagick](imagemagick/README.md): ImageMagick, `magick` and its ImageMagick 6 commands, built inside Dolly by its own configure, as a package.
- [javascript](javascript/README.md): QuickJS-ng, Janis and TypeScript, each a package.
- [landing](landing/README.md): a start page drawn by Dolly, at `/landing/`: cher, a screen of tiles that fetch what they open, and the page's links through `href@0`.
- [lean](lean/README.md): Lean 4.36, bootstrapped inside Dolly from upstream's stage0, with Lake building programs through `cc`, as a package.
- [llvm](llvm/README.md): LLVM, Clang and LLD built inside Dolly by its own `cc`, and the resulting compiler.
- [local-llm](local-llm/README.md): llama.cpp and model packages for Pi.
- [mojo](mojo/README.md): the Mojo compiler built inside Dolly, as the package `mojo`; its programs run there, with kernels on WebGPU where `gpu@0` is enabled.
- [neovim](neovim/README.md): Neovim with Lua and Tree-sitter parsers.
- [ocaml](ocaml/README.md): OCaml 5.5, bytecode, built inside Dolly from upstream's bootstrap compiler, as a package.
- [photocraft](photocraft/README.md): PhotoCraft, an image editor in Rust built inside Dolly by Cargo, drawn on `gpu@0` or in a window on the desktop, as a package.
- [pi](pi/README.md): the Pi coding agent.
- [pi-gpui](pi-gpui/README.md): Pi GPUI, a native window for the Pi coding agent on cher, built inside Dolly by Cargo, as a package.
- [padu](padu/README.md): Padu, projects, tasks and terminals for the Pi coding agent in a window on cher, built inside Dolly by Cargo, as a package.
- [company](company/README.md): workspaces a company builds from the npm packages for its people (engineering, support, finance, people), with stand-in services to try them on.
- [python](python/README.md): CPython and stock pip over the HTTP broker.
- [rclone](rclone/README.md): rclone, which keeps a folder of the session in step with a folder a WebDAV server holds, as a package.
- [rts](rts/README.md): Seven Kingdoms, a real-time strategy game.
- [rust](rust/README.md): rustc and Cargo built inside Dolly, ripgrep and fd.
- [sdl2](sdl2/README.md): SDL2 over the Dolly framebuffer.
- [speech](speech/README.md): speech to text from the microphone, and `voice`: a terminal program worked by speech and buttons a finger taps.
- [tesseract](tesseract/README.md): Tesseract, OCR with English and Japanese models, and Leptonica, built inside Dolly by their CMake projects, as packages.
- [tmux](tmux/README.md): tmux on pseudo-terminals, as a package; libevent and NetBSD's terminfo library as packages.
- [tools](tools/README.md): SQLite, jq, the xz, zstd, bzip2, lz4 and pigz compressors, zip and unzip, tree, bc, xxd, base64, Meson, yacc, flex and gperf, wabt and Binaryen, toybox's grep and sed, a tar that writes archives, a small vi and the dte editor, and the libraries other demos build with (pkgconf, libpng, FreeType, Brotli, libjpeg-turbo, libtiff, expat, {fmt}), as packages built from their release archives.
- [typst](typst/README.md): Typst, documents and PDFs from markup, with Noto Sans JP, built inside Dolly by Cargo, as packages.
- [wine](wine/README.md): Wine 4.0.4 as one wasm64 process: a desktop that is a folder, with Notepad, WineMine, ReactOS Paint, GIMP 2.2, the NetSurf browser (fetching through libcurl), a Command Prompt, and an interpreter for small x86-64 Windows programs with TinyCC to compile them.
- [wordcraft](wordcraft/README.md): WordCraft, a word processor in Rust built inside Dolly by Cargo, drawn on `gpu@0` or in a window on the desktop, as a package.
- [workspace](workspace/README.md): a coding agent in a window on cher, which finds, installs and opens the programs a job needs beside it, for a company to make its own.
- [x11](x11/README.md): the X Window System built inside Dolly: X.Org's server on the display, twm, and X's own clients in windows of their own.
- [xonotic](xonotic/README.md): Xonotic 0.8.6 on the DarkPlaces engine, built inside Dolly and drawn on `gpu@0` or by its software rasterizer.
- [zero-ad](zero-ad/README.md): 0 A.D. Release 28 and its OpenAL build.
- [zig](zig/README.md): Zig 0.17 with its LLVM backend, built inside Dolly against LLVM 22.
- [zsh](zsh/README.md): zsh ported to spawn, its line editor and completion at the terminal, as a package.
