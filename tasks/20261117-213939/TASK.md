# Packages users can install: break out every useful library and tool, one consumer or not

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: packages,owner

## State, 5 December 2026

Done (round two on `ws/packages`, in main since 0.1.8): 24 packages, each with its own build from
a pinned upstream archive, a licence record and an amy case, and their consumers install them
instead of building them:
- `demos/tools`: eigen, imath, libdeflate, openjph, openexr, robin-map, pugixml, yaml-cpp,
  pystring, minizip-ng, opencolorio, openimageio, onetbb, glslang (Blender's libraries);
- `demos/gtk`: libepoxy; `demos/slopyard`: lua5.5; `demos/neovim`: utf8proc, tree-sitter;
  `demos/mojo`: xxhash, opentelemetry-cpp; `demos/zero-ad`: enet; `demos/x11`: libmd,
  libxfont2; `demos/sdl2`: sdl2-x11; `demos/ghostty-gtk`: libadwaita.
Round 5 built them and passed the amy tests of tools, gtk, slopyard, neovim, mojo, zero-ad, x11
and sdl2 in Chromium and Firefox (`work/night-1201/build/round-seed5-demos.log`).

Recorded reasons, none the consumer count:
- libadwaita has no amy case: it links GTK's static libraries, which only the `gtk-build`
  toolchain holds; `ghostty-gtk`'s build and test are its use.
- Box3D with threads: Slopyard reaches its pthread and SIMD paths by defining `__EMSCRIPTEN__`
  (`demos/slopyard/src/box3d-simd.c`); a package waits for Box3D's detection to know Dolly.
- OpenAL Soft's {fmt} 11.1.1: its CMake adds the bundled copy with no option for another; the
  `fmt` package (12.1.0) is the one a user installs.

Left:
- ggml: no package and no reason. llama.cpp's is built inside `llama-cpp` by
  `demos/local-llm/CMakeLists.txt` with the WebGPU backend; a package needs that file split,
  `llama-cpp` built over `LLAMA_USE_SYSTEM_GGML`, the local-llm and speech chains rebuilt and tested
  on WebGPU (transcribe.cpp's ggml is another commit).
- The audit's candidates of 1 December (below): GTK 4's stack in `gtk-build` and whether
  `amy install gtk3` links a program; `ladybird-deps`' 21 libraries; and the owner's question on a
  second version of a package (APNG libpng, ICU 78). Dear ImGui and cimgui are `pkg-03`'s (done).

The owner, 2026-11-18 morning, on `20261117-123021-packages-00`'s verdicts:

> Regarding not breaking out packages because there "is a single consumer", thats not an
> argument. I want users that try dolly to have as many useful packages to choose from as
> possible.

So the measure of a candidate is whether a user of Dolly would install it. How many of the
catalog's builds use it today does not count. Each candidate gets its own package with its own
build, a test or amy case, and a licence record, and the builds that compile it for themselves
`INSTALL` it.

## Reopened from packages-00

These are packages-00's verdicts given for one consumer, or for one example:
- ENet, from 0 A.D.;
- libmd and libXfont2, from xorg-server;
- utf8proc and Tree-sitter, from Neovim;
- libadwaita, from Ghostty;
- xxHash and OpenTelemetry's headers, from Mojo;
- OpenAL Soft's bundled {fmt}, against the `fmt` package;
- Blender's own libraries: OpenImageIO, OpenColorIO, OpenEXR, Imath, oneTBB, Eigen and the rest;
- Lua 5.5, from Slopyard;
- SDL2 with X11's video driver, from `imgui-x11`;
- Box3D with threads and SIMD, from Slopyard;
- libepoxy, from GTK and Blender;
- ggml, from llama.cpp and transcribe.cpp.

Other packages-00 verdicts stand where their reason is not the consumer count: a version a package
cannot share, or a build that patches its copies, decides those. Each such reason is to be read
again against the owner's measure.

## Done when

Every candidate above is a package that installs and passes its case in Chrome and Firefox, or
has a recorded reason that is not "one consumer".

## Audit 2026-12-01: library stacks that live in toolchains

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, helper packages; evidence
`work/audit-1201-evidence/packages/duplicates.tsv`, `packages.tsv`). Candidates this task does not
name yet:

- `demos/gtk/Dollyfile-gtk-build:64-75` (since 2026-10-15) builds FriBidi, HarfBuzz, fontconfig,
  cairo, graphene, gdk-pixbuf, Pango and GTK 4 into the toolchain; none is a package. The `gtk3`
  package's `gtk+-3.0.pc`, read in its snapshot, requires cairo, gdk-pixbuf, pangoft2, fribidi and
  fontconfig, which no package provides: `amy install gtk3` in a session likely cannot link a
  program. Not tried; `pkg-config --libs gtk+-3.0` after the install in `default` confirms or
  refutes it.
- `demos/ladybird/Dollyfile-ladybird-deps` (2026-11-25, a week after the owner's rule) builds 21
  libraries in one toolchain, by its own comment (`:11-17`) "the libraries Ladybird's browser
  links that Dolly has no package of": OpenSSL, ICU 78, libwebp, dav1d, libavif, libjxl, Highway,
  Little CMS, libpsl, WOFF2, simdutf, simdjson, libedit, LibTomMath, SDL3, Skia, and libpng 1.6.50
  with the APNG patch beside the `libpng` package's 1.6.59 and ICU 78.2 beside the `icu`
  package's 68.2.
- Dear ImGui and cimgui are compiled in `demos/desktop/Dollyfile-amy-gui` (2026-11-21) and
  `Dollyfile-system-monitor` (2026-11-28) beside the `imgui` package (`demos/sdl2/Dollyfile-imgui`);
  whether `libimgui.a` links over `sdl2-x11` is not measured.

The question the version cases raise for the owner: when a consumer needs another version or a
patched build of a library that is a package (APNG, ICU 78), is that a second package
(`icu78`), a newer first package that the older consumer moves to, or a recorded reason to build
inside the consumer's toolchain?

The catalog as measured: 250 packages (40 core, 210 in 37 demos), 215 with their own build; of
the 66 added since 2026-11-18, 58 are own builds; 53 have no recipe consumer and 98 exactly one,
which by the owner's measure is no defect.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. The owner's direction of 17 November; packages were broken out through 0.1.8 to 0.1.10.
