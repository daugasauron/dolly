/* The drawing of the bar with tabs and of the landing's home (ui.h): the terminal's font through stb_truetype, each glyph rasterized once
 * a size; icons through stb_image (PNG) and nanosvg (SVG); and a page shown a band of rows at a
 * time, so a line that changes costs its own rows and a scroll costs one write. */
#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#define STBI_NO_STDIO
#include "stb_image.h"
#define NANOSVG_IMPLEMENTATION
#include "nanosvg.h"
#define NANOSVGRAST_IMPLEMENTATION
#include "nanosvgrast.h"
#include "ui.h"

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
  if (bottom > (int)frame->rows) bottom = (int)frame->rows;
  if (top >= bottom) return;
  if (frame->dirty_top >= frame->dirty_bottom) frame->dirty_top = top, frame->dirty_bottom = bottom;
  if (top < frame->dirty_top) frame->dirty_top = top;
  if (bottom > frame->dirty_bottom) frame->dirty_bottom = bottom;
}

int ui_resize(ui_frame *frame, uint32_t width, uint32_t height) {
  frame->width = width, frame->height = height, frame->rows = height, frame->scroll = 0;
  frame->pixels = realloc(frame->pixels, (size_t)width * height * 4);
  if (frame->pixels == NULL) perror("landing"), exit(1);
  frame->dirty_top = 0, frame->dirty_bottom = (int)height;
  return tina_window_resize(&frame->window, width, height);
}

void ui_rows(ui_frame *frame, uint32_t rows) {
  if (rows < frame->height) rows = frame->height;
  if (rows == frame->rows) return;
  frame->pixels = realloc(frame->pixels, (size_t)frame->width * rows * 4);
  if (frame->pixels == NULL) perror("landing"), exit(1);
  const uint32_t before = frame->rows;
  frame->rows = rows;
  if (rows > before) touched(frame, (int)before, (int)rows);
  if (frame->scroll > (int)(rows - frame->height)) frame->scroll = (int)(rows - frame->height);
}

void ui_scroll(ui_frame *frame, int scroll) {
  frame->scroll = scroll;
  touched(frame, scroll, scroll + (int)frame->height);
}

