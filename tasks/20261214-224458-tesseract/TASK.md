# Tesseract as a package: OCR with English and Japanese

- STATUS: CLOSED
- PRIORITY: 430
- TAGS: packages,building-block,0.1.11

Images and scans to text, pairing with the existing poppler (PDF pages to images and text), so any
scanned paper becomes searchable text an agent can read. English and Japanese trained data (the
owner's documents are Japanese). The owner, 14 December: building blocks are the product.

Done when: `tesseract` runs from amy with eng and jpn; a browser test reads a scanned English and a
Japanese page (fixture images made for the test, not private documents) to the expected text, 10 of
10 alone per browser; size and speed against native recorded here.

## Done (lane A, 15 December 2026; feature/tesseract)

Evidence: `work/evidence-2026-12-15/tesseract/`. Tesseract 5.5.5 and Leptonica 1.87.0,
demos/tesseract; tessdata_fast's models at 87416418.

- Works: `tesseract` from amy, with `eng`, `jpn`, `jpn_vert` and `osd` in /usr/share/tessdata
  (found without `TESSDATA_PREFIX`). Text, searchable PDF, hOCR and TSV out; PNG, JPEG, TIFF and
  PNM in. `leptonica` is a package of its own (static, with zlib, PNG, JPEG and TIFF).
  tesseract-browser, on two pages made for the test as scans are (rotated half a degree, noisy,
  JPEG): an English page in an image-only PDF that poppler's pdftoppm draws, read exactly and
  written back as a searchable PDF whose text pdftotext reads exactly; a Japanese page (Natsume
  Soseki's opening lines) read exactly with `jpn`. 10 of 10 alone per browser (`series/runs.log`).
- Not there: training tools, other languages' models (a `.traineddata` copied into
  /usr/share/tessdata works), tessdata_best's slower and more accurate models, OpenMP; GIF, WebP
  and JPEG 2000 pages (Leptonica without those libraries).
- Building: Tesseract's CMake project compiles in no data directory (its configure does), so it
  looked in the current one: `add_compile_definitions(TESSDATA_PREFIX="/usr/share")` through
  `CMAKE_PROJECT_tesseract_INCLUDE`. Its configure must be native: with `CMAKE_SYSTEM_NAME` set,
  CMake takes it for a cross build and its `try_run` of Leptonica's TIFF fails. Built in Chrome:
  Leptonica 97 s, Tesseract 146 s (peak 1.9 GB); in a Donna session Tesseract compiled in 192 s.
- Size: the tesseract package is 25.8 MB, of which the models 20.2 MB (osd 10.6, eng 4.1,
  jpn_vert 3.0, jpn 2.5) and the program 4.9 MB; the native static build here is 6.4 MB.
  leptonica is 4.5 MB.
- Speed against native (the same pages; native: the same releases built with gcc, AVX-512, on
  CPUs 8-15, `bench/`): the English page 0.36 s in Chrome and 0.33-0.38 s in Firefox against 0.13 s
  native; the Japanese page 0.38-0.43 s against 0.14 s. About 3x: without SIMD, the LSTM runs in
  plain float.

## Closed (17 December 2026)

In main with round 11q's merge (d0855cbe7), which passed every suite: the branches above are ancestors of
main. Verified with `git merge-base --is-ancestor`.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
