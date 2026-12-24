/* words.c: the code that stands in the sky, the words about it, and the hands: over the land they fly, on the code they write. */
#include "fly.h"
#include "text.h"

#include <ctype.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { YELLOW = 0xF2D45C, WHITE = 0xE4E6E6, GREY = 0xA2B2BA, RED = 0xF2785C, DARK = 0x0B0C0F, RAISED = 0x23262C, GREEN = 0x9AD070 };
enum { LINES = 60, LONG = 160 };

static char lines[LINES][LONG], first_text[LINES * LONG];
static int count, row, column, writes;                      /* The caret; whether letters go to the code. */
static double changed_at = -1, now;
static uint32_t *pixels;
static int width, height, dirty = 1, flown;
static float scale = 1, horizon, text_x, text_y, text_size, text_high;

/* ---- the lands one can have at a press ---- */
#define LIGHT(sun, mist, snow, green) "\nfloat sun   = " sun ";   /* degrees over the horizon */\nfloat mist  = " mist ";   /* in the valleys */\nfloat snow  = " snow ";   /* lies above this, in km */\nfloat green = " green ";   /* grows below it */\n"
#define HEAD_LINE "/* How high the land is, in km. The sea is at 0. */\nfloat height(float x, float z) {\n"
static const struct ready { const char *name, *text; } readies[] = {
  {"Alps", NULL},
  {"Dunes", HEAD_LINE
    "  float bend = noise(x * 0.4, z * 0.4) * 2.5;\n"
    "  float wave = x * 1.7 + z * 0.5 + bend;\n"
    "  float up   = wave - floorf(wave);\n"
    "  float dune = up < 0.75 ? up / 0.75 : (1 - up) / 0.25;\n"
    "  dune = dune * dune * (3 - 2 * dune);\n"
    "  float much = 0.6 + 0.5 * noise(x * 0.7, z * 0.3);\n"
    "  float ripple = sinf(wave * 260) * 0.0004;\n"
    "  return 0.05 + 0.16 * dune * much + ripple;\n}\n"
    LIGHT("12", "0.1", "9", "0")},
  {"Islands", HEAD_LINE
    "  float high = 0, size = 0.55, close = 0.35;\n"
    "  for (int i = 0; i < 10; i++) {\n"
    "    high  += size * noise(x * close, z * close);\n"
    "    size  *= 0.47;\n"
    "    close *= 2.1;\n"
    "  }\n"
    "  return high * (1.1 + high) - 0.12;\n}\n"
    LIGHT("6", "0.3", "9", "1")},
  {"Crater", HEAD_LINE
    "  float far = hypotf(x @X, z @Z);\n"
    "  float rim = 1.3 * expf(-powf((far - 4) * 1.1, 2));\n"
    "  float cone = 0.7 * expf(-far * far * 3);\n"
    "  float rough = 0, size = 0.3, close = 0.6;\n"
    "  for (int i = 0; i < 10; i++) {\n"
    "    rough += size * (1 - fabsf(noise(x * close, z * close)));\n"
    "    size *= 0.5, close *= 2.1;\n"
    "  }\n"
    "  return (rim + cone) * (0.6 + rough) + rough * 0.4 - 0.27;\n}\n"
    LIGHT("8", "0.6", "1.3", "0.5")},
  {"City", HEAD_LINE
    "  float a = floorf(x * 9), b = floorf(z * 9);\n"
    "  float u = x * 9 - a, v = z * 9 - b;\n"
    "  float street = u < 0.2 || v < 0.2;\n"
    "  float far = hypotf(x @X, z @Z);\n"
    "  float tall = 0.5 * expf(-far * far * 0.6);\n"
    "  float house = 0.02 + tall * powf(chance(a, b), 4);\n"
    "  float shore = 1.7 - far + 0.3 * noise(x, z);\n"
    "  if (shore < 0) return shore * 0.2;\n"
    "  return 0.005 + (street ? 0 : house);\n}\n"
    LIGHT("5", "0.8", "9", "0.1")},
  {"Bursts", HEAD_LINE
    "  float high = 0, size = 0.7, close = 0.2;\n"
    "  for (int i = 0; i < 10; i++) {\n"
    "    high += size * noise(x * close, z * close);\n"
    "    size *= 0.5, close *= 2.07;\n"
    "  }\n"
    "  float side = (x @x) * @c + (z @z) * @s;\n"
    "  float none = floorf(fabsf(sinf(side * 1.5 + high * 0.5)) * 3);\n"
    "  return 0.35 + high * high + 0.01 / none;\n}\n"
    LIGHT("7", "0.5", "1.2", "0.6")},
};
enum { READIES = sizeof readies / sizeof *readies, FLY = READIES };
static int chosen = 0, alone;

