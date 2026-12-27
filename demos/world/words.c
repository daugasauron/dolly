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
static int beside;                                          /* The first line that stands in a column of its own at the right; 0: none does. */
static float beside_x, beside_y, beside_high;

#include "ready.h"
static int chosen = 0, alone, drawn_once;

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

static int apart(int line) { return beside && line >= beside; }
static float line_x(int line) { return apart(line) ? beside_x : text_x; }
static float line_y(int line) { return apart(line) ? beside_y + (float)(line - beside) * beside_high : text_y + (float)line * text_high; }
static float line_high(int line) { return apart(line) ? beside_high : text_high; }

/* ---- the code ---- */

static int is_word(int c) { return isalnum(c) || c == '_'; }

static uint32_t ink_of(const char *line, int i, int *comment_from) {
  if (*comment_from < 0) {
    const char *at = strstr(line, "/*");
    *comment_from = at ? (int)(at - line) : LONG;
  }
  if (i >= *comment_from) return 0xB8C6CC;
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

static void place(const char *from) {
  static char to[LINES * LONG];
  float x, z, yaw;
  land_eye(&x, &z, &yaw);
  ready_text(from, x, z, yaw, to, sizeof to);
  set_text(to);
}

static void take(int which) {
  chosen = which, writes = 0, flown = 1;
  place(readies[which].text ? readies[which].text : first_text);
  land_height(0.05f);
  if (!which) land_home();
  else if (readies[which].over > 0) land_to(readies[which].x, readies[which].z, readies[which].yaw, readies[which].over);
  if (which == READIES - 1) land_height(0.45f);
  if (!strcmp(readies[which].name, "City")) land_height(0.11f);
  changed(0);
}

/* ---- the hands ---- */

enum { NOTHING, LAND, NUMBER, CODE };
static struct finger { int id, holds; float x, y, at_x, at_y; int line, from, to, drawn, column; unsigned ms; double value, since; } fingers[10];
static int held[6];                                         /* w s a d, up, down. */

/* A line reaches as far as the longest beside it: a press past its end writes at its end, as in any editor. */
static float block_wide(int line) {
  int most = 0;
  for (int i = 0; i < count; i++) if (apart(i) == apart(line) && (int)strlen(lines[i]) > most) most = (int)strlen(lines[i]);
  return (float)(glyphs_of(text_size)->w * (most + 3));
}

void words_pointer(int id, int phase, float x, float y, unsigned ms) {
  struct finger *f = NULL;
  for (int i = 0; i < 10; i++) if (fingers[i].holds && fingers[i].id == id) f = &fingers[i];
  if (phase == 0) {
    int flies = 0;                                          /* While one finger flies the next flies with it, whatever stands under it. */
    for (int i = 0; id && i < 10; i++) flies |= fingers[i].holds == LAND;
    for (int i = 0; !flies && i <= READIES; i++) {
      const struct area *a = &areas[i];
      if (x >= (float)a->x && x < (float)(a->x + a->w) && y >= (float)a->y && y < (float)(a->y + a->h)) {
        if (a->which == FLY) land_alone(alone = !alone), writes = 0, dirty = 1;
        else take(a->which);
        return;
      }
    }
    for (int i = 0; !f && i < 10; i++) if (!fingers[i].holds) f = &fingers[i];
    if (!f) return;
    *f = (struct finger){.id = id, .holds = LAND, .x = x, .y = y, .at_x = x, .at_y = y, .ms = ms};
    const struct glyphs *g = glyphs_of(text_size);
    int line = -1, at = 0;
    for (int i = 0; i < count; i++) if (y >= line_y(i) && y < line_y(i) + line_high(i) && x >= line_x(i) && x < line_x(i) + block_wide(i)) line = i, at = (int)((x - line_x(i)) / (float)g->w);
    /* A finger is wider than a line is high: it means the nearest number. */
    float least = 15 * scale;
    for (int i = 0; id && i < count; i++) for (int k = 0, from, to; lines[i][k]; k++) {
      if (!number_at(i, k, &from, &to) || from != k) continue;
      const float left = line_x(i) + (float)(from * g->w), high = line_y(i);
      const float away = hypotf(fmaxf(0, fmaxf(left - x, x - left - (float)((to - from) * g->w))), fmaxf(0, fmaxf(high - y, y - high - line_high(i))));
      if (away < least) least = away, line = i, at = from;
    }
    if (line < 0 || flies) { writes = 0, flown = 1, dirty = 1; return; }
    f->holds = CODE, f->line = line, writes = 1;
    /* A finger is wide: the number beside it is meant as well. */
    for (int away = 0; away < 2; away++) for (int side = -1; side <= 1; side += 2)
      if (f->holds == CODE && at + side * away >= 0 && number_at(line, at + side * away, &f->from, &f->to)) f->holds = NUMBER, f->value = atof(lines[line] + f->from);
    at = at < (int)strlen(lines[line]) ? at : (int)strlen(lines[line]);
    if (id) {                                               /* A finger's tap writes there; one that stays flies, also from a number. */
      if (f->holds == CODE) f->holds = LAND;
      f->column = at, f->since = now, writes = 0, flown = 1, dirty = 1;
      return;
    }
    row = line, column = at;
    if (f->holds == CODE) f->since = now;                   /* The mouse writes at once; held, it flies from here as well. */
    dirty = 1;
    return;
  }
  if (!f) return;
  f->at_x = x, f->at_y = y;
  if (phase == 2 && id && f->since > 0 && !f->drawn && ms - f->ms < 300 && hypotf(x - f->x, y - f->y) < 10 * scale) row = f->line, column = f->column, writes = 1, dirty = 1;
  if (phase == 2) { f->holds = NOTHING; return; }
  if (f->holds != NUMBER || (!f->drawn && fabsf(x - f->x) < 7 * scale)) return;
  f->drawn = drawn_once = 1;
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
  for (int i = 0; i < 10; i++) if (fingers[i].holds == NUMBER && !fingers[i].drawn && fingers[i].since > 0 && now - fingers[i].since > 0.35) fingers[i].holds = LAND;
  for (int i = 0; i < 10; i++) if (fingers[i].holds == CODE && fingers[i].since > 0 && now - fingers[i].since > 0.35) fingers[i].holds = LAND, writes = 0, flown = 1, dirty = 1;
  for (int k = 0; k < 6; k++) hands |= held[k];
  for (int i = 0; i < 10; i++) hands |= fingers[i].holds == LAND;
  if (hands && alone) land_alone(alone = 0), dirty = 1;
  float ahead = (float)(held[0] - held[1]), turn = (float)(held[3] - held[2]), rise = (float)(held[4] - held[5]);
  const struct finger *two[2];
  int on = 0;
  for (int i = 0; i < 10; i++) if (fingers[i].holds == LAND && on < 2 && (fingers[i].since <= 0 || now - fingers[i].since > 0.25)) two[on++] = &fingers[i];   /* On the code it may yet be a tap. */
  if (on == 2) {                                            /* Apart: nearer. Together: back. Both along: round and higher. */
    const float was = hypotf(two[0]->x - two[1]->x, two[0]->y - two[1]->y), is = hypotf(two[0]->at_x - two[1]->at_x, two[0]->at_y - two[1]->at_y);
    ahead += logf((is + 20 * scale) / (was + 20 * scale)) * 2;
    turn += (two[0]->x + two[1]->x - two[0]->at_x - two[1]->at_x) / (float)width * 2;
    rise += (two[0]->at_y + two[1]->at_y - two[0]->y - two[1]->y) / (float)height * 2;
  }
  land_aim(0, 0, 0);
  if (on == 1) {
    const struct finger *f = two[0];
    const float eyes = (float)(width > height ? height : width) * (width > height ? 0.92f : 1.05f);
    land_aim(1, (f->at_x - (float)width * 0.5f) / eyes, (horizon - f->at_y) / eyes);
    ahead += 1, turn += (f->at_x / (float)width - 0.5f) * 2.6f, rise += (fminf(horizon, (float)height * 0.63f) - f->at_y + (float)height * 0.12f) / (float)height * 2.2f;
  }
#define UNIT(v) fmaxf(-1, fminf(1, v))
  land_steer(UNIT(ahead), UNIT(turn), UNIT(rise));
}

void words_type(const char *text) {
  drawn_once = 1;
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
  drawn_once = 1;                                           /* Who writes needs no hint how to begin. */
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

/* A window dragged low, or a phone lying: the code takes the height, all else makes room. */
static int low(void) { return width >= height && height < px(700); }

/* A phone on its side. */
static int lies(void) { return low() && height < px(480); }

/* The letters' size at which WIDE of them fit beside each other and ROWS below each other in HIGH. */
static float fitting_size(int wide, int rows, float high, float most) {
  float size = fminf(most, high / (float)rows / 1.12f);
  while (size > 8 && glyphs_of(size)->w * wide > width - 2 * px(narrow() ? 10 : lies() ? 12 : 30)) size -= 1;
  return (float)(int)size;
}

static void lay_out(void) {
  enum { ROOM = 36 };                                       /* Letters a light may take, with "drag it" beside it. */
  const int small = narrow();
  const float top = (float)px(low() ? 46 : small ? 88 : 80), h = (float)height;
  int longest = 40, end = 0, law = 40;
  for (int i = 0; i < count; i++) {
    const int n = (int)strlen(lines[i]);
    if (n > longest) longest = n;
    if (!end && n > law) law = n;
    if (!end && lines[i][0] == '}') end = i + 1;
  }
  /* On a phone the land lies under the code, not behind it. */
  const float foot = low() ? h - (float)px(lies() ? 54 : 44) : h * (small ? 0.60f : 0.63f), most = (float)px(low() ? 17 : small ? 15 : 22);
  horizon = low() ? h * 0.66f : small ? h * 0.79f : foot;
  int rows = count > 19 ? count : 19;
  text_size = fitting_size(longest, rows, foot - top, most);
  beside = 0;
  if (lies() && end && end < count) {
    const int law_rows = end > 14 ? end : 14;
    const float size = fitting_size(law + ROOM, law_rows, foot - top, most);
    if (size > text_size) {
      text_size = size, rows = law_rows, beside = end;
      while (beside < count - 1 && !lines[beside][0]) beside++;
    }
  }
  text_high = fminf(text_size * (beside ? 1.5f : 1.32f), (foot - top) / (float)rows);
  text_y = top, text_x = (float)px(small || low() ? 12 : 40);
  if (beside) {
    beside_high = fminf((float)px(30), (foot - top) / (float)(count - beside));
    beside_x = (float)(width - px(12) - ROOM * glyphs_of(text_size)->w), beside_y = foot - beside_high * (float)(count - beside);
  }
}

void words_layout(float *head) {
  land_head(head, width, height, horizon);
  head[61] = text_x + (float)(glyphs_of(text_size)->w * 46), head[62] = text_y + (float)(beside ? beside : count) * text_high;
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
  if (w < h) land_go(-43.5f, 82.2f, 0.22f, 0.2f);          /* Its peak in the middle. */
  return pixels != NULL;
}

void words_tick(double at, double dt) {
  static int last_said = -1;
  now = at;
  steer();
  if (changed_at >= 0 && now >= changed_at) changed_at = -1, land_compile(all_text());
  land_tick(now, dt);
  static float last_filled;
  static int last_second;
  if ((land_said == LOADING || land_said == COMPILING) && (int)land_since() != last_second) last_second = (int)land_since(), dirty = 1;
  if (land_said != last_said || land_filled != last_filled) last_said = land_said, last_filled = land_filled, dirty = 1;
}

int words_paint(void) {
  if (!dirty) return 0;
  dirty = 0;
  lay_out();
  memset(pixels, 0, (size_t)width * (size_t)height * 4);
  const int small = narrow(), left = (int)text_x;
  letters(left, px(low() ? 7 : small ? 12 : 20), (float)px(low() ? 17 : small ? 21 : 26), small ? "A world made of C" : "A world made of twenty lines of C", 99, YELLOW);
  char said[200];
  uint32_t ink = WHITE;
  if (land_said == STANDS && land_known) snprintf(said, sizeof said, small ? "Compiled before; here in %.1f s" : "Compiled before, its land here after %.2f s; %d,%03d heights in %.0f ms", (double)land_took, LEVELS * POINTS / 1000, LEVELS * POINTS % 1000, (double)land_filled * 1000), ink = GREEN;
  else if (land_said == OPENS) snprintf(said, sizeof said, small ? "Its shaders are made for this device" : "The shaders are being made for your graphics card; then the land rises");
  else if (land_said == LOADING) snprintf(said, sizeof said, small ? "The compiler is being loaded, once: %d s" : "The compiler is being loaded into this tab, once; then it takes your change: %d s", (int)land_since());
  else if (land_said == COMPILING) snprintf(said, sizeof said, small ? "Your change is being compiled: %d s" : "Your change is being compiled in this tab: %d s", (int)land_since());
  else if (land_said == HEIGHTS) snprintf(said, sizeof said, small ? "Its heights are being made" : "Compiled; its %d,%03d heights are being made", LEVELS * POINTS / 1000, LEVELS * POINTS % 1000);
  else if (land_said == STANDS) snprintf(said, sizeof said, small ? "Compiled in %.1f s, %d,%03d heights in %.0f ms" : "Compiled in this tab, its land here after %.2f s; %d,%03d heights in %.0f ms", (double)land_took, LEVELS * POINTS / 1000, LEVELS * POINTS % 1000, (double)land_filled * 1000), ink = GREEN;
  else if (land_said == DRAWN_ANEW) snprintf(said, sizeof said, small ? "No compiler: %d,%03d heights in %.0f ms" : "Drawn, so no compiler is needed: %d,%03d heights in %.0f ms", LEVELS * POINTS / 1000, LEVELS * POINTS % 1000, (double)land_filled * 1000), ink = GREEN;
  else if (land_said == LIT) snprintf(said, sizeof said, small ? "No compiler, no new heights: only the light" : "No compiler and no new heights: only what lights and covers the land"), ink = GREEN;
  else if (land_said == NOT_C) snprintf(said, sizeof said, small ? "Not C yet; the old land stays" : "The compiler doesn't take it yet; the land before stays"), ink = RED;
  else if (land_said == TORN) snprintf(said, sizeof said, small ? "Where it divides by zero, no land" : "Where it divides by zero there is no land"), ink = RED;
  else if (land_said == FELL) snprintf(said, sizeof said, small ? "It crashed or gave no answer" : "It crashed or gave no answer. The land before stays"), ink = RED;
  else snprintf(said, sizeof said, small ? "Drag a blue number: the land becomes it" : lies() ? "Drag a blue number: the land becomes it. Hold the land: fly there. Two fingers: nearer, higher, round" : "Drag a blue number sideways, or change a line: the land becomes it. Hold the land to fly there, or W A S D.");
  letters(left, px(low() ? 28 : small ? 42 : 52), (float)px(low() ? 13 : small ? 14 : 18), said, 120, ink);
  if (small && !low()) letters(left, px(62), (float)px(12), "Hold the land: fly there. Two fingers: nearer, higher, round", 99, GREY);
  const struct glyphs *g = glyphs_of(text_size);
  /* The lights stand over the land itself, and rock in the sun is as bright as they are. */
  int widest = 0;
  for (int i = 0; i < beside; i++) if ((int)strlen(lines[i]) > widest) widest = (int)strlen(lines[i]);
  if (beside) box(0, (int)text_y - px(4), (int)text_x + g->w * widest + px(10), (int)(text_high * (float)beside), DARK, 95);
  if (beside) box((int)beside_x - px(10), (int)beside_y - px(4), width - (int)beside_x, (int)(beside_high * (float)(count - beside)) + px(8), DARK, 150);
  for (int i = 0; i < count; i++) {
    const int left = (int)line_x(i), high = apart(i) ? g->h + px(3) : (int)line_high(i), y = (int)line_y(i) + (apart(i) ? ((int)line_high(i) - high) / 2 : 0);
    int comment = -1, from, to;
    if (i == row && writes) box(left - px(4), y - px(1), g->w * 52, high, 0x3A3F48, 150);
    const char *const said_beside = apart(i) ? strstr(lines[i], "/*") : NULL;   /* There is no room for the comment. */
    const char *const hint = !drawn_once && !strncmp(lines[i], "float sun", 9) ? strstr(lines[i], "/*") : NULL;
    for (int k = 0; lines[i][k] && (!said_beside || k < said_beside - lines[i]) && (!hint || k < hint - lines[i]); k++) letters(left + k * g->w, y, text_size, lines[i] + k, 1, ink_of(lines[i], k, &comment));
    if (hint) letters(left + (int)(hint - lines[i]) * g->w, y, text_size, "< drag it >", 99, YELLOW);
    /* What a hand can grip: each number has a line under it, and at first one says how. */
    for (int k = 0; lines[i][k]; k++) if (number_at(i, k, &from, &to) && from == k) {
      box(left + from * g->w, y + high - px(3), (to - from) * g->w, px(1), 0x5FD0DC, 130);
      if (!drawn_once && !strncmp(lines[i], "float sun", 9)) {
        const int x = left + from * g->w - px(5), wide = (to - from) * g->w + px(10);
        box(x, y - px(2), wide, px(2), YELLOW, 255), box(x, y + high - px(2), wide, px(2), YELLOW, 255);
        box(x, y - px(2), px(2), high + px(2), YELLOW, 255), box(x + wide - px(2), y - px(2), px(2), high + px(2), YELLOW, 255);
      }
    }
    if (i == row && writes && number_at(i, column, &from, &to)) box(left + from * g->w, y + high - px(3), (to - from) * g->w, px(2), YELLOW, 255);
    if (i == row && writes) box(left + column * g->w, y, px(2), high - px(2), YELLOW, 255);
    if (i == error_line && land_said == NOT_C) {
      const int x = left + ((int)strlen(lines[i]) + 1) * g->w, wide = ((int)strlen(error_words) + 1) * g->w, under = x + wide > width;
      box(under ? left : x, under ? y + high : y, wide, high, 0x4A1A12, 235);
      letters((under ? left : x) + g->w / 2, under ? y + high : y, text_size, error_words, 160, RED);
      if (under) i++;
    }
  }
  const float size = (float)px(low() ? 14 : small ? 15 : 18);
  const int h = px(lies() ? 44 : low() ? 28 : small ? 44 : 38);
  int x = left, y = height - px(lies() ? 48 : low() ? 36 : small ? 52 : 56), row = left - px(small ? 5 : 8);
  for (int i = 0; i <= READIES; i++) row += glyphs_of(size)->w * (int)strlen(i == FLY ? "Fly" : readies[i].name) + px(small ? 15 : 22) + px(small ? 5 : 8);
  if (row > width - px(8)) y -= h + px(6);                  /* Two lines of buttons, both above the lower edge. */
  for (int i = 0; i <= READIES; i++) {
    const char *const name = i == FLY ? "Fly" : readies[i].name;
    const int on = i == FLY ? alone : chosen == i;
    const int w = glyphs_of(size)->w * (int)strlen(name) + px(small ? 15 : 22);
    if (x + w > width - px(8)) x = left, y += h + px(6);
    box(x, y, w, h, on ? YELLOW : RAISED, on ? 255 : 190);
    letters(x + px(small ? 7 : 11), y + (h - (int)size) / 2, size, name, 99, on ? DARK : WHITE);
    areas[i] = (struct area){x, y, w, h, i};
    x += w + px(small ? 5 : 8);
  }
  return 1;
}

void words_again(void) { dirty = 1; }

const uint32_t *words_pixels(void) { return pixels; }

/* The sky just before the sun, from the top down to the horizon, and the sea; the picture then takes over from it. */
const uint32_t *words_opening(void) {
  static const float sky[][4] = {{0, 26, 38, 70}, {0.45f, 52, 68, 104}, {0.8f, 104, 108, 128}, {1, 150, 136, 132}, {1.0001f, 92, 90, 102}, {1.25f, 40, 48, 68}, {3, 14, 20, 34}};
  words_paint();
  uint32_t *screen = malloc((size_t)width * (size_t)height * 4);
  for (int y = 0; screen && y < height; y++) {
    const float at = fminf((float)y / horizon, 2.99f);
    int k = 0;
    while (at >= sky[k + 1][0]) k++;
    const float t = (at - sky[k][0]) / (sky[k + 1][0] - sky[k][0]);
    for (int x = 0; x < width; x++) {
      const uint32_t ink = pixels[y * width + x];
      uint32_t out = 0xFF000000;
      for (int c = 0; c < 3; c++) out |= (uint32_t)((sky[k][c + 1] * (1 - t) + sky[k + 1][c + 1] * t + (float)(((x * 7 + y * 13) ^ (x * y)) & 15) / 16) * (float)(255 - (ink >> 24)) / 255 + (float)(ink >> (8 * c) & 255)) << (8 * c);
      screen[y * width + x] = out;
    }
  }
  dirty = 1;
  return screen;                                            /* Shown once, and kept: it is a picture's size. */
}
