# 129 of our 244 threaded programs hold no `pthread_create`

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: core,rust,threads,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** To count which unthreaded programs hold `pthread_create` (task `20261225-122837`). The reverse is the larger number.

**Counted** (25 December, the 430 images in `work/swarm/tree-04ag/dist`, without libc-test; `work/swarm/scratch-R3/pt/count.py`). A program is threaded if it exports `dolly_thread_start`. It holds `pthread_create` if the ten longest pieces of that function's code, those the linker doesn't change, are all in it. 522 programs, 244 threaded: 85 hold it, 129 don't, and of 30 it can't be said, since wasm-opt rewrote their code (Blender, Ladybird, the GTK programs).

| Which | How many | What threads them |
| --- | --- | --- |
| Rust build scripts of padu-deps and pi-gpui-crates | 95 | `demos/rust/rust-linker.c` line 92: `-pthread` for every executable |
| cbindgen, naga, protox, biscuit, onedrawing, one of pi-gpui's | 6 | the same line |
| Poppler's ten tools; IceWM's five in two images; dmenu | 21 | `fontconfig.pc`: `Libs: ... -pthread` |
| Qt's `moc`, `syncqt` and three others | 5 | `-DCMAKE_CXX_FLAGS=-pthread` in `Dollyfile-qtbase` |
| `llvm-config` of rust-llvm | 1 | `-pthread` in `CMAKE_CXX_FLAGS` |
| `ocamlyacc` | 1 | `LDFLAGS=-pthread` |

The fontconfig row is shown with the host's `pkg-config` on the images' own `.pc` files: each of the three recipes' package lists gives `-pthread` once, from fontconfig, and IceWM's list without fontconfig gives none. `libfontconfig.a` uses mutexes only and starts no thread.

**What it costs: not measured yet.** A threaded program reserves a shared memory of its whole ceiling at once, and an image must give it `threads@0`. The time of a start and the memory held, threaded against plain, in Chrome and WebKit, come tonight (`scratch-R3/page/needless.mjs`).

**A way.** `-lpthread` instead of `-pthread` in these places, once `cc` threads only a program that starts a thread (`round/lpthread`).
- It must wait until the images' own `cc` has that driver, a round after the driver's commit. Before that `-lpthread` is dropped in silence, and every Rust program that does start a thread would fail.
- Rust: one word in `rust-linker.c`, one pin in `Dollyfile-rust-sdk`. 46 more recipes stand on that image and get new pins (Codex, Pi, Typst, SpiderMonkey, 0 A.D., Xonotic among them). `rustc` itself is linked `-rdynamic` and stays threaded.
- fontconfig: `sed` in `Dollyfile-gtk-build`, as `Dollyfile-pixman` already does for pixman's file. 39 recipes stand on it. GTK programs get `-pthread` from `glib-2.0.pc` in any case.
- A program that starts threads is then linked twice. One that no longer is threaded gets libc's malloc instead of mimalloc: for cbindgen or `moc` that may cost time, to be measured.

**How to know it's done.** The count again: no plain program is threaded without `pthread_create`, and those that hold it still run their threads.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
