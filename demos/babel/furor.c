/* furor: an office after hours, and something to hit it with. All in it breaks where and as it is struck.
 *   furor [-s WIDTHxHEIGHT] [-o FRAME.ppm] [-t SECONDS] [-v]
 * The mouse looks, W A S D walk, a click strikes, 1 and 2 or the wheel choose the tool; F shows the last blows slowly, R runs all of it
 * backwards until the room is whole. On a phone a tap strikes there and a drag looks. The processors cut (cells.h) and move the
 * pieces (Box3D); the graphics card carries the light (light.wgsl) and draws. */
#include <dolly/gpu.h>
#include <errno.h>
#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <dolly/input.h>
#include <dolly/touch.h>
static void die(const char *what) { fprintf(stderr, "furor: %s: %s\n", what, strerror(errno)); exit(1); }
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
#define WORLD "office.wgsl"
#define WORDS 255
#include "device.h"
#include "marks.h"
#include "view.h"
#include "cells.h"
#include "room.h"
#include "flesh.h"
#include "struck.h"
#include "speaker.h"
#include "noises.h"
static const char light_code[] = {
#embed "surface.wgsl" suffix(,)
#embed "light.wgsl"
}, room_code[] = {
#embed "surface.wgsl" suffix(,)
#embed "room.wgsl"
}, haze_code[] = {
#embed "haze.wgsl"
}, end_code[] = {
#embed "end.wgsl"
};
enum { RATE = 60, MOST_CORNERS = 1200000, MOST_PLACES = 460000, MOST_BITS = 12000 };

/* What the card holds of all things. */
typedef struct { vec at; uint32_t cell, normal, kind; float u, v; } corner;
typedef struct { uint32_t body, thing, alive, seed; } cell_row;
typedef struct { float colour[3], shine, struck[3], since; uint32_t pattern, axis; float bends, spare; } thing_row;
typedef struct { float at[4], turn[4]; } pose_row;
typedef struct { vec at; uint32_t cell, normal; float area, u, v; } place;
typedef struct { vec at; float born; vec speed; float size, colour[3], kind; } bit_;
static corner *corners; static place *places; static cell_row cell_rows[MOST_CELLS + 320 * 180 / 4 + 480 * 270 / 16 + 2 * 128 * 32 / 16]; /* Behind the cells the wall's picture, a word a dot, and the desk's and the machines' plates, a byte a dot: a shader may read no ninth buffer. */ static thing_row thing_rows[MOST_THINGS]; static pose_row pose_rows[MOST_SOLIDS]; static bit_ bits[MOST_BITS];
static int corners_used, glass_from, places_used, bits_used;
static struct { int from, to; } fresh_corners, fresh_glass, fresh_places, fresh_cells, fresh_things, fresh_poses, fresh_bits;
#define TOUCH(WHAT, A, B) (WHAT.from = WHAT.to > WHAT.from && WHAT.from < (A) ? WHAT.from : (A), WHAT.to = WHAT.to > (B) ? WHAT.to : (B))
static uint32_t packed_normal(vec n) {
  const int x = (int)roundf(n.x * 127), y = (int)roundf(n.y * 127), z = (int)roundf(n.z * 127);
  return (x & 255) | (y & 255) << 8 | (uint32_t)(z & 255) << 16;
}
static float grid_low[3] = {-4.32f, -0.12f, -5.82f}, grid_cell = 0.07f; static int grid_size[3] = {148, 44, 128};
static int room_whole; /* Built and not yet struck: edges are rounded, normals smooth. */
static void row_of(int n) { const cell_ *c = &cells[n]; cell_rows[n] = (cell_row){c->body, c->thing, c->alive, (uint32_t)n * 2654435761u}; TOUCH(fresh_cells, n, n + 1); }
static void thing_row_of(int n) {
  const thing *t = &things[n];
  thing_rows[n] = (thing_row){{t->colour[0], t->colour[1], t->colour[2]}, t->shine, {t->struck.x, t->struck.y, t->struck.z}, t->since < 0 ? -1 : t->since / RATE, t->pattern, t->axis, t->bends};
  if (t->pattern == 5) thing_rows[n].struck[0] = (t->struck.x - t->paint_at.x) / (2 * t->paint_half.x) + 0.5f, thing_rows[n].struck[1] = 0.5f - (t->struck.y - t->paint_at.y) / (2 * t->paint_half.y);
  TOUCH(fresh_things, n, n + 1);
}
static float along; /* A cable, metres from its beginning. */
static void paint_of(const thing *t, vec p, vec n, float *u, float *v) {
  *u = *v = 0;
  if (t->pattern == 29) *u = along + p.y;
  if (t->pattern == 1 || t->pattern == 33) *u = (t->axis == 0 ? n.x : t->axis == 1 ? n.y : n.z) * t->front < -0.5f;
  if (t->paint_half.x > 0) {
    *u = (t->axis ? (p.x - t->paint_at.x) / t->paint_half.x : (p.z - t->paint_at.z) / t->paint_half.z) / 2 + 0.5f;
    *v = t->axis == 1 ? (p.z - t->paint_at.z) / (2 * t->paint_half.z) + 0.5f : 0.5f - (p.y - t->paint_at.y) / (2 * t->paint_half.y);
  }
}
static int emitting, emit_glass; static float to_rim = -1; /* RIM: metres from a pane's point to its broken edge, where the paint's place would be. */
static void put_corner(vec p, vec n, int kind) {
  const cell_ *c = &cells[emitting]; float u, v;
  if (corners_used + 4 > glass_from) return;
  paint_of(&things[c->thing], p, n, &u, &v);
  if (to_rim >= 0) u = to_rim;
  corners[emit_glass ? --glass_from : corners_used++] = (corner){p, emitting, packed_normal(n), kind, u, v};
}
static void put_three(vec a, vec na, vec b, vec nb, vec c, vec nc, int kind) { put_corner(a, na, kind), put_corner(b, nb, kind), put_corner(c, nc, kind); }
static void put_places(int n, const hull *h) {
  const thing *t = &things[cells[n].thing];
  if (t->pattern == 7) return;
  for (int f = 0; f < h->sides; f++) {
    const side *s = &h->side[f]; vec sum = {0}, middle = {0};
    for (int k = 0; k < s->count; k++) middle = add(middle, scale(h->corner[s->at[k]], 1.f / s->count));
    for (int k = 2; k < s->count; k++) sum = add(sum, cross(sub(h->corner[s->at[k - 1]], h->corner[s->at[0]]), sub(h->corner[s->at[k]], h->corner[s->at[0]])));
    const float area = length_of(sum) / 2;
    if (area < 2.5e-4f) continue;
    const vec x = unit(cross(fabsf(s->normal.y) < 0.8f ? at3(0, 1, 0) : at3(1, 0, 0), s->normal)), y = cross(s->normal, x);
    float lo[2] = {1e9f, 1e9f}, hi[2] = {-1e9f, -1e9f};
    for (int k = 0; k < s->count; k++) { const vec o = sub(h->corner[s->at[k]], middle); const float a = dot(o, x), b = dot(o, y); lo[0] = fminf(lo[0], a), hi[0] = fmaxf(hi[0], a), lo[1] = fminf(lo[1], b), hi[1] = fmaxf(hi[1], b); }
    const float every = hi[0] - lo[0] < 0.27f && hi[1] - lo[1] < 0.27f ? 0.10f : 0.066f; const int na = (int)ceilf((hi[0] - lo[0]) / every), nb = (int)ceilf((hi[1] - lo[1]) / every); /* Rubble needs fewer. */ int got = 0;
    for (int i = 0; i < na * nb && places_used < MOST_PLACES; i++) {
      const vec p = add(middle, add(scale(x, lo[0] + (i % na + 0.5f) * (hi[0] - lo[0]) / na), scale(y, lo[1] + (i / na + 0.5f) * (hi[1] - lo[1]) / nb)));
      int in = p.x > grid_low[0] && p.y > grid_low[1] && p.z > grid_low[2] && p.x < 6 && p.y < 3 && p.z < 3.13f;
      for (int k = 0; k < s->count && in; k++) { const vec a = h->corner[s->at[k]], b = h->corner[s->at[(k + 1) % s->count]]; in = dot(cross(sub(b, a), sub(p, a)), s->normal) >= 0; }
      if (!in) continue;
      float u, v; paint_of(t, p, s->normal, &u, &v);
      places[places_used++] = (place){p, n, packed_normal(s->normal), area, u, v}, got = 1;
    }
    if (!got && places_used < MOST_PLACES && area < 0.02f) { float u, v; paint_of(t, middle, s->normal, &u, &v); places[places_used++] = (place){middle, n, packed_normal(s->normal), area, u, v}; }
  }
}
static int talks; static double ball_since;
/* The points of what no longer is are given up when room runs out; what comes back, in the film or put back, gets its own anew. */
static unsigned char without_places[MOST_CELLS]; static int places_moved;
static void regain_places(void) {
  static int looked; if (places_used < MOST_PLACES * 9 / 10 || (deed_count >= looked && deed_count - looked < 400)) return;
  looked = deed_count; int kept = 0;
  for (int i = 0; i < places_used; i++) if (cell_rows[places[i].cell].alive) places[kept++] = places[i]; else without_places[places[i].cell] = 1;
  if (talks) fprintf(stderr, "  light: %d points, %d of them still there\n", places_used, kept);
  places_used = kept, places_moved = 1, TOUCH(fresh_places, 0, kept);
}
static void show_cell(int n) {
  cell_ *c = &cells[n]; const hull *h = c->h; const thing *t = &things[c->thing];
  const int from = corners_used, places_from = places_used, glass_was = glass_from;
  emitting = n, emit_glass = t->pattern == 7;
  const vec d = sub(c->top, c->low); const float least = fminf(d.x, fminf(d.y, d.z)), b = fminf(0.0028f, least * 0.16f);
  const int soft = room_whole && !t->round && least > 0.006f && (c->material == WOOD || c->material == PLASTIC || c->material == METAL || c->material == PAPER || c->material == RUBBER);
#define P(F, K) h->corner[h->side[F].at[(K) % h->side[F].count]]
  if (t->bends) {
    /* A net fine enough to bend. */
    for (int f = 0; f < h->sides; f++) {
      const side *s = &h->side[f];
      if (s->count != 4) { for (int k = 2; k < s->count; k++) put_three(P(f, 0), s->normal, P(f, k - 1), s->normal, P(f, k), s->normal, s->kind); continue; }
      const vec o = P(f, 0), u = sub(P(f, 1), o), w = sub(P(f, 3), o); const int nu = (int)ceilf(length_of(u) / 0.026f), nw = (int)ceilf(length_of(w) / 0.026f);
#define NET(I, J) add(o, add(scale(u, (float)(I) / nu), scale(w, (float)(J) / nw)))
      for (int i = 0; i < nu; i++) for (int j = 0; j < nw; j++) put_three(NET(i, j), s->normal, NET(i + 1, j), s->normal, NET(i + 1, j + 1), s->normal, s->kind), put_three(NET(i, j), s->normal, NET(i + 1, j + 1), s->normal, NET(i, j + 1), s->normal, s->kind);
    }
  } else if (soft) {
    static vec in[SIDES][ROUND];
    for (int f = 0; f < h->sides; f++) for (int k = 0; k < h->side[f].count; k++) {
      const vec p = P(f, k), u = unit(sub(P(f, k + 1), p)), v = unit(sub(P(f, k + h->side[f].count - 1), p));
      in[f][k] = add(p, scale(add(u, v), b / fmaxf(0.3f, length_of(cross(u, v)))));
    }
    for (int f = 0; f < h->sides; f++) {
      const side *s = &h->side[f];
      for (int k = 2; k < s->count; k++) put_three(in[f][0], s->normal, in[f][k - 1], s->normal, in[f][k], s->normal, s->kind);
      for (int k = 0; k < s->count; k++) {
        const int p = s->at[k], q = s->at[(k + 1) % s->count], k2 = (k + 1) % s->count;
        if (p > q) continue;
        for (int o = 0; o < h->sides; o++) for (int m = 0; m < h->side[o].count; m++) if (h->side[o].at[m] == q && h->side[o].at[(m + 1) % h->side[o].count] == p) {
          const int m2 = (m + 1) % h->side[o].count; const vec na = s->normal, nb = h->side[o].normal;
          put_three(in[f][k2], na, in[f][k], na, in[o][m2], nb, s->kind), put_three(in[f][k2], na, in[o][m2], nb, in[o][m], nb, s->kind);
        }
      }
    }
    for (int p = 0; p < h->corners; p++) {
      int f_[8], k_[8], many = 0;
      for (int f = 0; f < h->sides; f++) for (int k = 0; k < h->side[f].count; k++) if (h->side[f].at[k] == p && many < 8) f_[many] = f, k_[many++] = k;
      if (many != 3) continue;
      const vec a = in[f_[0]][k_[0]], b_ = in[f_[1]][k_[1]], c_ = in[f_[2]][k_[2]], na = h->side[f_[0]].normal, nb = h->side[f_[1]].normal, nc = h->side[f_[2]].normal;
      if (dot(cross(sub(b_, a), sub(c_, a)), add(na, add(nb, nc))) > 0) put_three(a, na, b_, nb, c_, nc, 0); else put_three(a, na, c_, nc, b_, nb, 0);
    }
  } else for (int f = 0; f < h->sides; f++) {
    const side *s = &h->side[f]; vec normal[ROUND];
    if (emit_glass && !t->round && s->kind != BROKEN) {
      vec middle = {0}; for (int k = 0; k < s->count; k++) middle = add(middle, scale(h->corner[s->at[k]], 1.f / s->count));
      for (int k = 0; k < s->count; k++) {
        const int p = s->at[k], q = s->at[(k + 1) % s->count]; int cracked = 0;
        for (int o = 0; o < h->sides; o++) if (h->side[o].kind == BROKEN) for (int m = 0; m < h->side[o].count; m++) cracked |= h->side[o].at[m] == q && h->side[o].at[(m + 1) % h->side[o].count] == p;
        const vec a = h->corner[p], b_ = h->corner[q], along = unit(sub(b_, a)), in = sub(middle, a);
        to_rim = cracked ? length_of(sub(in, scale(along, dot(in, along)))) : 9, put_corner(middle, s->normal, s->kind);
        to_rim = cracked ? 0 : 9, put_corner(a, s->normal, s->kind), put_corner(b_, s->normal, s->kind), to_rim = -1;
      }
      continue;
    }
    for (int k = 0; k < s->count; k++) {
      normal[k] = s->normal;
      if (s->kind == BROKEN) continue;
      if (t->round == 1) { vec sum = {0}; for (int o = 0; o < h->sides; o++) if (h->side[o].kind == FACE && dot(h->side[o].normal, s->normal) > 0.55f) for (int m = 0; m < h->side[o].count; m++) if (h->side[o].at[m] == s->at[k]) sum = add(sum, h->side[o].normal); normal[k] = unit(sum); }
      if (t->round == 2 && fabsf(s->normal.y) < 0.3f) {
        const vec p = h->corner[s->at[k]], o = unit(at3(p.x - t->paint_at.x, 0, p.z - t->paint_at.z)); const float in_ = dot(o, s->normal);
        if (fabsf(in_) > 0.9f) normal[k] = scale(o, in_ > 0 ? 1 : -1);
      }
    }
    for (int k = 2; k < s->count; k++) put_three(h->corner[s->at[0]], normal[0], h->corner[s->at[k - 1]], normal[k - 1], h->corner[s->at[k]], normal[k], s->kind);
  }
  put_places(n, h);
  if (corners_used > from) TOUCH(fresh_corners, from, corners_used);
  if (glass_from < glass_was) TOUCH(fresh_glass, glass_from, glass_was);
  if (places_used > places_from) TOUCH(fresh_places, places_from, places_used);
  row_of(n);
}

