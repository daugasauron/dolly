/* ui.c: the eye, the hands, and the one line written over the picture. */
#include "ui.h"
#include "gravity.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int text_width(float size, const char *text);
void text_coverage(uint8_t *coverage, uint32_t width, uint32_t height, int x, int y, float size, const char *text);

/* Linear light, as the walls shine. */
const float inks[8][3] = {{0.62f, 0.60f, 0.54f}, {0.13f, 0.20f, 0.24f}, {1.00f, 0.46f, 0.07f}, {0.12f, 0.75f, 0.85f},
  {0.40f, 0.70f, 0.18f}, {0.62f, 0.26f, 0.60f}, {0.95f, 0.72f, 0.22f}, {0.55f, 0.66f, 0.92f}};

double ui_now;

enum { WHITE = 0xE4E6E6, DARK = 0x0B0C0F, YELLOW = 0xF2D45C, GREY = 0x565C62 };

static uint32_t *pixels;
static int width, height, dirty = 1;
static float scale = 1;

/* ---- letters ---- */

static int px(float css) { return (int)(css * scale + 0.5f); }
static int narrow(void) { return (float)width / scale < 700; }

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

static void letters(int x, int y, float size, const char *text, uint32_t rgb) {
  const int w = text_width(size * scale, text), h = px(size * 1.3f);
  uint8_t *cover = calloc((size_t)w, (size_t)h);
  if (!cover) return;
  text_coverage(cover, (uint32_t)w, (uint32_t)h, 0, 0, size * scale, text);
  for (int j = 0; j < h; j++) for (int i = 0; i < w; i++)
    if (cover[j * w + i] && x + i >= 0 && x + i < width && y + j >= 0 && y + j < height) over(&pixels[(y + j) * width + x + i], rgb, cover[j * w + i]);
  free(cover);
}

/* A line on its plate in the middle of the first ROOM pixels of the page. */
static void plate(int room, int y, float size, const char *text, uint32_t rgb) {
  const int w = text_width(size * scale, text), x = (room - w) / 2;
  box(x - px(12), y - px(7), w + px(24), px(size * 1.3f) + px(14), DARK, 200);
  letters(x, y, size, text, rgb);
}

/* ---- the eye ---- */

static struct { float at[3], yaw, pitch, away; } eye, to;
static float right[3], up[3], ahead[3], place[3], focal;
static int follows = 1;                   /* The whole city, turning slowly about it, until a hand takes the eye. */
static struct { int left, right, on, back; } keys;
static float speed[2];

static void frame_of(void) {
  const float cp = cosf(eye.pitch), sp = sinf(eye.pitch), cy = cosf(eye.yaw), sy = sinf(eye.yaw);
  ahead[0] = -sy * cp, ahead[1] = -sp, ahead[2] = -cy * cp;
  right[0] = cy, right[1] = 0, right[2] = -sy;
  up[0] = -sy * sp, up[1] = cp, up[2] = -cy * sp;
  for (int k = 0; k < 3; k++) place[k] = eye.at[k] - ahead[k] * eye.away;
  if (place[1] < 0.6f) place[1] = 0.6f;
  focal = (float)(width > height ? height : width) * (width > height ? 1.25f : 1.15f);
}

static void follow(void) {
  city_middle(to.at);
  to.at[1] += 0.5f, to.away = narrow() ? 62 : 44;
}

/* From here on the hand has the eye: it turns about the place it looked at, the city's middle, until it is moved from there. */
static void take(void) {
  if (follows) to = eye, follows = 0;
}

static void look(float dx, float dy) {
  take();
  const float lowest = to.away > 1 ? asinf(fmaxf(-1, fminf(1, (0.6f - to.at[1]) / to.away))) : -1.5f;
  to.yaw -= dx * 0.0036f, to.pitch = fmaxf(lowest, fminf(1.5f, to.pitch + dy * 0.0036f));
}

