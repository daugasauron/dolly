/* ui.c: what stands over the picture, the hands, and the eye. */
#include "ui.h"
#include "gravity.h"

#include <ctype.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int text_open(void);
int text_width(float size, const char *text);
void text_coverage(uint8_t *coverage, uint32_t width, uint32_t height, int x, int y, float size, const char *text);

/* Linear light, as the walls shine. */
const float inks[8][3] = {{0.62f, 0.60f, 0.54f}, {0.13f, 0.20f, 0.24f}, {1.00f, 0.46f, 0.07f}, {0.12f, 0.75f, 0.85f},
  {0.40f, 0.70f, 0.18f}, {0.62f, 0.26f, 0.60f}, {0.95f, 0.72f, 0.22f}, {0.55f, 0.66f, 0.92f}};
const float changed_ink[3] = {1.0f, 0.62f, 0.06f};

double ui_now;

enum { SPELL = 1, BALL, AS_IT_WAS, COMPILE, HALVE, DOUBLE, NEGATE, ZERO, CLOSE, HERE, PANEL };
enum { YELLOW = 0xF2D45C, WHITE = 0xE4E6E6, GREY = 0x8C9298, RED = 0xF2785C, DARK = 0x0B0C0F, RAISED = 0x23262C, GREEN = 0x9AD070 };

/* What one press changes; NEEDS: nothing moves by it until a ball comes. */
static struct { const char *name, *file, *from, *to; int needs; } spells[] = {
  {"Gravity up", "types.c", "def.gravity.y = -10.0f;", "def.gravity.y = 4.0f;", 0},
  {"No friction", "types.c", "surfaceMaterial.friction = 0.6f;", "surfaceMaterial.friction = 0.0f;", 1},
  {"Rubber", "types.c", "surfaceMaterial.friction = 0.6f;", "surfaceMaterial.friction = 0.6f; surfaceMaterial.restitution = 0.95f;", 1},
  {"A slope", "types.c", "def.gravity.x = 0.0f;", "def.gravity.x = 7.0f;", 0},
  {"Soft stone", "types.c", "def.contactHertz = 30.0f;", "def.contactHertz = 0.4f;", 0},
  {"A planet", "solver.c", "// Gravity scale will be zero for kinematic bodies", "gravity = b3MulSV( 0.5f, b3Sub( (b3Vec3){ 0, 34, 0 }, sim->center ) );", 0},
  {"A wild pointer", "solver.c", "b3BodyState* state = states + simIndex;", "b3BodyState* state = states + 1000000000 * simIndex;", 0},
};
enum { SPELLS = sizeof spells / sizeof *spells };

static uint32_t *pixels;
static int width, height, dirty = 1;
static float scale = 1;
static struct area { int x, y, w, h, action, arg; } areas[80];
static int area_count;
static int panel_x, panel_y, panel_w, panel_h;

static int open_file = -1, caret_line, caret, scroll_line, scroll_column, shown_lines, shown_columns;
static int touched, began_to_look = 0;
static int needs_ball;
static double compile_at;                  /* When what was changed by a button is compiled. */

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

/* So many letters of TEXT at most; returns where it ends. */
static int letters(int x, int y, float size, const char *text, int most, uint32_t rgb, int right) {
  const struct glyphs *g = glyphs_of(size * scale);
  for (; *text && most-- > 0; text++, x += g->w) {
    const int c = (unsigned char)*text - 32;
    if (c <= 0 || c > 95 || x + g->w > right) continue;
    const uint8_t *from = g->bits + c * g->w * g->h;
    for (int j = 0; j < g->h; j++) {
      if (y + j < 0 || y + j >= height) continue;
      for (int i = 0; i < g->w; i++) if (from[j * g->w + i] && x + i >= 0 && x + i < width) over(&pixels[(y + j) * width + x + i], rgb, from[j * g->w + i]);
    }
  }
  return x;
}

static int px(float css) { return (int)(css * scale + 0.5f); }
static int narrow(void) { return (float)width / scale < 700; }
/* A phone, upright or on its side. */
static int phone(void) { return narrow() || (float)height / scale < 480; }

static void area(int x, int y, int w, int h, int action, int arg) {
  if (area_count < 80) areas[area_count++] = (struct area){x, y, w, h, action, arg};
}

static int button(int x, int y, const char *name, int action, int arg, int lit) {
  const float size = narrow() ? 15 : 16;
  const int w = glyphs_of(size * scale)->w * (int)strlen(name) + px(22), h = px(phone() ? 44 : 34);
  box(x, y, w, h, lit ? YELLOW : RAISED, lit ? 255 : 235);
  letters(x + px(11), y + (h - px(size)) / 2, size, name, 99, lit ? DARK : WHITE, width);
  area(x, y, w, h, action, arg);
  return w;
}

/* Words over several lines of at most W pixels; returns the y after the last. */
static int words(int x, int y, int w, float size, const char *text, uint32_t rgb) {
  const int most = w / glyphs_of(size * scale)->w;
  while (*text) {
    int n = (int)strlen(text);
    if (n > most) { n = most; while (n > 1 && text[n] != ' ') n--; }
    letters(x, y, size, text, n, rgb, width);
    y += px(size * 1.35f);
    text += n;
    while (*text == ' ') text++;
  }
  return y;
}