/* Where all was at each step. */
typedef struct { int solid, before; vec at; float turn[4]; } trace;
static trace *traces; static int trace_count, trace_room; static int last_trace[MOST_SOLIDS];
typedef struct { int trace, deed; } moment;
static moment *moments; static int moment_room;
static vec was_at[MOST_SOLIDS]; static float was_turn[MOST_SOLIDS][4]; static int movers[MOST_SOLIDS], mover_count;
static void write_pose(int n, vec at, const float *turn) { pose_rows[n] = (pose_row){{at.x, at.y, at.z, 0}, {turn[0], turn[1], turn[2], turn[3]}}; TOUCH(fresh_poses, n, n + 1); }
static void trace_solid(int n) {
  if (trace_count == trace_room) traces = realloc(traces, (trace_room = trace_room * 2 + 65536) * sizeof *traces);
  const solid *s = &solids[n];
  traces[trace_count] = (trace){n, last_trace[n], s->at, {s->turn[0], s->turn[1], s->turn[2], s->turn[3]}}, last_trace[n] = trace_count++;
}
static vec between_two(vec a, const float *p, vec b, const float *q, float t, float *turn) {
  float sign = p[0] * q[0] + p[1] * q[1] + p[2] * q[2] + p[3] * q[3] < 0 ? -1 : 1, l = 0;
  for (int i = 0; i < 4; i++) turn[i] = p[i] * (1 - t) * sign + q[i] * t, l += turn[i] * turn[i];
  for (int i = 0; i < 4; i++) turn[i] /= sqrtf(l);
  return add(scale(a, 1 - t), scale(b, t));
}
static void between_poses(vec a, const float *p, vec b, const float *q, float t, int n) { float turn[4]; const vec at = between_two(a, p, b, q, t, turn); write_pose(n, at, turn); }
/* A deed as the picture has it: done, or undone. */
static void picture_deed(const deed *d, int done) {
  const int n = d->which;
  if (d->what == WAS_BORN || d->what == HAS_DIED) {
    cell_rows[n].alive = (d->what == WAS_BORN) == done, TOUCH(fresh_cells, n, n + 1);
    if (cell_rows[n].alive && without_places[n]) { const int from = places_used; without_places[n] = 0, put_places(n, cells[n].h); if (places_used > from) TOUCH(fresh_places, from, places_used); }
  }
  if (d->what == WENT_OVER) cell_rows[n].body = done ? d->to : d->from, TOUCH(fresh_cells, n, n + 1);
  if (d->what == WAS_STRUCK) thing_row_of(n), thing_rows[n].since = done ? (float)d->step / RATE : -1; /* And where. */
}
static int pictured; /* How many deeds the picture has while it plays. */
static void picture_deeds(void) { while (pictured < deed_count) picture_deed(&deeds[pictured++], 1); }
/* The film and the way back go through the same moments. */
static int shown_step;
static void undo(int s) {
  const int traced_ = s < step_now ? moments[s + 1].trace : trace_count, did = s < step_now ? moments[s + 1].deed : deed_count;
  for (int i = traced_; i-- > moments[s].trace;) { const trace *t = &traces[i]; if (t->before >= 0) write_pose(t->solid, traces[t->before].at, traces[t->before].turn); }
  for (int i = did; i-- > moments[s].deed;) picture_deed(&deeds[i], 0);
}
static void redo(int s) {
  const int traced_ = s < step_now ? moments[s + 1].trace : trace_count, did = s < step_now ? moments[s + 1].deed : deed_count;
  for (int i = moments[s].deed; i < did; i++) picture_deed(&deeds[i], 1);
  for (int i = moments[s].trace; i < traced_; i++) write_pose(traces[i].solid, traces[i].at, traces[i].turn);
}
static void show_time(float step) {
  const int to = (int)step;
  while (shown_step > to) undo(shown_step--);
  while (shown_step < to && shown_step < step_now) redo(++shown_step);
  const float part_ = step - to;
  if (to >= step_now) return;
  const int end = to + 1 < step_now ? moments[to + 2].trace : trace_count;
  for (int i = moments[to + 1].trace; i < end; i++) { const trace *t = &traces[i]; if (t->before >= 0) between_poses(traces[t->before].at, traces[t->before].turn, t->at, t->turn, part_, t->solid); }
}

/* What flies off. */
static float puffs_[32][4]; static int puff_count_;
static void puff(vec at, float much) { if (puff_count_ < 32) memcpy(puffs_[puff_count_++], (float[]){at.x, at.y, at.z, much}, 16); }
static int bit_next;
static void fling(vec at, vec way, int many, float size, const float *colour, int kind, float wide_) {
  for (int i = 0; i < many; i++) {
    const vec aside = {any() - 0.5f, any() - 0.5f, any() - 0.5f}; const float fast = 0.25f + 0.9f * any();
    const int n = bit_next++ % MOST_BITS;
    bits[n] = (bit_){add(at, scale(aside, 0.05f)), (float)step_now / RATE + 0.004f * i / many, add(scale(way, fast), scale(aside, length_of(way) * wide_)), size * (0.4f + 1.2f * any() * any()), {colour[0], colour[1], colour[2]}, kind};
    TOUCH(fresh_bits, n, n + 1);
    if (bits_used < n + 1) bits_used = n + 1;
  }
}

/* Sound: every thing speaks as what it is made of (struck.h). */
static pthread_mutex_t sound_lock = PTHREAD_MUTEX_INITIALIZER; static atomic_int sound_ended;
static void sound_step(float *stereo, int first) { (void)first; struck_mix(stereo, SPEAKER_TICK), noises(stereo, SPEAKER_TICK); }
static speaker_world sound_world = {sound_step, &sound_lock, &sound_ended, 2048};
static struck_thing sound_of_cell(int n) {
  static const struck_stuff stuff[MATERIALS] = {[GLASS] = STRUCK_GLASS, [PLASTER] = STRUCK_PLASTERBOARD, [WOOD] = STRUCK_CHIPBOARD, [LACQUERED] = STRUCK_WOOD, [PLASTIC] = STRUCK_PLASTIC, [METAL] = STRUCK_STEEL, [CERAMIC] = STRUCK_PORCELAIN, [SCREEN] = STRUCK_GLASS, [ALU] = STRUCK_ALUMINIUM, [CONCRETE] = STRUCK_CARPET, [BRICK] = STRUCK_STONE, [CARD] = STRUCK_BOOK, [PILE] = STRUCK_CARPET, [RUBBER] = STRUCK_RUBBER, [PAPER] = STRUCK_BOOK, [LAMP] = STRUCK_GLASS};
  const cell_ *c = &cells[n]; const vec d = sub(c->top, c->low);
  return (struck_thing){stuff[c->material], solids[c->body].held ? STRUCK_HELD : STRUCK_LOOSE, {fmaxf(d.x, 0.004f), fmaxf(d.y, 0.004f), fmaxf(d.z, 0.004f)}};
}
static void sound_hit(int a, int b, float speed, vec at, float when) {
  const struck_thing x = sound_of_cell(a), y = b >= 0 ? sound_of_cell(b) : (struck_thing){STRUCK_STEEL, STRUCK_LOOSE, {0.03f, 0.03f, 0.11f}};
  struck_hit(a + 1, &x, NULL, b >= 0 ? b + 1 : 0, &y, NULL, speed, (float[]){at.x, at.y, at.z}, when);
}

