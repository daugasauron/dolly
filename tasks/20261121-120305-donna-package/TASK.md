# Donna as an amy package

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: donna,packages,0.1.9

Owner (2026-11-21, to the Donna session): "I want dolly to be a specific compilation target for
donna along windows, mac and linux. Also I want to add it to amy." Donna (`~/dev/donna`, its task
`20261121-120000-inside-dolly`) builds for Dolly's target and runs as a GTK program in
`x11-desktop`; this is its package, `demos/donna`.

Done when, in `x11-desktop`, in Chromium and Firefox, as a browser test: `amy install donna`;
`donna run default` in xterm opens a GTK window after one click to place it; `echo $((6*7))` typed
there prints 42.

## State (2026-11-22)

Branch `feature/donna-package`, with `feature/gtk-apps` merged for `gtk-runtime`. The done-when
passes: `demos/donna/test/donna-browser.mjs` in headless Chromium and Firefox (33 s and 36 s;
window asked for its place 9 s and 10 s after the command, nested prompt within 6 s of the click;
no fontconfig error in what Donna prints). The owner allowed the package and the publishing of
Donna's source with it (through the integrator, 2026-11-21); its licence is MIT, "Copyright (c)
2026 Donna contributors", `donna/LICENSE` in the archive (SHA-256 `dfe9cc0e…`), made from
Donna's commit `e7179533579a` (local, `demos/donna/source-pins.sh`). The recipe calls Donna's
`compile` (two jobs), installs `gtk-runtime` (fontconfig's configuration, the libraries'
licences) and Donna's icon, `hicolor/scalable/apps/donna.svg`, which GPicView showed on
x11-desktop (`build/donna-evidence/icon-chromium.png`). The package: 45,423,982 bytes; image
build 491 s beside a round, peak 7.8 GB.

Left:

- The image builds only under `slot.sh bigbuild` (below): a round must give it that cap.
- rustc's larger stack belongs in `rust-build` (below); the recipe's row then goes.
- The upstream row's URL (`https://slopshare.dev/v0.1.9/dist/static/donna/donna.tar.gz`: Donna
  has no public repository and the inventory requires an https URL) serves nothing until 0.1.9
  is released, and must follow the version if the package ships in another.
- This tree's catalog is narrowed to `donna,x11-desktop,default,gpicview`; the images of
  `feature/gtk-apps` are hard links to `work/gtk-apps/dist`.

## Decisions

- The recipe is the Donna session's draft: `FROM gtk-build`, `USE cargo`, and its `compile` command with two jobs (below).
- `prepare-sources.sh` passes `--work build/donna-work`, as the Donna session asked, so that
  `build.py` writes in this tree alone and only reads `~/dev/donna`.
- The archive holds this tree's contracts, so its SHA-256 follows them: a contract change needs
  `update-recipe-pins.mjs --sources` after staging, as any generated source does.
- The test reads the nested terminal by its pixels: the nested session shares no file with the
  outer one. The line `echo $((6*7))` prints must be the line `echo 42` prints.

## Found building it (2026-11-21)

- rustc ends on the browser's stack in the image build. `wasmtime-environ` 50.0.1 fails in
  rustc's type checker (`check_overloaded_binop` under `stacker::_grow`) with Chrome's `Maximum
  call stack size exceeded`, status 126: reproduced in a headless Chrome session of `gtk-build`
  with `cargo` in 91 s (`cargo rustc -j 4 --offline -p wasmtime-environ`). With the
  `dolly.process.stack` record appended to `/opt/rust-sdk/bin/rustc-real` the same command ends
  with status 0 in 44 s. rustc's `stacker` grows the stack in memory, which the browser's stack
  does not follow. The recipe appends the record for its build alone. The Rust demo's `rustc-real`
  should carry it as `cc` does (`programs/compiler-main.c`): a change of `rust-build`, so a
  compiler round's.
- The build needs `slot.sh bigbuild`. Under the 6 GB cap the kernel killed Chrome three times
  (`journalctl -k`: memory cgroup, anon-rss 5.8 GB): with `-j 4` and `-j 2` in the `wasmtime`
  crate, with `-j 1` earlier, in `cranelift-codegen`'s neighbours. Under 9 GB with `-j 2` the
  build's peak was 7,876 MiB. So the recipe runs Cargo itself with `-j 2` instead of Donna's
  `compile` (`-j 4`).
- `EXPORTS ENV` of a package reaches a session only when it is next loaded (amy says so), so the
  draft's `FONTCONFIG_FILE` never reached `donna` after `amy install donna`. The window drew its
  title without it (fontconfig prints `Cannot load default config file` and finds
  `/usr/share/fonts`). The package installs `gtk-runtime` instead, whose `/etc/fonts/fonts.conf`
  fontconfig reads without a variable: the error is gone.

## For the Donna session

- Donna prints at start, in x11-desktop: three `GModule-CRITICAL` lines (known there), `Fontconfig
  error: Cannot load default config file`, and `Gtk-WARNING: Unable to acquire session bus`.
- Its window is wider than what is left of a 1600 pixel screen beside xterm; twm lets it pass
  the screen's edge.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Donna is a package inside Dolly with its desktop tile.
