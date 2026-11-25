# cc passes -Wl options ahead of its inputs: --whole-archive covers no archive

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: bug,compiler,seed,0.1.9

Found by `20261121-050402-gtk-apps` (2026-11-21), on `feature/gtk-apps`.

## State (2026-11-21)

Not fixed: the driver is in the seed. Worked around where it was met (below).

## Reproduction

Mousepad's Meson build with `link_whole: [libmousepad]` in place of `link_with` links

    cc ... -Wl,--whole-archive mousepad/libmousepad.a -Wl,--no-whole-archive ...

and the program still lacks the archive's member that nothing names
(`mousepad-resources.c.o`, whose constructor registers the program's GResource bundle): the
binary held one `section-share-id`, the code's, and none of the menu file's eight. `cc`
(`programs/compiler.cpp`) collects every `-Wl,` option into `linker_options` and every file into
`inputs`, and hands wasm-ld the options and then the inputs, so `--whole-archive
--no-whole-archive` stand together and apply to nothing. The same holds for any option whose
place among the inputs means something (`--start-group`, `--push-state`, `-Bstatic`).

## What it costs

A static library whose object registers something from a constructor (a GResource bundle, a
plugin table) cannot be kept by `link_whole` or `--whole-archive`. Each such program names a
symbol of the object instead: `-Wl,--export=NAME` (libadwaita in `ghostty-gtk`, GtkSourceView's
pkg-config file, Mousepad's patch).

## Done when

`cc main.o -Wl,--whole-archive libx.a -Wl,--no-whole-archive` keeps a member of `libx.a` that
nothing names (its constructor runs), in a test that failed before.

## Closed (2026-11-25)

Round 019d passed on `integrate/0.1.9` `9f9653aec` (`scripts/round.sh verdict` in `work/integrate-018`: seed, images, the compiler's fixed point, lint, the suites in Chromium and Firefox with every demo, and the GPU stage), merged into main at `f905fd570`, tag `checkpoint-2026-11-25`. The `--whole-archive` case in `test/cases/toolchain.json` passes in the round's suites.
