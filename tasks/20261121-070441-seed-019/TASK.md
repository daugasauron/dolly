# Seed fixes for 0.1.9: fstatat's AT_NO_AUTOMOUNT, cc's -Wl options in place

- STATUS: OPEN
- PRIORITY: 210
- TAGS: bug,libc,compiler,seed,0.1.9

Branch `fix/seed-0.1.9` (tree `work/seed-019`), from main `aab65ad87`. The two defects are those
of `20261121-055631-statx-automount` and `20261121-055631-cc-whole-archive` on
`feature/gtk-apps`, which hold the reproductions; this task holds what was done about them.

## State (2026-11-21)

In work: see "Proof" for what is measured so far.

## Proof

The tests: `test/fixtures/fs-check.c` (run by `test/cases/toolchain.json` in
`test/core-browser.mjs`) asks `fstatat(AT_FDCWD, "first.txt", AT_NO_AUTOMOUNT)`,
`statx(descriptor, "", AT_EMPTY_PATH | AT_NO_AUTOMOUNT)` and an empty path without the flag
(`ENOENT`); a step of `toolchain.json` builds an archive whose one member nothing names, with a
constructor that calls back into the program, and links it plain (the constructor does not run),
with `-Wl,--whole-archive libmember.a -Wl,--no-whole-archive` and with
`-Wl,--whole-archive,-lmember,--no-whole-archive` (it runs).

- Before (seed of main `aab65ad87`, image inputs `c22a18a7…`), `test/core-browser.mjs` in
  Chromium and in Firefox: `fs-check write` exits 40 (`AT_NO_AUTOMOUNT`: `EINVAL`), and the
  whole-archive step exits 1.
- The driver alone: `llvm-cc` rebuilt on that seed with the changed driver (only that image
  rebuilds; `compiler.cpp` is no image input, the pinned compiler is). In that image, opened as
  it is, the whole-archive step exits 0 in Chromium and Firefox. (`DOLLY_IMAGE=llvm-cc
  node test/core-browser.mjs` does not test that image's compiler: the workbench composes on
  `system`, whose `cc` is the seed's.)
- After: that compiler pinned (`DOLLY_SEED_COMPILER_SHA256=c7b61dda…`, `ae79a1bd3`) with the libc
  fix, image inputs `cfbc5506…`, `system` and its closure rebuilt on it (30 images, 41 minutes at
  one job on a machine at load 30). `test/core-browser.mjs` passes in Chromium (105 s). In
  Firefox it ran into its 120-second deadline twice on that machine, so the toolchain steps, the
  part that holds both tests, were run alone with a longer deadline (`runSteps` on the workbench,
  as the test does): they pass in Firefox (95 s) and Chromium (65 s). The whole core suite on a
  quiet machine is the round's.

Commits: `db62c9010` (libc, closes the libc part of `20261121-055631-statx-automount`),
`63733f245` (driver, closes `20261121-055631-cc-whole-archive`), `ae79a1bd3` (the pin).

## What the seed change costs

Every image rebuilds (image inputs `c22a18a7…` to `cfbc5506…`). The compiler pinned here was
linked on the old seed, so it holds the old `fstatat`: `llvm-cc` built on the new seed links
other bytes, and a round's compiler stage would repin and ask for a second round, unless the
compiler is rebuilt on the new seed and pinned first (see State).

## The fixes

1. `__syscall_newfstatat` (`process/libc-adapter.c`) takes `AT_NO_AUTOMOUNT` (no automounts: met
   by doing nothing) and `AT_EMPTY_PATH`. Closes `20261121-055631-statx-automount`'s libc part
   (its Mousepad part, removing the `gtk3` package's `statx` wrapper, is the GTK agent's).
   - `AT_EMPTY_PATH` is implemented, not refused: with an empty path the call is `fstat` of the
     descriptor (`FD_STAT`, which the adapter already has), or of the working directory for
     `AT_FDCWD`; with any other path Linux ignores the flag, and so does this. GIO reads an open
     file's information that way (`statx(fd, "", AT_EMPTY_PATH | …)`: `g_file_input_stream_query_info`,
     which `g_file_load_contents` uses for the size). An empty path without the flag stays `ENOENT`.
   - The adapter's other `*at` calls (`utimensat`, `fchmodat2`, `fchownat`, `faccessat`,
     `unlinkat`) keep refusing `AT_NO_AUTOMOUNT`: Linux defines it for `fstatat` and `statx`
     alone and answers `EINVAL` for it elsewhere too.
2. `cc` (`programs/compiler.cpp`) keeps each `-Wl,` option's place among the inputs. An option
   records how many inputs came before it and is put on wasm-ld's line there; the three link
   functions take one list. `-Wl,-lNAME` is `-lNAME` at its place. Closes
   `20261121-055631-cc-whole-archive`.
   - What changes for a link that used no positional option: options given after the last input
     now come before the runtime libraries the driver adds (libc and the rest) instead of after
     them, as with Clang. For an option that is no input that is no difference. A library or
     archive given through `-Wl,` is now searched in its place, so before libc: Clang's order.
   - `--start-group` and `--end-group` are still dropped (wasm-ld rescans archives).
   - What becomes effective in the catalog: Zig's patch (`demos/zig/zig-0.17.0-dolly-llvm.patch`)
     gives `-Wl,--whole-archive PATH -Wl,--no-whole-archive` for a `must_link` object, and any
     upstream build that used the option now gets what it asked for. The workarounds the GTK
     task lists (`-Wl,--export=NAME`) keep working and can go when their owners choose.

## Other seed tasks

`tatr ls :seed` has three more open: `modules-r4` (a design change), `cc-flto` (done, waits for
its own closing) and `c-thread-local` (needs a change to LLVM). None is small and certain:
nothing folded in.
