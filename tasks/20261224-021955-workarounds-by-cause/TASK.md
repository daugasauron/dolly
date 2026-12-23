# What the ports work around, by cause: the holes of the core as 387 recipes and their patches show them

- STATUS: OPEN
- PRIORITY: 230
- TAGS: audit,core,ports,unlock

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (round/0.1.12 differs in pins). All recipe comments and patches outside X11 and Chromium were searched; the large patches (Go, Ladybird, 0 A.D., Mojo, Wine) by word only. A port counts once a cause.
The counts are "at least". Nothing is changed.

## The finding

| cause | ports that work round it | where it is mended |
| --- | --- | --- |
| **No `fork`**: a child cannot run code before its program starts | 21: codex, dte, flex (its `m4`), geany, ghostty-gtk, godot, janis and qjs (`os.exec`), lean, libfm and menu-cache, mtpaint, neovim (`:terminal`), padu, pi-gpui, python, qtbase (QProcess off), rust std, tar, tmux, wine, zig std, zsh | decided. Four shapes: `-Dfork=vfork` (make, vi, dte, tar), own `posix_spawn` (most), a thread instead (wine, git), switched off (qtbase, neovim, mtpaint, qjs). What most want of the child is a session, a terminal or a directory, so the next two rows mend more than `fork` would |
| **No session or group of its own** | 7: python, lean, emacs (2), codex, padu, pi-gpui; refused in janis | A4-spawn-new-session-promised; tasks 20261223-161000, 20261224-020036 |
| **A program on a pseudo-terminal**: each opens the pair and starts the child itself | 6: tmux, ghostty-gtk, padu, pi-gpui, `cyndi-console.c:104-116`, `pi-pane.c:226-239`, `mojo-terminal/terminal.c:18-29` (the last three the same dozen lines); off in python, emacs, neovim | a spawn with SETSID that takes descriptor 0 as its terminal, which `swarm/core-batch` brings near; then `forkpty` can be given over it as one function |
| **Function called through a pointer of another type** traps | linked through Binaryen: glib and the 13 packages on it, ghostty-gtk, shared-mime-info, qjs, zsh, blender. Patched: openblas (3,941 lines, going upstream's way), toybox, libterminfo, matplotlib (another FreeType). Wine has its own rewriter, `icall.c` with its run-time half, 670 lines, since the driver's flag works on a whole program only | WebAssembly's rule, not Dolly's. The one hole: the driver has no way to say it for some objects. Not worth building for Wine alone |
| **Collector cannot see locals** | emacs (2) at `-O0`; ladybird (3) by `--spill-pointers` | A4-emacs-without-optimisation |
| **Rust and Zig say "emscripten"** | 46 patch files, 268 lines | A4-rust-crate-patches-copied |
| **Shared writable mapping is a copy** | sqlite, codex, padu | A4-sqlite-three-ways |
| **No FIONREAD** | emacs (2), codex, craft, padu | A4-fionread |
| **`poll` ignores POLLRDNORM** | padu (`polling.patch`) | task 20261222-155100-libc-poll-rdnorm |
| **Socket options**: SO_PEERCRED | tokio in codex, craft, padu; tmux | a small addition of libc and kernel: the peer's number is known to the kernel. SO_REUSEADDR on a local socket: pcmanfm patches a refusal |
| **An object that is only a constructor is dropped from a static library**, so its resources are missing at run time | libadwaita, gtksourceview4, libhandy, mousepad, ghostty-gtk, gtk4-check, gtk3 with librsvg: seven recipes with `-Wl,--export=X_get_resource` or `--undefined=` | the usual meaning of a static library; `--whole-archive`, which `cc` takes, or the packages' `.pc` files, as gtksourceview4 and libhandy do. libadwaita does not, so each user must know |
| **No `msgfmt`** | geany, evince, mousepad (three patches of 9 hunks), shared-mime-info | a `gettext-tools` package, or 60 lines of Python as `msgfmt` with `--desktop` and `--xml` in the `gtk-build` image: no core |
| **An image keeps one time for all files**, so make starts again | llvm-build, padu, pi-gpui, zig-llvm, emacs-gtk, blender: a `touch` or a second build | wanted for images that repeat (task 20261210-154534-reproducible-images) |
| **`configure` by hand** | 18 | A4-configure-answers-by-hand |

Of the process rows one change does the most: a spawn that can start a session on a given terminal. It takes the reason from 10 of the 21 ports in the first row.

How the languages do the same thing today:

| | starts a program | its own session | net |
| --- | --- | --- | --- |
| C, Rust, Zig, Lean | libc `posix_spawn` | refused; Lean says yes | local sockets by libc |
| Python | own C module over the process contract, own search of PATH | says yes | local sockets; HTTP by `_dolly_http` |
| Go | own packet to the kernel, written in Go beside libc's (`syscall`, `StartProcess`) | no field | none, not even local; HTTP by the broker |
| Janis | `Dolly.processSpawn`, own search of PATH | refused | HTTP by `fetch` over the broker |
| Qt, Neovim's terminal | not at all | | |

Go and libc encode the same spawn request twice, so a change of the contract (the session flag) must be made in both.

## Ways to reconcile
Recommended: use this as the list of what a core batch should bring, in this order: the session flag with its terminal, POLLRDNORM, SO_PEERCRED, FIONREAD; and after each, take out the port's workaround in the same round. The rest is in the packages and is named in the files above.
Each core item rebuilds every image, so none goes alone.

## Done when
After the next core round every port named in rows 2, 3 and 9 has been looked at, and its workaround is gone or its reason is written anew.
