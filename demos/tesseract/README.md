# Tesseract

Tesseract 5.5.5 and Leptonica 1.87.0 from upstream's releases, unchanged, built inside Dolly by
their CMake projects, as the `tesseract` and `leptonica` packages: `amy install tesseract`.

## Images

- `tesseract`: Tesseract's OCR, with English and Japanese models.
- `leptonica`: Leptonica, the image library Tesseract reads pages through, static.

## Use

- `tesseract PAGE.png - -l eng` prints a page's text; `-l jpn`, `-l jpn_vert` for vertical
  Japanese, `-l eng+jpn` both. `tesseract PAGE.png OUT pdf` writes a searchable PDF, `hocr` and
  `tsv` the words with their boxes. Pages are PNG, JPEG, TIFF or PNM.
- A scanned PDF: poppler's `pdftoppm -r 300 -png SCAN.pdf page` draws its pages, then Tesseract
  reads each (`amy install poppler`).
- Models: tessdata_fast's (`eng`, `jpn`, `jpn_vert`, `osd`) in /usr/share/tessdata, where it looks
  without `TESSDATA_PREFIX`. Others: their `.traineddata` there, or `--tessdata-dir DIR`.

## Building

[`Dollyfile-leptonica`](Dollyfile-leptonica) builds Leptonica with zlib, PNG, JPEG and TIFF from
the tools demo's packages; [`Dollyfile-tesseract`](Dollyfile-tesseract) builds Tesseract on it,
without its training tools, OpenMP, libarchive or libcurl, and compiles in its data directory,
which its CMake project, unlike its configure, leaves out. Without SIMD it computes its LSTM in
plain float. [`prepare-sources.sh`](prepare-sources.sh) stages the models with Tesseract's sources.

[`tesseract-browser.mjs`](test/tesseract-browser.mjs) reads two pages made for the test as scans
are (test/fixtures): an English one in an image-only PDF, drawn by pdftoppm and written back as a
searchable PDF that pdftotext reads, and a Japanese one, the opening lines of Natsume Soseki's
"I Am a Cat" (1905).