static uint32_t shown_ink(int kind) {
  static const uint32_t all[8] = {0xD8D9D4, 0x74858E, 0xF29A4A, 0x5FD0DC, 0xA8D070, 0xCF8CCB, 0xF2D45C, 0xB4C4F2};
  return all[kind];
}

/* ---- what is said ---- */

static int spell_on(int i) {
  const int f = file_named(spells[i].file);
  return f >= 0 && spells[i].to[0] && find_line(f, spells[i].to) >= 0;
}

static int number_at(int *from, int *to) {
  if (open_file < 0) return 0;
  const char *l = files[open_file].lines[caret_line];
  const int n = (int)strlen(l);
  int a = caret < n ? caret : n;
#define IN(I) ((I) >= 0 && (I) < n && (isalnum((unsigned char)l[I]) || l[I] == '.'))
  if (!IN(a)) a--;
  if (!IN(a)) return 0;
  int b = a;
  while (IN(a - 1)) a--;
  while (IN(b)) b++;
#undef IN
  if (!isdigit((unsigned char)l[a]) || (l[a] == '0' && (l[a + 1] == 'x' || l[a + 1] == 'X'))) return 0;
  if (a > 0 && l[a - 1] == '-') a--;
  *from = a, *to = b;
  return 1;
}

static double sheet_at;                   /* When the phone's panel began to rise. */

static void paint_editor(void) {
  const struct file *f = &files[open_file];
  const float size = narrow() ? 13 : 15;
  const struct glyphs *g = glyphs_of(size * scale);
  const int row_h = px(size * 1.36f), x = panel_x, w = panel_w;
  box(x, panel_y, w, panel_h, DARK, 238);
  box(x, panel_y, w, px(2), YELLOW, 255);
  area(x, panel_y, w, panel_h, PANEL, 0);
  char title[160];
  snprintf(title, sizeof title, "%s  line %d of %d", f->name, caret_line + 1, f->count);
  letters(x + px(14), panel_y + px(12), 16, title, 99, YELLOW, x + w - px(40));
  letters(x + w - px(28), panel_y + px(8), 22, "x", 1, GREY, width);
  area(x + w - px(48), panel_y, px(48), px(44), CLOSE, 0);
  int foot = panel_y + panel_h - px(phone() ? 60 : 52);
  const int said = log_count && (state == COMPILES || state == FAILED || state == CRASHED) ? (state == COMPILES ? 1 : (narrow() ? 4 : 7)) : 0;
  int top = panel_y + px(42);
  if (narrow()) {                         /* The one line that matters, large. */
    const char *l = f->lines[caret_line];
    while (*l == ' ' || *l == '\t') l++;
    const float large = glyphs_of(21 * scale)->w * (int)strlen(l) + px(28) <= w ? 21 : 15;
    box(x, top, w, px(44), 0x2A2C33, 255);
    letters(x + px(14), top + px(large > 15 ? 9 : 12), large, l, 200, YELLOW, x + w - px(8));
    top += px(50);
  }
  int log_top = foot - (said ? px(16) * said + px(10) : 0);
  const int gutter = g->w * 5 + px(8);
  shown_lines = (log_top - top) / row_h;
  shown_columns = (w - gutter - px(10)) / g->w;
  if (caret_line < scroll_line) scroll_line = caret_line;
  if (caret_line >= scroll_line + shown_lines) scroll_line = caret_line - shown_lines + 1;
  if (scroll_line > f->count - 1) scroll_line = f->count - 1;
  if (scroll_line < 0) scroll_line = 0;
  if (caret < scroll_column) scroll_column = caret > 4 ? caret - 4 : 0;
  if (caret >= scroll_column + shown_columns - 2) scroll_column = caret - shown_columns + 6;
  int comment = 0;
  static uint8_t kinds[1024];
  for (int i = 0; i < scroll_line; i++) kinds_of(f->lines[i], kinds, 0, &comment);
  static int shown_error = -1;            /* It comes into sight by itself, once. */
  if (state == FAILED && open_file == error_file) {
    if (shown_error != error_line && (error_line < scroll_line || error_line >= scroll_line + shown_lines - 1)) scroll_line = error_line > 4 ? error_line - 4 : 0;
    shown_error = error_line;
  } else shown_error = -1;
  int number_from = -1, number_to = -1;
  const int has_number = number_at(&number_from, &number_to);
  for (int r = 0; r < shown_lines && scroll_line + r < f->count; r++) {
    const int line = scroll_line + r, y = top + r * row_h;
    const char *l = f->lines[line];
    const int n = (int)strlen(l);
    memset(kinds, 0, sizeof kinds);
    kinds_of(l, kinds, 1024, &comment);
    const int changed = f->first_lines && (line >= f->first_count || strcmp(l, f->first_lines[line]));
    if (line == caret_line) box(x, y, w, row_h, 0x2A2C33, 255);
    if (changed) box(x, y, px(3), row_h, YELLOW, 255);
    char number[12];
    snprintf(number, sizeof number, "%5d", line + 1);
    letters(x, y + px(size * 0.15f), size, number, 5, line == caret_line ? YELLOW : 0x565C62, x + gutter);
    if (line == caret_line && has_number && number_from >= scroll_column) box(x + gutter + (number_from - scroll_column) * g->w, y, (number_to - number_from) * g->w, row_h, 0x5A4A14, 255);
    for (int c = scroll_column; c < n && c < scroll_column + shown_columns; ) {
      int e = c;
      while (e < n && e < scroll_column + shown_columns && kinds[e] == kinds[c]) e++;
      letters(x + gutter + (c - scroll_column) * g->w, y + px(size * 0.15f), size, l + c, e - c, shown_ink(kinds[c]), width);
      c = e;
    }
    if (state == FAILED && open_file == error_file && line == error_line) {   /* The compiler's words, at the line. */
      const int shown = n - scroll_column > 0 ? n - scroll_column : 0, at = x + gutter + (shown + 2) * g->w, w_words = ((int)strlen(error_words) + 2) * g->w;
      const int under = at + w_words > x + w;
      box(x, y, px(3), row_h, RED, 255);
      box(under ? x + gutter : at, under ? y + row_h : y, under ? w - gutter : w_words, row_h, 0x4A1A12, 255);
      letters((under ? x + gutter : at) + g->w, y + (under ? row_h : 0) + px(size * 0.15f), size, error_words, 200, RED, x + w - px(4));
      if (under) r++;
    }
    if (line == caret_line) box(x + gutter + (caret - scroll_column) * g->w - 1, y, px(2), row_h, YELLOW, 255);
    area(x, y, w, row_h, HERE, line);
  }
  if (said) {
    box(x, log_top, w, foot - log_top, 0x15171B, 255);
    for (int i = 0; i < said && i < log_count; i++) {
      const char *l = log_lines[state == FAILED ? i : log_count - (said < log_count ? said : log_count) + i];
      letters(x + px(12), log_top + px(6) + i * px(16), 13, l, 200, strstr(l, "error") || strstr(l, "crash") ? RED : GREY, x + w - px(8));
    }
  }
  int at = x + px(10);
  const int by = foot + px(8);
  if (state == COMPILES) at += button(at, by, "compiling", PANEL, 0, 0) + px(8);
  else at += button(at, by, phone() ? "Compile" : "Compile  Ctrl+S", COMPILE, 0, f->unsaved) + px(8);
  if (has_number) {
    at += button(at, by, narrow() ? "/2" : "half", HALVE, 0, 0) + px(6);
    at += button(at, by, narrow() ? "x2" : "double", DOUBLE, 0, 0) + px(6);
    at += button(at, by, narrow() ? "+-" : "minus", NEGATE, 0, 0) + px(6);
    at += button(at, by, "0", ZERO, 0, 0) + px(6);
  }
}