/* ---- letters ---- */

static struct glyphs { int size, w, h; uint8_t *bits; } sets[8];
static int set_count;

static const struct glyphs *glyphs_of(float size) {
  const int s = (int)(size + 0.5f);
  for (int i = 0; i < set_count; i++) if (sets[i].size == s) return &sets[i];
  if (set_count == 8) { for (int i = 0; i < 8; i++) free(sets[i].bits); set_count = 0; }
  struct glyphs *g = &sets[set_count++];
  g->size = s, g->w = text_width((float)s, "M"), g->h = s + 2;
  if (g->w < 1) g->w = 1;
  g->bits = calloc(96, (size_t)(g->w * g->h));
  for (int c = 1; c < 96; c++) text_coverage(g->bits + c * g->w * g->h, (uint32_t)g->w, (uint32_t)g->h, 0, 0, (float)s, (char[]){(char)(c + 32), 0});
  return g;
}

/* A pixel of the letters: light already multiplied by its cover, which is the top byte. */
static void over(uint32_t *at, uint32_t rgb, unsigned a) {
  const uint32_t under = *at;
  uint32_t out = (a + (under >> 24) * (255 - a) / 255) << 24;
  for (int k = 0; k < 3; k++) {
    const unsigned c = rgb >> (16 - 8 * k) & 255;
    out |= (c * a / 255 + (under >> (8 * k) & 255) * (255 - a) / 255) << (8 * k);
  }
  *at = out;
}

static void box(int x, int y, int w, int h, uint32_t rgb, unsigned a) {
  for (int j = y < 0 ? 0 : y; j < y + h && j < height; j++)
    for (int i = x < 0 ? 0 : x; i < x + w && i < width; i++) over(&pixels[j * width + i], rgb, a);
}

static int letters(int x, int y, float size, const char *text, int most, uint32_t rgb) {
  const struct glyphs *g = glyphs_of(size);
  for (; *text && most-- > 0; text++, x += g->w) {
    const int c = (unsigned char)*text - 32;
    if (c <= 0 || c > 95 || x + g->w > width) continue;
    const uint8_t *from = g->bits + c * g->w * g->h;
    for (int j = 0; j < g->h; j++) {
      if (y + j < 0 || y + j >= height) continue;
      for (int i = 0; i < g->w; i++) if (from[j * g->w + i] && x + i >= 0) over(&pixels[(y + j) * width + x + i], rgb, from[j * g->w + i]);
    }
  }
  return x;
}

static int px(float css) { return (int)(css * scale + 0.5f); }
static int narrow(void) { return (float)width / scale < 700; }

static struct area { int x, y, w, h, which; } areas[READIES + 1];

/* ---- the code ---- */

static int is_word(int c) { return isalnum(c) || c == '_'; }

static uint32_t ink_of(const char *line, int i, int *comment_from) {
  if (*comment_from < 0) {
    const char *at = strstr(line, "/*");
    *comment_from = at ? (int)(at - line) : LONG;
  }
  if (i >= *comment_from) return 0xA2B2BA;
  int a = i, b = i;
  if (!is_word(line[i]) && line[i] != '.') return 0xD8D9D4;
  while (a > 0 && (is_word(line[a - 1]) || line[a - 1] == '.')) a--;
  while (is_word(line[b]) || line[b] == '.') b++;
  if (isdigit((unsigned char)line[a])) return 0x5FD0DC;
  const int n = b - a;
  if ((n == 5 && !strncmp(line + a, "float", 5)) || (n == 3 && !strncmp(line + a, "int", 3))) return 0xF2D45C;
  if (n == 6 && !strncmp(line + a, "return", 6)) return 0xF29A4A;
  return line[b] == '(' ? 0xB4C4F2 : 0xF0F0EA;
}

static void changed(double wait) { changed_at = now + wait, dirty = 1; }

