# Typst as a package: documents and PDFs from markup

- STATUS: CLOSED
- PRIORITY: 420
- TAGS: packages,building-block,0.1.11

The output side of documents: fast, single-binary typesetting from a simple markup to PDF (and PNG),
built with Dolly's Rust toolchain. An agent writes a .typ file and gets a finished PDF. The owner, 14
December: building blocks are the product.

Done when: `typst compile` runs from amy with its bundled fonts (and CJK fonts available); a browser
test compiles a document with a table, an image and Japanese text to a PDF that poppler reads back,
10 of 10 alone per browser; size and speed against native recorded here.

## Done (lane A, 15 December 2026; feature/typst-port)

Evidence: `work/evidence-2026-12-15/typst/`. Typst 0.15.1, demos/typst, built inside Dolly by Cargo
from the release and its locked crates, offline.

- Works: `amy install typst` (with noto-sans-jp, Regular and Bold); `typst compile` to PDF and PNG
  with the fonts Typst embeds (Libertinus Serif, New Computer Modern, DejaVu Sans Mono) and Noto
  Sans JP from /usr/share/fonts. typst-browser (a table, an SVG image and Japanese text, a
  `@preview` package from the cache; poppler reads the PDF back, fonts embedded) 10 of 10 alone per
  browser (`series3/runs.log`: 8 to 14 s a run in Chrome, 11 to 18 s in Firefox).
- Packages: the build downloads nothing. A Typst Universe package is fetched as a person would:
  `amy install curl gzip`, then curl over http@0 (where the page's policy admits
  packages.typst.org) into the package cache, as the README shows; the test does it with a
  fixture package.
- Not there: Typst's own downloader and `typst watch` (no TLS in a session, no file events).
  typst-features.patch makes them Cargo features, on by default as upstream has them, and the
  recipe builds without them. Other patches: the `open` crate takes Emscripten's target for the
  Unix it is; zlib-rs 0.5.1's wasm64 SIMD and rustix 0.38.44 as the rust demo patches them;
  typst-dev-assets, a git dependency of the tests, is staged as its manifest.
- Size: /usr/bin/typst 55.2 MB (upstream's static x86-64 musl binary 55.7 MB); the package
  59.4 MB, noto-sans-jp 9.3 MB. Built in Chrome in 640 s, peak 7.7 GB: the bigbuild slot (the
  6 GB cap killed it).
- Speed against native (bench/bench.typ: 100 sections of text, a table each and a Japanese line,
  64 pages; upstream's binary on CPUs 8-15 beside round 11p): warm 0.77 to 0.80 s in Chrome and
  0.79 to 0.94 s in Firefox against 0.53 to 0.57 s native, about 1.5x; the first compile 1.4 s
  and 1.8 s against 0.96 s (`bench-dolly/`, `bench/native-0258.txt`). Built at the shared dev
  profile of Dolly's Rust recipes (opt-level 1).
- Left: merge feature/typst-port in a round (after 11p).

## Closed (17 December 2026)

In main with round 11q's merge (d0855cbe7), which passed every suite: the branches above are ancestors of
main. Verified with `git merge-base --is-ancestor`.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