static void status_line(char *out, size_t room) {
  int lines = 0;
  const char *name = compiled_now(&lines);
  if (state == COMPILES && name) snprintf(out, room, "Compiling %s, %d lines, %.1f s", name, lines, ui_now - compile_began);
  else if (state == COMPILES) snprintf(out, room, "Compiling, %.1f s", ui_now - compile_began);
  else if (state == FAILED) snprintf(out, room, "It does not compile; the engine before still runs. The compiler's words stand under the text.");
  else if (state == CRASHED) snprintf(out, room, "%s Nothing moves without it. Mend the line, or press As it was.", crash);
  else if (state == REWINDS) snprintf(out, room, "Back the way it came");
  else if (awake) snprintf(out, room, "%d of %d bricks move, %.1f ms a step", awake < gravity_bricks() ? awake : gravity_bricks(), gravity_bricks(), (double)step_ms);
  else snprintf(out, room, "%d bricks stand still", gravity_bricks());
}

static void paint(void) {
  memset(pixels, 0, (size_t)width * (size_t)height * 4);
  area_count = 0;
  const int small = narrow(), pad = px(small ? 14 : 24);
  char line[260];
  status_line(line, sizeof line);
  panel_w = open_file < 0 ? 0 : (small ? width : px((float)width / scale * 0.40f > 640 ? 640 : (float)width / scale * 0.40f));
  panel_h = open_file < 0 ? 0 : (small ? (int)((float)height * 0.50f) : height);
  static int was_open;
  if (open_file >= 0 && !was_open) sheet_at = ui_now;
  was_open = open_file >= 0;
  const float rest = small ? 1 - fminf(1, (float)(ui_now - sheet_at) / 0.28f) : 0;
  panel_x = width - panel_w, panel_y = height - (int)((float)panel_h * (1 - rest * rest * rest));
  const int room = (small ? width : width - panel_w) - 2 * pad;
  /* The title on its plate. */
  const uint32_t tone = state == CRASHED || state == FAILED ? RED : (state == COMPILES ? YELLOW : WHITE);
  int y = pad, plate = small ? width : (room + pad < px(860) ? room + pad : px(860));
  static int plate_h, plate_w;
  char tests[260] = "";
  const int known = tests_passed + tests_failed, tests_ink = tests_failed ? RED : GREEN;
  if (known && !tests_run && !tests_failed) snprintf(tests, sizeof tests, "%s%d tests pass", narrow() ? "Green: its own tests. All " : "All its ", known);
  else if (known && !tests_run) snprintf(tests, sizeof tests, "%s%d of %d tests pass, %s fail%s", narrow() ? "Green and red: its own tests. " : "", tests_passed, known, tests_red, tests_failed == 1 ? "s" : "");
  else if (known) snprintf(tests, sizeof tests, "Its own tests run: %d pass%s%s", tests_passed, tests_failed ? ", not " : "", tests_red);
  box(0, 0, plate_w, plate_h, DARK, 200);
  const float size = small ? 14 : 15;
  if (touched) {                          /* Who has begun knows what it is: one line. */
    y = pad / 2;
    if (small) y = words(pad, y, width - 2 * pad, size, *tests && state != COMPILES && state != CRASHED && state != FAILED ? tests : line, *tests && state != COMPILES && state != CRASHED && state != FAILED ? tests_ink : tone);
    else {
      const int each = glyphs_of(size * scale)->w, first = each * (int)strlen(line) + px(30);
      if (first + each * (int)strlen(tests) < room) {
        words(pad, y, room, size, line, tone);
        plate = pad + first + each * (int)strlen(tests) + pad;
        y = words(pad + first, y, room - first, size, *tests ? tests : " ", tests_ink);
      } else {
        y = words(pad, y, plate - 2 * pad, size, line, tone);
        y = words(pad, y + px(4), plate - 2 * pad, size, tests, tests_ink);
      }
    }
  } else {
    y = words(pad, y, plate - 2 * pad, small ? 19 : 24, small ? "A city of its engine's source" : "This city is the source of the engine that holds it up", YELLOW);
    y = words(pad, y + px(4), plate - 2 * pad, size, small ? "Each brick is 48 lines of Box3D, lit while they run. Change one: it is compiled here, and the city answers." :
      "Each brick is 48 lines of Box3D, lit while they run. Change one: it is compiled here, in this tab, and the city answers.", WHITE);
    y = words(pad, y + px(4), plate - 2 * pad, size, line, tone);
    y = words(pad, y + px(4), plate - 2 * pad, 13, phone() ? "Tap a brick: its code. Drag turns, two fingers go near." :
      "Click a brick: its code.  Space: a ball where you point.  Drag turns, the wheel goes near, W A S D goes along.", GREY);
  }
  if (plate_h != y + px(8) || plate_w != plate) { plate_h = y + px(8), plate_w = plate; paint(); return; }
  /* What can be changed with one press. */
  const int row = px(phone() ? 50 : 42), end = small ? width - pad : width - panel_w - pad;
  int rows = 1, x = pad;
  const char *names[SPELLS + 2];
  for (int i = 0; i < SPELLS; i++) names[i] = spells[i].name;
  names[SPELLS] = "Throw a ball", names[SPELLS + 1] = "As it was";
  const int each = glyphs_of((small ? 15 : 16) * scale)->w;
  for (int i = 0; i < SPELLS + 2; i++) {
    const int w = each * (int)strlen(names[i]) + px(22) + px(8);
    if (x + w > end + px(8)) x = pad, rows++;
    x += w;
  }
  if (!(small && open_file >= 0)) {
    int by = height - pad - rows * row + px(8);
    x = pad;
    for (int i = 0; i < SPELLS + 2; i++) {
      const int w = each * (int)strlen(names[i]) + px(22) + px(8);
      if (x + w > end + px(8)) x = pad, by += row;
      x += button(x, by, names[i], i < SPELLS ? SPELL : (i == SPELLS ? BALL : AS_IT_WAS), i, i < SPELLS ? spell_on(i) : (i > SPELLS && state == CRASHED)) + px(8);
    }
  }
  if (open_file >= 0) paint_editor();
  if (small && open_file >= 0) {                            /* On a phone, over the text: what a thumb needs with it. */
    x = pad;
    x += button(x, panel_y - px(50), "Throw a ball", BALL, 0, 0) + px(8);
    button(x, panel_y - px(50), "As it was", AS_IT_WAS, 0, state == CRASHED);
  }
}

