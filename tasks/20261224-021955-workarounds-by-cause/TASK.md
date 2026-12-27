# What the ports go round, ranked by cause: the list that says what the next core rounds are worth

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,core,ports,unlock,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0; round/0.1.12 differs in pins, not in these. Not run. Nothing is changed.
Counted: ports (a demo, a package, or a language's library) whose recipe, README or patch states the cause or cuts the call out. X11 and Chromium are left out. All recipe comments were read, and in a second pass the big patches by groups of
hunks (Go, Ladybird, 0 A.D. with SpiderMonkey, Wine, Mojo, Zig, OpenBLAS, zsh, libxev); rows 1, 4 and 7 changed by it. A count is still a lower bound, and a port may stand in several rows. Causes were checked in the core's code where a file is named.

## The finding

### Holes in the core, by number of ports

| | cause | ports | who | today in the core | task |
| --- | --- | --- | --- | --- | --- |
| 1 | **No `fork`**: a child runs no code before its program starts | 26 | own spawn code: codex, geany, ghostty-gtk, git, go, godot, lean, padu, PCManFM (libfm), pi-gpui, python, rust's std, tmux, zig's std, zsh. `-Dfork=vfork`: dte, make, tar, vi. A thread instead: wine. Switched off: flex's `m4`, mtpaint, neovim's `:terminal`, qjs `os.exec`, Qt's QProcess, 0 A.D.'s opening of links | decided; `vfork` and `posix_spawn` instead, `vfork` not with threads (`vfork.c`) | GLib's part: 20261224-021902 |
| 2 | **A program on a pseudo-terminal of its own** (what `forkpty` does) | 11 | by hand: tmux, ghostty-gtk, padu, pi-gpui, and three copies of the same dozen lines, `cyndi-console.c:103-116`, `pi-pane.c:226-239`, `mojo-terminal/terminal.c:19-29`. Off: python, emacs, emacs-gtk, neovim | the pair exists (`openpty`); no spawn makes it the child's terminal and session in one step | none; near 20261223-161000 |
| 3 | **No session or group for a child** | 9 | codex, emacs, emacs-gtk, neovim, padu, pi-gpui cut it; python, lean say yes and do nothing; janis refuses | ENOTSUP, `posix_spawn.c:87-88` | 20261224-021905, 20261223-161000, 20261224-020036 |
| 4 | **A mapping is a copy, at no chosen address** | 13 | file read in place of mapped: git (`NO_MMAP`), lean, go. Unsafe shared index: sqlite, codex, padu. MAP_FIXED or reserved room: ocaml, wine, 0 A.D., SpiderMonkey. No shared memory: ghostty, Qt, ladybird | `libc/musl/src/dolly/mmap.c:99`, `docs/process-model.md:84`; mostly WebAssembly's nature | 20261224-021906 |
| 5 | **The driver refuses flags clang takes** | 7 | ladybird (highway, libjxl, skia), poppler, Qt and transcribe (precompiled headers), mojo (`-Xlinker`), wine (`-fshort-wchar`), libc-test | `programs/compiler.cpp` | 20261224-021853 |
| 6 | **An image keeps one time for all files** | 6 | llvm-build, padu, pi-gpui, zig-llvm, emacs-gtk, blender | wanted, for images that repeat | 20261210-154534 (closed, decided) |
| 7 | ~~A library with threads forces `threads@0` on every program~~ **Not so; no hole in the core** | 0 (4 believed it) | sqlite, xz, ffmpeg, quickjs. openblas, libxml2, sdl2 and LLVM are also built for one thread | refuted from driver, libc and loader | A4-threaded-library-belief; wrong results from it: A4-libraries-without-locks |
| 8 | **No FIONREAD** | 5 | codex, craft, padu, emacs, emacs-gtk | `terminal.c`, not there | 20261224-021901 |
| 9 | **No signal to one thread, no fault signal, no signal stack** | 5 | cargo's and `cc`'s jobserver, python, ocaml, wine, ladybird (bounds of Wasm code) | faults and threads are the browser's | near 20261224-021841 |
| 10 | **SO_PEERCRED, SO_REUSEADDR refused on local sockets** | 5 | `tokio` in codex, craft, padu; tmux; pcmanfm | `sockets.c` | none |
| 11 | **No hard links** | 4 | emacs, python, rust, zig | copies cost memory in rust's builds only | none |
| 12 | **No word when a file changes** | 3 | emacs, emacs-gtk, typst; and libuv's users | no inotify | 20261224-020032 |
| 13 | **libcurl lacks parts** (multipart, WebSocket, a socket to wait on) | 2 | netsurf, ladybird | the broker's client | 20261224-021844 for the waiting |
| 14 | **A descriptor cannot be passed to another process** | 2 | **ladybird, wine** | `sendmsg` with ancillary data is EOPNOTSUPP, `sockets.c:206` | none |
| 15 | **No times of a child or process** | 2 | go, zsh | | 20261224-020038 |
| 16 | **`poll` ignores POLLRDNORM** | 1 | padu | `descriptors.c` | 20261222-155100 |

**Row 14 is small in number and the largest in lines.** Ladybird and Wine both turned their processes into threads of one program. Ladybird's patch names `__dolly__` 150 times, most of it to make state that was a process's into a thread's
(`demos/ladybird/dolly-thread-local.py`), which also gives up its isolation: one page's crash is the browser's. Wine gives descriptors as the first reason (`demos/wine/README.md:428`). Passing descriptors alone would not undo either: both also share
memory between processes, which row 4 rules out. A copy through a pipe instead of shared memory is possible for Ladybird's frames, at a cost nobody has measured.

**No network sockets** is behind at least 10 more (codex, duckdb, go, godot's editor, padu, python, rclone, sendmail, xonotic, 0 A.D.). It is the boundary, decided, and not counted as a hole.

**Looked for and not found as causes:** locale, character sets, time zones, clocks, and `dlopen`. `iconv` is off in eight recipes, by choice. `dlopen` works with `-rdynamic` and `dso@0`; evince, geany, gdk-pixbuf, GTK 3, Qt, OpenAL and wine link their
modules in instead, since a static program is smaller and needs no module. Terminals beyond row 2 cost little.

### The nine big patches, by groups of hunks

| patch (lines) | what the hunks answer | still needed? |
| --- | --- | --- |
| go (6,748) | A new system and a 64-bit WebAssembly, most of it. Holes: rows 1, 4, 15, no network sockets. One thread, by Go's own WebAssembly runtime | yes. Not using what is there: local (AF_UNIX) sockets, which libc has and `net_dolly.go` refuses. Upstream has no option |
| openblas (3,941) | LAPACK's C code calls functions by another type. No hole in the core | yes. Upstream's `USE_LOCKING` is missing: A4-libraries-without-locks |
| ladybird (3,128) | Rows 14 and 4: helpers as threads, about half of its 83 files. Row 13: curl without a socket, redirects and headers the broker hides. The rest is speed (images, video, layout) and faults of its own | mostly. Three hunks speak of limits that are gone (128 sockets, 64 threads): A4-workarounds-whose-cause-is-gone |
| 0 A.D. engine (2,830) | A WebGPU backend, 1,082 lines, and a control protocol. Row 4. Network over HTTP. **All work on one thread** | the one-thread part dates from before `threads@0`: the same task |
| SpiderMonkey (497) | Build scripts that do not know the target; WASI's one-thread paths; row 4 | yes, except the libclang path already in that task |
| mojo (1,996 + 1,273 + 415 + 179) | Not a workaround: a WebGPU backend for the compiler (1,697 lines) and the names of a new system. Row 5 (`-Xlinker`) | yes |
| wine (1,536) | Rows 1, 14, 4, 9 and WebAssembly's typed calls | yes |
| libxev in ghostty-gtk (1,412) | Neither epoll nor kqueue: a loop on `poll`, 998 lines | yes; libxev has no such backend, and it is the only port that had to write one |
| zsh (588) | Row 1 only | yes |
| zig (435 + 273) | Rows 1, 11; the target's name (libc's numbers and types under "emscripten") | yes |

### Causes outside the core

| cause | ports | who | where it is mended |
| --- | --- | --- | --- |
| No window, key and clipboard library for all | 9 backends by hand | SDL2, GTK 3, GTK 4, Qt, winit, GPUI, Blender, Godot, wine | display stack (A5's tasks 20261224-021910 to -021914) |
| Rust and Zig call the system "emscripten" | 46 patch files, 268 lines | all Rust workspaces, zig, ghostty-gtk | 20261224-021904 |
| Code that lists systems by name and does not know Dolly | 12 | blender, fontconfig, glib, icu, libffi, libuv, llvm, openal, openimageio, premake, Qt, spirv-wgsl | one line each; nothing to mend here |
| `configure` answered by hand | 18 recipes | | 20261224-021859 |
| A call through a pointer of another type traps | 10, and all that stands on GLib | whole program through Binaryen: glib, ghostty-gtk, shared-mime-info, qjs, zsh, blender. Patched: openblas (3,941 lines), toybox, libterminfo. Own tool: wine (`icall.c`, 670 lines) | WebAssembly's rule |
| An object with only a constructor falls out of a static library | 7 | libadwaita, gtksourceview4, libhandy, mousepad, ghostty-gtk, gtk4-check, gtk3 | the packages' `.pc` files; libadwaita's lacks it |
| No `msgfmt` | 4 | geany, evince, mousepad, shared-mime-info | a small package; no core |
| A collector does not see locals | 2 | emacs, emacs-gtk (ladybird has the cure) | 20261224-021900 |
| `int` read as `long` in a variadic call | 2 | libterminfo, neovim: the same terminfo fault mended twice | upstream |

### How packages are built, over 290 recipes (X11 and Chromium left out)

| | |
| --- | --- |
| Optimisation | `cc` alone means `-O2` (`programs/compiler.cpp:878`), Meson and CMake builds say release. Only Emacs, Emacs on GTK and seven files of Python are at `-O0`, with a reason (20261224-021900) |
| SIMD | five recipes name it: openblas, transcribe, speech-to-text, voice, ghostty-gtk; Slopyard and Skia have it through `wasm-sse`. Without, and saying so: ffmpeg, Box3D's plain build, tesseract, libjpeg-turbo, OpenColorIO, Blender's Cycles. ImageMagick and libwebp do not say. No measurement says which would gain |
| Debug data | none found: `cc` strips it unless asked with `-g`, and no recipe that ships asks |
| Sizes | compared since, on the 33 built application images: five leftovers worth a change, 2.5 to 36 MB each, beside the two filed (compiler, fonts); see A4-images-carry-what-they-do-not-use |
| Manual pages | all 156 packages with a command have one |
| Upstream's own tests | searched by word, only CMake's recipe names any; the rest check with a line or two of their own |
| Licence files | no package of somebody else's code found without its text at hand, its own or a package it installs. Libraries linked in are 20261223-100300. The 290 were searched by word, the claims in `upstreams.json` compared by keyword with the licence file at the top of about 150 cached archives (wheels, git trees, large ones and those without such a file were not): no contradiction |

### How the languages start a program

C, Rust, Zig and Lean go through libc's `posix_spawn`. Python has its own C module and its own search of PATH; Janis too. Go writes the kernel's spawn request itself (`StartProcess` in `demos/go/go-1.27.5-dolly.patch`). So a change of that request, such as the
session flag, is made in libc, Go, Python and Janis, or it is missing in one of them.

## Ways to reconcile
Recommended, for the next core batch, by ports freed for the work:
1. **Rows 2 and 3 as one**: a spawn that starts a session on a given terminal, in libc as `posix_spawn` with SETSID and as a `forkpty`-like call that takes the program. `swarm/core-batch` has the session half. 14 different ports; nothing else comes near. Row 1 needs no more than this for most.
2. **The small socket and poll answers together**, rows 8, 10 and 16: 7 different ports, little code.
3. **Row 7** costs the core nothing: build the libraries with their locks. A demo round, and the first thing to do, since results can be wrong without it.
4. **Row 14** only after someone has measured what Ladybird's frames cost as copies.

Each of 1 and 2 changes the seed, so every image: one round, with the ports' workarounds taken out in the same round. Row 5 has its own task.

## Done when
After that round each port named in rows 2, 3, 8, 10 and 16 has lost its workaround, or its recipe says anew why not.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