/* A blow: the cells give way (cells.h), and what flies, sounds and shakes with it. */
static int dents;
static void dent(int c, vec at, vec way, float hard, float size) { /* Sheet metal gives: the picture's points move, the body stays what it was. */
  if (!things[cells[c].thing].bends || dents == 64) return;
  const solid *s = &solids[cells[c].body]; const vec p = into(s, at), d = scale(unturned(s->turn, unit(way)), 0.034f * powf(hard, 0.7f));
  const int n = 60 + 3 * dents++;
  set(n, p.x, p.y, p.z, 0.055f + 1.9f * size + 0.02f * hard), set(n + 1, d.x, d.y, d.z, (float)step_now / RATE), set(n + 2, cells[c].thing + 1, 0, 0, 0);
}
static float crumbs = 1; /* What part of its crumbs a break throws. */
static float kick, stop; /* Of the eye; seconds the tool stands still in what it met. */
static void hurt_machine(int which, float hard), wall_breaks(float hard);
static void ceiling_shakes(vec at, float far) { /* Its panels let go, one after the other. */
  for (int i = 0; i < solid_count; i++) { solid *s = &solids[i]; if (!s->held || !s->count) continue;
    const cell_ *c = &cells[s->cells[0]]; const int pattern = things[c->thing].pattern; if (pattern != 8 && pattern != 17 && !(pattern == 6 && c->low.y > 2.68f)) continue;
    const float off = hypotf(c->middle.x - at.x, c->middle.z - at.z); if (off > far || any() < off / far * 0.75f) continue;
    const float when = 8 + 70 * off + 30 * any(); for (int k = 0; k < s->bond_count; k++) if (s->bonds[k].b < 0 && !s->bonds[k].fuse) s->bonds[k].fuse = when + (k & 1 ? 14 * any() : 0); }
}
static int blow(int which, vec at, vec push, float hard, float size, int by_hand) {
  if (things[cells[which].thing].pattern == 29) { b3Body_ApplyLinearImpulse(solids[cells[which].body].id, b3(scale(push, 0.03f)), b3(at), true); return 0; } /* A cable gives. */
  const int stuff = cells[which].material, pattern = things[cells[which].thing].pattern; const vec away = scale(push, -0.22f);
  const struck_thing sounds = sound_of_cell(which); const int fresh = things[cells[which].thing].since < 0;
  if (by_hand || hard > 0.4f) dent(which, at, push, by_hand ? hard : hard * 0.5f, size);
  const int made = strike_cell(which, at, push, hard, size); hurt_machine(which, by_hand ? fmaxf(hard, 0.3f) : hard * 0.25f); if (pattern == 30) wall_breaks(hard);
  if (by_hand) sound_hit(which, -1, length_of(push) * 0.8f, at, 0);
  if (made > 1) struck_break(&sounds, made, (float[]){at.x, at.y, at.z}, 0);
  static const float chalk[] = {0.82f, 0.80f, 0.76f}, wood_[] = {0.72f, 0.52f, 0.30f}, dark_[] = {0.03f, 0.03f, 0.035f}, clear_[] = {0.55f, 0.72f, 0.66f}, white_[] = {0.8f, 0.79f, 0.75f};
  const int many = (int)(fminf(hard, 2) * 26 * crumbs);
  if (stuff == GLASS || stuff == LAMP) fling(at, scale(push, 0.4f), many * 4, 0.0035f, clear_, 2, 0.5f), fling(at, away, many * 2, 0.003f, clear_, 2, 0.9f);
  if (stuff == PLASTER) fling(at, away, many * 3, 0.0045f, chalk, 0, 0.7f), puff(add(at, scale(away, 0.05f)), 0.34f * fminf(hard, 1.5f));
  if (stuff == BRICK) {
    static const float red_[] = {0.42f, 0.17f, 0.10f}; const float r = 0.07f + 1.25f * size + 0.1f * hard;
    fling(at, away, many * 3, 0.007f, red_, 0, 0.8f), fling(at, scale(push, 0.35f), many * 3, 0.007f, red_, 0, 0.7f), fling(at, away, many * 2, 0.0045f, chalk, 0, 0.9f);
    for (int i = 0; i < (r > 0.4f ? 7 : 1); i++) puff(add(at, at3(r * (any() - 0.5f), r * (any() - 0.5f), r * (any() - 0.5f))), 0.14f * fminf(hard, 1.8f));
  }
  if (made && size > 0.2f && (stuff == BRICK || stuff == PLASTER)) ceiling_shakes(at, 1.9f);
  if (stuff == PLASTER && size > 0.2f) for (int i = 0; i < 6; i++) puff(add(at, at3(0.5f * (any() - 0.5f), 0.7f * (any() - 0.5f), 0.7f * (any() - 0.5f))), 0.18f), fling(at, scale(push, i & 1 ? 0.4f : -0.25f), 60, 0.006f, chalk, 0, 0.9f);
  if (solids[cells[which].body].held && made && (stuff == METAL || stuff == WOOD)) wall_struck = step_now;
  if (stuff == WOOD && by_hand) fling(at, add(away, at3(0, 1.2f, 0)), many * 2, 0.006f, wood_, 0, 0.8f), puff(at, 0.12f * hard);
  if (stuff == PLASTIC) fling(at, away, many, 0.004f, dark_, 0, 0.9f);
  if (stuff == CONCRETE && hard > 0.25f) fling(at, add(away, at3(0, 0.8f, 0)), many * 2, 0.0055f, pattern == 2 ? dark_ : (const float[]){0.42f, 0.41f, 0.38f}, 0, 0.9f), puff(at, 0.12f * fminf(hard, 1.5f));
  if (stuff == CLOTH && hard > 0.25f && pattern == 12) fling(at, add(away, at3(0, 0.5f, 0)), many, 0.010f, white_, 0, 1.4f); /* What it is stuffed with. */
  if (stuff == PAPER && hard > 0.25f) fling(at, add(away, at3(0, 1.5f, 0)), many, 0.020f, white_, 0, 2.2f);
  if (stuff == CARD) fling(at, away, many, 0.007f, wood_, 0, 1.1f);
  if (stuff == PILE) { fling(at, add(away, at3(0, 0.6f, 0)), many, 0.006f, dark_, 0, 0.9f), puff(at, 0.05f * fminf(hard, 1.5f));
    for (int i = 0; i < solid_count; i++) { solid *s = &solids[i]; if (!s->held || !s->count || cells[s->cells[0]].material != PILE) continue; const vec m = cells[s->cells[0]].middle; const float off = hypotf(m.x - at.x, m.z - at.z); /* The next ones come up with it. */
      if (off < 0.35f + 0.55f * fminf(hard, 2) && any() < 0.85f - 0.4f * off) tear_off(i, at3(1.2f * (m.x - at.x), (1.2f + any()) * fminf(hard, 2), 1.2f * (m.z - at.z))); } }
  if (stuff == CERAMIC) fling(at, away, many, 0.003f, white_, 0, 0.9f);
  if (stuff == SCREEN) fling(at, away, many * 2, 0.003f, clear_, 2, 0.8f);
  if (pattern == 5 && fresh) fling(at, add(away, at3(0, 1.5f, 0)), 90, 0.0022f, white_, 1, 1.3f);
  if ((stuff == METAL || stuff == ALU) && by_hand) fling(at, away, 14, 0.0016f, white_, 1, 0.9f);
  /* The air it moves lifts paper. */
  if (by_hand) for (int i = 0; i < sheet_count; i++) {
    const solid *s = &solids[sheets[i]]; const vec d = sub(from3(b3Body_GetWorldCenterOfMass(s->id)), at); const float far = length_of(d);
    if (far > 0.75f) continue;
    const float much = b3Body_GetMass(s->id) * hard * (1 - far / 0.75f) * (1.5f + 2.5f * any());
    b3Body_ApplyLinearImpulse(s->id, b3(add(scale(unit(add(d, at3(0, 0.25f, 0))), much), at3(0, much * 0.9f, 0))), b3Body_GetWorldPoint(s->id, (b3Vec3){0, 0, 0}), true);
    b3Body_SetAngularVelocity(s->id, (b3Vec3){9 * (any() - 0.5f), 9 * (any() - 0.5f), 9 * (any() - 0.5f)});
  }
  return made;
}
static vec wet_at; static float wet_since = -1;
/* Paper glides: across itself the air holds it, along itself hardly. And the bottle runs out through what is broken of it. */
static void air_and_water(void) {
  for (int i = 0; i < sheet_count; i++) {
    const solid *s = &solids[sheets[i]]; if (!b3Body_IsAwake(s->id)) continue;
    const vec v = from3(b3Body_GetLinearVelocity(s->id)), n = turned(s->turn, at3(0, 1, 0)); const float across = dot(v, n);
    if (length_of(v) < 0.25f) continue;
    const vec aside = scale(at3(n.x, 0, n.z), n.y * fminf(1.5f, -v.y) * 0.16f);
    b3Body_SetLinearVelocity(s->id, b3(add(sub(v, scale(n, across * 0.16f)), v.y < 0 ? aside : at3(0, 0, 0))));
  }
  const thing *t = &things[bottle_thing];
  if (t->since < 0 || water <= 0) return;
  if (wet_since < 0) wet_since = (float)step_now / RATE;
  vec from = {0}; int parts = 0; /* The middle of what is left of it. */
  for (int i = 0; i < cell_count; i++) if (cells[i].alive && cells[i].thing == bottle_thing && cells[i].volume > 4e-5f) from = add(from, onto(&solids[cells[i].body], cells[i].middle)), parts++;
  if (!parts) { water = 0; return; }
  from = scale(from, 1.f / parts);
  if (water == 1) wet_at = at3(from.x, 0, from.z);
  static const float clear_[] = {0.45f, 0.62f, 0.75f};
  fling(add(from, at3(0, -0.12f, 0)), at3(-0.7f * (0.3f + water), -0.4f, 0.3f * (any() - 0.5f)), (int)(4 + 26 * water), 0.011f, clear_, 2, 0.9f), water -= 0.0055f;
}
/* A length of pipe that is off its bracket leaves the next ones open. */
static void pipes_run(void) {
  static const float water_[] = {0.55f, 0.68f, 0.78f}; static float opened_[24];
  if (step_now < 2) memset(opened_, 0, sizeof opened_);
  for (int i = 0; i < pipe_count; i++) {
    const solid *s = &solids[pipes[i]]; if (s->held) continue;
    if (opened_[i] == 0) opened_[i] = step_now; const float since = (step_now - opened_[i]) / RATE; if (since > 14 || step_now % 2) continue;
    const float z = HALL_Z + 0.48f + (i % 9) * 0.955f, y = 2.28f + 0.12f * (i / 9), much = expf(-since * 0.12f);
    for (int e = -1; e < 2; e += 2) { const int next = i + e; if (next / 9 != i / 9 || next < 0 || !solids[pipes[next]].held) continue; fling(at3(5.70f, y, z + e * 0.47f), at3(-3.2f * much, 0.5f, -e * 2.4f * much), 9, 0.010f, water_, 2, 0.35f); if (i < 9 && step_now % 12 == 0) puff(at3(5.6f, y, z), 0.16f * much); }
  }
}
static void one_step(void) {
  step_now++;
  if (step_now + 2 >= moment_room) moments = realloc(moments, (moment_room = moment_room * 2 + 8192) * sizeof *moments);
  moments[step_now] = (moment){trace_count, deed_count};
}
static int landed_steps = 1; /* How many sixtieths the last one had. */
static double physics_time; static int physics_most, fell_apart;
enum { MOST_BALLS = 16 };
static int balls[MOST_BALLS], ball_count; static vec ball_had[MOST_BALLS]; static int ball_goes[MOST_BALLS]; /* What is thrown, how fast it was, and for how many steps nothing stops it. */
static unsigned char by_falling[MOST_THINGS]; /* How often each broke without a hand in it. */
static void crane_on(void), crane_links(void), crane_through(int made); static int crane_ball(void), crane_stuck(void); static vec crane_wants(void); static void swing_on(float seconds, int button, vec wish);
/* Where one step of Box3D takes 7 ms and more it runs beside the picture, and until it has LANDED nothing else touches the world; the eye, the feet and the
 * tool in the hand go on. Where pictures come late anyway only from 30 ms on: there a step to a picture is too few, and all falls slower. */
static int quick; /* Pictures come as fast as the screen shows them. */
#ifndef TWICE
#define TWICE 300
#endif
#ifndef EAGER
#define EAGER 1.3f
#endif
/* Who touches whom is found once a step and is more than half of its time. Where more than TWICE pieces fall, one step does two sixtieths, each solved as
 * finely as before; the film has the middle too. */
