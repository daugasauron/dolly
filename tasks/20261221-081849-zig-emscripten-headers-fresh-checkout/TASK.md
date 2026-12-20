# A fresh checkout cannot stage zig-llvm's Emscripten headers

- STATUS: OPEN
- PRIORITY: 500
- TAGS: bootstrap,zig,sources,0.1.12

## Finding (Codex's release audit, 21 December 2026)

demos/zig/prepare-sources.sh stages dist/static/zig-llvm/emscripten-headers.tar from
`.cache/emscripten/sysroot/include/emscripten`, the emsdk container's cache. Since build.sh runs no
emsdk (tasks/20261215-072154-no-emscripten, step 2), nothing fills it: a fresh checkout stops there
(ENOENT, reproduced with the real tar producer on a clean path). Long-lived trees keep an old cache,
so rounds pass. The pinned input (4249acab21ed3326...) is byte-identical in 0.1.10's published
dist/static and in 0.1.11's; 0.1.8, 0.1.9 and 0.1.10 all publish it.

## Decision (21 December, 08:05)

Not a 0.1.11 release gate: every release publishes the input under dist/static, so a rebuild from a
release has it byte for byte; only staging sources from scratch in a git checkout lacks it.

## Fix

The no-emscripten task's step 1, left at its close: Zig's patch gives C compiled for its
wasm64-emscripten target -U__EMSCRIPTEN__ (imgui's demo then takes its generic path), and
emscripten-headers.tar, its SOURCE row and libc.txt's sys_include_dir go. It changes zig-llvm's
recipe, so it rebuilds zig-llvm and what builds on it (ghostty-gtk, cyndi, amy-gui,
system-monitor): the next core round's batch. Codex is testing a staging-only alternative (a
fetch of the verified file, the pin unchanged), which could land between releases.

## Done when

A fresh checkout stages zig-llvm's sources and the images that use it build and pass their tests.
