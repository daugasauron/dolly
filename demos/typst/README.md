# Typst

Typst 0.15.1 from its release, built inside Dolly by Cargo from its sources and locked crates, as
the `typst` package, with Noto Sans JP for Japanese: `amy install typst`.

## Images

- `typst`: Typst, documents and PDFs from markup.
- `noto-sans-jp`: Noto Sans JP, Regular and Bold, for Japanese text.

## Use

- `typst compile report.typ` writes report.pdf; `--format png --ppi 144` or `svg` a page each,
  `typst query`, `typst fonts`. Fonts: those Typst embeds (Libertinus Serif, New Computer Modern,
  DejaVu Sans Mono) and /usr/share/fonts, Noto Sans JP among them
  (`#set text(font: ("Libertinus Serif", "Noto Sans JP"))`).
- Packages: this build downloads nothing. A Typst Universe package is an archive at
  `https://packages.typst.org/preview/NAME-VERSION.tar.gz`; fetched over http@0 (where the page's
  policy admits packages.typst.org) into the package cache, `@preview/NAME:VERSION` finds it:

  ```sh
  amy install curl gzip
  mkdir -p ~/.cache/typst/packages/preview/NAME/VERSION
  curl -fsS https://packages.typst.org/preview/NAME-VERSION.tar.gz |
    gzip -dc | tar -xf - -C ~/.cache/typst/packages/preview/NAME/VERSION
  ```

  `--package-cache-path DIR` and `--package-path DIR` name other directories.
- `typst watch` is refused: compile again after an edit.

## Building

[`prepare-typst-sources.py`](prepare-typst-sources.py) stages the release with its crates, as the
rust demo's programs are (`../rust/rust_sources.py`), with two patches and Dolly's usual crate
adaptations (libc, rustix, zlib-rs):

- [`typst-features.patch`](typst-features.patch): the CLI's downloader and file watcher become
  Cargo features, on by default as upstream has them, and a build without them refuses the two
  plainly. Here there is no TLS library (native-tls is OpenSSL) and no inotify.
- [`open-emscripten.patch`](open-emscripten.patch): the open crate, behind `typst compile --open`,
  takes Emscripten's target for the Unix it is; there is no viewer to start.
- typst-dev-assets, a git dependency of Typst's tests, is staged as its manifest alone: Cargo
  resolves it and builds none of it.

[`Dollyfile-typst`](Dollyfile-typst) builds `typst-cli` without default features but the embedded
fonts. [`typst-browser.mjs`](test/typst-browser.mjs) compiles a document with a table, an SVG
image, Japanese text and a package (a fixture fetched into the cache as above) to PDF, which
poppler reads back, and to PNG.
