#include "city.h"

/* The wind over the sea: chance, made dull, now strong, now weak. */
float wind(double t) {
  static float dull, duller;
  const float strong = 0.6f + 0.4f * sin(t * 0.21) * sin(t * 0.13 + 2);
  dull = mixed(dull, chance((t - floor(t)) * 48000) - 0.5f, 0.03f);
  duller = mixed(duller, dull, 0.03f);
  return duller * strong;
}

/* One bell, `age` seconds after it was struck. */
float bell(float pitch, float age) {
  const float round = 6.2832f * pitch * age;
  return sinf(round) * expf(-age * 1.8f) + 0.3f * sinf(round * 2.76f) * expf(-age * 5);
}

/* A bell each so many seconds, out of five notes that never quarrel. */
float bells(double t) {
  const float notes[] = {0, 3, 5, 7, 10};
  const float every = 0.75f; /* seconds */
  const float deep = 220;    /* how often the deepest swings in a second */
  float all = 0;
  for (int back = 0; back < 4; ++back) {
    const float n = floor(t / every) - back;
    if (n < 0 || chance(n * 3 + 1) < 0.35f) continue;
    const float note = notes[(int)(chance(n * 7) * 5)] + 12 * floorf(chance(n * 11) * 3);
    all += bell(deep * powf(2, note / 12), t - n * every);
  }
  return all;
}

/* What you hear: asked 48000 times for each second, it says how far the air is moved, from -1 to 1. */
float sound(double t) {
  const float loud = 0.5f;
  return loud * (0.12f * bells(t) + 1.5f * wind(t));
}