static char *all_text(void) {
  static char out[LINES * (LONG + 1)];
  char *at = out;
  for (int i = 0; i < count; i++) at += sprintf(at, "%s\n", lines[i]);
  return out;
}

static void set_text(const char *text) {
  count = 0;
  while (*text && count < LINES) {
    size_t n = strcspn(text, "\n");
    snprintf(lines[count++], LONG, "%.*s", (int)(n < LONG - 1 ? n : LONG - 1), text);
    text += n + (text[n] == '\n');
  }
  if (!count) lines[count++][0] = 0;
  if (row >= count) row = count - 1;
}

/* The number in LINE about COLUMN: 1, and from where to where. */
static int number_at(int line, int at, int *from, int *to) {
  if (line < 0 || line >= count) return 0;
  const char *s = lines[line], *comment = strstr(s, "/*");
  const int n = (int)strlen(s);
  if (at > n || (comment && at >= comment - s)) return 0;
  int a = at, b = at;
  while (a > 0 && (is_word(s[a - 1]) || s[a - 1] == '.')) a--;
  while (b < n && (is_word(s[b]) || s[b] == '.')) b++;
  if (a == b || !isdigit((unsigned char)s[a])) return 0;
  *from = a, *to = b;
  return 1;
}

static void replace(int line, int from, int to, const char *with) {
  char made[2 * LONG];
  /* What stands behind keeps its column where there is room. */
  const char *rest = lines[line] + to;
  int grown = (int)strlen(with) - (to - from), spaces = 0;
  if (*rest == ';') {
    while (rest[1 + spaces] == ' ') spaces++;
    int keep = spaces - grown;
    if (spaces && rest[1 + spaces]) {
      if (keep < 1) keep = 1;
      snprintf(made, sizeof made, "%.*s%s;%*s%s", from, lines[line], with, keep, "", rest + 1 + spaces);
      snprintf(lines[line], LONG, "%s", made);
      return;
    }
  }
  snprintf(made, sizeof made, "%.*s%s%s", from, lines[line], with, rest);
  snprintf(lines[line], LONG, "%s", made);
}

static void number_text(char *out, size_t room, double value) {
  int digits = value > 0 ? 2 - (int)floor(log10(value)) - 1 : 1;
  if (digits < 0) digits = 0;
  if (digits > 9) digits = 9;
  snprintf(out, room, "%.*f", digits, value);
  if (strchr(out, '.')) for (size_t n = strlen(out); n > 3 && out[n - 1] == '0'; n--) out[n - 1] = 0;
}

/* A land's text with what it says of a place put before the eye: @X and @Z 2.2 km ahead, @x and @z here, @c and @s across the way ahead. */
static void place(const char *from) {
  char to[LINES * LONG];
  size_t n = 0;
  float x, z, yaw;
  land_eye(&x, &z, &yaw);
  for (; *from && n < sizeof to - 20; from++) {
    if (*from != '@') { to[n++] = *from; continue; }
    const char what = *++from;
    const float at = what == 'X' ? x + sinf(yaw) * 2.2f : what == 'Z' ? z - cosf(yaw) * 2.2f : what == 'x' ? x : what == 'z' ? z : what == 'c' ? cosf(yaw) : sinf(yaw);
    if (what == 'c' || what == 's') n += (size_t)snprintf(to + n, sizeof to - n, "%.2f", (double)at);
    else n += (size_t)snprintf(to + n, sizeof to - n, "%c %.1f", at < 0 ? '+' : '-', (double)fabsf(at));
  }
  to[n] = 0;
  set_text(to);
}

static void take(int which) {
  chosen = which, writes = 0, flown = 1;
  place(readies[which].text ? readies[which].text : first_text);
  if (which == READIES - 1) land_height(0.45f);
  changed(0);
}

/* ---- the hands ---- */

enum { NOTHING, LAND, NUMBER, CODE };
static struct finger { int id, holds; float x, y, at_x, at_y; int line, from, to, drawn; double value; } fingers[10];
static int held[6];                                         /* w s a d, up, down. */

