# Upstreams built more than once: sbase 3, Dear ImGui 3, Git 2, NumPy 2, libpng and ICU at two versions

- STATUS: OPEN
- PRIORITY: 180
- TAGS: audit,packages

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, helper packages). The full table with
recipe lines and recorded reasons: `work/audit-1201-evidence/packages/duplicates.tsv`.

## What it is

Recipes that compile the same upstream instead of installing one package:

| upstream | where | recorded reason |
|---|---|---|
| sbase, one archive, three compiles | `Dollyfile-system-tools:18` (40 tools), `demos/tools/Dollyfile-sbase:19` (8 tools), `demos/tools/Dollyfile-tar:29` (tar, two patches) | the core may not install a demo's package |
| Git, objects compiled twice | `Dollyfile-git:25`, `Dollyfile-git-http:27` | Git keeps no libgit.a (`packages-00`) |
| NumPy | `demos/python/Dollyfile-python-data-build:46`, `demos/blender/Dollyfile-blender:58` | Blender links with cast emulation |
| Dear ImGui, three; cimgui, two | `demos/sdl2/Dollyfile-imgui`, `demos/desktop/Dollyfile-amy-gui:33`, `Dollyfile-system-monitor:29` | amy-gui's comment: over `sdl2-x11` |
| libpng 1.6.59 and 1.6.50 with APNG | `libpng` package, `ladybird-deps` | Ladybird's vcpkg pin |
| ICU 68.2 and 78.2 | `icu` package (0 A.D.), `ladybird-deps` | SpiderMonkey's ICU against Ladybird's |
| Python build wheels (cython, meson-python, ...) | pip-installed in three builds | none found |

Recorded and not questioned here: LLVM at four revisions (Dolly's, 22 for Zig, Rust's fork,
Modular's), Box3D with threads, Zig and WAMR in two configurations, Ghostty 1.0 and 1.4, Lua 5.1
and 5.5, Wine's GIMP-era GLib.

The sbase case is in the core: `tar` in the core extracts only, the `tar` package creates, both
from the same archive, because a core recipe cannot `INSTALL` from `demos/tools`. That is the
rule "the core never depends on demos" producing a duplicate; the other way round (the demo
installing the core's build) is open to it.

## The question

Per row without a recorded reason (ImGui and cimgui, the Python wheels, sbase): a package the
others install, or a reason written in the recipe. For sbase: do the eight tools and `tar` of
`demos/tools` belong in the core's `posix`, or does `demos/tools` keep them from the core's
build?

## What would settle it

For ImGui: a link test of `amy-gui` against the `imgui` package over `sdl2-x11`. For sbase: the
size of `posix` with the eight tools added against the owner's view of what the base holds
(`tasks/20261104-143110-modules-r3`).

## State, 1 December 2026

Folded into the owner's pkg-02 decision (1 December): every upstream gets one package with its own build, which removes the duplicates here. Still to check per row: amy-gui against the `imgui` package over `sdl2-x11`; sbase built once; Blender's NumPy variant. Not started.

## State, 2 December 2026: Dear ImGui and cimgui built once each

Four recipes compiled ImGui (the audit counted three: `imgui-x11` makes four). Now:
- `cimgui` (`demos/desktop`) builds ImGui, cimgui and the SDL2 and SDL_Renderer backends over
  `sdl2-x11` once, as cimgui's own build makes them (C linkage, no exceptions or RTTI, obsolete
  functions and demo windows out): `libcimgui.a` and `cimgui.h`. `amy-gui` and `system-monitor`
  use it, each adding its own C object to a copy of the archive for `zig build`.
- `imgui-x11` links the `imgui` package's core (`-limgui`) and compiles only the backends over
  `sdl2-x11` and upstream's example.
- What stays two builds, being two configurations: the `imgui` package (upstream's defaults, for
  C++ programs) and `cimgui` (cimgui's).
Built: cimgui, amy-gui, system-monitor, imgui-x11, desktop. Passed in Chromium and Firefox:
imgui, sdl2, sdl2 both, sdl2 audio, amy sdl2 (its cases install imgui-x11), amy-gui alone, the
System Monitor; source tests 479.

Left of this task: sbase and Git (core recipes: after arch-06's seed round, which rewrites
`system-build`), Blender's NumPy variant, libpng and ICU at two versions.