static int hand_presses; static vec hand_wish;
static struct { pthread_t runs; pthread_mutex_t lock; pthread_cond_t turn; int apart, flies, goes, done, awake, steps, beside; double took, landed, every; } step_ = {.lock = PTHREAD_MUTEX_INITIALIZER, .turn = PTHREAD_COND_INITIALIZER};
static void step_world(void) { const double t = now(); b3World_Step(world, (float)step_.steps / RATE, step_.awake > 600 ? 2 * step_.steps : 4), step_.took = now() - t; }
static void *step_beside(void *unused) {
  pthread_mutex_lock(&step_.lock);
  for (;;) {
    while (!step_.goes) pthread_cond_wait(&step_.turn, &step_.lock);
    step_.goes = 0, pthread_mutex_unlock(&step_.lock), step_world(), pthread_mutex_lock(&step_.lock);
    step_.done = 1, pthread_cond_broadcast(&step_.turn);
  }
  return unused;
}
static int step_done(void) { pthread_mutex_lock(&step_.lock); const int is = step_.done; pthread_mutex_unlock(&step_.lock); return is; }
/* What stands in the way of a ball of half a ton gives, whatever it is made of; no contact is waited for. */
static int post_struck(int i, vec at, vec v); static void frame_step(void);
static void opens_wall(int q) {
  const solid *b = &solids[balls[q]]; const vec v = balls[q] == crane_ball() && length_of(ball_had[q]) < 1.2f ? scale(crane_wants(), 4) : ball_had[q], at = add(b->at, scale(v, 1.5f / RATE)); const float r = cells[b->cells[0]].top.y, fast = length_of(v), hard = fminf(3, 0.5f * fast); int came = 0, went = 0;
  for (int i = 0; i < 7; i++) { const vec o = at3(posts[i][0] - at.x, 0, posts[i][1] - at.z); if (length_of(o) < r + 0.20f && dot(o, v) > 0 && post_struck(i, at, v)) went = 1, came += 40; }
  if (at.y < r + 0.06f) for (int i = 0; i < solid_count; i++) { const solid *s = &solids[i]; if (s->held && s->count && cells[s->cells[0]].material == PILE && hypotf(cells[s->cells[0]].middle.x - at.x, cells[s->cells[0]].middle.z - at.z) < 0.35f) tear_off(i, add(scale(v, 0.3f), at3(0, 1.5f, 0))); }
  for (int body = 0, all = solid_count; body < all; body++) {
    int met[10], many = 0; if (!solids[body].held || !solids[body].count || cells[solids[body].cells[0]].material == PILE) continue;
    for (int k = 0; k < solids[body].count && many < 10; k++) { const cell_ *c = &cells[solids[body].cells[k]]; int had = c->material == CONCRETE || off_cell(c, at) > 0.92f * r; for (int z = 0; z < many; z++) had |= cells[met[z]].thing == c->thing; if (!had) met[many++] = solids[body].cells[k]; }
    for (int z = 0; z < many; z++) {
      const cell_ *c = &cells[met[z]]; if (!c->alive || c->body != body) continue;
      const vec on = at3(fmaxf(c->low.x, fminf(c->top.x, at.x)), fmaxf(c->low.y, fminf(c->top.y, at.y)), fmaxf(c->low.z, fminf(c->top.z, at.z))); went = 1;
      if (!materials[c->material].reach && c->material != BRICK) tear_off(body, scale(v, 0.5f)), wall_struck = step_now, came += 9; else came += blow(met[z], on, scale(v, 0.7f), hard, 0.85f * r, 0);
    }
  }
  if (went) ball_goes[q] = 5, crane_through(came);
}
static void start_step(void) { /* The tool has done its part. */
  const double t = now();
  air_and_water(), pipes_run(), crane_on(), frame_step();
  for (int i = 0; i < ball_count; i++) ball_had[i] = from3(b3Body_GetLinearVelocity(solids[balls[i]].id));
  step_.awake = b3World_GetAwakeBodyCount(world), much_falls = step_.awake > MUCH, step_.steps = 1 + (step_.awake > TWICE), physics_time += now() - t;
  if ((step_.beside = step_.apart && step_.awake > 150 && step_.took > (quick || step_.steps == 2 ? 0.007 : 0.03))) pthread_mutex_lock(&step_.lock), step_.done = 0, step_.goes = step_.flies = 1, pthread_cond_broadcast(&step_.turn), pthread_mutex_unlock(&step_.lock);
  else step_world();
}
static void land_step(void) { /* What comes of it. */
  if (step_.flies) { pthread_mutex_lock(&step_.lock); while (!step_.done) pthread_cond_wait(&step_.turn, &step_.lock); step_.flies = 0, pthread_mutex_unlock(&step_.lock); }
  const double t = now();
  if (step_.beside) step_.every = t - step_.landed < 0.3 ? 0.6 * step_.every + 0.4 * (t - step_.landed) : step_.took, step_.landed = t;
  const b3BodyEvents moved = b3World_GetBodyEvents(world);
  for (int i = 0; i < mover_count; i++) { const int n = movers[i]; was_at[n] = solids[n].at, memcpy(was_turn[n], solids[n].turn, 16), write_pose(n, solids[n].at, solids[n].turn); }
  mover_count = 0;
  if (step_.steps == 2) { /* The middle, for the film. */
    for (int i = 0; i < moved.moveCount; i++) {
      const b3BodyMoveEvent *e = &moved.moveEvents[i]; const int n = (int)(intptr_t)e->userData - 1; if (n < 0) continue;
      solid *s = &solids[n]; const solid was = *s;
      s->at = between_two(was.at, was.turn, from3(e->transform.p), (const float *)&e->transform.q, 0.5f, s->turn), trace_solid(n), s->at = was.at, memcpy(s->turn, was.turn, 16);
    }
    one_step();
  }
  for (int i = 0; i < moved.moveCount; i++) {
    const b3BodyMoveEvent *e = &moved.moveEvents[i]; const int n = (int)(intptr_t)e->userData - 1;
    if (n < 0) continue;
    solid *s = &solids[n];
    was_at[n] = s->at, memcpy(was_turn[n], s->turn, 16);
    s->at = from3(e->transform.p), memcpy(s->turn, &e->transform.q, 16);
    movers[mover_count++] = n, trace_solid(n);
    if (!s->count) continue;
    /* One shard that trembles, wedged in a heap, would keep a thousand pieces awake. */
    const vec here = onto(s, cells[s->cells[0]].middle);
    /* So would a plate that rattles by a hand's breadth between two others, for two seconds. */
    if (length_of(sub(here, s->stays)) > 0.12f) s->stays = here, s->stays_since = step_now;
    if (step_now - s->stays_since > 2 * RATE) { if (s->calmed < 2) s->calmed = 2, b3Body_SetSleepThreshold(s->id, 30), b3Body_SetAngularDamping(s->id, 20), b3Body_SetLinearDamping(s->id, 6); }
    else if (length_of(sub(here, s->rests)) > 0.02f) { s->rests = here, s->rests_since = step_now; if (s->calmed) s->calmed = 0, b3Body_SetSleepThreshold(s->id, CALM), b3Body_SetAngularDamping(s->id, 0.15f), b3Body_SetLinearDamping(s->id, 0); }
    else if (!s->calmed && step_now - s->rests_since > RATE) s->calmed = 1, b3Body_SetSleepThreshold(s->id, 3), b3Body_SetAngularDamping(s->id, 8);
    if (s->at.y < -9) b3Body_Disable(s->id); /* Out of the window. */
    const vec spin = from3(b3Body_GetAngularVelocity(s->id)); const float turns = length_of(spin);
    if (!(turns < 1e6f) || !(length_of(s->at) < 1e3f)) s->at = was_at[n], memcpy(s->turn, was_turn[n], 16), b3Body_Disable(s->id);
    else if (turns > 45) b3Body_SetAngularVelocity(s->id, b3(scale(spin, 45 / turns)));
  }
  /* A blind is torn off by a ball that goes through it, and a pane bursts, even if the ball meets its frame first. */
  for (int q = 0; q < ball_count; q++) if (length_of(ball_had[q]) > 2) {
    const vec m = solids[balls[q]].at; const float r = cells[solids[balls[q]].cells[0]].top.y; int burst = -1;
    for (int i = 0; i < cell_count; i++) if ((cells[i].material == ALU || cells[i].material == GLASS) && cells[i].alive && solids[cells[i].body].held) {
      const vec l = add(solids[cells[i].body].at, cells[i].low), h = add(solids[cells[i].body].at, cells[i].top), back = sub(was_at[balls[q]], m);
      float least = 9; /* Of all the way it came in this step. */
      for (int k = 0; k < 5; k++) { const vec p = add(m, scale(back, k / 4.f)); least = fminf(least, length_of(sub(p, at3(fmaxf(l.x, fminf(h.x, p.x)), fmaxf(l.y, fminf(h.y, p.y)), fmaxf(l.z, fminf(h.z, p.z)))))); }
      if (least >= r) continue;
      if (cells[i].material == ALU) tear_off(cells[i].body, scale(ball_had[q], 0.5f)); else if (length_of(sub(h, l)) > 0.3f) burst = i;
    }
    if (burst >= 0 && blow(burst, m, scale(ball_had[q], 0.7f), fminf(3, 0.05f * length_of(ball_had[q]) * sqrtf(b3Body_GetMass(solids[balls[q]].id))), 0.05f, 0)) ball_goes[q] = 9;
  }
  for (int q = 0; q < ball_count; q++) if (cells[solids[balls[q]].cells[0]].top.y > 0.2f && (length_of(ball_had[q]) > 1.2f || (balls[q] == crane_ball() && crane_stuck()))) opens_wall(q);
  /* What strikes something hard enough breaks there; the rest is heard. */
  static struct { int a, b; vec at, way; float speed; } hit[96]; int hits = 0;
  const b3ContactEvents met = b3World_GetContactEvents(world);
  for (int i = 0; i < met.hitCount && hits < 96; i++) {
    const b3ContactHitEvent *e = &met.hitEvents[i];
    if (!b3Shape_IsValid(e->shapeIdA) || !b3Shape_IsValid(e->shapeIdB)) continue;
    hit[hits].a = (int)(intptr_t)b3Shape_GetUserData(e->shapeIdA) - 1, hit[hits].b = (int)(intptr_t)b3Shape_GetUserData(e->shapeIdB) - 1;
    hit[hits].at = from3(e->point), hit[hits].way = from3(e->normal), hit[hits++].speed = e->approachSpeed;
  }
  /* Half as many steps see fewer blows: each cracks a little more, so that as much breaks. */
  const float eager = step_.steps == 2 ? EAGER : 1; int broke = 0, heard = 0;
  for (int i = 0; i < hits; i++) {
    const int two[2] = {hit[i].a, hit[i].b};
    if (two[0] < 0 || two[1] < 0) continue;
    for (int q = 0; q < ball_count; q++) for (int k = 0; k < 2; k++) if (cells[two[k]].body == balls[q]) { const cell_ *met = &cells[two[1 - k]]; if (met->material == CONCRETE) ball_goes[q] = 0; else if (solids[met->body].held) { if (ball_goes[q] < 5) ball_goes[q] = 5; } } /* What is thin and fixed does not stop it either. */
    if (heard < 20 && hit[i].speed > 0.5f) sound_hit(two[0], two[1], hit[i].speed, hit[i].at, heard * 0.8f / 60 / 20), heard++;
    for (int k = 0; k < 2 && broke < 5 * step_.steps; k++) {
      const cell_ *c = &cells[two[k]]; const material *m = &materials[c->material];
      if (!c->alive || c->ghost || hit[i].speed * eager < m->fragile) continue;
      const vec d = sub(c->top, c->low); const float long_ = fmaxf(d.x, fmaxf(d.y, d.z));
      const int glass = c->material == GLASS || c->material == SCREEN || c->material == LAMP;
      if (long_ < (glass ? 0.16f : 2.2f * m->smallest)) continue;
      const cell_ *o = &cells[two[1 - k]]; const float weighs = solids[o->body].held ? 4 : b3Body_GetMass(solids[o->body].id), own = solids[c->body].held ? 4 : b3Body_GetMass(solids[c->body].id);
      const float heavy = b3Body_GetType(solids[o->body].id) == b3_dynamicBody ? weighs : 0; /* A ball, a piano: a blow like a tool's. */
      const float hard = heavy > 4 && hit[i].speed > 2 ? fminf(3, 0.05f * eager * hit[i].speed * sqrtf(heavy)) : fminf(1.2f, 0.10f * eager * hit[i].speed * sqrtf(fminf(weighs, own) + 0.02f));
      if (hard < (glass && solids[c->body].held ? 0.10f : 0.02f)) continue;
      const vec push = scale(hit[i].way, (k ? 1 : -1) * hit[i].speed * (heavy > 4 ? 0.7f : 0.25f));
      if (c->material == LACQUERED && hit[i].speed > 2.5f) { static int last; if (step_now - last > 14 || step_now < last) last = step_now, piano_fell = fminf(1.6f, hit[i].speed * 0.16f); }
      int sent = 0; for (int q = 0; q < ball_count; q++) sent |= balls[q] == o->body;
      if (by_falling[c->thing] >= (sent ? 120 : 10)) continue; /* A thing that has fallen to pieces is left in them; a ball breaks it further. */
      by_falling[c->thing]++, broke++;
      const int fixed = solids[c->body].held > 0, other = o->body; const float r = sent ? o->top.y : 0; /* A ball makes a hole it fits through. */
      const int came = blow(two[k], hit[i].at, push, hard, r > 0.2f || (r > 0 && c->material == BRICK) ? 0.85f * r : heavy > 4 && hit[i].speed > 2 ? 0.05f : 0.006f, 0);
      if (came && fixed)
        for (int q = 0; q < ball_count; q++) if (balls[q] == other) ball_goes[q] = 9; /* What gives way does not stop it. */
    }
  }
  for (int i = 0; i < ball_count; i++) if (ball_goes[i] > 0) { 
    solid *s = &solids[balls[i]]; const vec v = scale(ball_had[i], 0.985f); ball_goes[i] -= step_.steps; const vec on = add(was_at[balls[i]], scale(v, (float)step_.steps / RATE)); int post = 0; for (int k = 0; k < 7; k++) post |= !frame_[k].gone && hypotf(on.x - posts[k][0], on.z - posts[k][1]) < cells[s->cells[0]].top.y + 0.13f;
    if (post) { ball_goes[i] = 0; continue; }
    s->at = on;
    b3Body_SetTransform(s->id, b3(s->at), b3Body_GetRotation(s->id)), b3Body_SetLinearVelocity(s->id, b3(v)), trace_solid(balls[i]);
  }
  for (int i = 0; i < step_.steps; i++) burn_fuses();
  if (wall_struck >= 0 && step_now > wall_struck + 6) { if (step_now % 5 == 0) unhang(); if (step_now > wall_struck + 90) wall_struck = -1; }
  crane_links();
  if (step_.steps == 2) swing_on(1.f / RATE, hand_presses, hand_wish);
  fell_apart += broke;
  landed_steps = step_.steps, physics_time += now() - t + step_.took;
}
static void move_all(void) { start_step(), land_step(); }

static void turn_from(vec x, vec y, vec z, float *q); static float shake_speed[3];
#include "machines.h"
#include "desk.h"
static void other_boxes(void) { desk_runs(); }
static void wall_breaks(float hard) {
  if (!wall_.broken) { pthread_mutex_lock(&wires), wall_.broken = 1, pthread_mutex_unlock(&wires); for (int i = 0; i < cable_count; i++) if (cables[i].to == WALL) { cables[i].fuse = cables[i].count; if (cables[i].from != NOBODY) reader_gone = WALL; } }
  if (hard < 0.6f || wall_.fell) return;
  /* Off its bars it falls, and pulls its cables along. */
  solid *s = &solids[wall_.solid]; int kept = 0; wall_.fell = 1;
  for (int i = 0; i < s->bond_count; i++) { const bond b = s->bonds[i]; if (b.b < 0 || (cells[b.a].thing == wall_.bars) == (cells[b.b].thing == wall_.bars)) s->bonds[kept++] = b; }
  s->bond_count = kept, part(wall_.solid, wall_.in[0], at3(0, -0.2f, 0.5f), 2), wall_.solid = cells[wall_.frame].body;
  for (int i = 0; i < cable_count; i++) if (cables[i].to == WALL) { cable *c = &cables[i]; if (c->joined[c->count] && b3Joint_IsValid(c->joint[c->count])) b3DestroyJoint(c->joint[c->count], true); c->settles = step_now + 60, plug(c, 1, WALL); }
}
#include "tools.h"
#include "choice.h"

/* Hands: keys that are down, a mouse that looks, fingers. */
static struct { float turn, tilt, x, y; int button, tapped, captured, held, choose, film, again, grab, types, leave, width, height, phone; float point; int walks[4], wheel, moved_mouse; float stride[2]; /* HELD: a finger that stays. STRIDE: two fingers walk. */ } in = {.point = 1, .choose = -1};
static uint64_t mouse_lease, touch_lease;
static void read_hands(void) {
  static int let_go; static float x, y; static struct { uint32_t id; float x, y, moved; double since; float from_x, from_y; } finger; static int fingers;
  dolly_input_event e; static double tap_time;
  while (dolly_input_next_event(mouse_lease, &e, 0) == 1) {
    const int press = e.action == DOLLY_KEY_ACTION_PRESS, let = e.action == DOLLY_KEY_ACTION_RELEASE;
    if (e.type == DOLLY_INPUT_EVENT_SURFACE && e.x > 0 && e.y > 0) {
      const float fit = fminf(1, fminf(4096.f / e.x, 2304.f / e.y)); const uint32_t s = e.reserved[0];
      in.width = e.x * fit, in.height = e.y * fit, in.point = s / 1000.f * fit, in.phone |= s >= 2000 && fminf(e.x, e.y) * 1000 / s < 500;
    }
    if (talks && (e.type == DOLLY_INPUT_EVENT_DROPPED || e.type == DOLLY_INPUT_EVENT_FOCUS || e.type == DOLLY_INPUT_EVENT_POINTER_CAPTURE || (e.type != DOLLY_INPUT_EVENT_KEY && (e.action == DOLLY_POINTER_ACTION_PRESS || e.action == DOLLY_POINTER_ACTION_RELEASE)))) fprintf(stderr, "  hand: event %d, action %d, held %d, captured %d\n", e.type, e.action, in.button, in.captured);
    if (e.type == DOLLY_INPUT_EVENT_DROPPED || (e.type == DOLLY_INPUT_EVENT_FOCUS && !e.action)) memset(in.walks, 0, sizeof in.walks), in.button = 0;
    if (e.type == DOLLY_INPUT_EVENT_POINTER_CAPTURE) in.captured = e.action, in.tapped |= e.action && now() - tap_time > 0.6, in.button = e.action && !let_go, let_go = 0; /* The press that captures comes only as this, sometimes after its release. */
    if (e.type == DOLLY_INPUT_EVENT_POINTER_CAPTURE && in.tapped) tap_time = now();
    if (e.type == DOLLY_INPUT_EVENT_POINTER_MOTION && in.captured) in.turn += e.x * 1e-3f, in.tilt += e.y * 1e-3f, in.moved_mouse = 1;
    if (e.type == DOLLY_INPUT_EVENT_SCROLL && e.y) in.wheel += e.y > 0 ? 1 : -1;
    if (e.type == DOLLY_INPUT_EVENT_KEY && desk_.types) {
      if (let) continue;
      if (e.key_length == 3 && !memcmp(e.data, "Tab", 3)) in.types = 1; else desk_key((const char *)e.data, e.key_length);
      continue;
    }
    if (e.type == DOLLY_INPUT_EVENT_KEY && e.key_length) {
      if (press && e.key_length == 5 && !memcmp(e.data, "Enter", 5)) in.types = 1; /* Tab only stands up: who presses it standing does not want to type. */
      const char c = e.key_length == 1 ? e.data[0] | (e.data[0] >= 'A' && e.data[0] <= 'Z' ? 32 : 0) : 0;
      const char *keys = "wsad"; const char *at = c ? strchr(keys, c) : NULL; int way = at ? (int)(at - keys) : -1;
      if (e.key_length > 5 && !memcmp(e.data, "Arrow", 5)) way = e.data[5] == 'U' ? 0 : e.data[5] == 'D' ? 1 : e.data[5] == 'L' ? 2 : 3;
      if (way >= 0) in.walks[way] = !let;
      if (press && c >= '1' && c < '1' + TOOLS) in.choose = c - '1';
      if (press && c == 'f') in.film = 1;
      if (press && c == 'r') in.again = 1;
      if (press && c == 'q') in.leave = 1;
      if (press && c == 'e') in.grab = 1;
    }
    if (e.type != DOLLY_INPUT_EVENT_POINTER) continue;
    if (e.action == DOLLY_POINTER_ACTION_PRESS && e.flags >> 8 == 0) in.button = 1, in.tapped = 1;
    if (e.action == DOLLY_POINTER_ACTION_RELEASE) let_go = !in.captured, in.tapped |= !in.button && !in.captured && now() - tap_time > 0.6, in.button = 0; /* Where capture is refused, no press comes at all. */
    if (in.tapped) tap_time = now(); /* One press may come as three things: itself, its release, the capture. */
    x = e.x, y = e.y;
    if (!in.captured) in.x = x, in.y = y;
  }
  dolly_touch_record r[64];
  for (int n; touch_lease && (n = dolly_touch_read(touch_lease, r, 64, 0)) > 0;) for (int i = 0; i < n; i++) {
    in.phone = 1;
    if (r[i].phase == DOLLY_TOUCH_DOWN) { if (!fingers++) finger = (typeof(finger)){r[i].id, r[i].x, r[i].y, 0, now()}; else finger.from_x = finger.x, finger.from_y = finger.y, finger.moved = 1e6f; continue; }
    if (r[i].phase == DOLLY_TOUCH_MOVE) { if (r[i].id == finger.id) { const float dx = r[i].x - finger.x, dy = r[i].y - finger.y; finger.moved += fabsf(dx) + fabsf(dy), finger.x = r[i].x, finger.y = r[i].y; 
        if (in.held) in.x = finger.x, in.y = finger.y; /* The saw goes where the finger goes. */
        else if (fingers > 1) in.stride[0] = fmaxf(-1, fminf(1, (finger.from_y - finger.y) / in.point / 50)), in.stride[1] = fmaxf(-1, fminf(1, (finger.x - finger.from_x) / in.point / 50));
        else if (finger.moved > in.width * 0.02f) in.turn -= dx / in.point * 1.6f, in.tilt -= dy / in.point * 1.6f; } continue; }
    fingers = fingers > 0 ? fingers - 1 : 0;
    if (fingers < 2) in.stride[0] = in.stride[1] = 0;
    if (r[i].id == finger.id && r[i].phase == DOLLY_TOUCH_UP && finger.moved < in.width * 0.02f && !in.held) in.tapped = 1, in.x = finger.x, in.y = finger.y;
    if (r[i].id == finger.id || !fingers) in.held = 0;
  }
  if (fingers == 1 && !in.held && finger.moved < in.width * 0.02f && now() - finger.since > 0.25) in.held = in.tapped = 1, in.x = finger.x, in.y = finger.y, finger.moved = 1e6f;
}