void words_pointer(int id, int phase, float x, float y) {
  struct finger *f = NULL;
  for (int i = 0; i < 10; i++) if (fingers[i].holds && fingers[i].id == id) f = &fingers[i];
  if (phase == 0) {
    for (int i = 0; i <= READIES; i++) {
      const struct area *a = &areas[i];
      if (x >= (float)a->x && x < (float)(a->x + a->w) && y >= (float)a->y && y < (float)(a->y + a->h)) {
        if (a->which == FLY) land_alone(alone = !alone), writes = 0, dirty = 1;
        else take(a->which);
        return;
      }
    }
    for (int i = 0; !f && i < 10; i++) if (!fingers[i].holds) f = &fingers[i];
    if (!f) return;
    *f = (struct finger){.id = id, .holds = LAND, .x = x, .y = y, .at_x = x, .at_y = y};
    const struct glyphs *g = glyphs_of(text_size);
    const int line = (int)((y - text_y) / text_high), at = (int)((x - text_x) / (float)g->w);
    if (y < text_y || line >= count || at < 0 || at > (int)strlen(lines[line]) + 2) { writes = 0, flown = 1, dirty = 1; return; }
    f->holds = CODE, f->line = line, writes = 1;
    /* A finger is wide: the number beside it is meant as well. */
    for (int away = 0; away < (narrow() ? 3 : 2); away++) for (int side = -1; side <= 1; side += 2)
      if (f->holds == CODE && at + side * away >= 0 && number_at(line, at + side * away, &f->from, &f->to)) f->holds = NUMBER, f->value = atof(lines[line] + f->from);
    row = line, column = at < (int)strlen(lines[line]) ? at : (int)strlen(lines[line]);
    dirty = 1;
    return;
  }
  if (!f) return;
  f->at_x = x, f->at_y = y;
  if (phase == 2) { f->holds = NOTHING; return; }
  if (f->holds != NUMBER || (!f->drawn && fabsf(x - f->x) < 7 * scale)) return;
  f->drawn = 1;
  char value[24];
  const double base = f->value > 0 ? f->value : 0.01;
  number_text(value, sizeof value, base * exp((double)(x - f->x) / (double)(130 * scale)));
  int from, to;
  if (!number_at(f->line, f->from, &from, &to)) return;
  if (strncmp(value, lines[f->line] + from, (size_t)(to - from)) || (int)strlen(value) != to - from) {
    replace(f->line, from, to, value);
    row = f->line, column = from + (int)strlen(value), chosen = -1;
    if (changed_at < 0) changed(0.02);
    dirty = 1;
  }
}

/* Where the hands steer to: held keys, and a finger or the pointer held over the land, beside or above its middle. */
static void steer(void) {
  int hands = 0;
  for (int k = 0; k < 6; k++) hands |= held[k];
  for (int i = 0; i < 10; i++) hands |= fingers[i].holds == LAND;
  if (hands && alone) land_alone(alone = 0), dirty = 1;
  float ahead = (float)(held[0] - held[1]), turn = (float)(held[3] - held[2]), rise = (float)(held[4] - held[5]);
  for (int i = 0; i < 10; i++) {
    const struct finger *f = &fingers[i];
    if (f->holds != LAND) continue;
    ahead += 1, turn += (f->at_x / (float)width - 0.5f) * 2.6f, rise += (horizon - f->at_y + (float)height * 0.12f) / (float)height * 2.2f;
  }
#define UNIT(v) fmaxf(-1, fminf(1, v))
  land_steer(UNIT(ahead), UNIT(turn), UNIT(rise));
}

void words_type(const char *text) {
  for (; *text; text++) {
    char *s = lines[row];
    const int n = (int)strlen(s);
    if (*text == '\n') { words_key("Enter", 0); continue; }
    if (*text < 32 || *text > 126 || n >= LONG - 1) continue;
    if (column > n) column = n;
    memmove(s + column + 1, s + column, (size_t)(n - column + 1));
    s[column++] = *text;
  }
  chosen = -1, changed(0.45);
}

