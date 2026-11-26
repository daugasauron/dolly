# Mesa is a build stage over GTK's, so Godot builds on GTK's whole stack for Mesa alone

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: packages,audit,0.1.9

## State (2026-11-17)

Done on `ws/packages`: `mesa-build`, a toolchain `FROM gtk-build`, is now the `mesa` package
(`demos/ghostty-gtk/Dollyfile-mesa`): the same Meson build with the same options and its EGL check,
`FROM system-tools` with the meson and pkgconf packages for the build, keeping libEGL, the gallium
driver, the EGL, KHR and GL headers and two `.pc` files. `gtk-build` installs it, in place of the
Khronos headers it staged from Mesa's archive; `ghostty-gtk` builds `FROM gtk-build`; `godot` and
`godot-editor` build `FROM system-tools` with the `mesa` and `x11-libs` packages, no longer on GTK.

Godot is a heavy chain this tree does not build: the next round builds `godot`, `godot-editor` and
the games on it and runs their tests.

Built in `work/packages`: `mesa` (34,876,198 bytes against mesa-build's 358 MB, 533 s; Meson finds
the same dependencies as in mesa-build's log and its EGL check draws with softpipe).

Built in `work/packages`: `gtk-build` over the packages (371,121,626 bytes, 1,655 s): fontconfig's
Meson found expat 2.8.5 and gperf, GTK's libtiff-4 4.7.2, libjpeg 3.2.0 and the five X libraries,
libepoxy Mesa's `egl.pc`; its check links and runs a GTK program.

`ghostty-gtk`, the one program built on `gtk-build`, is the consumer with a browser test
(`demos/ghostty-gtk/test/`); it builds on Zig's chain (`zig-llvm`), which this tree does not build:
the next round builds it and runs that test.

Run on `feature/gtk-apps` (2026-11-21), on v0.1.8's catalog: `demos/ghostty-gtk/test/` passed in
Chromium and Firefox over the `mesa` package. Left before closing: Godot's tests on `godot` and
`godot-editor` built `FROM system-tools` (they need a GPU window; not run here).

## Candidate

- Who installs it: GTK's build (headers), Ghostty, Godot; sessions with a GL program.
- What the consumers lose: Godot's builds depend on X's libraries and Mesa instead of the GTK
  stack (a GTK change rebuilt Godot); one toolchain fewer.
- Its own build: Mesa's Meson, softpipe, EGL's surfaceless platform, static.
- Verdict: done.

## Closed (2026-11-26)

Left was Godot's tests over the `mesa` package, `godot` and `godot-editor` built `FROM system-tools`.
Round 019e (`work/integrate-018`, `ba3714a38`) built the catalog and passed, in Chromium and Firefox,
`demos/godot/test/godot-browser.mjs` (the scene drawn at 11.2 and 11.6 FPS),
`godot-editor-browser.mjs` and `demos/ghostty-gtk/test/ghostty-gtk-browser.mjs`
(`build/round/suites.log`).
