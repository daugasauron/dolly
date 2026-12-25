/* ready.h: the lands one can have at a press, and where the eye goes for one; one that says itself where it lies (@) stands before the eye. */
#pragma once
#include <math.h>
#include <stddef.h>
#include <stdio.h>

#define LIGHT(sun, mist, snow, green, clouds) "\nfloat sun    = " sun ";   /* degrees over the horizon */\nfloat mist   = " mist ";   /* in the valleys */\nfloat snow   = " snow ";   /* lies above this, in km */\nfloat green  = " green ";   /* how much grows */\nfloat clouds = " clouds ";\n"
#define HEAD_LINE "/* How high the land is, in km. The sea is at 0. */\nfloat height(float x, float z) {\n"
static const struct ready { const char *name, *text; float x, z, yaw, over; } readies[] = {
  {"Alps", NULL},
  {"Dunes", HEAD_LINE
    "  float bend = noise(x * 0.4, z * 0.4) * 2.5;\n"
    "  float wave = x * 1.1 + z * 0.4 + bend;\n"
    "  float up   = wave - floorf(wave);\n"
    "  float dune = up < 0.75 ? up / 0.75 : (1 - up) / 0.25;\n"
    "  dune = dune * dune * (3 - 2 * dune);\n"
    "  float much = 0.6 + 0.5 * noise(x * 0.7, z * 0.3);\n"
    "  float ripple = sinf(wave * 400) * 0.0004;\n"
    "  return 0.05 + 0.24 * dune * much + ripple;\n}\n"
    LIGHT("6", "0.1", "9", "0", "0.4"), -42.9f, 81.7f, -1.8f, 0.05f},
  {"Islands", HEAD_LINE
    "  float high = 0, size = 0.55, close = 0.35;\n"
    "  for (int i = 0; i < 10; i++) {\n"
    "    high  += size * noise(x * close, z * close);\n"
    "    size  *= 0.47;\n"
    "    close *= 2.1;\n"
    "  }\n"
    "  return high * (1.1 + high) - 0.12;\n}\n"
    LIGHT("6", "0.3", "9", "1", "0.45"), -43.43f, 81.89f, 2.487f, 0.05f},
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
    LIGHT("17", "0.6", "1.3", "0.7", "0.5")},
  {"City", HEAD_LINE
    "  float far   = hypotf(x @X, z @Z);\n"
    "  float shore = 1.5 - far + 0.3 * noise(x, z);\n"
    "  if (shore < 0) return shore * 0.2;\n"
    "  float a = floorf(x * 9), u = x * 9 - a;   /* blocks */\n"
    "  float b = floorf(z * 9), v = z * 9 - b;\n"
    "  if (u < 0.2 || v < 0.2) return 0.004;     /* streets */\n"
    "  if (chance(a, b) < 0.12) return 0.008 + 0.002 * noise(x * 20, z * 20);\n"
    "  a = a * 2 + (u > 0.6), b = b * 2 + (v > 0.6);   /* four houses each */\n"
    "  float tall = floorf(32 * expf(-far * far * 2) * powf(chance(a, b), 3)) / 72;\n"
    "  float in = fmaxf(fabsf(fabsf(u - 0.6) - 0.2), fabsf(fabsf(v - 0.6) - 0.2));\n"
    "  if (in > 0.14) tall *= 0.6;\n"
    "  return 0.018 + 0.014 * chance(b, a) + tall;\n}\n"
    LIGHT("5", "0.5", "9", "0.6", "0.5")},
  {"Bursts", HEAD_LINE
    "  float high = 0, size = 0.7, close = 0.2;\n"
    "  for (int i = 0; i < 10; i++) {\n"
    "    high += size * noise(x * close, z * close);\n"
    "    size *= 0.5, close *= 2.07;\n"
    "  }\n"
    "  float side = (x @x) * cosf(@a) + (z @z) * sinf(@a);\n"
    "  float none = floorf(fabsf(sinf(side * 1.5 + high * 0.5)) * 3);\n"
    "  return 0.35 + high * high + 0.01 / none;\n}\n"
    LIGHT("7", "0.5", "1.2", "0.6", "0.45")},
};
enum { READIES = sizeof readies / sizeof *readies, FLY = READIES };

/* A land's text with what it says of a place put before the eye: @X and @Z 2.2 km ahead, @x and @z here, @a which way it looks. */
static void ready_text(const char *from, float x, float z, float yaw, char *to, size_t room) {
  size_t n = 0;
  const float turned = fmodf(yaw, 6.2831853f);
  for (; *from && n < room - 20; from++) {
    if (*from != '@') { to[n++] = *from; continue; }
    const char what = *++from;
    const float at = what == 'X' ? x + sinf(yaw) * 2.2f : what == 'Z' ? z - cosf(yaw) * 2.2f : what == 'x' ? x : z;
    if (what == 'a') n += (size_t)snprintf(to + n, room - n, "%.2f", (double)(turned < 0 ? turned + 6.2831853f : turned));
    else n += (size_t)snprintf(to + n, room - n, "%c %.1f", at < 0 ? '+' : '-', (double)fabsf(at));
  }
  to[n] = 0;
}
