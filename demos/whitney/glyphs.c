/* whitney's glyphs: a font's glyphs as coverage, by stb_truetype, for whitney's atlas (text.mojo). */
#include <math.h>
#include <stdlib.h>

#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"

/* The font in the bytes, which must outlive it; NULL if they are none. */
void *whitney_font(const unsigned char *bytes) {
  stbtt_fontinfo *font = malloc(sizeof *font);
  const int offset = stbtt_GetFontOffsetForIndex(bytes, 0);
  if (font && offset >= 0 && stbtt_InitFont(font, bytes, offset)) return font;
  free(font);
  return NULL;
}

/* Whether the font has the codepoint. */
int whitney_has_glyph(void *font, int codepoint) { return stbtt_FindGlyphIndex(font, codepoint) != 0; }

/* The scale for lines of `pixels`; its ascent, descent and line gap at it, in whole pixels. */
float whitney_font_metrics(void *font, float pixels, int *metrics) {
  const float scale = stbtt_ScaleForPixelHeight(font, pixels);
  int ascent, descent, gap;
  stbtt_GetFontVMetrics(font, &ascent, &descent, &gap);
  metrics[0] = (int)ceilf(ascent * scale);
  metrics[1] = (int)ceilf(-descent * scale);
  metrics[2] = (int)ceilf(gap * scale);
  return scale;
}

/* A codepoint's box at the scale (left from the pen, top from the baseline, width, height) and the
 * pen's advance in 64ths of a pixel. */
void whitney_glyph(void *font, int codepoint, float scale, int *glyph) {
  int advance, bearing, x0, y0, x1, y1;
  stbtt_GetCodepointHMetrics(font, codepoint, &advance, &bearing);
  stbtt_GetCodepointBitmapBox(font, codepoint, scale, scale, &x0, &y0, &x1, &y1);
  glyph[0] = x0;
  glyph[1] = y0;
  glyph[2] = x1 - x0;
  glyph[3] = y1 - y0;
  glyph[4] = (int)lroundf(advance * scale * 64);
}

/* The codepoint's coverage into width by height bytes, rows `stride` apart. */
void whitney_glyph_coverage(void *font, int codepoint, float scale, unsigned char *out, int width, int height,
                            int stride) {
  stbtt_MakeCodepointBitmap(font, out, width, height, stride, scale, scale, codepoint);
}
