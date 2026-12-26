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

enum { WHITE = 0xE4E6E6, DARK = 0x0B0C0F };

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

/* A line on its plate in the middle of the page. */
static void plate(int y, float size, const char *text, uint32_t rgb) {
  const int w = text_width(size * scale, text), x = (width - w) / 2;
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

/* ---- the hands ---- */

enum { NOTHING, AIMS, LOOKS };
static struct { int id; float x, y; } hands[2];
static int hand_count, does;
static float went, said = 1;              /* How much is seen of the words: they go with the first shot. */
static double since;

/* The longer it is held, the larger the ball. */
static float radius(void) { return 0.35f + 0.55f * fminf(1.8f, fmaxf(0, (float)(ui_now - since) - 0.15f)); }

/* From where a ball starts, and which way it goes to be where the hand points. */
static void aim(float *from, float *way) {
  float n = 0;
  for (int k = 0; k < 3; k++) way[k] = ahead[k] * focal + right[k] * (hands[0].x - (float)width / 2) + up[k] * ((float)height / 2 - hands[0].y), n += way[k] * way[k];
  for (int k = 0; k < 3; k++) way[k] /= sqrtf(n);
  const float far = fminf(14, gravity_meets(place, way) * 0.5f);
  for (int k = 0; k < 3; k++) from[k] = place[k] + way[k] * far;
}

/* ID 0 the mouse, else a finger; BUTTON 0 shoots, 2 looks; PHASE 0 down, 1 moved, 2 up. */
void ui_pointer(int id, int button, int phase, float x, float y) {
  int i = 0;
  while (i < hand_count && hands[i].id != id) i++;
  if (phase == 0) {
    if (i < hand_count || i == 2) return;
    hands[hand_count].id = id, hands[hand_count].x = x, hands[hand_count++].y = y;
    does = hand_count == 2 || button == 2 ? LOOKS : button == 0 ? AIMS : NOTHING;
    went = 0, since = ui_now;
    take();
    return;
  }
  if (i == hand_count) return;
  const float dx = x - hands[i].x, dy = y - hands[i].y;
  if (phase == 1) {
    went += fabsf(dx) + fabsf(dy);
    if (id && went > 8 * scale) does = LOOKS;   /* A finger that is dragged. */
    if (hand_count == 2) {                /* Two fingers: apart is nearer, together along. */
      const int o = 1 - i;
      const float before = hypotf(hands[i].x - hands[o].x, hands[i].y - hands[o].y), now = hypotf(x - hands[o].x, y - hands[o].y);
      nearer((now - before) / scale * 0.05f);
      go(right, -dx / scale * 0.03f), go(up, dy / scale * 0.03f);
    } else if (does == LOOKS) look(dx / scale, dy / scale);
    hands[i].x = x, hands[i].y = y;
    return;
  }
  if (does == AIMS) {
    float from[3], way[3];
    aim(from, way);
    gravity_shoot(from, way, radius());
    if (said == 1) said = 0.999f;
  }
  hands[i] = hands[--hand_count];
  does = hand_count ? LOOKS : NOTHING;
}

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
  const char *line = state == FAILED ? "The engine ended." : narrow() && scale >= 2 ? "Tap to shoot, drag to look" : "Click to shoot, right button to look";
  plate(height - px(64), 16, line, WHITE);
}

/* ---- each picture ---- */

int ui_open(int w, int h, float s) {
  free(pixels);
  width = w, height = h, scale = s;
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
  if (said < 1) said = fmaxf(0, said - dt * 1.5f);
  const int new_words = dirty;
  if (dirty) dirty = 0, paint();
  move_eye(dt);
  float from[3], way[3];
  const int holds = does == AIMS && ui_now - since > 0.15;
  aim(from, way);
  gravity_hold(from, holds ? radius() : 0);
  for (int k = 0; k < 3; k++) head[k] = place[k], head[4 + k] = right[k], head[8 + k] = up[k], head[12 + k] = ahead[k];
  head[3] = head[7] = 0, head[11] = focal, head[15] = said;
  return new_words;
}

const uint32_t *ui_pixels(void) { return pixels; }

/* The inks by kind, 24 numbers. */
void ui_inks(float *out) { memcpy(out, inks, sizeof inks); }

int ui_moving(void) { return gravity_moves() || (said > 0 && said < 1); }

/* The words are asked for again: the picture has new buffers. */
void ui_again(void) { dirty = 1; }
