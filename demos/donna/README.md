# Donna

Donna is a second host of Dolly's interface: a Rust program on wasmtime that runs Dolly's images
outside a browser, on Linux, macOS and Windows. Dolly is its fourth target. The `donna` package is
Donna built inside Dolly by Cargo, offline, from its sources and vendored crates, with GTK 4 from
`gtk-build` linked in: `donna run default` opens a nested Dolly session in a GTK window on an X
server, which the `desktop` image has.

## Image

- `donna`: the `donna` command, its desktop entry, icon and licences.

## Use

On the desktop, Donna is a tile in amy's System category, whose install opens it on Donna's first
screen. In a terminal there:

```sh
amy install donna
donna run default
```

The nested session's images come from the
directory `amy server` names, the page's own, through the page's `http@0`; `--images URL` names
another. wasmtime interprets there (Pulley), so the nested session starts and runs slower than
the page's.

## Measured

2026-11-28, round 019q, Chrome and Firefox on a hardware adapter
([test](../desktop/test/desktop-donna-browser.mjs)): the nested shell's prompt is in the window 13 s
(Chrome) and 14 s (Firefox) after the press of the tile's install, and `echo $((6*7))` typed there
prints 42. On 2026-11-22 the package was 45.4 MB. Cargo compiles it in
5 min 31 s with two jobs on an idle machine (6 min 56 s beside a catalog round); the image build
took 382 s idle, and its browser reached 7.8 GB, so it needs the 9 GB build slot.

## Source

Donna's repository, at the commit `source-pins.sh` names (`DOLLY_DONNA_COMMIT`), writes the archive the recipe
builds, `dist/static/donna/donna.tar.gz`:

```sh
python3 ~/dev/donna/dolly/build.py source --dolly TREE --work TREE/build/donna-work --out FILE
```

`prepare-sources.sh` runs it from that commit, fetched from the repository `$DONNA_CHECKOUT`
(default `~/dev/donna`) into `.cache/donna-COMMIT` whatever that checkout holds, when the `donna`
image is selected. It needs Cargo on the machine and crates.io, for `cargo vendor`: a bootstrap
exception, as the archive is made outside Dolly. The archive holds Donna's sources, its crates
(wasmtime patched for atomics in its interpreter, libc patched as Dolly's Rust SDK patches it)
and the contracts of the Dolly tree it was made against (`dist/dolly-*-0.wasm`,
`dist/dolly-abi.json`, the image build ID). It is the same bytes for the same checkout and
contracts, and the recipe pins its SHA-256; a change of a contract changes it, and
`node scripts/update-recipe-pins.mjs --sources` repins.