/* ---- the eye ---- */

static struct { float at[3], yaw, pitch, away; } eye, to;
static float right[3], up[3], ahead[3], place[3], focal, aside, above;
static float aside_to, above_to;
static float turn_speed = 0.05f;

static void frame_of(void) {
  const float cp = cosf(eye.pitch), sp = sinf(eye.pitch), cy = cosf(eye.yaw), sy = sinf(eye.yaw);
  ahead[0] = -sy * cp, ahead[1] = -sp, ahead[2] = -cy * cp;
  right[0] = cy, right[1] = 0, right[2] = -sy;
  up[0] = -sy * sp, up[1] = cp, up[2] = -cy * sp;
  for (int k = 0; k < 3; k++) place[k] = eye.at[k] - ahead[k] * eye.away;
  if (place[1] < 0.25f) place[1] = 0.25f;
  focal = (float)(width > height ? height : width) * (width > height ? 1.25f : 1.15f);
}

/* The whole city, and with it wherever it goes, until the eye is moved by hand. */
static int follows;
static float first_far, first_up;

static void follow(void) {
  float at[3];
  const float far = city_middle(at);
  if (!first_far) first_far = far, first_up = at[1];
  to.at[0] = at[0], to.at[1] = at[1] + 0.5f - 0.85f * fminf(5, fmaxf(0, at[1] - first_up)), to.at[2] = at[2];
  to.away = (narrow() ? 54 : 50) * fmaxf(1, fminf(4, far / first_far));
}

