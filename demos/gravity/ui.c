/* ui.c: the eye, the hands, and the little that is written over the picture: gravity's button, the line under the compiler, the help. */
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
const float changed_ink[3] = {1.0f, 0.62f, 0.06f};

double ui_now;

enum { YELLOW = 0xF2D45C, WHITE = 0xE4E6E6, RED = 0xF2785C, DARK = 0x0B0C0F };

static uint32_t *pixels;
static int width, height, dirty = 1;
static float scale = 1;
static struct { int x, y, w, h; } button;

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

/* A line on its plate in the middle of the page. */
static void plate(int y, float size, const char *text, uint32_t rgb) {
  const int w = text_width(size * scale, text), x = (width - w) / 2;
  box(x - px(12), y - px(7), w + px(24), px(size * 1.3f) + px(14), DARK, 200);
  letters(x, y, size, text, rgb);
}

/* The way things fall: an arrow within W by H pixels. */
static void arrow(int x, int y, int w, int h, int up, uint32_t rgb) {
  for (int j = 0; j < h; j++) {
    const int row = up ? j : h - 1 - j, head = h / 2, half = row < head ? row * w / 2 / head : w / 7;
    box(x + w / 2 - half, y + j, 2 * half + 1, 1, rgb, 255);
  }
}

/* ---- the eye ---- */

static struct { float at[3], yaw, pitch, away; } eye, to;
static float right[3], up[3], ahead[3], place[3], focal;
static int follows = 1;                   /* The whole city, turning slowly about it, until a hand takes the eye. */
static float steps_back;                  /* Seconds in which no hand takes it: gravity was turned, and the eye goes to where it sees the city answer. */
static int moved, taken;                  /* A hand has moved the eye; the page's cursor is ours. */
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
  static float first_far, first_up;
  float at[3];
  const float far = city_middle(at);
  if (!first_far) first_far = far, first_up = at[1];
  to.at[0] = at[0], to.at[1] = at[1] + 0.5f - 0.2f * fmaxf(0, at[1] - first_up), to.at[2] = at[2];
  to.away = (narrow() ? 66 : 50) * fmaxf(1, fminf(2.2f, far / first_far));
}

/* From here on the eye is where it is, and goes where it looks. */
static void take(void) {
  if (follows) {
    memcpy(eye.at, place, sizeof place);
    eye.away = 0, to = eye, follows = 0;
  }
  if (!moved) moved = dirty = 1;
}

static void look(float dx, float dy) {
  if (steps_back > 0) return;
  take();
  to.yaw -= dx * 0.0036f, to.pitch = fmaxf(-1.5f, fminf(1.5f, to.pitch + dy * 0.0036f));
}

/* Along WAY, but not into a brick. */
static void go(const float *way, float far) {
  float d[3];
  for (int k = 0; k < 3; k++) d[k] = far < 0 ? -way[k] : way[k];
  far = fabsf(far);
  far = fminf(far, fmaxf(0, gravity_meets(to.at, d) - 1.6f));
  for (int k = 0; k < 3; k++) to.at[k] += d[k] * far;
  to.at[0] = fmaxf(-160, fminf(160, to.at[0])), to.at[1] = fmaxf(0.8f, fminf(120, to.at[1])), to.at[2] = fmaxf(-160, fminf(160, to.at[2]));
}

/* So much nearer to what is ahead: each step is a part of the way, so that it is quick from afar and slow before the letters. */
static void nearer(float steps) {
  take();
  go(ahead, steps * fmaxf(0.4f, fminf(8, gravity_meets(to.at, ahead) * 0.14f)));
}

