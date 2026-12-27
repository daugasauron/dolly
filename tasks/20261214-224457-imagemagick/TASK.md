# ImageMagick as a package: the `magick` CLI for images

- STATUS: CLOSED
- PRIORITY: 440
- TAGS: packages,building-block,0.1.11

The image counterpart of ffmpeg, and the image CLI agents already know: convert, resize, crop,
compose, annotate, montage, with JPEG, PNG, WebP and TIFF (HEIC if cheap). The owner, 14 December:
building blocks are the product.

Done when: `magick` runs from amy; a browser test converts, resizes and composes real photos across
those formats, 10 of 10 alone per browser; size and speed against native recorded here.

## Done (lane A, 15 December 2026; feature/imagemagick)

Evidence: `work/evidence-2026-12-15/imagemagick/`. ImageMagick 7.1.2-38, demos/imagemagick, and
libwebp 1.6.0 as a package of the tools demo.

- Works: `magick` from amy (`amy install imagemagick`, nena enables threads@0, the URW base 35 fonts
  come with it), and ImageMagick 6's names (convert, identify, mogrify, composite, montage,
  compare, stream). Built-in delegates: freetype, jng, jpeg, png, tiff, webp, zlib. Fonts by their
  PostScript names (`-font Helvetica`). imagemagick-browser, on NASA's Earthrise and Blue Marble
  (public domain, test/fixtures): JPEG to PNG, WebP and TIFF read back at their size, TIFF from WebP
  pixel-identical, WebP within 30 dB of the JPEG, a resize, the Blue Marble composed into
  Earthrise's corner (32 dB against the resized original) with a caption in Helvetica, and a
  labelled contact sheet: 10 of 10 alone per browser (`series/runs.log`).
- Not there: HEIC, AVIF and JPEG XL (libheif with libde265 or dav1d and libjxl are not packaged;
  HEIC decoding alone would take libheif and libde265), JPEG 2000, PDF and PostScript (no
  Ghostscript), SVG (librsvg is GTK's), colour management (lcms2), OpenMP.
- Building: `configure` under Slop, told `SED=sed GREP=grep` (it rejects the core's in long-line
  probes; no step needs them), `PKG_CONFIG="pkg-config --static"` (libwebp's SharpYUV and
  FreeType's Brotli are private dependencies), `CFLAGS=-O2` (it adds `-g` otherwise), and Dolly's
  `config.guess`. Built in Chrome in 131 s, peak 1.9 GB; libwebp in 51 s.
- Size: the package is 8.8 MB (`magick` 7.9 MB) and the fonts 3.6 MB; upstream's portable Linux
  x86-64 `magick`, with 22 delegates and OpenMP, is 42.6 MB.
- Speed against native (bench/bench.sh, six steps on a 2560x2560 image from Earthrise: resize,
  JPEG, WebP, TIFF, resize with blur, a montage; upstream's portable build, OpenMP, on CPUs 8-15):
  3.87 s in Chrome, 3.58 s in Firefox, 1.56 s native; WebP's encode is the slowest step (3.3x
  native in Chrome; `bench/`).

## Closed (17 December 2026)

In main with round 11q's merge (d0855cbe7), which passed every suite: the branches above are ancestors of
main. Verified with `git merge-base --is-ancestor`.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