void ui_fill(ui_frame *frame, int x, int y, int width, int height, uint32_t colour) {
  int right = x + width, bottom = y + height;
  if (x < 0) x = 0;
  if (y < 0) y = 0;
  if (right > (int)frame->width) right = (int)frame->width;
  if (bottom > (int)frame->rows) bottom = (int)frame->rows;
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
      if (py < 0 || py >= (int)frame->rows) continue;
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

/* The window's rows from a top past the page's end (a finger's pull): the background beyond it,
 * the whole window written and damaged at once. */
static void show_pulled(ui_frame *frame) {
  static uint32_t *rows;
  static size_t room;
  const size_t width = frame->width, size = width * frame->height;
  if (room < size && (rows = realloc(rows, size * 4)) == NULL) perror("landing"), exit(1);
  if (room < size) room = size;
  for (int row = 0; row < (int)frame->height; ++row) {
    const int page = frame->scroll + row;
    uint32_t *to = rows + (size_t)row * width;
    if (page < 0 || page >= (int)frame->rows) for (size_t x = 0; x < width; ++x) to[x] = UI_BACKGROUND;
    else memcpy(to, frame->pixels + (size_t)page * width, width * 4);
  }
  if (tina_window_rows(&frame->window, 0, frame->height, rows) != 0) perror("landing: frame");
  tina_window_damage(&frame->window, 0, 0, frame->width, frame->height);
}

void ui_show(ui_frame *frame) {
  int top = frame->dirty_top, bottom = frame->dirty_bottom;
  frame->dirty_top = frame->dirty_bottom = 0;
  if (frame->scroll < 0 || frame->scroll + (int)frame->height > (int)frame->rows) {
    show_pulled(frame);
    return;
  }
  if (top < frame->scroll) top = frame->scroll;
  if (bottom > frame->scroll + (int)frame->height) bottom = frame->scroll + (int)frame->height;
  if (top >= bottom) return;
  const uint32_t first = (uint32_t)(top - frame->scroll), rows = (uint32_t)(bottom - top);
  if (tina_window_rows(&frame->window, first, rows, frame->pixels + (size_t)top * frame->width) != 0) perror("landing: frame");
  tina_window_damage(&frame->window, 0, first, frame->width, rows);
}

/* The file's bytes, their count in *size; NULL where it cannot be read. */
static unsigned char *file_bytes(const char *path, long *size) {
  FILE *file = fopen(path, "rb");
  if (file == NULL) return NULL;
  fseek(file, 0, SEEK_END);
  *size = ftell(file);
  fseek(file, 0, SEEK_SET);
  unsigned char *bytes = malloc((size_t)*size + 1);
  if (bytes != NULL && fread(bytes, 1, (size_t)*size, file) != (size_t)*size) free(bytes), bytes = NULL;
  fclose(file);
  if (bytes != NULL) bytes[*size] = 0;
  return bytes;
}

ui_icon ui_icon_read(const char *path, int size) {
  ui_icon icon = {size, NULL};
  long length;
  unsigned char *bytes = file_bytes(path, &length);
  if (bytes == NULL || size <= 0) return free(bytes), icon;
  const char *dot = strrchr(path, '.');
  icon.pixels = calloc((size_t)size * size, 4);
  if (icon.pixels != NULL && dot != NULL && strcmp(dot, ".svg") == 0) {
    /* nanosvg parses its text in place. */
    NSVGimage *image = nsvgParse((char *)bytes, "px", 96);
    NSVGrasterizer *rasterizer = nsvgCreateRasterizer();
    if (image != NULL && rasterizer != NULL && image->width > 0 && image->height > 0) {
      const float larger = image->width > image->height ? image->width : image->height;
      nsvgRasterize(rasterizer, image, 0, 0, (float)size / larger, (unsigned char *)icon.pixels, size, size, size * 4);
    } else free(icon.pixels), icon.pixels = NULL;
    if (rasterizer != NULL) nsvgDeleteRasterizer(rasterizer);
    if (image != NULL) nsvgDelete(image);
  } else if (icon.pixels != NULL) {
    int width, height, channels;
    unsigned char *decoded = stbi_load_from_memory(bytes, (int)length, &width, &height, &channels, 4);
    if (decoded == NULL) free(icon.pixels), icon.pixels = NULL;
    /* Each of the icon's pixels the mean of the picture's it covers. */
    for (int y = 0; decoded != NULL && y < size; ++y) {
      for (int x = 0; x < size; ++x) {
        const int x0 = x * width / size, x1 = (x + 1) * width / size > x0 ? (x + 1) * width / size : x0 + 1;
        const int y0 = y * height / size, y1 = (y + 1) * height / size > y0 ? (y + 1) * height / size : y0 + 1;
        unsigned sum[4] = {0, 0, 0, 0}, count = 0, alpha = 0;
        for (int sy = y0; sy < y1 && sy < height; ++sy) {
          for (int sx = x0; sx < x1 && sx < width; ++sx) {
            const unsigned char *pixel = decoded + ((size_t)sy * width + sx) * 4;
            for (int channel = 0; channel < 3; ++channel) sum[channel] += pixel[channel] * pixel[3];
            alpha += pixel[3], ++count;
          }
        }
        if (count == 0 || alpha == 0) continue;
        icon.pixels[y * size + x] = sum[0] / alpha | sum[1] / alpha << 8 | sum[2] / alpha << 16 | alpha / count << 24;
      }
    }
    stbi_image_free(decoded);
  }
  free(bytes);
  return icon;
}

void ui_icon_draw(ui_frame *frame, int x, int y, const ui_icon *icon) {
  if (icon->pixels == NULL) return;
  for (int row = 0; row < icon->size; ++row) {
    const int py = y + row;
    if (py < 0 || py >= (int)frame->rows) continue;
    for (int column = 0; column < icon->size; ++column) {
      const int px = x + column;
      const uint32_t pixel = icon->pixels[row * icon->size + column];
      if (pixel >> 24 == 0 || px < 0 || px >= (int)frame->width) continue;
      uint32_t *under = &frame->pixels[(size_t)py * frame->width + px];
      *under = blend(*under, pixel, pixel >> 24);
    }
  }
  touched(frame, y, y + icon->size);
}