static void look_about(void) {
  if (hypotf(in.turn, in.tilt) > 2) drag = unit((vec){in.turn, -in.tilt, 0});
  yaw += in.turn * 0.0021f, pitch = fminf(1.35f, fmaxf(-1.35f, pitch - in.tilt * 0.0021f)), in.turn = in.tilt = 0;
}

static uint64_t world_buffer, corner_buffer, cell_buffer, thing_buffer, pose_buffer, grid_buffer, probe_buffer, place_buffer, dust_buffer, bit_buffer, mark_buffer, ink_buffer, shade, seen, sampled, depth, beam, target_, haze_group, end_group, beam_size;
static layout haze_layout, end_layout;
static void resize(unsigned width, unsigned height, int kept) {
  static uint64_t made[16]; static int count;
  while (count) named(DOLLY_GPU_RELEASE, 16, made[--count]);
  beam_size = (uint64_t)((width + 1) / 2) * ((height + 1) / 2) * 32, made[count++] = beam = buffer(beam_size, STORAGE);
  seen = texture(width, height, HDR, TARGET | SAMPLED, 1), made[count++] = seen + 1, made[count++] = seen;
  sampled = texture(width, height, HDR, TARGET, 4), made[count++] = sampled + 1, made[count++] = sampled;
  depth = texture(width, height, DEPTH, TARGET, 4), made[count++] = depth + 1, made[count++] = depth;
  if (kept) target_ = texture(width, height, RGBA8, TARGET | 1, 1);
  const uint64_t dust_bytes = (uint64_t)(grid_size[0] / 2) * (grid_size[1] / 2) * (grid_size[2] / 2) * 8;
  made[count++] = haze_group = bind(&haze_layout, (uint64_t[]){world_buffer, dust_buffer, beam, seen, shade}, (uint64_t[]){sizeof words, dust_bytes, beam_size, 0, 0});
  made[count++] = end_group = bind(&end_layout, (uint64_t[]){world_buffer, beam, seen, mark_buffer, ink_buffer}, (uint64_t[]){sizeof words, beam_size, 0, sizeof marks, sizeof ink});
}
static void save(const char *path, unsigned width, unsigned height) {
  const uint32_t row = (width * 4 + 255) & ~255u; const uint64_t bytes = (uint64_t)row * height, back_ = buffer(bytes, MAP_READ), chunk = DOLLY_GPU_REPLY_BYTES / row * row;
  void *r = named(DOLLY_GPU_COPY_TEXTURE_TO_BUFFER, 72, back_);
  u32(r, 24, row), u32(r, 28, height), u64(r, 32, target_), u32(r, 60, width), u32(r, 64, height), u32(r, 68, 1), dolly_gpu_submit(&g), send();
  FILE *out = fopen(path, "wb"); if (!out) die(path);
  fprintf(out, "P6\n%u %u\n255\n", width, height), dolly_gpu_map(&g, back_, bytes), send();
  for (uint64_t done = 0; done < bytes; done += chunk) { const uint64_t part_ = bytes - done < chunk ? bytes - done : chunk; check(dolly_gpu_read(&g, back_, done, part_), "the picture"); for (uint64_t y = 0; y < part_ / row; y++) for (unsigned x = 0; x < width; x++) fwrite(g.reply + y * row + x * 4, 1, 3, out); }
  fclose(out);
}
#define SEND(BUFFER, WHAT, ROWS) do { if (WHAT.to > WHAT.from) upload(BUFFER, WHAT.from * sizeof *(ROWS), (ROWS) + WHAT.from, (WHAT.to - WHAT.from) * sizeof *(ROWS)); WHAT.from = WHAT.to = 0; } while (0)
/* Who strikes at nothing within reach means the nearest thing beside it: a screen first of all. Returns whether there is one, and where. */
static int seek(vec way, float reach, float cone, vec *there) {
  float best = 1e9f;
  for (int i = 0; i < cell_count; i++) {
    const cell_ *c = &cells[i]; if (!c->alive || c->ghost || c->material == CONCRETE || c->volume < 2e-5f) continue;
    const vec to = sub(onto(&solids[c->body], c->middle), eye); const float far = length_of(to); if (far > reach || far < 0.2f) continue;
    const float off = acosf(fminf(1, dot(to, way) / far)), counts = off + 0.15f * far - (c->material == SCREEN ? 0.4f : 0);
    if (off > cone || counts >= best) continue;
    const int c_ = cast(eye, scale(to, 1 + 0.1f / far)); if (c_ < 0 || cells[c_].thing != c->thing) continue;
    best = counts, *there = sees.at;
  }
  return best < 1e9f;
}
static void send_all(void) {
  SEND(corner_buffer, fresh_corners, corners); SEND(corner_buffer, fresh_glass, corners); SEND(place_buffer, fresh_places, places); SEND(cell_buffer, fresh_cells, cell_rows);
  if (wall_.top > wall_.low && !pthread_mutex_trylock(&wires)) { /* The picture waits for nobody: else it takes it next time. */ const int low = wall_.low, top = wall_.top; wall_.low = WALL_HIGH, wall_.top = 0; pthread_mutex_unlock(&wires); upload(cell_buffer, MOST_CELLS * sizeof *cell_rows + low * WALL_WIDE * 4, wall_dots() + low * WALL_WIDE * 4, (top - low) * WALL_WIDE * 4); }
  if (desk_shows(now())) upload(cell_buffer, (MOST_CELLS + WALL_WIDE * WALL_HIGH / 4) * sizeof *cell_rows, desk_dots(), DESK_WIDE * DESK_HIGH);
  if (plates_show()) upload(cell_buffer, (MOST_CELLS + WALL_WIDE * WALL_HIGH / 4 + DESK_WIDE * DESK_HIGH / 16) * sizeof *cell_rows, desk_dots() + DESK_WIDE * DESK_HIGH, MACHINES * 128 * 32);
  show_cables(now()); SEND(thing_buffer, fresh_things, thing_rows); SEND(pose_buffer, fresh_poses, pose_rows); SEND(bit_buffer, fresh_bits, bits);
}
/* -v: where a picture's time goes, each part by its own clock. The same sum over and over tells how much of a processor is ours. */
static double told_steps, told_ready;
static struct { double pictures, time, own, longest, steps, stepped, sent, calls; int over; } in_ruin; /* Of the pictures with the room in pieces and these moving. */
static double yardstick(void) { const double t = now(); volatile unsigned x = 1; for (int i = 0; i < 400000; i++) x = x * 1664525u + 1013904223u; return (now() - t) * 1e3; }
static void tell_parts(int pictures) {
  static double handed_was, card_was, cards_was; double card, cards;
  check(dolly_gpu_info(&g), "info"), memcpy(&card, g.reply + 32, 8); uint64_t n; memcpy(&n, g.reply + 40, 8), cards = (double)n, dolly_gpu_begin(&g);
  fprintf(stderr, "  parts: steps %.1f, made ready %.1f, handed over %.1f, card %.1f (%.0f measured), yardstick %.2f\n", told_steps * 1e3 / pictures, told_ready * 1e3 / pictures,
    (handed - handed_was) * 1e3 / pictures, (card - card_was) / fmax(1, cards - cards_was), cards - cards_was, yardstick());
  told_steps = told_ready = 0, handed_was = handed, card_was = card, cards_was = cards;
}
static void build_all(int threads);
#include "fall.h"
#include "frame.h"
static void build_all(int threads) {
  crumbs = 1, opened = pianos = 0, fall.steps = fall.landed = 0, frame_new();
  if (step_now) b3DestroyWorld(world);
  for (int i = 0; i < cell_count; i++) free(cells[i].h);
  for (int i = 0; i < solid_count; i++) free(solids[i].cells), free(solids[i].bonds);
  cell_count = solid_count = thing_count = deed_count = pictured = trace_count = step_now = shown_step = corners_used = places_used = bits_used = bit_next = mover_count = lamp_panels = dents = 0, wet_since = -1, crane.ball = -1, ball_count = 0, memset(by_falling, 0, sizeof by_falling), memset(words + 60, 0, 192 * sizeof *words), glass_from = MOST_CORNERS;
  memset(without_places, 0, sizeof without_places), memset(bits, 0, sizeof bits), TOUCH(fresh_bits, 0, MOST_BITS), memset(last_trace, -1, sizeof last_trace), dice = 77;
  b3WorldDef def = b3DefaultWorldDef();
  def.gravity = (b3Vec3){0, -9.81f, 0}, def.workerCount = threads, def.hitEventThreshold = 0.45f, def.maximumLinearSpeed = 40;
  world = b3CreateWorld(&def);
  one_step(), step_now = 0, moments[0] = (moment){0, 0};
  room_whole = 1, build_room(), build_machines(), build_tools(), room_whole = 0;
  for (int i = 0; i < solid_count; i++) trace_solid(i), write_pose(i, solids[i].at, solids[i].turn);
  for (int i = 0; i < thing_count; i++) thing_row_of(i);
  picture_deeds(), deed_count = pictured = 0; /* The room as it is built is where all begins. */
  /* It is the same to the last corner each time, and nothing is ever written over those: the card has them. */
  static int again; if (again) fresh_corners.from = fresh_corners.to = fresh_glass.from = fresh_glass.to = 0;
  if (again && !places_moved) fresh_places.from = fresh_places.to = 0;
  again = 1, places_moved = 0;
}

static float late; /* 0 as one comes in, 1 when the sun is all but down. */
static void evening(unsigned shade_side) { /* Each storey lower it is later. */
  late = fminf(1, fall.storey / 3.f); const vec sun = unit((vec){-0.88f, 0.30f - 0.15f * late, 0.20f + 0.10f * late});
  sun_from(sun, 6.6f, (vec){0.6f, 1.3f, -1.2f}), set(12, sun.x, sun.y, sun.z, shade_side);
}

