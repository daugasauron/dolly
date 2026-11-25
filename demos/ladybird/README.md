# Ladybird

Ladybird, the browser, built inside Dolly from a pinned commit of its main branch, to compare
with Chromium. The first part is LibJS's shell.

## Images

- `ladybird-js`: `ladybird-js`, Ladybird's `js`: LibJS with its bytecode interpreter, BigInt on
  libtommath and Intl on ICU 78.
- `ladybird-deps`: a build stage, gtk-build with the libraries the browser links that Dolly has no
  package of, built into `/opt/ladybird` ([`browser-deps.slop`](browser-deps.slop)): Skia,
  OpenSSL, ICU 78, the image codecs, SDL3's gamepad part and the rest.
- `ladybird`: the browser, its helpers and its GTK 4 front end; `ladybird --headless=screenshot
  --screenshot-path=FILE URL` draws a page fetched through Dolly's HTTP broker into a PNG, and
  `GDK_BACKEND=dolly ladybird URL` opens its window on the page.
- `ladybird-browser`: Ladybird's window on the page at once, at its home page, slopshare.dev.

## How it is built

Upstream's libraries are built by their own `CMakeLists.txt`, their Python generators and their
Rust crates (with Cargo, offline), under Dolly's top level, [`CMakeLists.txt`](CMakeLists.txt),
in place of upstream's: upstream's asks for every dependency of the browser, and its compiler
options include some Dolly's driver does not take. The dependencies Dolly has no package of are
built first by [`deps.mk`](deps.mk) at the versions Ladybird's `vcpkg.json` pins.

- Clang has no `_Float16` for WebAssembly; `__fp16` computed as half is the same IEEE binary16
  (flags in `CMakeLists.txt`).
- AK allocates with the C library, upstream's path for sanitizer builds: a threaded program's
  allocator in Dolly is mimalloc already.
- [`ladybird-dolly.patch`](ladybird-dolly.patch): Dolly where upstream lists systems or
  processors (stack bounds, entropy, the NaN-boxed pointer's width, frame records), Rust linked
  through Dolly's rustc adapter, and LibJS's archive not merged with `ar -x`.
- Staged on the host ([`prepare-ladybird-sources.py`](prepare-ladybird-sources.py)): OpenSSL's
  `Configure` and the headers it generates, which are Perl ([`openssl-dolly.conf`](openssl-dolly.conf)),
  and libedit's function tables, which its `makelist` shell script writes.

The browser's helpers (WebContent, RequestServer, ImageDecoder, WebWorker, Compositor) are threads
of its process here: a Dolly process is a WebAssembly memory of its own, so separate processes
could share neither the buffers a page is painted into nor the descriptors handed on. Each helper's
program is linked into the browser under its own name and started on a thread at its entry; a
descriptor goes as its number in the message, and every mapping of a buffer's file is its first
(`ladybird-dolly.patch`). There is one WebContent at a time. The RequestServer fetches through
Dolly's libcurl, the HTTP broker's. LibWeb's WebGL calls GL ES, which Dolly's Mesa exports only
through `eglGetProcAddress`: [`gles-entry-points.py`](gles-entry-points.py) writes the functions
LibWeb names, each through it (WebGL is off here). [`link-lean.py`](link-lean.py) deletes the
objects their archives hold before the link, whose filesystem is in the build's memory.

LibGC scans the stack for pointers, and a WebAssembly function's locals are not in memory: a
collection at the wrong moment would free a live object. Binaryen's `--spill-pointers` (with
`demos/tools/binaryen-spill-wasm64.patch`, for wasm64) stores the pointers a function holds
across a call on its stack first, then `-O2` optimizes: `ladybird-js -g`, which collects at
every allocation, runs right only so, as does `ladybird -g`. On the browser the pass runs alone:
Binaryen's optimizations of a 165 MB program take more than 13 GB.

`ladybird-browser` sets the home page as a person would, in Ladybird's own settings file
(`newTabPageURL` in `~/.config/Ladybird/Settings.json`), and its bookmarks, sites that send CORS
headers, slopshare.dev first, in `Bookmarks.json` beside it; quitting Ladybird leaves a shell.

Test: `npm run test:demos -- ladybird` ([`test/`](test/)).
