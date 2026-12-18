# One palette and one glyph path: cher's text.c and colours onto whitney's

- STATUS: CLOSED
- PRIORITY: 400
- TAGS: whitney,cher,aretha,cleanup

## State (16 December 2026, 22:03)

Not started. After `tasks/20261216-125756-tina-h`. Rebuilds cher-build and the images that install
it; no core file. Part of `tasks/20261216-124202-modular-host-modules`'s reconciliation (tina, whitney
and cher each own one thing).

## What is doubled (feature/cher-day, 1d25b5baa)

- Glyphs, twice through stb_truetype: `demos/cher/text.c` (70 lines: IosevkaTerm-SemiBold from
  `/usr/share/fonts`, a bitmap per glyph per draw, its own blend), used by `launcher.c`, `bar.c` and,
  through `external_call`, by `wm.mojo:54`, `nest.mojo:30` and `titles.mojo:16,36`; and
  `demos/whitney/glyphs.c` with `whitney/text.mojo` (an atlas of aretha masks, four faces of the
  Nerd font, fallbacks). Two fonts on one screen: a window's title and its text differ.
- Colours as literals, the same six values written three times: `demos/cher/desk.mojo:22-28`
  (DESKTOP, DARK, ACCENT, QUIET, SHADE, TEXT, "the terminal's colours"), `launcher.c:20-21` (four
  tile colours, a background, a label) and `bar.c:17`; list the other managers' with
  `grep -rn -i '0xff[0-9a-f]\{6\}' demos/cher demos/whitney demos/mojo-terminal`. The owner's look
  is one palette, the terminal's, flat and square.

## Steps

1. The palette, once, in whitney: named colours (background, text, accent, the terminal's sixteen)
   as RGBA words, in `whitney/` for Mojo and in `whitney.h` for C. Decide first whether a session's
   theme file is its source (`tasks/20261215-230803-yellow-turns-blue` reads the palettes' byte
   orders): if it is, whitney reads it once at start and the constants are the fallback.
2. `launcher.c` and `bar.c` become whitney programs: `whitney_open`, `whitney_fill`, `whitney_text`,
   `whitney_present` in place of their own pixels, `pwrite` and `text_draw` (they then need no
   `tina.h` of their own: whitney's window is tina's).
3. The managers' titles through whitney's text (its atlas on aretha's path) instead of
   `text_coverage`; `demos/cher/text.c` and `text.h` are deleted, with the `cc -c text.c` and
   `-Xlinker text.o` rows of `Dollyfile-cher-build` and the names in `prepare-sources.sh`.
4. Measure before deleting: wm's frame time with titles from the atlas against today's
   (`demos/cher/test/wm-desk.mojo`'s timings), and bar's and launcher's binary sizes with whitney
   linked (`-lwhitney -lmojo-rt -lmojo-gpu`) against today's few kilobytes. If linking whitney makes
   bar a multi-megabyte program, say so here and keep C programs on a C glyph path that is
   whitney's `glyphs.c`, not cher's.

## Done when

One file draws glyphs and one names the colours; `grep -rn 'stbtt_\|0xff[0-9a-f]\{6\}' demos/cher`
finds nothing outside tests (case ignored); cher's browser tests pass in both browsers with the titles and the
bar's text in whitney's font.

## Closed (18 December 2026, 18:59)

Not done: cher's text.c and palette stay beside whitney's; one glyph path waits for whitney as a package.
