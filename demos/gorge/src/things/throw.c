/* Throws lamps, metal balls and crates down the canyon from where you stand: they fall, roll and pile up on its rock.
   Beside a running gorge: throw [HOW MANY] [SECONDS] */
#include "gorge.h"
#include <time.h>
#define MOST 2000
static float rnd(void) { return rand() / (float)RAND_MAX; }
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
static GorgeThing thing[MOST]; static float speed[MOST][3], spin[MOST][3];
static int grid[4096], next_[MOST];
static int cell(const float *p) { return ((int)floorf(p[0] * 2) * 73 + (int)floorf(p[1] * 2) * 151 + (int)floorf(p[2] * 2) * 283) & 4095; }

int main(int argc, char **argv) {
  int most = argc > 1 ? atoi(argv[1]) : 300, n = 0; double last_for = argc > 2 ? atof(argv[2]) : 60; if (most > MOST) most = MOST;
  Gorge g; GorgeHere h = {0};
  if (gorge_open(&g)) { fputs("throw: is gorge running?\n", stderr); return 1; }
  double start = now(), before = start, work = 0; long frames = 0; float owed = 0;
  while (now() - start < last_for) {
    double t = now(); float dt = fminf(t - before, .03f); before = t;
    if (gorge_here(&g, &h)) { usleep(100000); continue; }
    for (owed += dt * 30; owed >= 1 && n < most; owed--, n++) {
      GorgeThing *b = &thing[n]; int kind = n % 10; float r = kind ? .035f + .055f * rnd() * rnd() : .06f, a = h.yaw + (rnd() - .5f) * .7f, up = h.pitch + .25f + .3f * rnd(), v = 7 + 5 * rnd();
      *b = (GorgeThing){ .shape = kind % 3 == 1 ? GORGE_BLOCK : GORGE_BALL, .half = { r, r, r }, .round = r * .25f, .turn = { 0, 0, 0, 1 }, .rough = .85f, .mirror = .04f };
      for (int i = 0; i < 3; i++) b->at[i] = h.eye[i] + (float[]){ sinf(a), -.4f, cosf(a) }[i] * .8f;
      if (kind == 0) { b->glow = 9; b->colour[0] = 1; b->colour[1] = .45f + .3f * rnd(); b->colour[2] = .12f; }
      else if (kind < 4) { b->mirror = 1; b->rough = .12f; b->colour[0] = .95f; b->colour[1] = .78f; b->colour[2] = .45f; }
      else { float c = .5f + .5f * rnd(); b->colour[0] = .34f * c; b->colour[1] = (kind & 1 ? .20f : .29f) * c; b->colour[2] = (kind & 1 ? .10f : .25f) * c; }
      speed[n][0] = sinf(a) * cosf(up) * v; speed[n][1] = sinf(up) * v; speed[n][2] = cosf(a) * cosf(up) * v;
      for (int i = 0; i < 3; i++) spin[n][i] = 8 * (rnd() - .5f);
    }
    for (int step = 0; step < 2; step++) {
      float d = dt / 2; memset(grid, -1, sizeof grid);
      for (int i = 0; i < n; i++) { speed[i][1] -= 9.8f * d; for (int k = 0; k < 3; k++) thing[i].at[k] += speed[i][k] * d; int c = cell(thing[i].at); next_[i] = grid[c]; grid[c] = i; }
      for (int i = 0; i < n; i++) { /* two that touch push each other off */
        float *p = thing[i].at;
        for (int x = -1; x < 2; x++) for (int y = -1; y < 2; y++) for (int z = -1; z < 2; z++) {
          float q[3] = { p[0] + x * .5f, p[1] + y * .5f, p[2] + z * .5f };
          for (int j = grid[cell(q)]; j >= 0; j = next_[j]) if (j < i) {
            float o[3], l = 0, r = thing[i].half[0] + thing[j].half[0], v = 0;
            for (int k = 0; k < 3; k++) { o[k] = p[k] - thing[j].at[k]; l += o[k] * o[k]; }
            if (l >= r * r || l < 1e-9f) continue;
            l = sqrtf(l); for (int k = 0; k < 3; k++) { o[k] /= l; v += (speed[i][k] - speed[j][k]) * o[k]; }
            for (int k = 0; k < 3; k++) { p[k] += o[k] * (r - l) * .5f; thing[j].at[k] -= o[k] * (r - l) * .5f; if (v < 0) { speed[i][k] -= o[k] * v * .65f; speed[j][k] += o[k] * v * .65f; } }
          }
        }
        float r = thing[i].half[0], away = gorge_away(&g, p) - r;
        if (away < 0) { /* the rock: out of it, back from it, and rolling along it */
          float f[3], l = 0, v = 0, e = .12f;
          for (int k = 0; k < 3; k++) { float a[3] = { p[0], p[1], p[2] }, b[3] = { p[0], p[1], p[2] }; a[k] += e; b[k] -= e; f[k] = gorge_away(&g, a) - gorge_away(&g, b); l += f[k] * f[k]; }
          l = sqrtf(l) + 1e-6f; for (int k = 0; k < 3; k++) { f[k] /= l; v += speed[i][k] * f[k]; p[k] -= f[k] * away; }
          float drag = 1 - fminf(d * 1.6f, 1);
          for (int k = 0; k < 3; k++) { if (v < 0) speed[i][k] -= f[k] * v * 1.35f; speed[i][k] *= drag; }
          for (int k = 0; k < 3; k++) spin[i][k] = (f[(k + 1) % 3] * speed[i][(k + 2) % 3] - f[(k + 2) % 3] * speed[i][(k + 1) % 3]) / r;
        }
        float *q = thing[i].turn, *w = spin[i], a = d * .5f, c[4] = { q[0], q[1], q[2], q[3] }, l = 0;
        q[0] += a * (w[0] * c[3] + w[1] * c[2] - w[2] * c[1]); q[1] += a * (w[1] * c[3] + w[2] * c[0] - w[0] * c[2]);
        q[2] += a * (w[2] * c[3] + w[0] * c[1] - w[1] * c[0]); q[3] -= a * (w[0] * c[0] + w[1] * c[1] + w[2] * c[2]);
        for (int k = 0; k < 4; k++) l += q[k] * q[k];
        l = 1 / sqrtf(l); for (int k = 0; k < 4; k++) q[k] *= l;
      }
    }
    gorge_put(&g, thing, n); frames++; work += now() - t;
    double left = 1. / 60 - (now() - t); if (left > 0) usleep(left * 1e6);
  }
  printf("%d things, %.1f steps a second, %.2f ms each\n", n, frames / last_for, work / frames * 1000);
  return gorge_put(&g, thing, 0);
}
