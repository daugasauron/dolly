# whitney

Dolly's native renderer: the layer apps target instead of SDL or Qt, drawing with
[aretha](../aretha) on its CPU+SIMD or GPU path, with a C ABI to come. Its design is
`tasks/20261215-133140-whitney`.

So far:
- its drawing ([`whitney/draw.mojo`](whitney/draw.mojo)): a frame's aretha draws (rectangles,
  scaled images, alpha, text) with a stack of clips;
- its text ([`whitney/text.mojo`](whitney/text.mojo)):
  - loads a font, through stb_truetype in [`glyphs.c`](glyphs.c);
  - packs each glyph into one aretha mask, the atlas, the first time it is shown;
  - turns a line of text into mask draws from the atlas.

Windows and events wait for the desktop's design.

Test: [`test/text.mojo`](test/text.mojo) draws lines through the atlas on both paths, compares every
pixel, checks a clipped line, and times a terminal's screen of text. Natively:
`cc -c -I DIR_OF_stb_truetype.h glyphs.c` and
`mojo build -I ../aretha -I . -Xlinker glyphs.o -Xlinker -lm test/text.mojo`.