static int read_brick, read_side;
static int reads;                         /* The eye is before a brick to read it. */

static void home(void) {
  follows = 1, reads = 0;
  to.pitch = 0.24f;
}

/* The eye before a brick's side so that its lines can be read. */
static void go_to(int brick, int side) {
  float at[3], out[3];
  follows = 0, reads = 1, read_brick = brick, read_side = side;
  brick_place(brick, side, at, out);
  memcpy(to.at, at, sizeof at);
  const float yaw = atan2f(out[0], out[2]), pitch = asinf(fmaxf(-1, fminf(1, out[1])));
  float turn = yaw - eye.yaw;
  while (turn > 3.14159265f) turn -= 6.2831853f;
  while (turn < -3.14159265f) turn += 6.2831853f;
  to.yaw = eye.yaw + turn;
  to.pitch = pitch < 0.02f ? 0.02f : (pitch > 1.45f ? 1.45f : pitch);
  to.away = narrow() ? 3.4f : 5.2f;
  turn_speed = 0;
}

static void move_eye(float dt) {
  const float part = 1 - expf(-dt * (began_to_look ? 5.0f : 1.6f));
  if (follows) follow();
  if (reads) {                            /* Along with the brick, where it flies. */
    float out[3];
    brick_place(read_brick, read_side, to.at, out);
  }
  if (turn_speed > 0) to.yaw += turn_speed * dt;
  const float along = follows && began_to_look ? 1 - expf(-dt * (state == REWINDS ? 25.0f : 9.0f)) : part;
  for (int k = 0; k < 3; k++) eye.at[k] += (to.at[k] - eye.at[k]) * along;
  eye.yaw += (to.yaw - eye.yaw) * part;
  eye.pitch += (to.pitch - eye.pitch) * part;
  eye.away *= powf(to.away / eye.away, state == REWINDS ? along : part);
  aside_to = open_file >= 0 && !narrow() ? (float)-panel_w / 2 : 0;
  above_to = open_file >= 0 && narrow() ? (float)panel_h / 2 - (float)px(30) : (narrow() ? (float)px(34) : 0);
  aside += (aside_to - aside) * part, above += (above_to - above) * part;
  frame_of();
}

void ui_hears(const float *at, float *pan, float *far) {
  float d[3], n = 0;
  for (int k = 0; k < 3; k++) d[k] = at[k] - place[k], n += d[k] * d[k];
  *far = sqrtf(n);
  *pan = *far > 0.1f ? (d[0] * right[0] + d[1] * right[1] + d[2] * right[2]) / *far : 0;
}

/* What stands between the eye and a brick it reads isn't seen. */
static float clear_of(void) { return reads ? fminf(eye.away, narrow() ? 3.4f : 5.2f) - 0.7f : 0; }

static void ray(float x, float y, float *d) {
  const float a = x - (float)width / 2 - aside, b = (float)height / 2 - y - above;
  float n = 0;
  for (int k = 0; k < 3; k++) d[k] = ahead[k] * focal + right[k] * a + up[k] * b, n += d[k] * d[k];
  n = 1 / sqrtf(n);
  for (int k = 0; k < 3; k++) d[k] *= n;
}

/* The brick a ray from the eye meets first, and where: its side (0 front, 1 back, 2 another) and its line there. */
int gravity_pick(const float *o, const float *d, int *side, int *row);

/* ---- the hands ---- */

static float last_x, last_y, went, down_x, down_y;
static struct { int id; float x, y; } hands[3];
static int hand_count;
static int on_panel, holds_right;

static void open_at(int which, int line) {
  open_file = which;
  caret_line = line < files[which].count ? line : files[which].count - 1;
  if (caret_line < 0) caret_line = 0;
  const char *l = files[which].lines[caret_line];
  caret = 0;
  while (l[caret] == ' ') caret++;
  scroll_line = caret_line - 8, scroll_column = 0;
  focus_brick = brick_of_line(which, caret_line), focus_line = caret_line;
  dirty = 1;
}

static void face_line(void) {
  focus_brick = brick_of_line(open_file, caret_line);
  focus_line = caret_line;
  go_to(focus_brick, caret_line % LINES >= ROWS);
}

static void close_file(void) {
  open_file = -1;
  focus_brick = -1;
  dirty = 1;
  home();
}

static void throw_at(float x, float y) {
  float d[3], from[3], speed[3];
  ray(x, y, d);
  for (int k = 0; k < 3; k++) from[k] = place[k] + d[k] * 3 - up[k] * 0.8f, speed[k] = d[k] * 55;
  if (from[1] < 1.2f) from[1] = 1.2f;
  speed[1] += 3;
  throw_ball(from, speed, 1.1f);
}

