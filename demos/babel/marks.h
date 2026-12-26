/* Words, numbers and buttons over the picture: rectangles, plain or filled by a letter of the terminal's font. */
#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#include "stb_truetype.h"
#pragma clang diagnostic pop
#ifndef FONT
#define FONT "/usr/share/fonts/IosevkaTerm-SemiBold.ttf"
#endif
enum { MARKS = 256, INK = 4 << 20 };
static float marks[MARKS][8]; /* Left, top, width, height in pixels; red, green, blue; where its letter begins in ink, less one, or 0. */
static int mark_count;
static uint8_t ink[INK]; /* How much of a pixel each letter covers. */
static int ink_used;
static stbtt_fontinfo font;
typedef struct { float size, advance, ascent; struct { int at, x, y, w, h; } letter[128]; } writing;
static writing small, large;
/* What draw.wgsl makes of a count, 0 to 1, as it looks in the sun. */
static const float *heat(float much) {
  static float c[3];
  static const float stops[3][3] = {{0.74f, 0.73f, 0.71f}, {0.96f, 0.62f, 0.10f}, {0.66f, 0.06f, 0.05f}};
  const int at = much >= 0.5f;
  const float t = at ? much * 2 - 1 : much * 2, k = t * t * (3 - 2 * t);
  for (int i = 0; i < 3; i++) c[i] = stops[at][i] + (stops[at + 1][i] - stops[at][i]) * k;
  return c;
}
static const float PALE[] = {0.98f, 0.80f, 0.28f}, DARK[] = {0.055f, 0.05f, 0.045f};

static void open_font(void) {
  FILE *f = fopen(FONT, "rb");
  if (!f) die(FONT);
  fseek(f, 0, SEEK_END);
  const long size = ftell(f);
  uint8_t *bytes = malloc(size);
  rewind(f);
  if (fread(bytes, 1, size, f) != (size_t)size || !stbtt_InitFont(&font, bytes, 0)) die(FONT);
  fclose(f);
}
/* Letters SIZE pixels high, from the highest to the lowest. The first call of a size begins the ink anew. */
static void prepare_writing(writing *w, float size) {
  const float scale = stbtt_ScaleForPixelHeight(&font, size);
  int ascent, advance;
  stbtt_GetFontVMetrics(&font, &ascent, NULL, NULL), stbtt_GetCodepointHMetrics(&font, '0', &advance, NULL);
  w->size = size, w->ascent = ascent * scale, w->advance = advance * scale;
  for (int c = '!'; c <= 'z'; c++) {
    int x0, y0, x1, y1;
    stbtt_GetCodepointBitmapBox(&font, c, scale, scale, &x0, &y0, &x1, &y1);
    const int wide = x1 - x0, high = y1 - y0;
    if (ink_used + wide * high > INK) die("letters");
    stbtt_MakeCodepointBitmap(&font, ink + ink_used, wide, high, wide, scale, scale, c);
    w->letter[c] = (typeof(w->letter[c])){ink_used + 1, x0, y0, wide, high}, ink_used += wide * high;
  }
}
static void slab(float x, float y, float w, float h, const float *colour, int letter) {
  if (mark_count < MARKS) memcpy(marks[mark_count++], (float[]){x, y, w, h, colour[0], colour[1], colour[2], letter}, 32);
}
static float words_width(const writing *w, const char *text) { return w->advance * strlen(text); }
/* On a plate in the dark colour, which the letters' edges are mixed with; X is the middle. */
static void write_words(const writing *w, const char *text, float x, float y) {
  x -= words_width(w, text) / 2;
  for (; *text; text++, x += w->advance) {
    const int c = *text;
    if (c < '!' || c > 'z') continue;
    slab(roundf(x) + w->letter[c].x, roundf(y + w->ascent) + w->letter[c].y, w->letter[c].w, w->letter[c].h, PALE, w->letter[c].at);
  }
}
static void plate(const writing *w, const char *text, float x, float y) {
  const float wide = words_width(w, text) + w->advance * 1.6f;
  x = fmaxf(x, wide / 2 + w->size * 0.8f); /* Never over the left edge. */
  slab(roundf(x - wide / 2), y, roundf(wide), roundf(w->size * 1.1f), DARK, 0), write_words(w, text, x, y + w->size * 0.05f);
}
/* TITLE, and under it the colours from 0 to MOST, with the numbers at the ends. */
static void legend(const writing *w, const char *title, int most, float x, float y) {
  const float wide = words_width(w, title) + w->advance * 2, line = w->size * 1.15f;
  char end[12];
  snprintf(end, sizeof end, "%d", most);
  x = fmaxf(x, wide / 2 + w->size * 0.8f);
  slab(roundf(x - wide / 2), y, roundf(wide), roundf(line * 4.2f), DARK, 0), write_words(w, title, x, y + line * 0.1f);
  const float from = x - wide / 2 + w->advance, each = (wide - 2 * w->advance) / 40;
  for (int i = 0; i < 40; i++) slab(from + i * each, y + line * 1.25f, each + 1, line * 0.6f, heat(i / 39.f), 0);
  write_words(w, "0", from + w->advance / 2, y + line * 1.95f), write_words(w, end, from + 40 * each - words_width(w, end) / 2, y + line * 1.95f);
  write_words(w, "dark blue: not tried", x, y + line * 3.0f);
}
typedef struct { const char *text; float x, y, w, h; } button;
/* A seventh of its height around it too: buttons stand two sevenths apart, and a thumb is broad. */
static int inside(const button *b, float x, float y) { const float more = b->h / 7; return x >= b->x - more && x < b->x + b->w + more && y >= b->y - more && y < b->y + b->h + more; }
static void show_button(const writing *w, const button *b) {
  const float edge = fmaxf(2, roundf(w->size * 0.06f));
  slab(b->x, b->y, b->w, b->h, PALE, 0), slab(b->x + edge, b->y + edge, b->w - 2 * edge, b->h - 2 * edge, DARK, 0);
  write_words(w, b->text, b->x + b->w / 2, b->y + (b->h - w->size) / 2);
}
static float below; /* Where what was said last ends. */
static int by_finger;
/* TEXT on as many plates as it needs, the first at Y in units of U. Three spaces part two thoughts: a line may end there. */
static void say(const char *text, float middle, float y, float u, int across) {
  char line[80], own[96];
  if (by_finger && !strncmp(text, "Click", 5)) snprintf(own, sizeof own, "Tap%s", text + 5), text = own;
  for (; *text; y += 10) {
    int n = (int)strlen(text);
    if (n > across) {
      const char *parted = strstr(text, "   ");
      if (parted && parted - text <= across) n = (int)(parted - text);
      else for (n = across; n > 1 && text[n] != ' ';) n--;
    }
    snprintf(line, sizeof line, "%.*s", n, text), plate(&small, line, middle, y * u), text += n;
    while (*text == ' ') text++;
  }
  below = y;
}