/* How far something is from the eye along WAY. */
static float free_along(const float *way) {
  float from[3];
  for (int k = 0; k < 3; k++) from[k] = to.at[k] - ahead[k] * to.away;
  return gravity_meets(from, way);
}

/* Along WAY, but not into a brick. */
static void go(const float *way, float far) {
  float d[3];
  for (int k = 0; k < 3; k++) d[k] = far < 0 ? -way[k] : way[k];
  far = fminf(fabsf(far), fmaxf(0, free_along(d) - 1.6f));
  for (int k = 0; k < 3; k++) to.at[k] += d[k] * far;
  to.at[0] = fmaxf(-160, fminf(160, to.at[0])), to.at[1] = fmaxf(0.8f, fminf(120, to.at[1])), to.at[2] = fmaxf(-160, fminf(160, to.at[2]));
}

/* Toward the place it turns about, and past it; or back. */
static void approach(float far) {
  if (far > 0) far = fminf(far, fmaxf(0, free_along(ahead) - 1.6f));
  const float part = fmaxf(fminf(far, to.away), to.away - 120);
  to.away -= part;
  if (far > part && far > 0) go(ahead, far - part);
}

/* So much nearer to what is ahead: each step is a part of the way, so that it is quick from afar and slow before the letters. */
static void nearer(float steps) {
  take();
  approach(steps * fmaxf(0.4f, fminf(8, free_along(ahead) * 0.14f)));
}

static void move_eye(float dt) {
  const float want[2] = {(float)(keys.right - keys.left), (float)(keys.on - keys.back)};
  for (int k = 0; k < 2; k++) speed[k] += (want[k] * 15 - speed[k]) * (1 - expf(-dt * 9));
  if (want[0] || want[1]) take();
  if (!follows && fabsf(speed[0]) + fabsf(speed[1]) > 0.02f) go(right, speed[0] * dt), approach(speed[1] * dt);
  if (follows) follow(), to.yaw += 0.035f * dt, to.pitch = 0.24f;
  const float part = 1 - expf(-dt * (follows ? 1.6f : 16));
  for (int k = 0; k < 3; k++) eye.at[k] += (to.at[k] - eye.at[k]) * part;
  eye.yaw += (to.yaw - eye.yaw) * part, eye.pitch += (to.pitch - eye.pitch) * part, eye.away += (to.away - eye.away) * part;
  frame_of();
}

void ui_hears(const float *at, float *pan, float *far) {
  float d[3], n = 0;
  for (int k = 0; k < 3; k++) d[k] = at[k] - place[k], n += d[k] * d[k];
  *far = sqrtf(n);
  *pan = *far > 0.1f ? (d[0] * right[0] + d[1] * right[1] + d[2] * right[2]) / *far : 0;
}

/* ---- the code ---- */

static int open_file = -1, open_line;     /* The file that is read, and the line that was pressed. */
static float top_row, to_row;             /* Its first line on the page, and where it scrolls to. */
static int used;                          /* A ball was shot: the words about it go. */
static float said = 1;                    /* How much is seen of what is written. */
static struct { int x, y, w, h; } panel;

static int row_height(void) { return px(narrow() ? 17 : 19); }
static int panel_rows(void) { return (panel.h - px(44)) / row_height(); }

static void lay_panel(void) {
  if (narrow()) panel.x = 0, panel.w = width, panel.h = height * 45 / 100, panel.y = height - panel.h;
  else panel.w = (int)fminf((float)width * 0.46f, (float)px(820)), panel.x = width - panel.w, panel.y = 0, panel.h = height;
}

static int on_panel(float x, float y) { return open_file >= 0 && x >= (float)panel.x && x < (float)(panel.x + panel.w) && y >= (float)panel.y; }

static void scroll_code(float rows) {
  int count;
  gravity_name(open_file, &count);
  to_row = fmaxf(0, fminf((float)(count - panel_rows() / 2), to_row + rows));
}

