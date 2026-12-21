/* The landing's drawing (ui.h): the terminal's font through stb_truetype, each glyph rasterized once
 * a size, and a frame shown a band of rows at a time, so a line that changes costs its own rows. */
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"
#include "ui.h"

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static stbtt_fontinfo font;
static unsigned char *font_bytes;

typedef struct {
  int codepoint, size, width, height, left, top, advance;
  unsigned char *coverage;
} glyph;
static glyph *glyphs;
static int glyph_count, glyph_room;

int ui_px(const ui_frame *frame, int css) { return (css * (int)frame->scale + 500) / 1000; }

int ui_font_open(void) {
  FILE *file = fopen("/usr/share/fonts/IosevkaTerm-SemiBold.ttf", "rb");
  if (file == NULL) return -1;
  fseek(file, 0, SEEK_END);
  const long size = ftell(file);
  fseek(file, 0, SEEK_SET);
  font_bytes = malloc((size_t)size);
  const int read = font_bytes && fread(font_bytes, 1, (size_t)size, file) == (size_t)size;
  fclose(file);
  if (read && stbtt_InitFont(&font, font_bytes, 0)) return 0;
  free(font_bytes);
  font_bytes = NULL;
  return -1;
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

static const glyph *glyph_of(int codepoint, int size) {
  for (int i = 0; i < glyph_count; ++i)
    if (glyphs[i].codepoint == codepoint && glyphs[i].size == size) return &glyphs[i];
  if (glyph_count == glyph_room) {
    glyph_room = glyph_room ? glyph_room * 2 : 256;
    glyphs = realloc(glyphs, (size_t)glyph_room * sizeof(glyph));
    if (glyphs == NULL) perror("landing"), exit(1);
  }
  glyph *made = &glyphs[glyph_count++];
  const float scale = stbtt_ScaleForPixelHeight(&font, (float)size);
  int ascent, advance, bearing, x0, y0, x1, y1;
  stbtt_GetFontVMetrics(&font, &ascent, NULL, NULL);
  stbtt_GetCodepointHMetrics(&font, codepoint, &advance, &bearing);
  stbtt_GetCodepointBitmapBox(&font, codepoint, scale, scale, &x0, &y0, &x1, &y1);
  *made = (glyph){codepoint, size, x1 - x0, y1 - y0, x0, (int)(ascent * scale) + y0, (int)(advance * scale + 0.5f), NULL};
  if (made->width > 0 && made->height > 0) {
    made->coverage = malloc((size_t)made->width * made->height);
    if (made->coverage == NULL) perror("landing"), exit(1);
    stbtt_MakeCodepointBitmap(&font, made->coverage, made->width, made->height, made->width, scale, scale, codepoint);
  }
  return made;
}

int ui_text_width(int size, const char *text) {
  if (font_bytes == NULL) return 0;
  int width = 0;
  for (const unsigned char *at = (const unsigned char *)text; *at;) width += glyph_of(next_codepoint(&at), size)->advance;
  return width;
}

static void touched(ui_frame *frame, int top, int bottom) {
  if (top < 0) top = 0;
  if (bottom > (int)frame->height) bottom = (int)frame->height;
  if (top >= bottom) return;
  if (frame->dirty_top >= frame->dirty_bottom) frame->dirty_top = top, frame->dirty_bottom = bottom;
  if (top < frame->dirty_top) frame->dirty_top = top;
  if (bottom > frame->dirty_bottom) frame->dirty_bottom = bottom;
}

int ui_resize(ui_frame *frame, uint32_t width, uint32_t height) {
  frame->width = width, frame->height = height;
  frame->pixels = realloc(frame->pixels, (size_t)width * height * 4);
  if (frame->pixels == NULL) perror("landing"), exit(1);
  frame->dirty_top = 0, frame->dirty_bottom = (int)height;
  return tina_window_resize(&frame->window, width, height);
}

void ui_fill(ui_frame *frame, int x, int y, int width, int height, uint32_t colour) {
  int right = x + width, bottom = y + height;
  if (x < 0) x = 0;
  if (y < 0) y = 0;
  if (right > (int)frame->width) right = (int)frame->width;
  if (bottom > (int)frame->height) bottom = (int)frame->height;
  for (int row = y; row < bottom; ++row) {
    uint32_t *at = frame->pixels + (size_t)row * frame->width + x;
    for (int column = x; column < right; ++column) *at++ = colour;
  }
  touched(frame, y, bottom);
}

void ui_border(ui_frame *frame, int x, int y, int width, int height, int line, uint32_t colour) {
  ui_fill(frame, x, y, width, line, colour);
  ui_fill(frame, x, y + height - line, width, line, colour);
  ui_fill(frame, x, y, line, height, colour);
  ui_fill(frame, x + width - line, y, line, height, colour);
}

static uint32_t blend(uint32_t under, uint32_t over, unsigned coverage) {
  uint32_t out = 0xff000000u;
  for (int shift = 0; shift < 24; shift += 8) {
    const int a = (int)(under >> shift & 0xff), b = (int)(over >> shift & 0xff);
    out |= (uint32_t)(a + (b - a) * (int)coverage / 255) << shift;
  }
  return out;
}

int ui_text(ui_frame *frame, int x, int y, int size, const char *text, uint32_t colour, int limit) {
  if (font_bytes == NULL) return x;
  const int end = limit > 0 ? x + limit : (int)frame->width;
  for (const unsigned char *at = (const unsigned char *)text; *at;) {
    const glyph *shape = glyph_of(next_codepoint(&at), size);
    if (x + shape->advance > end) break;
    for (int row = 0; row < shape->height; ++row) {
      const int py = y + shape->top + row;
      if (py < 0 || py >= (int)frame->height) continue;
      for (int column = 0; column < shape->width; ++column) {
        const int px = x + shape->left + column;
        const unsigned covered = shape->coverage[row * shape->width + column];
        if (covered == 0 || px < 0 || px >= (int)frame->width) continue;
        uint32_t *pixel = &frame->pixels[(size_t)py * frame->width + px];
        *pixel = covered == 255 ? colour : blend(*pixel, colour, covered);
      }
    }
    x += shape->advance;
  }
  touched(frame, y, y + size + size / 2);
  return x;
}

void ui_show(ui_frame *frame) {
  const int top = frame->dirty_top, rows = frame->dirty_bottom - frame->dirty_top;
  if (rows <= 0) return;
  if (tina_window_rows(&frame->window, (uint32_t)top, (uint32_t)rows, frame->pixels + (size_t)top * frame->width) != 0)
    perror("landing: frame");
  tina_window_damage(&frame->window, 0, (uint32_t)top, frame->width, (uint32_t)rows);
  frame->dirty_top = frame->dirty_bottom = 0;
}

void ui_cher_read(ui_cher *cher) {
  char line[256];
  cher->count = 0, cher->shown = 0;
  FILE *state = fopen("/tmp/cher/state", "r");
  if (state == NULL) return;
  while (fgets(line, sizeof(line), state) != NULL) {
    if (strncmp(line, "workspaces", 10) == 0) {
      char *at = line + 10, *end;
      for (long n; cher->count < 32 && (n = strtol(at, &end, 10), end != at); at = end) cher->spaces[cher->count++] = (int)n;
    } else {
      sscanf(line, "shown %d", &cher->shown);
    }
  }
  fclose(state);
}

void ui_cher_tell(const char *command) {
  FILE *file = fopen("/tmp/cher/command", "w");
  if (file == NULL) return;
  fprintf(file, "%s\n", command);
  fclose(file);
  int pid = 0;
  FILE *pid_file = fopen("/tmp/cher/pid", "r");
  if (pid_file != NULL) {
    if (fscanf(pid_file, "%d", &pid) != 1) pid = 0;
    fclose(pid_file);
  }
  if (pid > 0) kill(pid, SIGUSR1);
}
