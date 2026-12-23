# What the ports go round, ranked by cause: the list that says what the next core rounds are worth

- STATUS: OPEN
- PRIORITY: 200
- TAGS: audit,core,ports,unlock

## State
Found by reading, 24 December 2026, at main 069e5a4c0; round/0.1.12 differs in pins, not in these. Not run. Nothing is changed.
Counted: ports (a demo, a package, or a language's library) whose recipe, README or patch states the cause or cuts the call out. X11 and Chromium are left out. All recipe comments were read; the big patches (Go, Ladybird, 0 A.D., Wine,
Mojo) were searched by word. So a count is a lower bound, and a port may stand in several rows. Causes were checked in the core's code where a file is named.

## The finding

### Holes in the core, by number of ports

| | cause | ports | who | today in the core | task |
| --- | --- | --- | --- | --- | --- |
| 1 | **No `fork`**: a child runs no code before its program starts | 25 | own spawn code: codex, geany, ghostty-gtk, git, go, godot, lean, padu, PCManFM (libfm), pi-gpui, python, rust's std, tmux, zig's std, zsh. `-Dfork=vfork`: dte, make, tar, vi. A thread instead: wine. Switched off: flex's `m4`, mtpaint, neovim's `:terminal`, qjs `os.exec`, Qt's QProcess | decided; `vfork` and `posix_spawn` instead, `vfork` not with threads (`vfork.c`) | GLib's part: 20261224-021902 |
| 2 | **A program on a pseudo-terminal of its own** (what `forkpty` does) | 11 | by hand: tmux, ghostty-gtk, padu, pi-gpui, and three copies of the same dozen lines, `cyndi-console.c:103-116`, `pi-pane.c:226-239`, `mojo-terminal/terminal.c:19-29`. Off: python, emacs, emacs-gtk, neovim | the pair exists (`openpty`); no spawn makes it the child's terminal and session in one step | none; near 20261223-161000 |
| 3 | **No session or group for a child** | 9 | codex, emacs, emacs-gtk, neovim, padu, pi-gpui cut it; python, lean say yes and do nothing; janis refuses | ENOTSUP, `posix_spawn.c:87-88` | 20261224-021905, 20261223-161000, 20261224-020036 |
| 4 | **A mapping is a copy, at no chosen address** | 9 | file read in place of mapped: git (`NO_MMAP`), lean. Unsafe shared index: sqlite, codex, padu. MAP_FIXED: ocaml, wine. No shared memory: ghostty, Qt | `libc/musl/src/dolly/mmap.c:99`, `docs/process-model.md:84`; mostly WebAssembly's nature | 20261224-021906 |
| 5 | **The driver refuses flags clang takes** | 7 | ladybird (highway, libjxl, skia), poppler, Qt and transcribe (precompiled headers), mojo (`-Xlinker`), wine (`-fshort-wchar`), libc-test | `programs/compiler.cpp` | 20261224-021853 |
| 6 | **An image keeps one time for all files** | 6 | llvm-build, padu, pi-gpui, zig-llvm, emacs-gtk, blender | wanted, for images that repeat | 20261210-154534 (closed, decided) |
| 7 | **A library with threads is thought to force `threads@0` on every program** | 5 | sqlite, lz4, zstd, pigz, quickjs say so; openblas, binaryen, libxml2, sdl2, LLVM are built for one thread too, without a stated reason | by the code perhaps no longer so: in a program linked without `-pthread`, `pthread_create` only refuses (`thread/dolly/pthread_create.c:1-4`) | OpenBLAS: 20261224-020037 |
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

**No network sockets** is behind at least 8 more (codex, duckdb, godot's editor, padu, python, rclone, sendmail, xonotic). It is the boundary, decided, and not counted as a hole.

**Looked for and not found as causes:** locale, character sets, time zones, clocks, and `dlopen`. `iconv` is off in eight recipes, by choice. `dlopen` works with `-rdynamic` and `dso@0`; evince, geany, gdk-pixbuf, GTK 3, Qt, OpenAL and wine link their
modules in instead, since a static program is smaller and needs no module. Terminals beyond row 2 cost little.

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

### How the languages start a program

C, Rust, Zig and Lean go through libc's `posix_spawn`. Python has its own C module and its own search of PATH; Janis too. Go writes the kernel's spawn request itself (`StartProcess` in `demos/go/go-1.27.5-dolly.patch`). So a change of that request, such as the
session flag, is made in libc, Go, Python and Janis, or it is missing in one of them.

## Ways to reconcile
Recommended, for the next core batch, by ports freed for the work:
1. **Rows 2 and 3 as one**: a spawn that starts a session on a given terminal, in libc as `posix_spawn` with SETSID and as a `forkpty`-like call that takes the program. `swarm/core-batch` has the session half. 14 different ports; nothing else comes near. Row 1 needs no more than this for most.
2. **The small socket and poll answers together**, rows 8, 10 and 16: 7 different ports, little code.
3. **Row 7**, a test and not a change: link a `-pthread` build of `libsqlite3.a` into a program without `-pthread`. If it runs, five packages can offer threads to those who ask, without the core.
4. **Row 14** only after someone has measured what Ladybird's frames cost as copies.

Each of 1 and 2 changes the seed, so every image: one round, with the ports' workarounds taken out in the same round. Row 5 has its own task.

## Done when
After that round each port named in rows 2, 3, 8, 10 and 16 has lost its workaround, or its recipe says anew why not.
