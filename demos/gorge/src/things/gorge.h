/* Places things in the world gorge shows, from any program beside it: cc throw.c -o throw -lm && ./throw
   Three files in ~/gorge are the whole interface. A program writes `things`; gorge writes `here` each frame and `field` for
   each world. Metres; y is up, the way through a world is z. */
#ifndef GORGE_H
#define GORGE_H
#include <fcntl.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

enum { GORGE_BALL, GORGE_BLOCK, GORGE_PILL, GORGE_DRUM, GORGE_CONE, GORGE_RING, GORGE_PERSON, GORGE_UMBRELLA };
typedef struct { /* 80 bytes, as the graphics card reads them */
  float at[3]; uint32_t shape;
  float half[3], round;       /* half its size; how round a block's or a drum's edges are */
  float turn[4];              /* a unit quaternion x, y, z, w */
  float colour[3], glow;      /* the 16 that glow most light what is round them */
  float rough, mirror;        /* 0 to 1; mirror near 1 is metal */
  uint32_t look; float gait;  /* gorge's own */
} GorgeThing;
typedef struct { float eye[3], yaw, pitch, sun[3], time; uint32_t world; float spare[2]; } GorgeHere;
typedef struct { int things, here; uint32_t turn, world; uint32_t n[4]; float low[3], cell; signed char *field; } Gorge;

static inline int gorge_file(const char *name, int how) {
  char path[256]; snprintf(path, sizeof path, "%s/gorge/%s", getenv("HOME") ? getenv("HOME") : "/home/dolly", name);
  return open(path, how, 0644);
}
static inline int gorge_open(Gorge *g) {
  memset(g, 0, sizeof *g); g->turn = (uint32_t)getpid() << 16;
  g->things = gorge_file("things", O_RDWR | O_CREAT); g->here = gorge_file("here", O_RDONLY);
  return g->things < 0 || g->here < 0 ? -1 : 0;
}
/* Where the eye is and looks; loads the field when the world is another one. */
static inline int gorge_here(Gorge *g, GorgeHere *h) {
  if (pread(g->here, h, sizeof *h, 0) != sizeof *h) return -1;
  if (h->world != g->world) {
    int f = gorge_file("field", O_RDONLY); if (f < 0) return -1;
    if (read(f, g->n, 16) == 16 && read(f, g->low, 12) == 12 && read(f, &g->cell, 4) == 4) {
      size_t size = (size_t)g->n[3] * g->n[1] * g->n[2]; g->field = realloc(g->field, size);
      for (size_t at = 0; at < size;) { ssize_t got = read(f, g->field + at, size - at); if (got <= 0) break; at += got; }
      g->world = h->world;
    }
    close(f);
  }
  return 0;
}
/* How far the nearest rock is from a place, less than none inside it, at most 1.28. */
static inline float gorge_away(const Gorge *g, const float p[3]) {
  if (!g->field) return 1;
  float at[3], sum = 0; int c[3];
  for (int i = 0; i < 3; i++) { at[i] = fminf(fmaxf((p[i] - g->low[i]) / g->cell - .5f, 0), g->n[i] - 1.001f); c[i] = at[i]; at[i] -= c[i]; }
  for (int k = 0; k < 8; k++)
    sum += g->field[((size_t)(c[2] + (k >> 2)) * g->n[1] + c[1] + (k >> 1 & 1)) * g->n[3] + c[0] + (k & 1)]
      * (k & 1 ? at[0] : 1 - at[0]) * (k >> 1 & 1 ? at[1] : 1 - at[1]) * (k >> 2 ? at[2] : 1 - at[2]);
  return sum / 127 * g->cell * 4;
}
/* What is there from now on, all of it: at most 16384. gorge takes it only whole: the third number of the file's head changes
   before the things are written and the second after. */
static inline int gorge_put(Gorge *g, const GorgeThing *t, uint32_t count) {
  uint32_t head[4] = { count, g->turn, g->turn + 1, 0 };
  if (pwrite(g->things, head, 16, 0) != 16 || (count && pwrite(g->things, t, count * sizeof *t, 16) < 0)) return -1;
  head[1] = ++g->turn;
  return pwrite(g->things, head, 16, 0) == 16 ? 0 : -1;
}
#endif