static void open_code(int which, int line) {
  const int other = which != open_file;
  open_file = which, open_line = line;
  to_row = (float)line - (float)panel_rows() * 0.4f;
  scroll_code(0);
  if (other) top_row = to_row;
  said = 1, dirty = 1;
}

static void close_code(void) {
  open_file = -1;
  if (used) said = 0.999f;                /* It goes as it was written. */
  else dirty = 1;
}

/* ---- the hands ---- */

enum { NOTHING, PRESSES, AIMS, LOOKS, SCROLLS };
static struct { int id; float x, y; } hands[2];
static int hand_count, does, space;
static float went, points[2];             /* Where the mouse or the last finger is. */
static double since;

static int aims(void) { return space || does == AIMS; }

/* The longer it is held, the larger the ball. */
static float radius(void) { return 0.35f + 0.55f * fminf(1.8f, fmaxf(0, (float)(ui_now - since) - 0.15f)); }

/* The way from the eye through the place that is pointed at. */
static void along(float *way) {
  float n = 0;
  for (int k = 0; k < 3; k++) way[k] = ahead[k] * focal + right[k] * (points[0] - (float)width / 2) + up[k] * ((float)height / 2 - points[1]), n += way[k] * way[k];
  for (int k = 0; k < 3; k++) way[k] /= sqrtf(n);
}

/* From where a ball starts, and which way it goes to be where the hand points. */
static void aim(float *from, float *way) {
  along(way);
  const float far = fminf(14, gravity_meets(place, way) * 0.5f);
  for (int k = 0; k < 3; k++) from[k] = place[k] + way[k] * far;
}

static void shoot(void) {
  float from[3], way[3];
  aim(from, way);
  gravity_shoot(from, way, radius());
  if (used) return;
  used = 1;
  if (open_file < 0) said = 0.999f;
  else dirty = 1;
}

/* A press: the code of the wall there, or of the line in the street; the sky closes it, and so does its x. */
static void press(void) {
  if (on_panel(points[0], points[1])) {
    if (points[0] >= (float)(panel.x + panel.w - px(48)) && points[1] < (float)(panel.y + px(44))) close_code();
    return;
  }
  float way[3];
  int line, which;
  along(way);
  if ((which = gravity_line_at(place, way, &line)) >= 0) open_code(which, line);
  else if (open_file >= 0) close_code();
}

/* ID 0 the mouse, else a finger; BUTTON 0 reads, 2 looks; PHASE 0 down, 1 moved, 2 up. A finger held where it is shoots. */
void ui_pointer(int id, int button, int phase, float x, float y) {
  int i = 0;
  while (i < hand_count && hands[i].id != id) i++;
  if (phase == 0) {
    if (i < hand_count || i == 2) return;
    hands[hand_count].id = id, hands[hand_count].x = x, hands[hand_count++].y = y;
    points[0] = x, points[1] = y;
    does = hand_count == 2 || button == 2 ? LOOKS : button == 0 ? PRESSES : NOTHING;
    went = 0;
    if (!space) since = ui_now + 0.25;
    take();
    return;
  }
  if (id == 0 || i == 0) points[0] = x, points[1] = y;
  if (i == hand_count) return;
  const float dx = x - hands[i].x, dy = y - hands[i].y;
  if (phase == 1) {
    went += fabsf(dx) + fabsf(dy);
    if (went > 8 * scale && does == PRESSES) does = on_panel(hands[i].x, hands[i].y) ? SCROLLS : id ? LOOKS : NOTHING;
    if (hand_count == 2) {                /* Two fingers: apart is nearer, together along. */
      const int o = 1 - i;
      const float before = hypotf(hands[i].x - hands[o].x, hands[i].y - hands[o].y), now = hypotf(x - hands[o].x, y - hands[o].y);
      nearer((now - before) / scale * 0.05f);
      go(right, -dx / scale * 0.03f), go(up, dy / scale * 0.03f);
    } else if (does == LOOKS) look(dx / scale, dy / scale);
    else if (does == SCROLLS) scroll_code(-dy / (float)row_height()), top_row = to_row, dirty = 1;
    hands[i].x = x, hands[i].y = y;
    return;
  }
  if (does == PRESSES) press();
  if (does == AIMS) shoot();
  hands[i] = hands[--hand_count];
  does = hand_count ? LOOKS : NOTHING;
}