static void *build_first(void *threads) { build_all(*(int *)threads); return NULL; }
int main(int argc, char **argv) {
  unsigned width = 1600, height = 900; double seconds = 1e9; const char *file = NULL; int threads = 1; /* Measured on a busy machine only: README.md. */
  for (int c; (c = getopt(argc, argv, "s:o:t:j:v")) != -1;) {
    if (c == 's') sscanf(optarg, "%ux%u", &width, &height);
    else if (c == 'o') file = optarg;
    else if (c == 't') seconds = atof(optarg);
    else if (c == 'j') threads = atoi(optarg);
    else if (c == 'v') talks = 1;
    else return fputs("furor [-s WIDTHxHEIGHT] [-o FRAME.ppm] [-t SECONDS] [-j THREADS] [-v]\n", stderr), 2;
  }
  if (!file) {
    if (dolly_input_acquire(&mouse_lease) < 0) die("the keyboard and the mouse");
    if (dolly_touch_acquire(&touch_lease) < 0) touch_lease = 0;
    for (int i = 0; i < 100 && !in.width; i++) read_hands(), nanosleep(&(struct timespec){0, 5000000}, NULL);
    if (in.width) width = in.width, height = in.height;
    dolly_input_set_pointer_relative(mouse_lease, 1);
  }
  const int small_one = in.phone; const double starts_at = now();
  if (dolly_gpu_open(&g, file ? 0 : width, file ? 0 : height) < 0) return fprintf(stderr, "\nThe office needs WebGPU, and this browser gives none (%s).\nA current Chrome, Edge or Safari has it, where the graphics card is allowed.\n", strerror(errno)), 1;
  dolly_gpu_begin(&g);
  corners = calloc(MOST_CORNERS, sizeof *corners), places = calloc(MOST_PLACES, sizeof *places), open_font();
  pthread_t builds; pthread_attr_t wide_; pthread_attr_init(&wide_), pthread_attr_setstacksize(&wide_, 8 << 20);
  const int beside = !pthread_create(&builds, &wide_, build_first, &threads); /* While the browser compiles the shaders. */
  const unsigned shade_side = small_one ? 2048 : 4096;
  const int probes[3] = {25, 7, 22}; const uint64_t grid_cells = (uint64_t)grid_size[0] * grid_size[1] * grid_size[2], grid_bytes = grid_cells * 28, probe_bytes = probes[0] * probes[1] * probes[2] * 48ull, dust_bytes = (uint64_t)(grid_size[0] / 2) * (grid_size[1] / 2) * (grid_size[2] / 2) * 8;
  world_buffer = buffer(sizeof words, STORAGE), corner_buffer = buffer(MOST_CORNERS * sizeof(corner), STORAGE), cell_buffer = buffer(sizeof cell_rows, STORAGE), thing_buffer = buffer(sizeof thing_rows, STORAGE), pose_buffer = buffer(sizeof pose_rows, STORAGE);
  grid_buffer = buffer(grid_bytes, STORAGE), probe_buffer = buffer(probe_bytes, STORAGE), place_buffer = buffer(MOST_PLACES * sizeof(place), STORAGE), dust_buffer = buffer(dust_bytes, STORAGE), bit_buffer = buffer(sizeof bits, STORAGE), mark_buffer = buffer(sizeof marks, STORAGE), ink_buffer = buffer(sizeof ink, STORAGE);
  shade = texture(shade_side, shade_side, DEPTH, TARGET | SAMPLED, 1);
  layout sun_layout = make_layout("0r1r2r3r4r", 1), light_layout = make_layout("0r2r3r4r5w6w7r8w9t", 4), room_layout = make_layout("0r1r2r3r4r5r6r7r8t", 3);
  haze_layout = make_layout("0r1r2w3t4t", 4), end_layout = make_layout("0r1r2t3r4r", 3);
  const uint64_t w = sizeof words, cb = MOST_CORNERS * sizeof(corner);
  const uint64_t sun_group = bind(&sun_layout, (uint64_t[]){world_buffer, corner_buffer, cell_buffer, thing_buffer, pose_buffer}, (uint64_t[]){w, cb, sizeof cell_rows, sizeof thing_rows, sizeof pose_rows});
  const uint64_t light_group = bind(&light_layout, (uint64_t[]){world_buffer, cell_buffer, thing_buffer, pose_buffer, grid_buffer, probe_buffer, place_buffer, dust_buffer, shade}, (uint64_t[]){w, sizeof cell_rows, sizeof thing_rows, sizeof pose_rows, grid_bytes, probe_bytes, MOST_PLACES * sizeof(place), dust_bytes, 0});
  const uint64_t room_group = bind(&room_layout, (uint64_t[]){world_buffer, corner_buffer, cell_buffer, thing_buffer, pose_buffer, grid_buffer, probe_buffer, bit_buffer, shade}, (uint64_t[]){w, cb, sizeof cell_rows, sizeof thing_rows, sizeof pose_rows, grid_bytes, probe_bytes, sizeof bits, 0});
  const uint64_t light_module = shader(light_code, sizeof light_code), room_module = shader(room_code, sizeof room_code), haze_module = shader(haze_code, sizeof haze_code), end_module = shader(end_code, sizeof end_code);
  const uint64_t empty = compute(&light_layout, light_module, "empty"), fill = compute(&light_layout, light_module, "fill"), ask = compute(&light_layout, light_module, "ask"), drift = compute(&light_layout, light_module, "drift"), keep = compute(&light_layout, light_module, "keep"), march = compute(&haze_layout, haze_module, "march");
  const uint64_t to_sun = render(&sun_layout, room_module, "to_sun", NULL, 0, 5, 0, 1), deep_ = render(&room_layout, room_module, "to_depth", NULL, 0, 5, 0, 4), solid_ = render(&room_layout, room_module, "to_eye", "solid_light", HDR, 7, 0, 4), heaven = render(&room_layout, room_module, "everywhere", "sky_light", HDR, 7, 0, 4), bit_pipe = render(&room_layout, room_module, "bit", "bit_light", HDR, 5, 0, 4);
  see_through = 1; const uint64_t glass_ = render(&room_layout, room_module, "to_eye", "glass_light", HDR, 5, 0, 4); see_through = 0;
  const uint64_t show = render(&end_layout, end_module, "whole", "show", file ? RGBA8 : 0, 0, 0, 1), mark_ = render(&end_layout, end_module, "mark", "inked", file ? RGBA8 : 0, 0, 0, 1);
  resize(width, height, !!file);
  send(); const double asked_at = now();
  if (beside) pthread_join(builds, NULL); else build_all(threads);
  const double room_at = now();
  send(), check(dolly_gpu_wait(&g), "setting up"), dolly_gpu_begin(&g); const double shaders_at = now();
  struck_room((float[]){8, 2.7f, 8.6f}, 0.45f);
  step_.apart = !pthread_create(&step_.runs, NULL, step_beside, NULL);
  pthread_t speaker; if (!pthread_create(&speaker, NULL, speaker_run, &sound_world)) pthread_detach(speaker);

  evening(shade_side);
  set(14, grid_low[0], grid_low[1], grid_low[2], grid_cell), set(16, -3.8f, 0.2f, -5.4f, 0.4f);
  look_from(width, height, 0), choose(REMOTE);
  enum { PLAYS, FILMS, GOES_BACK } mode = PLAYS;
  int offers = 0; /* What the hand can do with a cable's end; that hint goes before the tool's. */
  int at_first = 0; /* All is put back: 1 shown so, 2 being built again. */
  double chosen_at = -9; float saws = 0; /* On a phone a tap runs the saw for a while. */
  float clock_at = 0, between = 0, film_from = 0, film_to = 0, back_speed = 0; int last_blow = -9999, first_step = 0, blows_ = 0, walks_to = 0, pressed_far = 0, fell = -1; vec tapped_at = {0}, stood = {0}; float stood_yaw = 0, stood_pitch = 0; unsigned room_since = 0; /* STOOD: where he was before the film of his fall, seen from the room's other side. FELL: the step he landed in. */
  const double began = now(); double before = began, first_took = 0, longest = 0, slow_sum = 0; unsigned frames = 0, slow_count = 0; int blows_seen = 0;
  for (double time = 0; time < seconds && !in.leave; frames++) {
    const double t = now(); const float passed = file ? 1.f / 60 : (float)fmin(t - before, 0.1);
    if (frames == 1) first_took = t - began;
    if (frames > 20) longest = fmax(longest, t - before);
    quick = t - before < 0.022;
    if (step_now - last_blow < 90) slow_sum += t - before, slow_count++;
    before = t, time = file ? time + passed : t - began;
    if (!file) read_hands();
    if (in.width && ((unsigned)in.width != width || (unsigned)in.height != height)) width = in.width, height = in.height, resize(width, height, 0);
    const int phone = width < height; const float unit_ = phone ? width / 110.f : fminf(width / 320.f, height / 170.f);
    static unsigned for_width, for_height;
    if (for_width != width || for_height != height) for_width = width, for_height = height, ink_used = 0, prepare_writing(&small, 7.5f * unit_), picture_tools((int)roundf(phone ? 12.4f * unit_ : fmaxf(13 * unit_, 40 * in.point * in.phone))), upload(ink_buffer, 0, ink, (ink_used + 3) & ~3);
    if (phone && yaw == 0) yaw = -0.2f; /* An upright picture is narrow: the screen stands in its middle, not at its edge. */
    mark_count = 0;

    /* Buttons, where there are no keys; the same words tell the keys where there are. */
    const float tall = roundf(fmaxf(13 * unit_, 46 * in.point * in.phone)), apart = roundf(3 * unit_);
    int on_button = 0;
    const int pressed = in.tapped && !in.captured;
    const float slot = roundf(phone ? fminf(14 * unit_, 52 * in.point) : fmaxf(15 * unit_, 46 * in.point * in.phone)), lowest = height - (phone ? fmaxf(6 * unit_, 40 * in.point) : 4 * unit_);
    const int busy = falls() || in_dark() || at_first; if (mode == PLAYS && !busy) { const int wanted = show_tools(&small, width / 2.f, roundf(lowest - slot), slot, roundf(1.2f * unit_), !in.phone, pressed, in.x, in.y); if (wanted >= 0) on_button = 1, in.choose = wanted; }
    const struct { const char *text; int *does, on; } offered[] = {{in.phone ? "Again" : phone ? "F  Again" : "F  See it again", &in.film, mode == PLAYS && blows_ && !busy && step_now - last_blow > 60}, {in.phone ? "Put it all back" : phone ? "R  Put back" : "R  Put it all back", &in.again, mode != GOES_BACK && blows_ && !busy && step_now - last_blow > 60}, {"On", &in.film, mode == FILMS && in.phone}, {"Enter  Type at the desk", &in.types, mode == PLAYS && !busy && !in.phone && !phone && !desk_.types && things[desk_screen].since < 0}};
    float all = -apart; for (int i = 0; i < 4; i++) if (offered[i].on) all += roundf(words_width(&small, offered[i].text) + 6 * unit_) + apart;
    float x = roundf(width / 2.f - all / 2);
    for (int i = 0; i < 4; i++) if (offered[i].on) {
      const button b = {offered[i].text, x, roundf(lowest - slot - apart - tall), roundf(words_width(&small, offered[i].text) + 6 * unit_), tall}; x += b.w + apart;
      show_button(&small, &b);
      if (pressed && inside(&b, in.x, in.y)) on_button = 1, *offered[i].does = 1;
    }
    if (refused) { char told[160]; snprintf(told, sizeof told, "%.40s did not start   /bin/sh: %s", machines[refused - 1].line, strerror(refusal)), say(told, width / 2.f, 6, unit_, phone ? 27 : 84); }
    else if (mode == PLAYS && !offers && held_tool == REMOTE && crane.steered < 40 && !busy && !desk_.types && (crane.ball < 0 || time - ball_since > 2.2)) say(crane.ball < 0 ? in.phone ? "Tap a wall" : "Click" : in.phone ? "Press and hold where it should go" : "Hold the button: the ball goes where you look", width / 2.f, 6, unit_, phone ? 27 : 84);
    else if (mode == PLAYS && blows_ < 1 && held_tool == SAW && !in.phone && !desk_.types) say(in.captured ? "Hold the button on a cable" : "Click, then saw through a cable", width / 2.f, 6, unit_, 84);
    else if (mode == PLAYS && blows_ < 1 && !desk_.types && time - chosen_at >= 2.6) say(in.phone ? held_tool == SAW ? "Tap a cable to saw it through   Drag to look   Two fingers walk" : "Tap to strike   Drag to look   Two fingers walk" : "Click to strike   hold for more   W A S D walks   1 to 7 or the wheel changes the tool", width / 2.f, 6, unit_, phone ? 27 : 84);
    if (crane.ball < 0) ball_since = time;
    static float burnt; /* One thing is said at a time. */
    if (mode == PLAYS && burnt <= 0 && !offers && !desk_.types && time > 1.4 && time - chosen_at < 2.6 && (blows_ || held_tool != SAW) && (held_tool != REMOTE || crane.steered >= 40)) { const char *does = tools[held_tool].does; const int clicks = in.phone && !strncmp(does, "click", 5); char both[90]; snprintf(both, sizeof both, "%s   %s%s", tools[held_tool].name, clicks ? "tap" : "", does + 5 * clicks); say(both, width / 2.f, 6, unit_, phone ? 27 : 60); }
    if (mode == PLAYS && !in.phone && !in_dark() && !desk_.types) { int link; vec there; const int meets = held_tool == SAW && !cable_cut && cable_near(add(eye, scale(back, -0.35f)), add(eye, scale(back, -2.1f)), 0.28f, &link, &there) != NOBODY;
      const float r = roundf((meets ? 3.2f : 1.1f) * unit_ / 2); slab(roundf(width / 2.f) - r, roundf(height / 2.f) - r, 2 * r, 2 * r, PALE, 0); }

    /* What is asked for. */
    if (busy) in.film = in.again = in.tapped = 0;
    if (!in_dark() && step_.flies && step_done()) land_step();
    const int away = step_.flies; /* What is asked for waits until the step has landed; the picture does not. */
    if (!away) {
    if (in.film) { in.film = 0; if (mode == FILMS) mode = PLAYS, show_time(step_now); else if (mode == PLAYS && blows_) mode = FILMS, stood = feet, stood_yaw = yaw, stood_pitch = pitch, film_from = fmaxf(0, last_blow - 26), film_to = fminf(step_now, last_blow + 130), clock_at = film_from; }
    if (talks && in.again) fprintf(stderr, "  falls: all is put back at step %d, %d pianos\n", step_now, pianos);
    if (in.again && blows_ && mode != GOES_BACK) groans = 0, mode = GOES_BACK, clock_at = mode == FILMS ? clock_at : step_now, back_speed = 0;
    in.again = 0;
    if (in.wheel && mode == PLAYS) in.choose = ((in.choose < 0 ? held_tool : in.choose) + (in.wheel > 0 ? 1 : TOOLS - 1)) % TOOLS;
    in.wheel = 0;
    if (in.choose >= 0 && in.choose != held_tool && mode == PLAYS && swing == READY) choose(in.choose), chosen_at = time;
    if (in.choose == held_tool || mode != PLAYS) in.choose = -1; /* Until then it waits for the hand to be free. */
    }
    static int watches; const int aside = mode == FILMS && fell >= 0 && last_blow == fell; /* Nobody sees himself come down but in the film. */
    if (aside && !watches) feet = at3(2.75f, 0, -1.15f), yaw = atan2f(0.1f - feet.x, feet.z - 1.5f), pitch = 0.06f;
    if (watches && !aside) feet = stood, yaw = stood_yaw, pitch = stood_pitch;
    watches = aside;


    /* The eye and the feet. */
    look_about();
    if (away && mode == PLAYS && !busy) feet = add(feet, scale(pace, passed)), bob += length_of(pace) * passed * 3.4f; /* A picture or two: less than what is kept from any wall. */
    else if (busy) pace = at3(0, 0, 0), walks_to = 0;
    else if (mode == PLAYS || mode == GOES_BACK) {
      vec wish = {0};
      const vec ahead = {sinf(yaw), 0, -cosf(yaw)}, aside = {cosf(yaw), 0, sinf(yaw)};
      wish = add(scale(ahead, in.walks[0] - in.walks[1] + in.stride[0]), scale(aside, in.walks[3] - in.walks[2] + in.stride[1]));
      if (walks_to) { const vec to = {tapped_at.x - feet.x, 0, tapped_at.z - feet.z}; if (length_of(wish) > 0) walks_to = pressed_far = 0; else if (hypotf(to.x, to.z) < tools[held_tool].reach * 0.62f) walks_to = 2; else if (walks_to == 1) wish = unit(to); } /* 2: he is there and turns to it, however many pictures that takes. */
      if (length_of(wish) > 1) wish = unit(wish);
      pace = add(pace, scale(sub(scale(wish, 2.6f), pace), 1 - expf(-passed * 10)));
      for (int a = 0; a < 2; a++) {
        const vec step = a ? at3(0, 0, pace.z * passed) : at3(pace.x * passed, 0, 0); const float far = length_of(step); int stops = 0;
        if (far < 1e-5f) continue;
        for (int k = 0; k < 5 && !stops; k++) {
          static const float high_[] = {0.25f, 0.50f, 0.725f, 1.05f, 1.50f}; const vec from = {feet.x, high_[k], feet.z}; /* The third is a table's. */
          if (cast(from, scale(step, (far + 0.24f) / far)) >= 0) { const solid *s = &solids[cells[sees.cell].body]; stops = b3Body_GetType(s->id) == b3_staticBody || b3Body_GetMass(s->id) > 6; if (!stops) b3Body_ApplyLinearImpulse(s->id, b3(scale(step, 0.4f / far * b3Body_GetMass(s->id))), b3(sees.at), true); }
        }
        if (stops) { if (a) pace.z = 0; else pace.x = 0; if (walks_to == 1) walks_to = 2; } else feet = add(feet, step);
      }
      feet.x = fminf(5.5f, fmaxf(-3.7f, feet.x)), feet.z = fminf(2.75f, fmaxf(HALL_Z + 0.3f, feet.z)), bob += length_of(pace) * passed * 3.4f;
    }
    if (fall.landed && fall.high == 0) fall.dip_speed += (-fall.dip * 60 - fall.dip_speed * 11) * fminf(passed, 0.03f), fall.dip += fall.dip_speed * fminf(passed, 0.03f), pitch += (-0.30f - pitch) * (step_now - fall.landed < 40 ? 1 - expf(-passed * 4) : 0); /* Knees. */
    if (fall.high < 0 && !in_dark()) look_back_up(passed);
    if (!falls()) lifted = -fall.dip;
    look_from(width, height, passed);
    const float cx = in.phone || !in.captured ? in.x : width / 2.f, cy = in.phone || !in.captured ? in.y : height / 2.f;
    static vec taps_end; vec wish_at = target; static int tap_waits, helped, to_cable; /* TO_CABLE: he stoops to one, so it may lie lower than an arm reaches. */ static vec help_at; static double first_blow;
    const int free_hand = swing == READY || (swing == RETURNS && swing_time > 0.12f);
    if (away && !on_button) tap_waits |= in.tapped;
    if (mode == PLAYS && !on_button && !away && !busy) {
      in.tapped |= tap_waits, tap_waits = 0;
      static int walked; static float raises, yaw_was, pitch_was;
      if (walked && to_cable && saws <= 0 && !wall_.broken) raises = 1, yaw_was = yaw, pitch_was = pitch; /* The cable is cut: he raises his eyes to what it fed. */
      if (in.tapped || in.held || saws <= 0) walked = 0;
      if (in.tapped || yaw != yaw_was || pitch != pitch_was) raises = 0; /* The finger turns him: it leads. */
      if (raises > 0) {
        const vec to = unit(sub(scale(add(onto(&solids[wall_.solid], wall_.in[0]), onto(&solids[wall_.solid], wall_.in[1])), 0.5f), eye)); const float some = 1 - expf(-passed * 5);
        yaw += remainderf(atan2f(to.x, -to.z) - yaw, 6.28319f) * some, pitch += (asinf(to.y) - pitch) * some, raises -= passed, yaw_was = yaw, pitch_was = pitch;
      }
      if (in.tapped || in.button || in.held || saws > 0 || swing == RAISED || swing == STRIKES) {
        vec way = sight(cx, cy, width, height); float reach_ = tools[held_tool].reach;
        if (in.tapped && (!in.phone || !blows_) && held_tool <= EXTINGUISHER && free_hand) {
          const int c = cast(eye, scale(way, 9)); const float far = c >= 0 ? length_of(sub(sees.at, eye)) : 9;
          helped = far > reach_ && seek(way, reach_ + 0.1f, blows_ ? 0.22f : 0.75f, &help_at);
          if (talks) fprintf(stderr, "  tapped: %.2f m to what is there, help %d at %.2f %.2f %.2f\n", far, helped, help_at.x, help_at.y, help_at.z);
        }
        if (helped && swing != RAISED && swing != STRIKES && !in.tapped) helped = 0;
        if (helped) {
          const vec to = unit(sub(help_at, eye)); const float some = 1 - expf(-passed * 16);
          yaw += remainderf(atan2f(to.x, -to.z) - yaw, 6.28319f) * some, pitch += (asinf(to.y) - pitch) * some, way = to;
        }
        if (walks_to == 2 || (walked && saws > 0)) way = unit(sub(tapped_at, eye)); /* The view has turned since: not where the finger was. */
        const int c = cast(eye, scale(way, 9)); const float far = c >= 0 ? length_of(sub(sees.at, eye)) : 9;
        if (in.tapped && in.phone && !helped && far > reach_ && c >= 0) walks_to = 1, to_cable = 0, tapped_at = sees.at, pressed_far = 1; /* The first tap finds the screen instead. */
        if (in.tapped && in.phone && carried_end.cable == NOBODY) { /* By finger: a loose end is taken, a cable met rather than what is behind it. */
          int link, end; vec there; if (loose_end(eye, way, &link, &end)) in.grab = 1, taps_end = way, walks_to = pressed_far = 0, in.tapped = 0;
          else if (held_tool == SAW && cable_near(add(eye, scale(way, 0.4f)), add(eye, scale(way, 5)), blows_ ? 0.22f : 1.5f, &link, &there) != NOBODY) tapped_at = there, to_cable = 1, helped = 0, walks_to = length_of(sub(there, eye)) > reach_ ? 1 : 2, pressed_far = 1;
        }
        if (talks && in.tapped && in.phone) fprintf(stderr, "  hand: tap at %.0f %.0f, helped %d, %.2f m to what is there, to %.2f %.2f %.2f, cable %d, walks %d\n", in.x, in.y, helped, far, tapped_at.x, tapped_at.y, tapped_at.z, to_cable, walks_to);
        /* A step towards what is a little too far, as long at ten pictures a second as at sixty, and the eye stays on it. */
        if (in.tapped && !in.phone && held_tool != SAW && far > reach_ && far < reach_ + 1.3f && free_hand) {
          const vec to = {way.x, 0, way.z}; const float left = expf(-passed * 10);
          pace = add(pace, scale(to, 1.2f * (far - reach_ + 0.12f) * (1 - left) / (left * fmaxf(0.004f, passed)) / fmaxf(0.5f, hypotf(to.x, to.z)))), helped = 1, help_at = sees.at;
        }
        const vec at = add(eye, scale(way, fminf(far, reach_ + 0.3f))), d = sub(at, eye); wish_at = (vec){dot(d, right), dot(d, up), dot(d, back)};
      }
      /* A desk may stop the feet short of what was tapped: then what stands within reach on that side is struck. */
      if (walks_to == 2 && swing == READY && length_of(sub(tapped_at, eye)) > (to_cable ? 2 : tools[held_tool].reach + 0.1f)) seek(unit(sub(tapped_at, eye)), tools[held_tool].reach + 0.1f, 0.9f, &tapped_at);
      if (walks_to == 2 && swing == READY) { const vec to = unit(sub(tapped_at, eye)); const float down = asinf(to.y) * (to_cable ? 0.7f : 0.9f); /* A cable stays well above the tools. */ yaw += remainderf(atan2f(to.x, -to.z) - yaw, 6.28319f) * 0.35f, pitch += (down - pitch) * 0.35f; if (fabsf(remainderf(atan2f(to.x, -to.z) - yaw, 6.28319f)) < 0.08f && fabsf(down - pitch) < 0.08f) walks_to = 0, walked = 1, talks ? fprintf(stderr, "  hand: there, %.2f m from %.2f %.2f %.2f, cable %d\n", length_of(sub(tapped_at, eye)), tapped_at.x, tapped_at.y, tapped_at.z, to_cable) : 0, swing = RAISED, swing_time = 0, charge = blows_ ? 0 : 0.8f, from_ = at_rest(held_tool), pressed_far = 0, saws = 2; }
      else if (in.tapped && !pressed_far && !walks_to && free_hand) { from_ = swing == READY ? at_rest(held_tool) : blend(from_, at_rest(held_tool), swing_time / 0.34f); swing = RAISED, swing_time = 0, charge = blows_ || held_tool > EXTINGUISHER ? 0 : 0.8f, saws = in.phone * 2; }
      else tap_waits = in.tapped && !free_hand && !pressed_far && !walks_to && held_tool != SAW; /* A click during a swing asks for the next one. */
    }
    int loose, sink; const int reaches = mode == PLAYS && !busy && !away && carried_end.cable == NOBODY && loose_end(eye, in.phone && in.grab ? taps_end : scale(back, -1), &loose, &sink);
    if (in.grab && !away) { in.grab = 0; if (carried_end.cable != NOBODY) let_end_go(); else if (reaches) { take_end(loose, sink); if (talks) fprintf(stderr, "  machines: takes %s end of cable %d, %d links\n", sink ? "the writer's" : "a reader's", loose, cables[loose].count); } }
    static vec sat; static float sat_yaw, sat_pitch; const int whole = things[desk_screen].since < 0; /* At the desk's keys: he sits down before the screen. */
    in.types &= !away; /* Enter in the middle of something is not kept for later. */
    if (in.types || (desk_.types && (!whole || busy || mode != PLAYS))) {
      in.types = 0;
      if (desk_.types) desk_.types = 0, feet = sat, yaw = sat_yaw, pitch = sat_pitch;
      else if (whole && mode == PLAYS && !busy) desk_.types = 1, sat = feet, sat_yaw = yaw, sat_pitch = pitch, memset(in.walks, 0, sizeof in.walks), pace = at3(0, 0, 0);
    }
    if (desk_.types) feet = at3(0.10f, 0, 0.02f), yaw = 0.05f, pitch = 0.12f, in.tapped = 0;
    static float sits; sits += (desk_.types * 0.53f - sits) * (1 - expf(-passed * 9)); if (!falls()) lifted -= sits;
    if (desk_.types) {
      char hint[90]; const int m = machines[1].pid ? 1 : 0; /* What stands in the files left and right runs in the machines. */
      if (desk_.ran < 3) snprintf(hint, sizeof hint, "Type   %s   Tab leaves", (const char *[]){"echo cat > right", "echo cat /dev/urandom > left", "echo flight > left"}[desk_.ran]);
      else if (machines[m].pid) snprintf(hint, sizeof hint, "Type   kill %d   Tab leaves", machines[m].pid); else snprintf(hint, sizeof hint, "Tab leaves");
      say(hint, width / 2.f, 6, unit_, 84);
    }
    if (!away) offers = reaches ? 1 : carried_end.cable != NOBODY ? 2 : 0;
    static int writer; int burns = 0; for (int i = 0; i < cable_count; i++) if (cables[i].fuse > 0 && cables[i].from != NOBODY) burns = 1, writer = cables[i].from;
    int dies = !machines[writer].pid; for (int i = 0; i < cable_count; i++) dies |= cables[i].from == writer && cables[i].over;
    burnt = mode == GOES_BACK ? 0 : burns ? 6 : burnt - passed; /* Time to read it. */
    if (mode == GOES_BACK) say("All goes back, then the programs start again", width / 2.f, 6, unit_, 60);
    if (burnt > 0 && mode == PLAYS && !busy && held_tool != REMOTE && held_tool != BELL) { /* What broke, which program that ends, and what to press. */
      char plain[160], broke[40];
      if (reader_gone == WALL) strcpy(broke, "The big screen"); else snprintf(broke, sizeof broke, "The %.16s machine", machines[reader_gone].name);
      if (burns) snprintf(plain, sizeof plain, "%s is broken. The spark in the cable stops the program behind it: cut the cable to save it", broke);
      else if (!dies) snprintf(plain, sizeof plain, "The program behind it still runs: plug its cable in somewhere else");
      else snprintf(plain, sizeof plain, "The program behind it has stopped too. %s puts everything back", in.phone || phone ? "The button below" : "R");
      say(plain, width / 2.f, 6, unit_, 60);
    }
    else if (offers) say(in.phone ? offers == 1 ? "Tap the loose end to take it" : "Look at a socket and walk there" : offers == 1 ? "E  take the loose end" : "Bring it to a socket or to another end   E  let go", width / 2.f, 6, unit_, 84);
    static int swing_told; if (talks && (in.tapped || swing != swing_told) && held_tool != SAW) fprintf(stderr, "  hand: %s, state %d, tapped %d, waits %d, held %d, free %d\n", tools[held_tool].name, swing, in.tapped, tap_waits, in.button, free_hand); swing_told = swing;
    in.tapped = 0, saws = in.phone ? fmaxf(0, saws - passed) : 0;

    /* The world goes on. */
    float shown; const double goes_on = now();
    if (mode == PLAYS && in_dark()) {
      static double fell_at_; if (fall.dark == 0) fell_at_ = time;
      if (darken(passed)) talks ? fprintf(stderr, "  falls: the next room stood after %.2f s, it is lit from %.2f s on, %d corners\n", fall.took, time - fell_at_, corners_used) : 0, evening(shade_side), mode = PLAYS, blows_ = 1, first_step = 0, last_blow = step_now, blows_seen = swing_hits, first_blow = time - 9, chosen_at = -9, between = coming = 0, room_since = frames, picture_deeds();
      lifted = fall.high, look_from(width, height, 0), shown = shown_step = step_now;
    } else if (mode == PLAYS) {
      fall.lid = fminf(1, fall.lid + passed / 0.2f);
      const float since = first_blow ? time - first_blow : 9; /* The first blow is seen slowly. */
      between += passed * RATE * (since > 1.3f ? 1 : 0.16f + 0.84f * fmaxf(0, since - 0.5f) / 0.8f) * (crane.slow > 0 ? 0.16f + 0.84f * fmaxf(0, 0.45f - crane.slow) / 0.45f : 1), crane.slow -= passed;
      const double limit = now() + 0.008; /* When very much falls it falls a little slower, and the picture does not wait. */
      for (int made = 0; !away && between >= 1 && fall.high >= -2.6f && made < 3 && (!made || now() < limit); made++) {
        if (step_.flies) { if (step_.took > 0.006) break; land_step(); } /* A second step to a picture only where steps are short: else it all falls a little slower. */
        one_step(), machines_on(), carry_end(eye, sight(width / 2.f, height / 2.f, width, height));
        swing_on(1.f / RATE, hand_presses = held_tool == SAW && saws > 0 ? 1 : in.phone ? in.held : in.button, hand_wish = wish_at);
        if (desk_.types) saw_runs = 0;
        start_step(), between -= step_.steps; if (!step_.flies) land_step();
        if (swing_hits > blows_seen) last_blow = step_now, first_step = blows_ ? first_step : step_now, first_blow = blows_++ || held_tool == REMOTE ? first_blow : time;
        blows_seen = swing_hits;
        if (fall.landed && fell != fall.landed) fell = last_blow = fall.landed;
      }
      /* What is on its way is not shown yet: beside the picture's steps all glides as fast as they land. */
      between = fminf(between, 1); const float part = step_.beside ? fmin(1, (now() - step_.landed) / fmax(0.95 * step_.every, 1. / RATE)) : (between + landed_steps - 1) / landed_steps;
      for (int i = 0; i < mover_count; i++) { const int n = movers[i]; between_poses(was_at[n], was_turn[n], solids[n].at, solids[n].turn, part, n); }
      if (!file) read_hands(), look_about(), look_from(width, height, 0); /* What the hand did during the step is seen in this picture, not in the next. */
      if (falls()) lifted = (landed_steps == 2 ? fall.before : fall.was) * (1 - part) + fall.high * part, look_from(width, height, 0);
      if (swing == READY && !(held_tool == SAW && saw_leans > 0.02f)) { stance s = at_rest(held_tool); s.at.y += 0.006f * sinf(bob * 2) + 0.002f * sinf((float)time * 1.3f), s.at.x += 0.005f * sinf(bob); hold_tool(s, 0); }
      else hold_tool(held_as, 0);
      if (desk_.types) hands_gone(); /* The saw lies beside him. */
      picture_deeds(), shown_step = step_now, shown = step_now - step_.flies + 1 - landed_steps + landed_steps * part;
      if (fall.high < -2.6f && !step_.flies) { go_dark(); if (talks) fprintf(stderr, "  falls: dark at %.1f s\n", time); }
    } else if (mode == FILMS) {
      /* Slowest where the blow falls. */
      const float off = clock_at - last_blow, rate = off < -8 ? 0.5f : off < 14 ? 0.07f : off < 60 ? 0.22f : 0.6f;
      clock_at += passed * RATE * rate, show_time(fminf(clock_at, step_now)), shown = clock_at; if (aside) hands_gone();
      if (clock_at >= film_to) mode = PLAYS, show_time(step_now);
    } else {
      back_speed = fminf(back_speed + passed * 1.6f, fmaxf(3, step_now / 400.f)), clock_at -= passed * RATE * back_speed;
      if (clock_at < fmaxf(0, first_step - 6)) clock_at = 0; /* Before the first blow nothing moved: a picture that seems to hang. */
      if (at_first < 2) show_time(clock_at), keep_in_hand();
      shown = clock_at;
      if (clock_at <= 0 && !at_first) at_first = 1; /* That picture first; then the room is built again beside the next ones. */
      else if (at_first == 1) remake(), at_first = 2;
      else if (at_first && fall.built) pthread_join(fall.builds, NULL), at_first = 0, choose(held_tool), mode = PLAYS, fell = -1, blows_ = 0, last_blow = -9999, between = coming = 0;
      if (at_first == 2) carry();
    }
    const int dark = (in_dark() && !fall.warm) || at_first == 2, warms = in_dark() && fall.warm, corners_now = dark ? fall.drawn.corners : corners_used, glass_now = dark ? fall.drawn.glass : glass_from, bits_now = dark ? fall.drawn.bits : bits_used;
    const double stands = now(); told_steps += stands - goes_on; const double handed_then = handed;
    struck_ear((float[]){eye.x, eye.y, eye.z}, (float[]){right.x, right.y, right.z});

    /* The picture. */
    if (!dark) regain_places();
    send_view();
    /* Rays are few and go another way each time: much of it is averaged while all is still, little while things move. */
    static float learns = 0.1f; learns = busy || step_.awake || mode != PLAYS ? 0.10f : fmaxf(0.012f, learns * 0.98f);
    set(8, eye.x, eye.y, eye.z, (float)time), set(9, right.x, right.y, right.z, wide), set(10, up.x, up.y, up.z, high), set(11, back.x, back.y, back.z, warms ? 1 : small_one ? 6 : 2);
    set(13, width, height, mode == PLAYS ? passed : passed * 0.2f, frames - room_since), set(15, grid_size[0], grid_size[1], grid_size[2], places_used), set(17, probes[0], probes[1], probes[2], small_one ? 24 : 40);
    set(18, puff_count_, learns, small_one ? 14 : 26, 0.62f * fall.lid * fall.lid), set(19, shown, 0, RATE, mode == GOES_BACK ? 3.5f : 1.5f), set(252, wet_at.x, wet_at.z, wet_since, 0);
    set(253, fall.drop, 0.05f + fminf(0.03f, 0.02f * fall.dark), 0, late), set(254, HOLE.x, HOLE.z, fall.storey ? 1.15f : 0, !fall.storey);
    memcpy(words[28], puffs_, sizeof puffs_), puff_count_ = 0;
    upload(world_buffer, 0, words, sizeof words), upload(mark_buffer, 0, marks, mark_count * sizeof *marks); if (!dark) send_all();
    /* What stands still keeps its shadow and its light; what moves is lit anew in every other picture. */
    static vec eye_was, back_was; const int moves = busy || frames < 90 || mode != PLAYS || mover_count || swing != READY || held_tool == SAW || length_of(sub(eye, eye_was)) + length_of(sub(back, back_was)) > 1e-4f; eye_was = eye, back_was = back;
    if (moves && !dark) begin_pass(shade, 0, 0, 0, 0, 0), draw(to_sun, sun_group, corners_used, 1), end_pass();
    if (!dark) {
    dolly_gpu_record(&g, DOLLY_GPU_BEGIN_COMPUTE_PASS, 8);
    if (warms || frames < 60 || frames % (moves ? 2 : 6) == 0) dispatch(empty, light_group, 250, (unsigned)(grid_cells * 7 / 64000 + 1), 1), dispatch(fill, light_group, (places_used + 63) / 64, 1, 1);
    dispatch(ask, light_group, (probes[0] * probes[1] * probes[2] / (warms ? 1 : small_one ? 6 : 2) + 15) / 16, 1, 1);
    dispatch(drift, light_group, grid_size[0] / 8 + 1, grid_size[1] / 8 + 1, grid_size[2] / 8), dispatch(keep, light_group, (unsigned)(dust_bytes / 8 / 256 + 1), 1, 1);
    dolly_gpu_record(&g, DOLLY_GPU_END_COMPUTE_PASS, 8);
    }
    if (!warms) {
    begin_pass(depth, 0, 0, 0, 0, 0), draw(deep_, room_group, corners_now, 1), end_pass();
    depth_known = 1, begin_pass(depth, sampled, seen, 0, 0, 0), depth_known = 0;
    draw(solid_, room_group, corners_now, 1), draw(bit_pipe, room_group, 3, bits_now), draw(heaven, room_group, 3, 1);
    /* Glass lies at the buffer's end. */
    if (glass_now < MOST_CORNERS) { named(DOLLY_GPU_SET_PIPELINE, 16, glass_), named(DOLLY_GPU_SET_BIND_GROUP, 24, room_group); void *r = dolly_gpu_record(&g, DOLLY_GPU_DRAW, 24); u32(r, 8, MOST_CORNERS - glass_now), u32(r, 12, 1), u32(r, 16, glass_now); }
    end_pass();
    dolly_gpu_record(&g, DOLLY_GPU_BEGIN_COMPUTE_PASS, 8), dispatch(march, haze_group, (width / 2 + 8) / 8, (height / 2 + 8) / 8, 1), dolly_gpu_record(&g, DOLLY_GPU_END_COMPUTE_PASS, 8);
    }
    begin_pass(0, file ? target_ : 0, 0, !file, width, height), draw(show, end_group, 3, 1), draw(mark_, end_group, 6, mark_count), end_pass();
    dolly_gpu_submit(&g), told_ready += now() - stands - (handed - handed_then), send();
    if (file) check(dolly_gpu_wait(&g), "a frame"), dolly_gpu_begin(&g);
    static double own_was, physics_was, sent_was; static unsigned calls_was; static int step_was;
    if (mode == PLAYS && !dark && cell_count > 2500 && step_.awake) {
      const double took = now() - t; in_ruin.pictures++, in_ruin.time += took, in_ruin.own += told_steps + told_ready - own_was, in_ruin.longest = fmax(in_ruin.longest, took), in_ruin.over += took > 1. / 30;
      in_ruin.sent += sent - sent_was, in_ruin.calls += batches - calls_was, in_ruin.steps += step_now - step_was, in_ruin.stepped += physics_time - physics_was;
    }
    own_was = told_steps + told_ready, physics_was = physics_time, step_was = step_now, sent_was = sent, calls_was = batches;
    static double told_at, told_physics, told_longest; told_longest = fmax(told_longest, passed);
    if (talks && !dark && frames % 120 == 0) { static long long calls_was; static double at_was; fprintf(stderr, "  machines: %.0f calls a second for the pipes\n", (calls_ - calls_was) / (time - at_was + 1e-9)), calls_was = calls_, at_was = time; }
    if (talks && !dark && frames % 120 == 0) for (int i = 0; i < MACHINES; i++) { box_state b; pthread_mutex_lock(&wires), box_look(machines[i].runs, &b), pthread_mutex_unlock(&wires); fprintf(stderr, "  machines: %s, process %d, in %.2f MB, out %.2f MB, runs %d\n", machines[i].line, b.pid, b.in / 1e6, b.out / 1e6, b.runs); }
    if (talks && !dark && frames % 60 == 0) { fprintf(stderr, "%.0f s: at %.2f %.2f, looks %.2f %.2f, step %d, %d cells, %d bodies, %d awake, %d corners, %d places, physics %.2f ms a step, %.1f ms of %.1f ms a picture, longest %.0f\n", time, feet.x, feet.z, yaw, pitch, step_now, cell_count, solid_count, step_.awake, corners_used + MOST_CORNERS - glass_from, places_used, physics_time * 1e3 / fmax(1, step_now), (physics_time - told_physics) * 1e3 / 60, (time - told_at) * 1e3 / 60, told_longest * 1e3); tell_parts(60), own_was = 0, told_at = time, told_physics = physics_time, told_longest = 0; }
  }
  if ((in_dark() && !fall.warm) || at_first == 2) pthread_join(fall.builds, NULL);
  if (step_.flies) land_step();
  sound_ended = 1;
  if (talks && in_ruin.pictures) fprintf(stderr, "in the ruin: %.0f pictures, %.1f ms each, %.1f of them the program's own, %.0f %% over 33 ms, the longest %.0f; %.0f steps, %.1f ms each; %.2f MB a picture in %.1f calls\n", in_ruin.pictures, in_ruin.time * 1e3 / in_ruin.pictures,
    in_ruin.own * 1e3 / in_ruin.pictures, in_ruin.over * 1e2 / in_ruin.pictures, in_ruin.longest * 1e3, in_ruin.steps, in_ruin.stepped * 1e3 / fmax(1, in_ruin.steps), in_ruin.sent / 1e6 / in_ruin.pictures, in_ruin.calls / in_ruin.pictures);
  if (talks) fprintf(stderr, "  start: asked for %.2f s, the room %.2f s later, then the shaders %.2f s, the rest %.2f s, the first picture %.2f s\n", asked_at - starts_at, room_at - asked_at, shaders_at - room_at, began - shaders_at, first_took);
  fprintf(stderr, "furor: %ux%u, %u frames in %.1f s, the longest %.0f ms, %.1f ms a frame after blows; %d steps, %.2f ms each; %d blows, %d cells, %d bodies, %d corners, %d places, %d fell apart in falling, %d posts gone, %d storeys down\n",
    width, height, frames, now() - began, longest * 1e3, slow_sum * 1e3 / fmax(1, slow_count), step_now, physics_time * 1e3 / fmax(1, step_now), blows_, cell_count, solid_count, corners_used + MOST_CORNERS - glass_from, places_used, fell_apart, posts_gone(), fall.storey);
  if (file) save(file, width, height);
  return 0;
}
