# Licences

An engineering audit of what the sites distribute, as of 2026-10-05 (the Wine
port's LGPL files noted 2026-11-07); not legal advice. **Owner** marks points that need the owner's decision.

[`config/upstreams.json`](../config/upstreams.json), for what the core builds,
and each demo's `demos/DEMO/upstreams.json`, for what only that demo builds,
name every upstream the catalog builds or bundles. Packaging generates
`/licences/` from them ([`upstreams.mjs`](../scripts/upstreams.mjs)) for the
site's catalog: project, use, licence, pinned version, what the site serves and
which recipes read it; upstreams pinned in other formats (Rust programs, models,
0 A.D. libraries) show no version. [`upstreams.test.mjs`](../test/upstreams.test.mjs)
fails when a recipe `SOURCE` or a pin of [`source-pins.sh`](../config/source-pins.sh)
(or of a demo's own `source-pins.sh`, which the core's sources) has no entry.

## What the sites distribute

- **Runtime**: `dist/dolly.wasm` and the seed `dist/dolly.data`: Dolly, Emscripten
  (the kernel) and the sources of musl, mimalloc, dlmalloc and compiler-rt, LLVM's
  compiler and headers, the Ghostty kernel plugin,
  and the Iosevka font.
- **Images**: snapshots of programs compiled in Dolly from pinned sources, plus
  the Rust and Go seeds, which Dolly's previous round built, and files built
  outside Dolly: model weights, fonts and game data.
- **Sources**: every site-path `SOURCE` of the catalog under `dist/static/`,
  the recipes and headers, at the same release path as the images.
- **Dolly's code**: MIT ([`LICENSE`](../LICENSE), `package.json`), except 32
  files marked `SPDX-License-Identifier: GPL-2.0-or-later` because they are
  compiled into GPL programs: the Seven Kingdoms port in `demos/rts`
  (`Makefile`, `OAUDIO.h`, `arena.*`, `config.h`, `input.*`, built with the game),
  the 0 A.D. `engine.patch`, the Xonotic port's `Makefile`, `dpgpurast.c`,
  `dpshaders.c` and `simd-unit.c`, and the Blender port's GHOST system and GPU
  backend (`demos/blender/ghost`, `demos/blender/webgpu`); the Blender port's `blender-dolly.patch`,
  which changes GPL files and is under their licence; and 4 files marked
  `SPDX-License-Identifier: LGPL-2.1-or-later` because they are compiled into
  Wine: the Wine port's `dlls/winedolly.drv/dolly.h`, `port/shcore/initguid.h`,
  `port/shell32-dolly.c` and `winebuild-dolly.c`; and the Qt port's platform plugin and
  mkspec, marked `LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only` because they are compiled
  into Qt (`demos/qt/qpa-dolly`, `demos/qt/mkspecs`). The agents, spectators and viewers are separate
  programs that drive the games over pipes and screenshots; they are Dolly's own
  and MIT. The MIT grant covers Dolly's own files only; it does not relicense
  the upstream code an image contains.

## Obligations and status

| Family | Shipped as binaries | Obligation | Status |
| --- | --- | --- | --- |
| GPL-2.0/3.0 | Git, Make, less (through GNU termcap), Emacs, tree, dte, the lz4 program, Seven Kingdoms, 0 A.D. engine, Xonotic (engine, game logic, data, fonts), Blender, Mousepad, galculator, GPicView, PCManFM, shared-mime-info's `update-mime-database`, desktop-file-utils, Emacs's GTK build (`emacs-gtk`), Poppler and its tools, Evince, mtPaint, Geany (with Scintilla and Lexilla, whose HPND licence text is in `/usr/share/licenses/geany`), NetSurf's GTK build (the `netsurf` package: GPL-2.0-only, with GTK and GLib under LGPL, a combination GPL-2.0 permits; its libraries' licences are in `/usr/share/licenses/netsurf` and its source is the served `gtk-apps/netsurf-gtk.tar.gz`), Dolly's GPL files | Complete corresponding source, including build scripts, or a written offer | Met: the prepared source archives and the recipe that builds them are served beside the images, for 0 A.D., Xonotic and Blender too (below) |
| IJG | IJG libjpeg in Wine's NetSurf; libjpeg-turbo in Xonotic, Pillow (`python-data`), GTK and Blender | Source: the unaltered `README` with it; binaries: the documentation states that the software is based in part on the work of the Independent JPEG Group | `README` kept as `/usr/share/licenses/libjpeg/README` in `wine`, libjpeg-turbo's `README.ijg` as `/usr/share/licenses/libjpeg-turbo/README.ijg` (and `/usr/share/licenses/blender/libjpeg-turbo/README.ijg`, `/usr/share/licenses/pillow/libjpeg-turbo/README.ijg`, `/usr/share/licenses/xonotic/libjpeg-turbo/README.ijg`); the statement is in the Xonotic section below, under combined binaries and on `/licences/` |
| LGPL-2.0+ | OpenAL Soft, static in the 0 A.D. engine; FFmpeg (LGPL-2.1-or-later), static in `ffmpeg` and `ffprobe`; GLib, Pango, cairo, gdk-pixbuf, ATK, GTK 3 and GtkSourceView, static in `mousepad`, `galculator`, `gpicview`, `emacs-gtk`, `evince` (with libhandy) and `pcmanfm` (with libfm and menu-cache); librsvg 2.40 and libcroco, static in each of them; IceWM (LGPL-2.0-or-later), the programs of `icewm`; docstring-to-markdown (LGPL-2.1-or-later), Python source in `python-lsp-server` | Source, and the means to relink | Source served (`openal/source.tar`, `ffmpeg/ffmpeg-9.0.2.tar.gz` and the `gtk/` archives as released), and the engine's (below) and the four programs' with libfm's and menu-cache's (`gtk-apps/`), so they can be relinked; the `ffmpeg` package holds its libraries' archives, `gtk-build`, `gtk3` and `gtksourceview4` GTK's; the texts are in `gtk-runtime` (`/usr/share/licenses/gtk-runtime`). IceWM's source is served as released (`desktop/icewm-4.1.0.tar.gz`) with `icewm-dolly.patch`, which changes four of its files, and the recipe that builds it; `COPYING` is in the package. docstring-to-markdown ships as its own source, its licence in its `dist-info` |
| LGPL-3.0 | Qt 6's qtbase (`LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only`, taken under LGPL-3.0), static in `qt-check` | Source, the means to relink, the licence text with the program | Source served as released (`qt/qtbase-everywhere-src-6.12.1.tar.xz`) with `qtbase-dolly.patch`, which changes three of its files, the plugin and mkspec it adds (`qt/qt-dolly.tar`) and the recipe that builds them; the `qtbase` package holds Qt's archives, so a program can be relinked; Qt's texts are in `/usr/share/licenses/qtbase`, and `qt-check` carries the LGPL-3.0 text |
| MPL-2.0 | SpiderMonkey in 0 A.D.; MPL crates vendored by Codex; Eigen's headers in Blender | Source of the MPL files available; tell recipients where | Codex sources served; SpiderMonkey's pinned tarball is served (below); its MPL text is in `zero-ad`; Eigen's source is the `eigen` package's served archive, unchanged, its texts in `eigen` and `blender` |
| Apache-2.0 | LLVM (with exception), Mojo (with exception), TypeScript, Neovim, luv, Codex, WAMR, Meson, WABT, Droid Sans Fallback, crates, npm packages; OpenImageIO and oneTBB in Blender; importlib_metadata and Jedi's typeshed stubs in `python-lsp-server` | Licence copy, NOTICE files, modified files marked | OpenImageIO's changed files are those of `openimageio-dolly.patch`, served with its source; its and oneTBB's licence and third-party notices are in their packages and `blender`. Codex `NOTICE`, crates' notices and TypeScript notices shipped; the Android fonts' `NOTICE`, the licence's text, is in `display`. LLVM's text is in every compiler image as `/usr/share/licenses/libcxx`; its exception covers runtime code compiled into programs. The Mojo compiler's patched files are those of `mojo-dolly.patch` and the target's patches, served with its source |
| MIT, BSD, ISC, HPND, curl, Zlib, BSL, bzip2, ICU | Most of the catalog, X.Org's libraries and programs (libXft among them), dmenu, Dear ImGui and cimgui in `amy-gui` | Copyright and permission notice with copies, binaries included (not for Zlib or BSL binaries) | Shipped in `/usr/share/licenses`, including musl, Emscripten and every vendored crate's own licence files |
| Info-ZIP | zip, unzip | The licence with copies, binaries included; an altered version may not be called Zip or UnZip | Built from the release archives unchanged; `LICENSE` is in each package |
| Public domain, 0BSD | SQLite, XZ Utils, Berkeley Yacc, toybox, IANA's time zone rules (`tzdata`) | None | SQLite's dedication, xz's `COPYING`, and yacc's, toybox's and the time zone database's `LICENSE` are in the packages |
| flex 2.5.4's licence (BSD, with an acknowledgement) | flex (reflex) | Documentation with binaries displays: this product includes software developed by the University of California, Berkeley and its contributors | The sentence is in this row and in the package's `COPYING`; scanners that it writes carry no such term (flex's own notice) |
| PSF-2.0 | CPython; typing_extensions in `python-lsp-server` | Licence, and a brief summary of changes in a derivative | Both shipped (`DOLLY-CHANGES`); typing_extensions is unchanged, its licence in its `dist-info` |
| CC-BY-SA-3.0 | 0 A.D. art and audio | Attribution and licence; share-alike for adaptations | The repacked mod archives keep `art/`, `audio/` and font licence files; repacking adapts nothing |
| OFL-1.1 | Iosevka, Noto Emoji; 0 A.D. fonts | Licence with the font; no sale of the font alone | The name tables of Iosevka and Noto Emoji carry their notices, and Noto Emoji's licence is in `display`; Iosevka, which reserves no font name, is subset to the glyphs a program can draw, the other fonts are unmodified |
| AGPL-3.0 with the PostScript and PDF font exception | URW's base 35 fonts (`urw-base35-fonts`) | Licence text with the fonts; source of a changed font | `COPYING` and `LICENSE` in `/usr/share/licenses/urw-base35-fonts`; the fonts are Artifex's OpenType files, unmodified, and the exception lets a document embed them |
| GPL-2.0-or-later with the font embedding exception | Xolonium and GNU Unifont 7.0.06 in Xonotic | Licence text with the font | `GPL-2` in the image; the fonts are unmodified inside the release's archives |
| Apache-2.0 weights | Qwen3.5-2B (GGUF by bartowski) | Licence copy; no use restrictions | `qwen3.5-2b` keeps the licence copied into the demo; nothing checks it against the pinned Hugging Face revision |
| LFM Open License v1.0 weights | LFM3-1.7B by Liquid AI | Redistribution with the licence text and Liquid AI's notices; commercial use is licensed only below 10 million US dollars of annual revenue | `lfm3` keeps the licence's text (the same as LFM2.5's, which the owner accepted on 2026-10-23); Dolly is free and earns nothing; nothing checks it against the pinned Hugging Face revision |
| CC-BY-4.0 weights | Parakeet TDT-CTC 110M by NVIDIA (GGUF by transcribe.cpp's authors) | Credit, the licence, and a note of changes | `speech-to-text` and `voice` keep the licence's text and a `NOTICE` naming NVIDIA and the conversion; nothing checks the conversion against the pinned Hugging Face revision |
| Apache-2.0 weights, downloaded | The models Pi's `/local` downloads (`demos/local-llm/models` without `packages`): nothing. Each comes from its publisher's Hugging Face repository at a pinned revision into the user's session, after `/local` names its licence; no file of them is in the repository, an image or a site | None for a download; the user takes the licence | `pi-llm` ships the licence texts the descriptions name (`/usr/lib/dolly-llm/licenses`) |
| CC-BY-4.0 models | Chair Damask Purplegold, (c) 2021 Wayfair, by Eric Chadwick, from Khronos's glTF sample assets, in `newera-editor` | Credit, a link to the licence, a note of changes | Unmodified; the GLB names its author and licence in its own `asset.copyright`, and `/licences/` credits it |
| Anthropic Commercial Terms | Claude Code: nothing. The `closed-source-agent` image downloads 2.1.112 from the npm registry into the user's session after a notice; no file of it is in the repository, an image or a site | Unmodified binary, every built-in sign-in method kept, no paid or intermediated usage, no use of the names as a product name | Met by construction; **Owner**: acceptance of the Commercial Terms |

## Combined binaries

- C and C++ programs link musl with Dolly's port and mimalloc (MIT), dlmalloc (CC0), compiler-rt and
  libc++ (Apache-2.0 WITH LLVM-exception) and Dolly's host clients (MIT).
  All are compatible with GPL-2.0-only Git: the LLVM exception waives the
  sections that conflict with GPLv2.
- Git (GPL-2.0-only) links curl's API over Dolly's fetch-backed libcurl and
  zlib; Emacs (GPL-3.0-or-later) has no GPL-incompatible dependency. No
  program links GNU readline or ncurses.
- `wine` is one executable, so the licences of all it links meet in it: Wine
  and ReactOS Paint (LGPL-2.1-or-later), GLib, ATK, Pango, GTK+ and libart
  (LGPL-2.0-or-later), FreeType (taken under GPL-2.0) with Brotli, libpng, IJG libjpeg,
  fontconfig and Expat (permissive), GIMP (GPL-2.0-or-later) and NetSurf with
  its libraries (GPL-2.0-only). As a whole it is GPL-2.0-only. Every source
  is in the served `wine/source.tar.gz` and each licence under
  `/usr/share/licenses`; TinyCC's win64 release is data beside it, not linked.
- `mojo` is one executable of Mojo and its LLVM (Apache-2.0 WITH
  LLVM-exception), Zstandard (taken under BSD-3-Clause), {fmt} (MIT), xxHash
  (BSD-2-Clause) and inline code of OpenTelemetry's headers (Apache-2.0); each
  text is in `/usr/share/licenses/mojo`. Nothing of Modular's `max/`, which
  has another licence, is fetched or staged.
- Of the packages of `demos/tools`, `lz4` (the program,
  GPL-2.0-or-later) links liblz4 (BSD-2-Clause) and keeps both texts; `jq`
  links the Oniguruma (BSD-2-Clause) and decNumber (ICU licence, in jq's
  `COPYING`) of its own archive; `sqlite3` links zlib and linenoise
  (BSD-2-Clause).
- `python` links SQLite, bzip2 and XZ Utils statically, and `git` libcurl; each
  package carries their licence files.
- `python-data` and the packages of its libraries
  (`numpy`, `python-dateutil`, `pandas`, `matplotlib`, `seaborn`) hold NumPy (BSD-3-Clause,
  with 0BSD, MIT, Zlib and CC0-1.0 parts), pandas, contourpy, kiwisolver,
  cycler, seaborn, python-dateutil, Jinja and MarkupSafe (BSD-3-Clause), Pillow
  (MIT-CMU), fontTools, pyparsing, openpyxl, et_xmlfile and tabulate (MIT),
  packaging (Apache-2.0 OR BSD-2-Clause), tzdata (Apache-2.0)
  and Matplotlib (its PSF-style licence; OFL-1.1 and Bitstream Vera fonts), whose
  extensions link FreeType (under the FTL: portions of this software are
  copyright The FreeType Project, www.freetype.org) with Brotli (MIT), libpng,
  zlib and Qhull statically. Pillow
  links zlib, FreeType and libjpeg-turbo: this software is based in part on the work of the
  Independent JPEG Group. Each library's licence files
  are in its `*.dist-info/licenses/`, as its wheel installs them (Matplotlib's
  include its bundled fonts'); FreeType's, Brotli's, libpng's and Qhull's are in
  `/usr/share/licenses/matplotlib`, and libjpeg-turbo's and Brotli's in `/usr/share/licenses/pillow`.
- `blender` is one executable: Blender (GPL-3.0-or-later as a whole; its own
  sources GPL-2.0-or-later, Cycles Apache-2.0, and the libraries it bundles
  under the licences its `doc/license` lists, kept in
  `/usr/share/doc/blender/license`) with CPython (PSF-2.0) and, statically,
  OpenImageIO and oneTBB (Apache-2.0), OpenColorIO, OpenEXR, Imath and
  pystring (BSD-3-Clause), OpenJPH (BSD-2-Clause), Eigen (MPL-2.0), FreeType
  (under the FTL: portions of this software are copyright The FreeType
  Project, www.freetype.org), libjpeg-turbo (IJG and BSD-3-Clause: this
  software is based in part on the work of the Independent JPEG Group),
  libtiff, Brotli, {fmt}, libdeflate, robin-map, pugixml, expat, yaml-cpp,
  Epoxy (MIT and alike), minizip-ng, zlib, libpng and Zstandard, and glslang
  (BSD-3-Clause, BSD-2-Clause, MIT and Apache-2.0, its Bison parser
  GPL-3.0-or-later with Bison's exception). All are
  compatible with GPL-3.0. Each one's licence files are in
  `/usr/share/licenses/blender`, the sources in the served
  `blender/blender.tar.gz` and the packages' archives, with the recipes
  that build them.
- less links GNU termcap (GPL-2.0-or-later) statically, so the program is a
  GPL one. less itself is taken under its own two-clause licence, which the
  GPL admits; its `LICENSE` and termcap's `COPYING` are in the package.
- tmux (ISC) links libevent (BSD-3-Clause) and NetBSD's libterminfo
  (BSD-2-Clause and BSD-3-Clause) statically: permissive throughout. The
  terminal descriptions compiled into libterminfo are from ncurses's
  `terminfo.src`, which carries no copyright notice of its own. The three
  licence files are in the package.
- OCaml (LGPL-2.1 with its linking exception) is modified for Dolly: the
  patched files are those of the demo's patch, which is applied in the source
  archive served beside the image (`ocaml/ocaml.tar.gz`), so clause 2 is met.
  A program `ocamlc` builds contains its runtime and libraries, which the
  exception lets its author distribute under any terms. The licence is in the
  package.
- The 0 A.D. engine (GPL-2.0-or-later) links SpiderMonkey (MPL-2.0, whose
  secondary-licence clause allows the GPL combination), OpenAL Soft (LGPL),
  SDL2, FreeType, libpng, Ogg/Vorbis, ICU, Boost, {fmt}, libxml2, ENet and
  libsodium: all GPL-compatible. FreeType is dual-licensed and is used here
  under its GPL-2.0-or-later option: its own `LICENSE.TXT` calls the FTL
  incompatible with GPLv2. Seven Kingdoms (GPL-2.0-or-later) links
  SDL2 and Dolly's GPL-marked arena code.
- Codex (Apache-2.0) vendors 1,218 crates for every target and compiles 790
  into the binary: mostly MIT OR Apache-2.0; no crate is GPL-only (`self_cell`
  offers Apache-2.0, `r-efi` MIT). The compiled MPL-2.0 crates (`symphonia*`,
  `option-ext`) stay file-level copyleft; their source is served.
- `newera`, [3D New Era AI](https://3dneweraai.com)'s editor (MIT OR Apache-2.0), is one
  executable of its crates and the 313 crates.io crates it compiles for Dolly's target: MIT,
  Apache-2.0, BSD, ISC, Zlib, Unicode-3.0 and the like, permissive throughout (one offers
  Apache-2.0 OR GPL-2.0-only, taken under Apache-2.0); egui's default fonts are under OFL-1.1 and
  the Ubuntu Font Licence. Its licences and each crate's are in `/usr/share/licenses/newera`; its
  source is served with Dolly's changes (`demos/newera/config/newera.patch`), and its route
  credits it with a link to 3dneweraai.com.
- Donna (MIT, `donna/LICENSE` in the served `donna/donna.tar.gz`) links
  wasmtime and its other vendored crates (Apache-2.0 WITH LLVM-exception,
  MIT OR Apache-2.0 and other permissive terms) and, statically, GTK 4 with
  GLib, Pango, cairo, GDK-PixBuf and FriBidi (LGPL), HarfBuzz, fontconfig,
  FreeType, graphene, libepoxy, pixman and the X client libraries. The
  archive holds the crates' sources, and the libraries' sources are served
  with the recipes that build them, so the program can be relinked. The
  package keeps Donna's licence and each crate's in
  `/usr/share/licenses/donna`; the libraries' come with `gtk-runtime`, which
  it installs.
- `godot` and `godot-editor` are each one executable of Godot (MIT), the
  third-party libraries its release carries, each named with its licence in
  Godot's `COPYRIGHT.txt` (FreeType under the FTL among them: portions of this
  software are copyright The FreeType Project, www.freetype.org), and Mesa
  (MIT and permissive parts), linked in: permissive throughout. Both texts and
  Mesa's are in each package. `dodge-the-creeps`'s pack holds the demo's code
  (MIT), Kenney's images (CC0-1.0), the Xolonium font (OFL-1.1) and HorrorPen's
  music (CC-BY-3.0, credited in the game's `README.md`); each text is in
  `/usr/share/licenses/dodge-the-creeps`.
- `ladybird-js` is one executable of Ladybird's libraries (BSD-2-Clause) and, statically, ICU 78
  (Unicode-3.0), simdutf, simdjson and fast_float (Apache-2.0 OR MIT), LibTomMath (Unlicense),
  libedit (BSD-3-Clause), NetBSD's libterminfo, {fmt} (MIT) and the vendored crates of LibJS's,
  LibRegex's and LibUnicode's Rust (MIT OR Apache-2.0, ICU4X's Unicode-3.0): permissive
  throughout. OpenSSL's headers (Apache-2.0) are compiled in, its library not. Each text is in
  `/usr/share/licenses/ladybird`.
- `ladybird`, the browser, is Ladybird's libraries, helpers and GTK 4 front end (BSD-2-Clause)
  with, statically, what `ladybird-js` has and OpenSSL's library (Apache-2.0), Skia (BSD-3-Clause),
  libpsl, woff2, Little CMS (MIT), libwebp, libjxl (BSD-3-Clause), dav1d, libavif (BSD-2-Clause),
  highway (Apache-2.0 OR BSD-3-Clause), libpng (libpng-2.0), SDL3 (Zlib), Wuffs (Apache-2.0),
  ANGLE's headers (BSD-3-Clause), Chromium's HSTS list (BSD-3-Clause), the vendored crates of its
  Rust (MIT OR Apache-2.0 and permissive terms; `adblock` MPL-2.0, its source served in
  `ladybird/vendor.tar.gz`), and Dolly's GTK 4 with libadwaita, GLib, Pango, cairo, GDK-PixBuf,
  FriBidi and FFmpeg's libraries (LGPL), HarfBuzz, fontconfig, FreeType, graphene, libepoxy,
  pixman, libxml2, SQLite, libjpeg-turbo, Mesa's EGL and softpipe and zlib, whose sources are
  served with the recipes that build them, so the program can be relinked. It carries six of URW's
  base 35 fonts (above). The texts of its own parts are in `/usr/share/licenses/ladybird`, URW's
  in `/usr/share/licenses/urw-base35-fonts`.
- Pi and the npm packages it depends on, run in QuickJS, are under MIT,
  Apache-2.0, BSD-3-Clause, ISC, BlueOak-1.0.0, Unlicense and 0BSD.

## Cloudflare

Serving is distribution whatever the host: the site carries the obligations
for the binaries it serves. Packaging takes sources from the same catalog
closure as the images, so the site serves its own catalog's sources, and
slopshare.dev (and daugasauron.com, the same deployment) keeps every published
version's sources under that version's path for as long as it serves the
version. Each release records the Dolly commit that built it
(`release/source.commit`); the patches and preparation scripts behind a
prepared source are in that commit on GitHub. The host's terms do not change a
licence. The export writes the site's `robots.txt` at the host root
([development](development.md)).

## 0 A.D.

0 A.D. is built in Dolly: the packages of the libraries it links (each from
its own source archive, such as `spidermonkey/source.tar.gz`, SpiderMonkey
128.13's pinned tarball without its test suites, with 0 A.D.'s patches and
Dolly's, and `enet/source.tar.gz`, ENet with Dolly's transport) and
`zero-ad-engine` (the engine, from `zero-ad-build/engine.tar.gz`), whose inputs
the site serves. `zero-ad-data` makes the game content from Wildfire Games' data
archive, which the site serves too: its SPIR-V shaders are translated to WGSL
by Naga, built in Dolly (the GLSL sources stay in the mod archives). `zero-ad-engine` keeps the
licences of every statically linked library under `/usr/share/licenses/zero-ad/`,
SpiderMonkey's MPL-2.0 text and the licence files of the vendored Rust crates
compiled into its `libjsrust.a` (Mozilla's own crates are MPL-2.0).

## Xonotic

Xonotic 0.8.6 is built in Dolly: the `xonotic-engine` package compiles DarkPlaces
(GPL-2.0-or-later) and Dolly's files for the port, and the `gmqcc` package gmqcc (MIT), from
`xonotic/source.tar.gz`, the release's source zip; the engine links libjpeg-turbo
(its own licences, `README.ijg` kept as `/usr/share/licenses/xonotic/libjpeg-turbo/README.ijg`),
which the `libjpeg-turbo` package builds from `libjpeg-turbo/source.tar.gz`; the site
serves both as recipe inputs, together with the
QuakeC game logic (`qcsrc`, GPL-3.0-or-later; `lib/warpzone` MIT or
GPL-2.0-or-later, `lib/csqcmodel` MIT) that gmqcc compiles in `xonotic-build`.
Dolly's own files compiled into the engine, `demos/xonotic/Makefile`,
`dpgpurast.c`, `dpshaders.c` and `simd-unit.c`, carry
`SPDX-License-Identifier: GPL-2.0-or-later`; the six
hunks of `darkplaces-dolly.patch` change engine files and take the engine's
licence. FreeType, libpng, Ogg and Vorbis come as static libraries from their
packages, with their licence files; FreeType is used under its GPL option, as in 0 A.D.,
and its source, `freetype/source.tar.gz`, is in the `xonotic` closure the
site serves. The `xonotic-data` package takes the release's
`data`, `maps` and font archives unmodified as prebuilt files
(`xonotic/data/`, GPL-3.0-or-later by Xonotic's `COPYING`; the compiled
`progs.dat`, `csprogs.dat` and `menu.dat` inside `data.pk3` are the
release's; Xolonium and GNU Unifont 7.0.06 are GPL-2.0-or-later with the
font embedding exception, and the site serves their corresponding source
beside the image: GNU's `unifont-7.0.06.tar.gz`, whose precompiled TTF is
the shipped file, and `xolonium-v4.2.tar.gz` from the font's repository,
whose `xonotic/` directory and Makefile build the shipped GPL variant from
the FontForge sources) and keeps Xolonium's README, Bitstream's notice for
the Vera glyph sheet and Dolly's `NOTICE` for the fonts under
`/usr/share/licenses/xonotic-data/`. `xonotic-engine` keeps Xonotic's `COPYING`,
`GPL-2` and `GPL-3`, the warpzone and csqcmodel MIT notices, Dolly's `NOTICE`
(the IJG sentence and FreeType's GPL option) and the licences of what the client
links (libjpeg-turbo, FreeType, Brotli, libpng, Ogg, Vorbis, SDL2 and the X
libraries) under `/usr/share/licenses/xonotic/`.
This software is based in part on the work of the Independent JPEG Group.
The pass over the shipped archives (task `20261006-122433-xonotic`,
2026-10-07) found every statement inside them GPL or GPL-compatible and none
under non-commercial, no-derivatives, Creative Commons or used-with-permission
terms. The owner's calls: the assets without a statement of their own rest
on the release grant; `gfx/vera-sans-big.jpg` is a Bitstream Vera glyph
sheet with no notice, upstream included; the release has no trademark
statement for the Xonotic name and logo.

## Fixed gaps

musl's, mimalloc's and compiler-rt's notices (kept by `system-build`), WAMR's licence in its
source archive, every vendored crate's licence files under
`/usr/share/licenses/PROGRAM/crates/` for rg, fd, protox and codex (123 of
Codex's crates ship none; their `Cargo.toml` names the licence), and CPython's change
summary.

## Decisions

The owner delegated three decisions (task `20261005-135857-licence-owner`):

1. 0 A.D.'s missing corresponding source is now served (above).
2. Dolly's agents, spectators and viewers are MIT; only the 12 files compiled
   into Seven Kingdoms, 0 A.D. or Xonotic stay GPL-2.0-or-later.
3. ClassiCube's default texture pack names no licence: upstream's
   `license.txt` covers its code, `credits.txt` names Goodlyay as the artist,
   and when asked for the pack's licence (ClassiCube issue 1430, 2025-09-07) he
   granted permission to one named project only. Dolly ships its own MIT
   procedural textures instead (`demos/classicube/textures.mjs`).
