# Upstreams built more than once: sbase 3, Dear ImGui 3, Git 2, NumPy 2, libpng and ICU at two versions

- STATUS: CLOSED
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

## State, 5 December 2026

Done: Dear ImGui and cimgui (`191635269`, in main). `cimgui` (`demos/desktop`) builds ImGui,
cimgui and the SDL2 backends over `sdl2-x11` once, for `amy-gui` and `system-monitor`;
`imgui-x11` links the `imgui` package's core and compiles only its backends. Two builds stay, being
two configurations: `imgui` (upstream's defaults, for C++) and `cimgui` (cimgui's). Round 5
passed imgui, sdl2, sdl2 both, sdl2 audio, amy sdl2, amy-gui alone and the System Monitor in
Chromium and Firefox (`work/night-1201/build/round-seed5-demos.log`).

Recorded reasons: Blender's NumPy is linked with cast emulation (`demos/blender/Dollyfile-blender`,
`demos/blender/README.md`), so the `numpy` package cannot serve it; libpng with APNG and ICU 78
in `ladybird-deps` wait for the owner's answer on a second version of a package
(`20261117-213939`).

Left, by the owner's pkg-02 rule (one package an upstream, its own build):
- sbase, compiled three times (`Dollyfile-system-tools`, `demos/tools/Dollyfile-sbase`,
  `demos/tools/Dollyfile-tar`);
- Git's objects, compiled twice (`Dollyfile-git`, `Dollyfile-git-http`);
- the Python build wheels (cython, meson-python, ...), pip-installed in three builds, no reason
  recorded.
The core recipes waited for arch-06's seed rounds, which rewrite `system-build`; nothing was
started.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. An audit finding not taken up.