void ui_scroll(float lines) {
  if (on_panel(points[0], points[1])) scroll_code(lines * 3);
  else nearer(-lines);
}

void ui_key(const char *key, int down) {
  static const struct { const char *name; int *held; } all[] = {{"w", &keys.on}, {"ArrowUp", &keys.on}, {"s", &keys.back}, {"ArrowDown", &keys.back},
    {"a", &keys.left}, {"ArrowLeft", &keys.left}, {"d", &keys.right}, {"ArrowRight", &keys.right}};
  if (!strcmp(key, " ")) {
    if (down && !space) since = ui_now;
    if (!down && space) shoot();
    space = down;
    return;
  }
  if (!strcmp(key, "Escape") && down && open_file >= 0) close_code();
  char low[16];
  snprintf(low, sizeof low, "%s", key);
  if (!low[1] && low[0] >= 'A' && low[0] <= 'Z') low[0] = (char)(low[0] + 32);
  for (size_t i = 0; i < sizeof all / sizeof *all; i++) if (!strcmp(low, all[i].name)) *all[i].held = down;
}

/* The page has lost the keys: none is held. */
void ui_let_go(void) { memset(&keys, 0, sizeof keys), space = 0; }

/* ---- what is written ---- */

static uint32_t shown_ink(int kind) {
  static const uint32_t all[8] = {0xD8D9D4, 0x74858E, 0xF29A4A, 0x5FD0DC, 0xA8D070, 0xCF8CCB, YELLOW, 0xB4C4F2};
  return all[kind];
}

/* Letters of one size, each drawn once. */
static struct { float size, wide; int w, h; uint8_t *cover; } type;

static void set_type(float size) {
  if (type.size == size * scale) return;
  type.size = size * scale;
  type.wide = (float)text_width(type.size, "MMMMMMMMMMMMMMMMMMMM") / 20, type.w = (int)type.wide + 2, type.h = px(size * 1.3f);
  free(type.cover);
  type.cover = calloc((size_t)(type.w * type.h), 95);
  for (int c = 0; c < 95 && type.cover; c++)
    text_coverage(type.cover + c * type.w * type.h, (uint32_t)type.w, (uint32_t)type.h, 0, 0, type.size, (char[]){(char)(32 + c), 0});
}

/* A letter at X, Y, but none of it above TOP. */
static void letter(int x, int y, int top, int c, uint32_t rgb) {
  if (c <= 32 || c > 126 || !type.cover) return;
  const uint8_t *cover = type.cover + (c - 32) * type.w * type.h;
  for (int j = y < top ? top - y : 0; j < type.h && y + j < height; j++) for (int i = 0; i < type.w && x + i < width; i++)
    if (cover[j * type.w + i]) over(&pixels[(y + j) * width + x + i], rgb, cover[j * type.w + i]);
}