static void cast(int i) {
  if (!spells[i].to[0]) return;
  const int f = file_named(spells[i].file);
  if (f < 0) return;
  const int on = spell_on(i);
  needs_ball = !on && spells[i].needs;
  /* One of them at a time: the others' lines go back first. */
  for (int k = 0; k < SPELLS; k++) if (spell_on(k)) {
    const int g = file_named(spells[k].file), line = find_line(g, spells[k].to);
    char out[400];
    const char *l = files[g].lines[line], *at = strstr(l, spells[k].to);
    snprintf(out, sizeof out, "%.*s%s%s", (int)(at - l), l, spells[k].from, at + strlen(spells[k].to));
    set_line(g, line, out);
  }
  if (!on) {
    const int line = find_line(f, spells[i].from);
    if (line >= 0) {
      char out[400];
      const char *l = files[f].lines[line], *at = strstr(l, spells[i].from);
      snprintf(out, sizeof out, "%.*s%s%s", (int)(at - l), l, spells[i].to, at + strlen(spells[i].from));
      set_line(f, line, out);
      if (!narrow()) { open_at(f, line); home(); }
    }
  }
  compile();
  dirty = 1;
}

static void change_number(int how) {
  int from, to_at;
  if (!number_at(&from, &to_at)) return;
  const char *l = files[open_file].lines[caret_line];
  char number[64], out[1100];
  snprintf(number, sizeof number, "%.*s", to_at - from, l + from);
  const int is_float = strchr(number, '.') != NULL, suffix = is_float && strchr(number, 'f') != NULL;
  double v = strtod(number, NULL);
  if (how == HALVE) v /= 2;
  else if (how == DOUBLE) v = v == 0 ? 1 : v * 2;
  else if (how == NEGATE) v = v == 0 ? -1 : -v;
  else v = 0;
  if (is_float) {
    snprintf(number, sizeof number, "%.4g", v);
    if (!strpbrk(number, ".e")) strcat(number, ".0");
    if (suffix) strcat(number, "f");
  } else snprintf(number, sizeof number, "%lld", (long long)v);
  snprintf(out, sizeof out, "%.*s%s%s", from, l, number, l + to_at);
  set_line(open_file, caret_line, out);
  caret = from + (int)strlen(number);
  compile_at = ui_now + 0.7;
  dirty = 1;
}

static void act(int action, int arg, float x) {
  if (action == SPELL) cast(arg);
  else if (action == BALL) throw_at((float)width / 2 + aside, (float)height * (narrow() ? 0.42f : 0.5f) - above);
  else if (action == AS_IT_WAS) { if (restore_all()) compile(); rewind_city(); close_file(); }
  else if (action == COMPILE) compile();
  else if (action == CLOSE) close_file();
  else if (action >= HALVE && action <= ZERO) change_number(action);
  else if (action == HERE) {
    const struct glyphs *g = glyphs_of((narrow() ? 13 : 15) * scale);
    caret_line = arg;
    caret = scroll_column + (int)((x - (float)(panel_x + g->w * 5 + px(8))) / (float)g->w + 0.5f);
    const int n = (int)strlen(files[open_file].lines[arg]);
    if (caret > n) caret = n;
    if (caret < 0) caret = 0;
    face_line();
  }
  dirty = 1;
}

static const struct area *area_at(float x, float y) {
  for (int i = area_count; i-- > 0; ) if (x >= (float)areas[i].x && y >= (float)areas[i].y && x < (float)(areas[i].x + areas[i].w) && y < (float)(areas[i].y + areas[i].h)) return &areas[i];
  return NULL;
}

