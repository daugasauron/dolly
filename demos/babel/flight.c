/* flight: over hills towards the evening sun, for ever, as pictures one after another on its standard output (PPM, 320 by 180). */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <unistd.h>
enum { WIDE = 320, HIGH = 180, LAND = 1024, FAR = 420 };
static float height[LAND][LAND]; static uint8_t colour[LAND][LAND][3]; static uint8_t picture[HIGH][WIDE][3];
static float hash(int x, int y) { uint32_t n = (uint32_t)x * 73856093u ^ (uint32_t)y * 19349663u; n = (n ^ n >> 13) * 1274126177u; return (n >> 8) / 16777216.f; }
static float noise(float x, float y, int over) { /* Comes again after OVER. */
  const int i = (int)x, j = (int)y; float u = x - i, v = y - j; u *= u * (3 - 2 * u), v *= v * (3 - 2 * v);
#define AT(A, B) hash((i + A) % over, (j + B) % over)
  return (AT(0, 0) * (1 - u) + AT(1, 0) * u) * (1 - v) + (AT(0, 1) * (1 - u) + AT(1, 1) * u) * v;
}
static float mix(float a, float b, float t) { return a + (b - a) * t; }
static uint8_t byte(float x) { return x <= 0 ? 0 : x >= 1 ? 255 : (uint8_t)(x * 255); }
static void make_land(void) {
  for (int y = 0; y < LAND; y++) for (int x = 0; x < LAND; x++) {
    float h = 0, much = 1; for (int o = 5; o <= 128; o *= 2, much *= 0.48f) h += much * (o < 40 ? 1 - fabsf(2 * noise(x * (float)o / LAND, y * (float)o / LAND, o) - 1) : noise(x * (float)o / LAND, y * (float)o / LAND, o));
    height[y][x] = fmaxf(0, h - 0.92f) * 150;
  }
  for (int y = 0; y < LAND; y++) for (int x = 0; x < LAND; x++) {
    const float h = height[y][x], dx = height[y][(x + 1) % LAND] - h, dy = height[(y + 1) % LAND][x] - h, light = fmaxf(0.27f, (0.46f + 0.55f * dy - 0.25f * dx) / sqrtf(1 + dx * dx + dy * dy));
    const float snow = fminf(1, fmaxf(0, (h - 84) / 14)), rock = fminf(1, fmaxf(0, (h - 46) / 22)), grain = 0.85f + 0.3f * hash(x, y);
    const float c[3] = {mix(mix(0.20f, 0.42f, rock), 1.0f, snow), mix(mix(0.34f, 0.30f, rock), 0.93f, snow), mix(mix(0.10f, 0.24f, rock), 0.95f, snow)}, sun[3] = {2.3f, 1.55f, 1.05f}, sea[3] = {0.10f, 0.22f, 0.36f};
    for (int k = 0; k < 3; k++) colour[y][x][k] = h <= 0 ? byte(sea[k] * (0.8f + 0.5f * hash(x / 3, y))) : byte(c[k] * grain * light * sun[k]);
  }
}
int main(void) {
  make_land();
  float x = 100, y = 900, turn = 0, up = 120;
  for (int n = 0;; n++) {
    turn = 0.55f * sinf(n * 0.0085f) + 0.2f * sinf(n * 0.021f); const float lean = 0.42f * cosf(n * 0.0085f), s = sinf(turn), c = cosf(turn);
    x += s * 1.5f, y -= c * 1.5f;
#define UNDER(X, Y) height[(int)(Y) & (LAND - 1)][(int)(X) & (LAND - 1)]
    float over = 0; for (int k = 0; k < 90; k += 6) over = fmaxf(over, UNDER(x + s * k, y - c * k)); up += (over + 36 - up) * 0.035f;
    for (int i = 0; i < WIDE; i++) {
      const float aside = (i - WIDE / 2) / 160.f, horizon = 62 + aside * lean * 60, dx = s + c * aside, dy = -c + s * aside; int low = HIGH;
      for (float far = 2, step = 0.5f; far < FAR && low > 0; far += step, step *= 1.012f) {
        const float px = x + dx * far, py = y + dy * far; const int top = (int)((up - UNDER(px, py)) / far * 150 + horizon); if (top >= low) continue;
        const uint8_t *of = colour[(int)py & (LAND - 1)][(int)px & (LAND - 1)]; const float haze = far / FAR * far / FAR;
        const uint8_t dot[3] = {(uint8_t)mix(of[0], 246, haze), (uint8_t)mix(of[1], 168, haze), (uint8_t)mix(of[2], 118, haze)};
        for (int j = top < 0 ? 0 : top; j < low; j++) for (int k = 0; k < 3; k++) picture[j][i][k] = dot[k];
        low = top < 0 ? 0 : top;
      }
      const float across = atan2f(aside, 1) + turn - 0.12f;
      for (int j = 0; j < low; j++) {
        const float rise = (horizon - j) / 150.f, d = sqrtf(across * across + (rise - 0.13f) * (rise - 0.13f)), sun = d < 0.055f ? 1 : 0.5f * expf(-d * 7), t = fminf(1, fmaxf(0, rise * 2.1f));
        const float sky[3] = {mix(0.96f, 0.16f, t) + sun, mix(0.62f, 0.26f, t) + sun * 0.8f, mix(0.42f, 0.52f, t) + sun * 0.4f}; for (int k = 0; k < 3; k++) picture[j][i][k] = byte(sky[k]);
      }
    }
    if (printf("P6\n%d %d\n255\n", WIDE, HIGH) < 0 || fwrite(picture, sizeof picture, 1, stdout) != 1 || fflush(stdout)) return 1;
  }
}