void words_key(const char *name, int released) {
  static const char *const flies[6][3] = {{"w", "W", "ArrowUp"}, {"s", "S", "ArrowDown"}, {"a", "A", "ArrowLeft"}, {"d", "D", "ArrowRight"}, {"e", "E", " "}, {"q", "Q", "c"}};
  for (int k = 0; k < 6; k++) for (int i = 0; i < 3; i++) if (!strcmp(name, flies[k][i]) && (released || !writes)) {
    held[k] = !released;
    if (!released) flown = 1, dirty = 1;
  }
  if (released || !writes) return;
  if (!strcmp(name, "Escape")) { writes = 0, dirty = 1; return; }
  if (strlen(name) == 1) { words_type(name); return; }
  char *s = lines[row];
  int n = (int)strlen(s);
  if (!strcmp(name, "ArrowLeft")) { if (column > 0) column--; else if (row > 0) row--, column = (int)strlen(lines[row]); }
  else if (!strcmp(name, "ArrowRight")) { if (column < n) column++; else if (row < count - 1) row++, column = 0; }
  else if (!strcmp(name, "ArrowUp")) { if (row > 0) row--; }
  else if (!strcmp(name, "ArrowDown")) { if (row < count - 1) row++; }
  else if (!strcmp(name, "Home")) column = 0;
  else if (!strcmp(name, "End")) column = n;
  else if (!strcmp(name, "Backspace") || !strcmp(name, "Delete")) {
    if (name[0] == 'D') { if (column < n) column++; else if (row < count - 1) row++, column = 0; else return; }
    s = lines[row], n = (int)strlen(s);
    if (column > 0) memmove(s + column - 1, s + column, (size_t)(n - column + 1)), column--;
    else if (row > 0) {
      const int before = (int)strlen(lines[row - 1]);
      if (before + n >= LONG) return;
      strcat(lines[row - 1], s);
      memmove(lines[row], lines[row + 1], sizeof lines[0] * (size_t)(count - row - 1));
      count--, row--, column = before;
    }
    chosen = -1, changed(0.45);
  } else if (!strcmp(name, "Enter") && count < LINES) {
    memmove(lines[row + 1], lines[row], sizeof lines[0] * (size_t)(count - row));
    count++;
    memmove(lines[row + 1], lines[row + 1] + column, (size_t)(n - column + 1));
    lines[row][column] = 0, row++, column = 0;
    chosen = -1, changed(0.45);
  }
  const int length = (int)strlen(lines[row]);
  if (column > length) column = length;
  dirty = 1;
}

/* ---- the room ---- */

static void lay_out(void) {
  const int small = narrow();
  const float top = (float)px(small ? 88 : 80), h = (float)height;
  int longest = 40;
  for (int i = 0; i < count; i++) if ((int)strlen(lines[i]) > longest) longest = (int)strlen(lines[i]);
  const int rows = count > 19 ? count : 19;
  horizon = h * (small ? 0.60f : 0.63f);
  text_size = fminf((float)px(small ? 15 : 22), (horizon - top) / (float)rows / 1.12f);
  while (text_size > 8 && glyphs_of(text_size)->w * longest > width - 2 * px(small ? 10 : 30)) text_size -= 1;
  text_size = (float)(int)text_size;
  text_high = fminf(text_size * 1.32f, (horizon - top) / (float)rows);
  text_y = top, text_x = (float)px(small ? 10 : 40);
}

void words_layout(float *head) {
  land_head(head, width, height, horizon);
  const float wide = (float)(glyphs_of(text_size)->w * 46), high = text_y + (float)count * text_high;
  const float at[4] = {text_x + wide * 0.5f, high * 0.5f, wide * 0.42f, high * 0.48f};
  memcpy(head + 56, at, sizeof at);
}

void words_resize(int w, int h, float s) {
  width = w, height = h, scale = s, dirty = 1;
  free(pixels);
  pixels = calloc((size_t)w * (size_t)h, 4);
  lay_out();
}

int words_open(int w, int h, float s, const char *path) {
  FILE *file = fopen(path, "rb");
  if (!file) return 0;
  const size_t got = fread(first_text, 1, sizeof first_text - 1, file);
  fclose(file);
  first_text[got] = 0;
  set_text(first_text);
  words_resize(w, h, s);
  return pixels != NULL;
}

void words_tick(double at, double dt) {
  static int last_said = -1;
  now = at;
  steer();
  if (changed_at >= 0 && now >= changed_at) changed_at = -1, land_compile(all_text());
  land_tick(now, dt);
  static float last_filled;
  if (land_said != last_said || land_filled != last_filled) last_said = land_said, last_filled = land_filled, dirty = 1;
}