/* PHASE 0 down, 1 moved, 2 up. */
void ui_pointer(int id, int phase, float x, float y, int is_right) {
  const float slop = 6 * scale;
  int i = 0;
  while (i < hand_count && hands[i].id != id) i++;
  if (phase == 0) {
    began_to_look = touched = 1;
    turn_speed = 0;
    if (i == hand_count && hand_count < 2) hands[hand_count].id = id, hands[hand_count].x = x, hands[hand_count++].y = y;
    if (hand_count == 1) went = 0, down_x = x, down_y = y, on_panel = area_at(x, y) != NULL, holds_right = is_right;
  } else if (phase == 2) {
    if (i == hand_count) return;
    hands[i] = hands[--hand_count];
    if (hand_count || went > slop) return;
    const struct area *a = area_at(x, y);
    if (a) { act(a->action, a->arg, x); return; }
    if (on_panel) return;
    if (holds_right) { throw_at(x, y); return; }
    float d[3];
    int side, row;
    ray(x, y, d);
    float from[3];
    for (int k = 0; k < 3; k++) from[k] = place[k] + d[k] * clear_of();
    const int brick = gravity_pick(from, d, &side, &row), which = file_of_brick(brick);
    if (which >= 0) {
      open_at(which, (brick - files[which].brick) * LINES + (side == 1 ? ROWS : 0) + (side < 2 ? row : 0));
      go_to(brick, side == 1);
    } else if (open_file >= 0) close_file();
  } else {
    if (i < hand_count) {
      const float dx = x - hands[i].x, dy = y - hands[i].y;
      went += fabsf(dx) + fabsf(dy);
      if (went > slop) {
        if (hand_count == 2) {
          const int o = 1 - i;
          const float a = hypotf(hands[i].x - hands[o].x, hands[i].y - hands[o].y), b = hypotf(x - hands[o].x, y - hands[o].y);
          follows = 0;
          to.away = fmaxf(2, fminf(220, to.away * (a + 20) / (b + 20)));
          const float each = eye.away / focal * 0.5f;
          /* Near a brick what stands before it stays unseen, as with the wheel: the eye would be inside of it. */
          if (to.away > 12) reads = 0;
          for (int k = 0; k < 3 && !reads; k += 2) to.at[k] -= right[k] * dx * each - up[k] * dy * each;
        } else if (on_panel && open_file >= 0 && down_y >= (float)panel_y && down_x >= (float)panel_x) {
          static float rest;
          rest -= dy / ((narrow() ? 13 : 15) * scale * 1.36f);
          const int n = (int)rest;
          rest -= (float)n;
          if (n) {
            caret_line += n;
            scroll_line += n;
            const int last = files[open_file].count - 1;
            caret_line = caret_line < 0 ? 0 : (caret_line > last ? last : caret_line);
            const int size = (int)strlen(files[open_file].lines[caret_line]);
            if (caret > size) caret = size;
            face_line();
            dirty = 1;
          }
        } else if (!on_panel) {
          to.yaw -= dx * 0.005f / scale;
          to.pitch = fmaxf(0.02f, fminf(1.5f, to.pitch + dy * 0.004f / scale));
        }
      }
      hands[i].x = x, hands[i].y = y;
    }
    last_x = x, last_y = y;
  }
}

void ui_scroll(float lines) {
  began_to_look = 1;
  turn_speed = 0;
  if (open_file >= 0 && last_x >= (float)panel_x && last_y >= (float)panel_y) {
    const int last = files[open_file].count - 1, n = (int)(lines * 3 + (lines > 0 ? 0.5f : -0.5f));
    caret_line += n, scroll_line += n;
    caret_line = caret_line < 0 ? 0 : (caret_line > last ? last : caret_line);
    const int size = (int)strlen(files[open_file].lines[caret_line]);
    if (caret > size) caret = size;
    dirty = 1;
    return;
  }
  follows = 0;
  to.away = fmaxf(2, fminf(220, to.away * expf(lines * 0.16f)));
}

void ui_text(const char *typed) {
  if (open_file < 0) return;
  for (; *typed; typed++) {
    if ((unsigned char)*typed < 32 || (unsigned char)*typed > 126) continue;
    const char *l = files[open_file].lines[caret_line];
    if (strlen(l) > 900) return;
    char out[1024];
    snprintf(out, sizeof out, "%.*s%c%s", caret, l, *typed, l + caret);
    set_line(open_file, caret_line, out);
    caret++;
  }
  dirty = 1;
}

static void go_along(float dx, float dz) {
  const float far = fmaxf(eye.away * 0.05f, 0.6f);
  follows = 0;
  reads = 0;
  to.at[0] += (right[0] * dx - sinf(eye.yaw) * dz) * far;
  to.at[2] += (right[2] * dx - cosf(eye.yaw) * dz) * far;
  turn_speed = 0;
  began_to_look = 1;
}