static void paint_code(void) {
  int count, comment = 0;
  const char *name = gravity_name(open_file, &count);
  const int x = panel.x, top = panel.y + px(44), row_h = row_height(), first = (int)top_row;
  box(x, panel.y, panel.w, panel.h, DARK, 236);
  char title[160];
  snprintf(title, sizeof title, "%s  line %d of %d", name, open_line + 1, count);
  letters(x + px(16), panel.y + px(12), 16, title, YELLOW);
  letters(x + panel.w - px(30), panel.y + px(8), 22, "x", WHITE);
  set_type(narrow() ? 12.5f : 14);
  const int gutter = (int)(type.wide * 5) + px(14), most = (int)((float)(panel.w - gutter - px(6)) / type.wide);
  static uint8_t kinds[1024];
  for (int i = 0; i < first; i++) gravity_line(open_file, i, kinds, 0, &comment);
  for (int i = first; i < count; i++) {
    const int y = top + (int)(((float)i - top_row) * (float)row_h);
    if (y >= height) break;
    memset(kinds, 0, sizeof kinds);
    const char *text = gravity_line(open_file, i, kinds, sizeof kinds, &comment);
    const int from = y < top ? top : y;
    if (i == open_line) box(x, from, panel.w, y + row_h - from, 0x3A3B40, 255), box(x, from, px(3), y + row_h - from, YELLOW, 255);
    char number[12];
    snprintf(number, sizeof number, "%5d", i + 1);
    for (int c = 0; number[c]; c++) letter(x + px(6) + (int)((float)c * type.wide), y, top, number[c], i == open_line ? YELLOW : GREY);
    for (int c = 0; text[c] && c < most; c++) letter(x + gutter + (int)((float)c * type.wide), y, top, text[c], shown_ink(kinds[c]));
  }
}

static void paint(void) {
  memset(pixels, 0, (size_t)width * (size_t)height * 4);
  const int is_phone = narrow() && scale >= 2, open = open_file >= 0;
  if (open) paint_code();
  if (state != FAILED && (used || (open && narrow()))) return;
  const char *line = state == FAILED ? "The engine ended." : is_phone ? "Tap a wall to read it, hold to shoot, drag to look" : "Click a wall to read it, Space to shoot, right button to look";
  plate(open && !narrow() ? panel.x : width, (open && narrow() ? panel.y : height) - px(64), narrow() || open ? 14 : 16, line, WHITE);
}

/* ---- each picture ---- */

int ui_open(int w, int h, float s) {
  free(pixels);
  width = w, height = h, scale = s;
  lay_panel();
  pixels = calloc((size_t)w * (size_t)h, 4);
  dirty = 1;
  if (!eye.away && follows) {             /* From one brick out to the whole city. */
    gravity_place(eye.at);
    eye.pitch = 0.05f, eye.away = 6, to.yaw = 0.45f;
  }
  return pixels != NULL;
}

/* A moment on; HEAD gets the eye's words. Returns 1 where the words over the picture are new. */
int ui_frame(float dt, float *head) {
  if (state == FAILED && said < 1) said = 1, dirty = 1;
  if (said < 1) said = fmaxf(0, said - dt * (open_file < 0 && used ? 4 : 1.5f));
  if (does == PRESSES && hands[0].id && went <= 8 * scale && ui_now >= since && !on_panel(points[0], points[1])) does = AIMS;
  if (open_file >= 0 && top_row != to_row) {
    top_row += (to_row - top_row) * (1 - expf(-dt * 18)), dirty = 1;
    if (fabsf(to_row - top_row) < 0.02f) top_row = to_row;
  }
  const int new_words = dirty;
  if (dirty) dirty = 0, paint();
  move_eye(dt);
  float from[3], way[3];
  const int holds = aims() && ui_now - since > 0.15;
  aim(from, way);
  gravity_hold(from, holds ? radius() : 0);
  for (int k = 0; k < 3; k++) head[k] = place[k], head[4 + k] = right[k], head[8 + k] = up[k], head[12 + k] = ahead[k];
  head[3] = head[7] = 0, head[11] = focal, head[15] = said;
  return new_words;
}

const uint32_t *ui_pixels(void) { return pixels; }

/* The inks by kind, 24 numbers. */
void ui_inks(float *out) { memcpy(out, inks, sizeof inks); }

int ui_moving(void) { return gravity_moves() || aims() || does == PRESSES || (said > 0 && said < 1); }

/* The words are asked for again: the picture has new buffers. */
void ui_again(void) { dirty = 1; }
