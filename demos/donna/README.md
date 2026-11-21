# Donna

Donna is a second host of Dolly's interface: a Rust program on wasmtime that runs Dolly's images
outside a browser, on Linux, macOS and Windows. Dolly is its fourth target. The `donna` package is
Donna built inside Dolly by Cargo, offline, from its sources and vendored crates, with GTK 4 from
`gtk-build` linked in: `donna run default` opens a nested Dolly session in a GTK window on an X
server, which `x11-desktop` has.

## Image

- `donna`: the `donna` command, its desktop entry, and its licence with those of its crates and of
  the libraries linked into it (`/usr/share/licenses/donna`).

## Use

Open `/x11-desktop/` and, in xterm:

```sh
amy install donna
donna run default
```

twm asks where the window goes; a click places it. The nested session's images come from the
directory `amy server` names, the page's own, through the page's `http@0`; `--images URL` names
another. wasmtime interprets there (Pulley), so the nested session starts and runs slower than
the page's.

## Measured

2026-11-21, headless Chrome 156 and Playwright's Firefox ([test](test/donna-browser.mjs)): from the command
line above typed as one line, twm asks for the window's place after 11 to 12 s, and the nested
shell's prompt is in the window within 8 s of the click. `echo $((6*7))` typed there prints 42.
The package is 45.7 MB. Cargo compiles it in 5 min 31 s with two jobs on an idle machine; the image
build took 382 s so, 792 s beside a catalog round, and its browser reached 7.9 GB.

Donna prints three GLib criticals, a fontconfig error and a GTK warning about the session bus
when it starts; its window is wider than the screen has room for beside xterm.

## Source

Donna's repository, at commit `9d9c98284923` (`source-pins.sh`), writes the archive the recipe
builds, `dist/static/donna/donna.tar.gz`:

```sh
python3 ~/dev/donna/dolly/build.py source --dolly TREE --work TREE/build/donna-work --out FILE
```

`prepare-sources.sh` runs it from `$DONNA_CHECKOUT` (default `~/dev/donna`) when the `donna`
image is selected. It needs Cargo on the machine and crates.io, for `cargo vendor`: a bootstrap
exception, as the archive is made outside Dolly. The archive holds Donna's sources, its crates
(wasmtime patched for atomics in its interpreter, libc patched as Dolly's Rust SDK patches it)
and the contracts of the Dolly tree it was made against (`dist/dolly-*-0.wasm`,
`dist/dolly-abi.json`, the image build ID). It is the same bytes for the same checkout and
contracts, and the recipe pins its SHA-256; a change of a contract changes it, and
`node scripts/update-recipe-pins.mjs --sources` repins.
