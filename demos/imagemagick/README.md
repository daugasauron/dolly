# ImageMagick

ImageMagick 7.1.2-38 from upstream's release, unchanged, configured by its own `configure` under
Slop and built by its Makefiles inside Dolly, as the `imagemagick` package: `amy install
imagemagick`.

## Images

- `imagemagick`: `magick` and the commands of ImageMagick 6, for images in many formats.

## Use

- `magick IN OUT` converts by the files' names; `-resize`, `-crop`, `-composite`, `-annotate`,
  `montage`, `compare` and `identify` as everywhere. `convert`, `identify`, `mogrify`,
  `composite`, `montage`, `compare` and `stream` are `magick` under ImageMagick 6's names.
- Formats: ImageMagick's own (PNG through libpng, GIF, BMP, PPM, PSD and many more) and JPEG
  (libjpeg-turbo), TIFF, WebP and FreeType's fonts, linked in. Not HEIC, AVIF, JPEG XL or JPEG 2000,
  PDF or PostScript (no Ghostscript), nor SVG through librsvg.
- Fonts: the URW base 35, installed with it, by their PostScript names (`-font Helvetica`,
  `Times-Roman`, `Courier`); any other font file by its path.
- It runs threads for its pixel caches: an image that installs the package declares `threads@0`,
  as `default` does.

## Building

[`Dollyfile-imagemagick`](Dollyfile-imagemagick) runs upstream's `configure` in the `cmake-build`
toolchain, with libjpeg-turbo, libpng, libtiff, libwebp (the tools demo's) and FreeType linked
statically (`pkg-config --static`, `USE`), and the URW fonts as its font directory. `configure`
is told the `sed` and `grep` to use, as it rejects the core's in probes no step here needs.

[`imagemagick-browser.mjs`](test/imagemagick-browser.mjs) installs the package into `default`
and works on two photographs, NASA's Earthrise (AS08-14-2383) and Blue Marble (AS17-148-22727),
which NASA's images are, not under copyright (test/fixtures, from images.nasa.gov): converted
between JPEG, PNG, WebP and TIFF and compared, resized, composed with a caption, and a contact
sheet.