static void move_eye(float dt) {
  const float want[2] = {(float)(keys.right - keys.left), (float)(keys.on - keys.back)};
  for (int k = 0; k < 2; k++) speed[k] += (want[k] * 15 - speed[k]) * (1 - expf(-dt * 9));
  steps_back -= dt;
  if (steps_back <= 0 && (want[0] || want[1])) take();
  if (!follows && fabsf(speed[0]) + fabsf(speed[1]) > 0.02f) go(right, speed[0] * dt), go(ahead, speed[1] * dt);
  if (follows) follow(), to.yaw += 0.035f * dt, to.pitch = 0.24f;
  const float part = 1 - expf(-dt * (!follows ? 16 : gravity_is_up() ? 4 : steps_back > 0 ? 3 : 1.6f));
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

/* ---- the hands ---- */

static struct { int id; float x, y; } hands[2];
static int hand_count, on_button;
static float went;

static int within(float x, float y) {
  return x >= (float)button.x && y >= (float)button.y && x < (float)(button.x + button.w) && y < (float)(button.y + button.h);
}

static void press(void) {
  turn_gravity();
  follows = 1, steps_back = 1.8f;
}

/* PHASE 0 down, 1 moved, 2 up. Returns 1 where the city was clicked: its cursor is then to be taken. */
int ui_pointer(int id, int phase, float x, float y) {
  int i = 0;
  while (i < hand_count && hands[i].id != id) i++;
  if (phase == 0) {
    if (taken) { press(); return 0; }
    if (i == 2) return 0;
    if (!hand_count) went = 0, on_button = within(x, y);
    if (i == hand_count) hand_count++;
    hands[i].id = id, hands[i].x = x, hands[i].y = y;
    return 0;
  }
  if (i == hand_count) return 0;
  if (phase == 2) {
    hands[i] = hands[--hand_count];
    if (hand_count || went > 6 * scale) return 0;
    if (on_button && within(x, y)) press();
    return !on_button;
  }
  const float dx = x - hands[i].x, dy = y - hands[i].y;
  went += fabsf(dx) + fabsf(dy);
  if (went > 6 * scale && !on_button) {
    if (hand_count == 2) {                /* Two fingers: apart is nearer, together along. */
      const int o = 1 - i;
      const float before = hypotf(hands[i].x - hands[o].x, hands[i].y - hands[o].y), now = hypotf(x - hands[o].x, y - hands[o].y);
      nearer((now - before) / scale * 0.05f);
      go(right, -dx / scale * 0.03f), go(up, dy / scale * 0.03f);
    } else look(dx / scale, dy / scale);
  }
  hands[i].x = x, hands[i].y = y;
  return 0;
}

/* The cursor is ours, or the page's again; its moves meanwhile. */
void ui_taken(int is) { taken = is, dirty = 1; if (is) take(); }
void ui_moved(float dx, float dy) { if (taken) look(dx, dy); }

void ui_scroll(float lines) { nearer(-lines); }

void ui_key(const char *key, int down) {
  static const struct { const char *name; int *held; } all[] = {{"w", &keys.on}, {"ArrowUp", &keys.on}, {"s", &keys.back}, {"ArrowDown", &keys.back},
    {"a", &keys.left}, {"ArrowLeft", &keys.left}, {"d", &keys.right}, {"ArrowRight", &keys.right}};
  char low[16];
  snprintf(low, sizeof low, "%s", key);
  if (!low[1] && low[0] >= 'A' && low[0] <= 'Z') low[0] = (char)(low[0] + 32);
  for (size_t i = 0; i < sizeof all / sizeof *all; i++) if (!strcmp(low, all[i].name)) *all[i].held = down;
}

/* The page has lost the keys: none is held. */
void ui_let_go(void) { memset(&keys, 0, sizeof keys); }

/* ---- what is written ---- */

static void paint(void) {
  memset(pixels, 0, (size_t)width * (size_t)height * 4);
  const int is_up = gravity_is_up(), pad = px(narrow() ? 22 : 28);
  const float size = 20;
  const char *name = taken ? "Click: gravity" : "Gravity";
  button.h = px(56), button.w = text_width(size * scale, name) + px(72);
  button.x = (width - button.w) / 2, button.y = height - pad - button.h;
  box(button.x, button.y, button.w, button.h, YELLOW, state == COMPILES ? 150 : 255);
  letters(button.x + px(20), button.y + (button.h - px(size * 1.2f)) / 2, size, name, DARK);
  arrow(button.x + button.w - px(42), button.y + px(15), px(24), px(26), is_up, DARK);
  char line[240];
  const int by = button.y - px(48);
  if (state == COMPILES || (state == STANDS && wave >= 0 && wave < 2.5f)) {
    if (state == COMPILES) snprintf(line, sizeof line, "%s  compiling, %.1f s", gravity_line(), ui_now - compile_began);
    else snprintf(line, sizeof line, "%s  compiled in %.1f s", gravity_line(), compiled_in);
    plate(by, narrow() ? 11 : 16, line, YELLOW);
  } else if (state == FAILED) plate(by, narrow() ? 11 : 16, failed, RED);
  else if (!moved) plate(by, narrow() ? 13 : 16, narrow() ? "One finger looks, two fingers move" : "Click to look around, W A S D to move, wheel to come nearer", WHITE);
}

/* ---- each picture ---- */

int ui_open(int w, int h, float s) {
  free(pixels);
  width = w, height = h, scale = s;
  pixels = calloc((size_t)w * (size_t)h, 4);
  dirty = 1;
  if (!eye.away && follows) {             /* From the line that will change out to the whole city. */
    float at[3], out[3];
    gravity_place(at, out);
    memcpy(eye.at, at, sizeof at);
    eye.yaw = to.yaw = atan2f(out[0], out[2]), eye.pitch = 0.05f, eye.away = 6;
    to.yaw += 0.45f;
  }
  return pixels != NULL;
}

/* A moment on; HEAD gets the eye's words. Returns 1 where the words over the picture are new. */
int ui_frame(float dt, float *head) {
  static int said = -1;
  static double said_at;
  if (state != said || ((state == COMPILES || (wave > 0 && wave < 3)) && ui_now - said_at > 0.1)) said = state, said_at = ui_now, dirty = 1;
  const int new_words = dirty;
  if (dirty) dirty = 0, paint();
  move_eye(dt);
  for (int k = 0; k < 3; k++) head[k] = place[k], head[4 + k] = right[k], head[8 + k] = up[k], head[12 + k] = ahead[k];
  head[3] = head[7] = 0, head[11] = focal, head[15] = wave;
  return new_words;
}

const uint32_t *ui_pixels(void) { return pixels; }

/* The inks by kind and the changed line's, 27 numbers. */
void ui_inks(float *out) {
  memcpy(out, inks, sizeof inks);
  memcpy(out + 24, changed_ink, sizeof changed_ink);
}

int ui_moving(void) { return awake > 0 || state == REWINDS || state == COMPILES; }

/* The words are asked for again: the picture has new buffers. */
void ui_again(void) { dirty = 1; }
