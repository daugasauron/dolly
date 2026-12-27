/* The managers' C side: their text (text.h), the terminal's font, IosevkaTerm, which every image
 * has, drawn by stb_truetype as the display library draws it; and the command a manager starts. */
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"
#include "text.h"

#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>

extern char **environ;

/* A manager's command (cher COMMAND), by the shell, as its child for as long as it runs: its pid,
 * or -1. A program that takes the page over the manager must descend from it (docs/display.md),
 * which one the shell left behind (`&`) does not. */
int manager_start(const char *command) {
  char *arguments[] = {"sh", "-c", (char *)command, NULL};
  pid_t pid;
  while (waitpid(-1, NULL, WNOHANG) > 0) {} /* Those started before that have ended. */
  return posix_spawn(&pid, "/bin/sh", NULL, NULL, arguments, environ) == 0 ? pid : -1;
}

static stbtt_fontinfo font;
static unsigned char *font_bytes;

int text_open(void) {
  FILE *file = fopen("/usr/share/fonts/IosevkaTerm-SemiBold.ttf", "rb");
  if (file == NULL) return -1;
  fseek(file, 0, SEEK_END);
  const long size = ftell(file);
  fseek(file, 0, SEEK_SET);
  font_bytes = malloc((size_t)size);
  const int read = font_bytes && fread(font_bytes, 1, (size_t)size, file) == (size_t)size;
  fclose(file);
  return read && stbtt_InitFont(&font, font_bytes, 0) ? 0 : -1;
}

/* The UTF-8 text's next character, AT moved past it; a byte that starts none is itself. */
static int next_codepoint(const unsigned char **at) {
  const unsigned char *p = *at;
  const int length = p[0] >= 0xf0 ? 4 : p[0] >= 0xe0 ? 3 : p[0] >= 0xc0 ? 2 : 1;
  int codepoint = length == 1 ? p[0] : p[0] & (0x7f >> length);
  for (int i = 1; i < length; ++i) {
    if ((p[i] & 0xc0) != 0x80) return *at += 1, p[0];
    codepoint = codepoint << 6 | (p[i] & 0x3f);
  }
  *at += length;
  return codepoint;
}

int text_width(float size, const char *text) {
  if (font_bytes == NULL) return 0;
  const float scale = stbtt_ScaleForPixelHeight(&font, size);
  int width = 0;
  for (const unsigned char *at = (const unsigned char *)text; *at;) {
    const int codepoint = next_codepoint(&at);
    int advance, left;
    stbtt_GetCodepointHMetrics(&font, codepoint, &advance, &left);
    width += (int)(advance * scale);
  }
  return width;
}

static uint32_t blend(uint32_t under, uint32_t over, unsigned coverage) {
  uint32_t out = 0xff000000u;
  for (int shift = 0; shift < 24; shift += 8) {
    const unsigned a = under >> shift & 0xff, b = over >> shift & 0xff;
    out |= (a + (b - a) * coverage / 255) << shift;
  }
  return out;
}

void text_coverage(uint8_t *coverage, uint32_t width, uint32_t height, int x, int y, float size, const char *text) {
  if (font_bytes == NULL) return;
  const float scale = stbtt_ScaleForPixelHeight(&font, size);
  int ascent;
  stbtt_GetFontVMetrics(&font, &ascent, NULL, NULL);
  const int baseline = y + (int)(ascent * scale);
  for (const unsigned char *at = (const unsigned char *)text; *at;) {
    const int codepoint = next_codepoint(&at);
    int advance, left, x0, y0, x1, y1;
    stbtt_GetCodepointHMetrics(&font, codepoint, &advance, &left);
    stbtt_GetCodepointBitmapBox(&font, codepoint, scale, scale, &x0, &y0, &x1, &y1);
    const int glyph_width = x1 - x0, glyph_height = y1 - y0;
    if (glyph_width > 0 && glyph_height > 0) {
      unsigned char *glyph = malloc((size_t)glyph_width * glyph_height);
      if (glyph == NULL) return;
      stbtt_MakeCodepointBitmap(&font, glyph, glyph_width, glyph_height, glyph_width, scale, scale, codepoint);
      for (int row = 0; row < glyph_height; ++row)
        for (int column = 0; column < glyph_width; ++column) {
          const int px = x + x0 + column, py = baseline + y0 + row;
          if (px < 0 || py < 0 || px >= (int)width || py >= (int)height) continue;
          uint8_t *covered = &coverage[(size_t)py * width + px];
          if (glyph[row * glyph_width + column] > *covered) *covered = glyph[row * glyph_width + column];
        }
      free(glyph);
    }
    x += (int)(advance * scale);
    if (x >= (int)width) return;
  }
}

void text_draw(uint32_t *pixels, uint32_t width, uint32_t height, int x, int y, float size, const char *text, uint32_t colour) {
  uint8_t *coverage = calloc((size_t)width * height, 1);
  if (coverage == NULL) return;
  text_coverage(coverage, width, height, x, y, size, text);
  for (size_t i = 0; i < (size_t)width * height; ++i)
    if (coverage[i]) pixels[i] = blend(pixels[i], colour, coverage[i]);
  free(coverage);
}