int ui_key(const char *key, int control) {
  touched = 1;
#define IS(K) !strcmp(key, K)
  if (control) {
    if (IS("s") || IS("Enter")) { compile(); dirty = 1; }
    return 1;
  }
  if (IS("Escape")) { if (open_file >= 0) close_file(); else { home(); began_to_look = 1; } return 1; }
  if (open_file < 0) {
    if (IS(" ")) throw_at(last_x > 0 ? last_x : (float)width / 2, last_x > 0 ? last_y : (float)height / 2);
    else if (IS("w") || IS("ArrowUp")) go_along(0, 1);
    else if (IS("s") || IS("ArrowDown")) go_along(0, -1);
    else if (IS("a") || IS("ArrowLeft")) go_along(-1, 0);
    else if (IS("d") || IS("ArrowRight")) go_along(1, 0);
    else if (IS("PageUp")) follows = 0, to.away = fmaxf(2, to.away * 0.7f);
    else if (IS("PageDown")) follows = 0, to.away = fminf(220, to.away * 1.4f);
    else if (IS("Home")) home();
    return 1;
  }
  struct file *f = &files[open_file];
  const char *l = f->lines[caret_line];
  const int n = (int)strlen(l), before = caret_line;
  if (IS("ArrowUp") && caret_line > 0) caret_line--;
  else if (IS("ArrowDown") && caret_line < f->count - 1) caret_line++;
  else if (IS("PageUp")) caret_line = caret_line > shown_lines ? caret_line - shown_lines : 0;
  else if (IS("PageDown")) caret_line = caret_line + shown_lines < f->count ? caret_line + shown_lines : f->count - 1;
  else if (IS("ArrowLeft")) { if (caret > 0) caret--; else if (caret_line > 0) caret_line--, caret = 9999; }
  else if (IS("ArrowRight")) { if (caret < n) caret++; else if (caret_line < f->count - 1) caret_line++, caret = 0; }
  else if (IS("Home")) caret = 0;
  else if (IS("End")) caret = n;
  else if (IS("Tab")) ui_text("    ");
  else if (IS("Backspace")) {
    if (caret > 0) {
      char out[1100];
      snprintf(out, sizeof out, "%.*s%s", caret - 1, l, l + caret);
      set_line(open_file, caret_line, out);
      caret--;
    } else if (caret_line > 0) {
      char out[2100];
      const int size = (int)strlen(f->lines[caret_line - 1]);
      snprintf(out, sizeof out, "%s%s", f->lines[caret_line - 1], l);
      remove_line(open_file, caret_line);
      caret_line--;
      set_line(open_file, caret_line, out);
      caret = size;
    }
  } else if (IS("Delete")) {
    char out[2100];
    if (caret < n) { snprintf(out, sizeof out, "%.*s%s", caret, l, l + caret + 1); set_line(open_file, caret_line, out); }
    else if (caret_line < f->count - 1) {
      snprintf(out, sizeof out, "%s%s", l, f->lines[caret_line + 1]);
      remove_line(open_file, caret_line + 1);
      set_line(open_file, caret_line, out);
    }
  } else if (IS("Enter")) {
    char out[1100], indent[200];
    int k = 0;
    while (l[k] == ' ' && k < 199 && k < caret) indent[k] = ' ', k++;
    indent[k] = 0;
    snprintf(out, sizeof out, "%s%s", indent, l + caret);
    insert_line(open_file, caret_line + 1, out);
    snprintf(out, sizeof out, "%.*s", caret, f->lines[caret_line]);
    set_line(open_file, caret_line, out);
    caret_line++, caret = k;
  }
  const int size = (int)strlen(f->lines[caret_line]);
  if (caret > size) caret = size;
  if (caret_line / ROWS != before / ROWS) face_line();
  dirty = 1;
  return 1;
#undef IS
}

/* ---- each picture ---- */

int ui_open(int w, int h, float s) {
  free(pixels);
  width = w, height = h, scale = s;
  pixels = calloc((size_t)w * (size_t)h, 4);
  dirty = 1;
  if (!began_to_look && !eye.away) {
    /* Out of the lines that are changed first. */
    const int f = file_named("types.c"), line = f < 0 ? 0 : find_line(f, "def.gravity.y");
    if (f >= 0 && line >= 0) {
      go_to(brick_of_line(f, line), line % LINES >= ROWS);
      eye = to;
      eye.away = 2.6f;
    }
    home();
    to.yaw = 0.55f;
    turn_speed = 0.035f;
  } else if (open_file < 0) home();
  return pixels != NULL;
}

/* A moment on; HEAD gets the eye's words. Returns 1 where the words over the picture are new. */
int ui_frame(float dt, float *head) {
  static int said_state = -1, said_awake;
  static int said_tests;
  static double said_at;
  if (compile_at && ui_now >= compile_at) compile_at = 0, compile();
  if (state != said_state || (ui_now - said_at > 0.25 && (awake != said_awake || state == COMPILES || log_count))) {
    if (state != said_state || awake != said_awake || state == COMPILES) dirty = 1;
    said_state = state, said_awake = awake, said_at = ui_now;
  }
  /* Nobody has touched it: one ball, so that it is seen that this can fall. */
  static int shown_once;
  if (!touched && !shown_once && ui_now > 6.5) shown_once = 1, act(BALL, 0, 0);
  if (needs_ball && wave > 0.8f) needs_ball = 0, act(BALL, 0, 0);
  static int said_log;
  if (said_log != log_count) said_log = log_count, dirty = 1;
  if (said_tests != tests_passed * 100 + tests_failed + tests_run * 10000) said_tests = tests_passed * 100 + tests_failed + tests_run * 10000, dirty = 1;
  if (narrow() && open_file >= 0 && ui_now - sheet_at < 0.35) dirty = 1;
  const int new_words = dirty;
  if (dirty) paint(), dirty = 0;
  move_eye(dt);
  for (int k = 0; k < 3; k++) head[k] = place[k], head[4 + k] = right[k], head[8 + k] = up[k], head[12 + k] = ahead[k];
  head[3] = aside, head[7] = above, head[11] = focal, head[15] = wave;
  return new_words;
}

float ui_clear(void) { return clear_of(); }

const uint32_t *ui_pixels(void) { return pixels; }

/* The inks by kind and the changed lines', 27 numbers. */
void ui_inks(float *out) {
  memcpy(out, inks, sizeof inks);
  memcpy(out + 24, changed_ink, sizeof changed_ink);
}

/* The open line's row on its brick. */
int ui_focus_row(void) { return focus_line % LINES; }
int ui_state(void) { return state; }
int ui_moving(void) { return awake > 0 || state == REWINDS || state == COMPILES || tests_run; }

/* The words are asked for again: the picture has new buffers. */
void ui_again(void) { dirty = 1; }
