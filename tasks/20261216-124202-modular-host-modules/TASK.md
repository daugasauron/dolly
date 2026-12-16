# Modules that scale: windows@0 for /dev/win, toolchains free of display and input

- STATUS: OPEN
- PRIORITY: 600
- TAGS: core,modules

## State (16 December 2026, 21:45)

Findings below (a Fable review, read-only, of round/seed-10 in work/night-1201); nothing changed yet.
Steps 1-2 rebuild no image; step 3 rebuilds everything once and goes into the next core round.

## The owner (16 December 2026, evening)

"The goal isn't to shrink stuff, the goal is that the system is modular. Now there are like 10 modules
it should support 100. I want to do things correctly. I feel like I want to create a separate display
host module for this, to not interfere with anything rendering on the current one that works with X11
etc, since each app ported to this way to display needs a refactored renderer anyway, but I don't want
to break the current X11 one. Some of the main points here is that for example mojo, llvm, python etc
do not need a display to compile the artifact, so they should be able to remain exactly the same even
if the new/old display host modules are changed, avoiding A LOT of rebuild dependencies."
Also: tina reconciles aretha, whitney and cher (library functions and structures only).

## Findings

- An image's identity: the seed, the process-side contracts, the kernel-plugin and image contracts
  (scripts/write-build-id.mjs:12-14), its recipe closure and host requirements. dolly.wasm and the page
  are not inputs: a module's page side rebuilds nothing; its kernel side rebuilds the kernel image only.
- Drift: a module's HEADERS reach the toolchains. Dollyfile-system-tools:91 installs Dollyfile-display
  (the terminal, from ghostty-build, which installs libdolly-display and -input), and
  Dollyfile-system:19-21 installs libdolly-display, -input, -threads; 77 recipes are FROM system or
  system-tools. So llvm, mojo, python, rust and cmake rebuild when display.h, display-abi.h, client.c
  or input's change. Clean: system-build, cc, kernel, zig.
- REQUIRES HOST display@0 on 113 of 358 recipes, compilers among them (llvm-build:4, mojo-compiler:4).
- Unpackaged modules' headers in the seed: runtime, dso, http; every process contract (threads, dso,
  stack) in the build ID.
- The kernel proper names a module: process-kernel.c:242,254 (dolly_windows_boot, dolly_window_open),
  process-kernel.h:181-186 (display's scanout); terminal fields in the generic module struct (:41-42).
- /dev/win's protocol is copied (record in input.h, tina, whitney.h; types in five places; RESIZE named
  SURFACE in launcher.c and bar.c; the SDL driver opens the literal /dev/win/new, so its windows ignore
  a nested space).

## Plan

1. windows@0: host/windows/ with a manifest and windows.c as its kernel side, registered through the
   module table with generic hooks (boot; open by node), process-kernel.c's two calls gone. No page side:
   managers present through display@0's lease and gpu@0's surfaces; display@0 and its X11 path unchanged
   (display's 20-line scanout hook stays its kernel API). Kernel only; build:runtime's image inputs equal.
2. libdolly-windows, a header-only package: the records from 64, the ctl grammar; tina.h on it (the C
   side of tina), whitney.h, cher's launcher and bar on tina.h. Rebuilds nothing existing.
3. Base images free of module packages: Dollyfile-display out of system-tools, the libdolly lines out
   of system; images that show a terminal install it themselves; compile-only recipes drop REQUIRES HOST
   display@0 and input@0. Rebuilds everything once: the next core round, verified first (builds need no
   terminal in their base; leaf images get theirs).
4. Later rounds: dso's and http's headers packaged out of the seed; the terminal fields out of the
   generic module struct. Rules in docs/host-modules.md: no module name in kernel/, every module
   packaged with its headers, base and toolchain images install no module package, a process contract
   or ccExports only by a core decision.

## Done when

A change to display@0's or windows@0's headers, page or kernel side rebuilds no toolchain image
(llvm, mojo, python, rust, zig, cmake: checked with the image plan); /dev/win is windows@0's; the
protocol has one C header.