int words_paint(void) {
  if (!dirty) return 0;
  dirty = 0;
  lay_out();
  memset(pixels, 0, (size_t)width * (size_t)height * 4);
  const int small = narrow(), left = (int)text_x;
  letters(left, px(small ? 12 : 20), (float)px(small ? 21 : 26), small ? "A world made of C" : "A world made of twenty lines of C", 99, YELLOW);
  char said[200];
  uint32_t ink = WHITE;
  if (land_said == COMPILING) snprintf(said, sizeof said, "Compiling");
  else if (land_said == STANDS) snprintf(said, sizeof said, small ? "Compiled in %.1f s, %d,%03d heights in %.0f ms" : "Compiled in this tab, its land here after %.2f s; %d,%03d heights in %.0f ms", (double)land_took, LEVELS * POINTS / 1000, LEVELS * POINTS % 1000, (double)land_filled * 1000), ink = GREEN;
  else if (land_said == DRAWN_ANEW) snprintf(said, sizeof said, small ? "No compiler: %d,%03d heights in %.0f ms" : "Drawn, so no compiler is needed: %d,%03d heights in %.0f ms", LEVELS * POINTS / 1000, LEVELS * POINTS % 1000, (double)land_filled * 1000), ink = GREEN;
  else if (land_said == NOT_C) snprintf(said, sizeof said, small ? "Not C yet; the old land stays" : "The compiler doesn't take it yet; the land before stays"), ink = RED;
  else if (land_said == TORN) snprintf(said, sizeof said, small ? "Where it divides by zero, no land" : "Where it divides by zero there is no land"), ink = RED;
  else if (land_said == FELL) snprintf(said, sizeof said, small ? "It crashed or gave no answer" : "It crashed or gave no answer. The land before stays"), ink = RED;
  else snprintf(said, sizeof said, small ? "Hold a finger on the land: fly there" : "W A S D or a held button flies. Change a line, or draw a number sideways: the land becomes it.");
  letters(left, px(small ? 42 : 52), (float)px(small ? 14 : 18), said, 120, ink);
  if (small) letters(left, px(62), (float)px(12), "Draw a number sideways: the land becomes it", 99, GREY);
  const struct glyphs *g = glyphs_of(text_size);
  for (int i = 0; i < count; i++) {
    const int y = (int)(text_y + (float)i * text_high);
    int comment = -1, from, to;
    if (i == row && writes) box((int)text_x - px(4), y - px(1), g->w * 52, (int)text_high, 0x3A3F48, 150);
    for (int k = 0; lines[i][k]; k++) letters((int)text_x + k * g->w, y, text_size, lines[i] + k, 1, ink_of(lines[i], k, &comment));
    if (i == row && writes && number_at(i, column, &from, &to)) box((int)text_x + from * g->w, y + (int)text_high - px(3), (to - from) * g->w, px(2), YELLOW, 255);
    if (i == row && writes) box((int)text_x + column * g->w, y, px(2), (int)text_high - px(2), YELLOW, 255);
    if (i == error_line && land_said == NOT_C) {
      const int x = (int)text_x + ((int)strlen(lines[i]) + 1) * g->w, wide = ((int)strlen(error_words) + 1) * g->w, under = x + wide > width;
      box(under ? (int)text_x : x, under ? y + (int)text_high : y, wide, (int)text_high, 0x4A1A12, 235);
      letters((under ? (int)text_x : x) + g->w / 2, under ? y + (int)text_high : y, text_size, error_words, 160, RED);
      if (under) i++;
    }
  }
  int x = left, y = height - px(small ? 50 : 56);
  for (int i = 0; i <= READIES; i++) {
    const char *const name = i == FLY ? "Fly" : readies[i].name;
    const int on = i == FLY ? alone : chosen == i;
    const float size = (float)px(small ? 15 : 18);
    const int w = glyphs_of(size)->w * (int)strlen(name) + px(small ? 15 : 22), h = px(small ? 40 : 38);
    if (x + w > width - px(8)) x = px(10), y += h + px(6);
    box(x, y, w, h, on ? YELLOW : RAISED, on ? 255 : 235);
    letters(x + px(small ? 7 : 11), y + (h - (int)size) / 2, size, name, 99, on ? DARK : WHITE);
    areas[i] = (struct area){x, y, w, h, i};
    x += w + px(small ? 5 : 8);
  }
  return 1;
}

void words_again(void) { dirty = 1; }

const uint32_t *words_pixels(void) { return pixels; }
