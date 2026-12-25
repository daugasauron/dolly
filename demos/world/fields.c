/* fields.c: a land's heights about a place, as land.c says them. Squares of points, each twice as wide as the one before. */
#include "land.h"
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static inline uint32_t mixed(int x, int z) {
  uint32_t n = (uint32_t)x * 0x9E3779B1u ^ (uint32_t)z * 0x85EBCA77u;
  n = (n ^ n >> 15) * 0x2C1B3C6Du;
  n = (n ^ n >> 12) * 0x297A2D39u;
  return n ^ n >> 15;
}
/* 0 to 1, the same for the same two whole numbers. */
static inline float chance(float x, float z) { return (float)(mixed((int)floorf(x), (int)floorf(z)) >> 8) / 16777216.0f; }
static inline float leaning(int i, int j, float x, float z) {
  const uint32_t n = mixed(i, j);
  return x * ((float)(n & 1023) / 511.5f - 1) + z * ((float)(n >> 10 & 1023) / 511.5f - 1);
}
/* Smooth hills between -1 and 1, one or so to each whole number. */
static inline float noise(float x, float z) {
  x += 0.37f, z += 0.71f;
  const float a = floorf(x), b = floorf(z);
  const int i = (int)a, j = (int)b;
  x -= a, z -= b;
  const float u = x * x * x * (x * (x * 6 - 15) + 10), v = z * z * z * (z * (z * 6 - 15) + 10);
  const float p = leaning(i, j, x, z), q = leaning(i + 1, j, x - 1, z), r = leaning(i, j + 1, x, z - 1), s = leaning(i + 1, j + 1, x - 1, z - 1);
  return 1.5f * (p + (q - p) * u + (r - p + (p - q - r + s) * u) * v);
}

float sun, mist, snow, green, clouds;
#ifdef DRAWN
static float K[NUMBERS];
#include "live-land.c"
#else
#include "land.c"
#endif

static float heights[LEVELS][POINTS];
static int from[LEVELS][2], made[LEVELS];                    /* Which points stand there now. */
static struct ask ask;
static atomic_int next_row, rows_done, torn;

/* A sketch, while a number is drawn: every second point of every second row, the others between them. */
static int phase;
static void sketched_row(int level, int j) {
  const float step = FINEST * (float)(1 << level);
  float *into = heights[level] + (j & (ACROSS - 1)) * ACROSS;
  const int from_x = ask.from[level][0], last = from_x + ACROSS;
  if (phase == 0) {
    if (j & 1) return;
    for (int i = from_x; i < last; i += 2) {
      const float h = height((float)i * step, (float)j * step);
      into[i & (ACROSS - 1)] = fabsf(h) < 30 ? h : CHASM;
    }
    for (int i = from_x + 1; i < last; i += 2) {
      const float a = into[(i - 1) & (ACROSS - 1)], b = into[(i + 1 < last ? i + 1 : i - 1) & (ACROSS - 1)];
      into[i & (ACROSS - 1)] = ask.upright && fabsf(a - b) > step * 1.6f ? a : (a + b) / 2;   /* A wall stays upright. */
    }
  } else if (j & 1) {
    const float *above = heights[level] + ((j - 1) & (ACROSS - 1)) * ACROSS;
    const float *below = heights[level] + ((j + 1 < ask.from[level][1] + ACROSS ? j + 1 : j - 1) & (ACROSS - 1)) * ACROSS;
    for (int i = 0; i < ACROSS; i++) into[i] = ask.upright && fabsf(above[i] - below[i]) > step * 1.6f ? above[i] : (above[i] + below[i]) / 2;
  }
}

static void row(int number) {
  const int level = LEVELS - 1 - number / ACROSS, j = ask.from[level][1] + number % ACROSS;
  const float step = FINEST * (float)(1 << level);
  const int kept = made[level] && j >= from[level][1] && j < from[level][1] + ACROSS;
  float *into = heights[level] + (j & (ACROSS - 1)) * ACROSS;
  if (ask.anew == 2) { sketched_row(level, j); return; }
  int bad = 0;
  for (int i = ask.from[level][0]; i < ask.from[level][0] + ACROSS; i++) {
    if (kept && i >= from[level][0] && i < from[level][0] + ACROSS) continue;
    const float h = height((float)i * step, (float)j * step), sound = fabsf(h) < 30 ? h : CHASM;
    into[i & (ACROSS - 1)] = sound, bad += sound == CHASM;
  }
  if (bad) atomic_fetch_add(&torn, bad);
}

/* ---- as many hands as help ---- */
enum { HANDS = 3 };
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t begins = PTHREAD_COND_INITIALIZER, ends = PTHREAD_COND_INITIALIZER;
static int round_number;

static void rows(void) {
  for (int k; (k = atomic_fetch_add(&next_row, 1)) < LEVELS * ACROSS;) {
    row(k);
    if (atomic_fetch_add(&rows_done, 1) == LEVELS * ACROSS - 1) pthread_mutex_lock(&lock), pthread_cond_signal(&ends), pthread_mutex_unlock(&lock);
  }
}

static void *hand(void *none) {
  for (int seen = 0;;) {
    pthread_mutex_lock(&lock);
    while (round_number == seen) pthread_cond_wait(&begins, &lock);
    seen = round_number;
    pthread_mutex_unlock(&lock);
    rows();
  }
  return none;
}

static int all(int out, void *data, size_t size) {
  for (char *at = data; size > 0;) {
    const ssize_t n = out ? write(1, at, size) : read(0, at, size);
    if (n <= 0) return 0;
    at += n, size -= (size_t)n;
  }
  return 1;
}

int main(void) {
  for (int k = 0; k < HANDS; k++) {
    pthread_t one;
    if (pthread_create(&one, NULL, hand, NULL)) break;       /* Without them it does all itself. */
    pthread_detach(one);
  }
  while (all(0, &ask, sizeof ask)) {
    struct timespec a, b;
    if (ask.anew) memset(made, 0, sizeof made);
#ifdef DRAWN
    memcpy(K, ask.k, sizeof K), globals();
#endif
    clock_gettime(CLOCK_MONOTONIC, &a);
    for (phase = 0; phase < (ask.anew == 2 ? 2 : 1); phase++) {
      atomic_store(&rows_done, 0), atomic_store(&next_row, 0);
      pthread_mutex_lock(&lock);
      round_number++;
      pthread_cond_broadcast(&begins);
      pthread_mutex_unlock(&lock);
      rows();
      pthread_mutex_lock(&lock);
      while (atomic_load(&rows_done) < LEVELS * ACROSS) pthread_cond_wait(&ends, &lock);
      pthread_mutex_unlock(&lock);
    }
    clock_gettime(CLOCK_MONOTONIC, &b);
    struct answer answer = {.sun = sun, .mist = mist, .snow = snow, .green = green, .clouds = clouds, .torn = torn,
#ifdef DRAWN
      .drawn = 1,
#endif
      .took = (float)(b.tv_sec - a.tv_sec) + (float)(b.tv_nsec - a.tv_nsec) * 1e-9f};
    for (int level = LEVELS - 1; level >= 0; level--) {
      if (made[level] && !memcmp(from[level], ask.from[level], sizeof from[level])) continue;
      memcpy(from[level], ask.from[level], sizeof from[level]), made[level] = 1;
      answer.level = level, memcpy(answer.from, from[level], sizeof answer.from);
      if (!all(1, &answer, sizeof answer) || !all(1, heights[level], sizeof heights[level])) return 1;
    }
    answer.level = -1;
    if (!all(1, &answer, sizeof answer)) return 1;
  }
  return 0;
}
