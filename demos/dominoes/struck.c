#include "struck.h"
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#define RATE 48000
#define AIR 343.0f
#define NOTES 40       /* Of a thing at most; a large plate has thousands, and these stand for them. */
#define THINGS 512
#define MOST_NOTES 6000
#define WAITING 2048
#define PLANS 256
#define TICK 64
#define FLOOR 3e-5f    /* Pa: what is quieter is gone. */
#define LAG 1200       /* Frames by which a hit sounds later than asked, so that a packet of sound asked early still holds it. */

/* kg/m3, Pa, one, the part of its energy it loses in a radian, and how stiff its surface is where it is touched. From handbooks,
 * wood as the mean of along and across the grain; the losses, which vary most from piece to piece, are chosen within their ranges. */
static const struct { float density, young, poisson, loss, skin; } stuffs[STRUCK_STUFFS] = {
  [STRUCK_GLASS] = {2500, 70e9f, 0.22f, 0.0015f, 70e9f}, [STRUCK_PORCELAIN] = {2400, 65e9f, 0.22f, 0.003f, 65e9f},
  [STRUCK_STEEL] = {7850, 200e9f, 0.29f, 0.0012f, 200e9f}, [STRUCK_ALUMINIUM] = {2700, 69e9f, 0.33f, 0.002f, 69e9f},
  [STRUCK_WOOD] = {680, 5e9f, 0.3f, 0.013f, 0.9e9f}, [STRUCK_CHIPBOARD] = {680, 2.8e9f, 0.25f, 0.02f, 0.7e9f},
  [STRUCK_PLASTERBOARD] = {700, 2.5e9f, 0.25f, 0.02f, 0.25e9f}, [STRUCK_PLASTIC] = {1050, 2.3e9f, 0.35f, 0.03f, 2.3e9f},
  [STRUCK_DOMINO] = {1500, 9e9f, 0.3f, 0.016f, 9e9f}, [STRUCK_CONCRETE] = {2300, 28e9f, 0.2f, 0.012f, 10e9f},
  [STRUCK_STONE] = {2700, 50e9f, 0.22f, 0.005f, 50e9f}, [STRUCK_RUBBER] = {1100, 6e6f, 0.48f, 0.25f, 6e6f},
  [STRUCK_CARPET] = {200, 1e6f, 0.2f, 0.4f, 2e5f}, [STRUCK_BOOK] = {800, 0.3e9f, 0.2f, 0.15f, 5e6f},
};

typedef struct { float hertz, many, u, v; short m, n; } Note; /* many: how loud it is for those it stands for. */
typedef struct { struck_thing thing; float mass, plate, face, thick, volume, least; int notes; Note note[NOTES]; } Plan;
typedef struct { double time; unsigned id; int notes; float left, right, far, click, wide; float turn[NOTES], tilt[NOTES], loud[NOTES]; } Hit;
typedef float Four __attribute__((vector_size(16)));
typedef struct { unsigned id; int fours; float left, right, to_left, to_right, far, energy; Four re[NOTES / 4], im[NOTES / 4], turn[NOTES / 4], tilt[NOTES / 4]; } Thing;

static pthread_mutex_t gate = PTHREAD_MUTEX_INITIALIZER; /* Between those who hit; the sound takes hits without it. */
static Plan plans[PLANS];
static Hit queue[WAITING], waiting[WAITING];
static atomic_uint put, got;
static atomic_int lost, said_things, said_notes;
static _Atomic float full = 6;
static float ear[3], side[3] = {1, 0, 0};
static unsigned chance = 2463534242u;

#ifndef STRUCK_NOW
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
#define STRUCK_NOW now()
#endif
static float any(void) { chance ^= chance << 13, chance ^= chance >> 17, chance ^= chance << 5; return (chance >> 8) / 16777216.0f; }

/* A bar's share in a plate's note, by its nodal lines: held at its ends (sines) or free (Warburton 1954). */
static void share(int held, int m, float *g, float *h, float *j) {
  if (held) { *g = m, *h = *j = m * m; return; }
  float k = m - 0.5f, pi = 3.14159265f;
  *g = m < 2 ? 0 : k, *h = m < 2 ? 0 : m == 2 ? 1.248f : k * k * (1 - 2 / (k * pi)), *j = m == 0 ? 0 : m == 1 ? 12 / (pi * pi) : k * k * (1 + 6 / (k * pi));
}
/* How far it swings at x, -1 to 1: its mean square along the bar is one. */
static float swing(int held, int m, float x) {
  if (held) return 1.41421356f * sinf(m * 1.57079633f * (x + 1));
  if (m < 2) return m ? 1.7320508f * x : 1;
  float k = (m - 0.5f) * 1.57079633f, e = expf(k * (x - 1)), o = expf(-k * (x + 1)), all = expf(-2 * k);
  return m % 2 ? sinf(k * x) / sinf(k) + (e - o) / (1 - all) : cosf(k * x) / cosf(k) + (e + o) / (1 + all);
}
static int rising(const void *a, const void *b) { float x = ((const Note *)a)->hertz, y = ((const Note *)b)->hertz; return (x > y) - (x < y); }

static void plan(Plan *p, const struck_thing *thing) {
  static Note all[4096];
  float side_[3] = {thing->size[0], thing->size[1], thing->size[2]}, e = stuffs[thing->stuff].young, rho = stuffs[thing->stuff].density, nu = stuffs[thing->stuff].poisson;
  int found = 0, held = thing->hold == STRUCK_HELD || thing->wall > 0;
  for (int i = 0; i < 2; i++) for (int k = 0; k < 2; k++) if (side_[k] < side_[k + 1]) { float t = side_[k]; side_[k] = side_[k + 1], side_[k + 1] = t; }
  float a = fmaxf(side_[0], 1e-3f), b = fmaxf(side_[1], 1e-3f), c = fmaxf(side_[2], 1e-4f), h = thing->wall > 0 ? thing->wall : c;
  *p = (Plan){.thing = *thing, .volume = a * b * c, .least = c, .thick = h, .face = a * b};
  if (thing->hold == STRUCK_VESSEL) { /* Its rim goes oval, then three-cornered and so on (French 1983); a twelfth higher, for its foot. */
    float r = thing->size[0] / 2, tall = thing->size[1];
    h = p->thick = thing->wall > 0 ? thing->wall : 0.003f;
    p->face = 6.2831853f * r * tall, p->mass = p->plate = rho * h * (p->face + 3.14159265f * r * r), p->volume = 3.14159265f * r * r * tall * 0.3f, p->least = 2 * r;
    for (int n = 2; n < 12; n++) {
      float base = n * (n * n - 1) / sqrtf(n * n + 1) * h / (r * r) * sqrtf(e / (12 * rho)) / 6.2831853f * sqrtf(1 + 4.0f / 3 * powf(r / tall * 2 / n, 4)) * 1.08f;
      for (int two = 0; two < 2 && base < 19000; two++) p->note[found++] = (Note){.hertz = base * (two ? 1.0021f : 0.9979f), .many = 1, .m = n, .n = two};
    }
    p->notes = found;
    return;
  }
  p->plate = rho * a * b * h;
  p->mass = thing->wall > 0 ? 2 * rho * h * (a * b + b * c + a * c) : p->plate;
  float bend = sqrtf(e * h * h / (12 * rho * (1 - nu * nu))), shear = 0.93f * sqrtf(e / (2 * rho * (1 + nu))), ratio = a / b;
  /* Twisted, it is a bar (Saint-Venant). */
  float square = h / b, twist = 3.14159265f / a * sqrtf(e / (2 * rho * (1 + nu)) * 12 * (0.3333f - 0.21f * square * (1 - powf(square, 4) / 12)) / (1 + 1 / (square * square)));
  for (int n = held; n < 64; n++) {
    int before = found;
    for (int m = held; m < 200 && found < 4096; m++) {
      float g[2], hh[2], j[2];
      if (!held && m + n < 2) continue;
      share(held, m, g, hh, j), share(held, n, g + 1, hh + 1, j + 1);
      float r2 = ratio * ratio, k2 = 9.8696044f / (a * a) * sqrtf(powf(g[0], 4) + powf(g[1], 4) * r2 * r2 + 2 * r2 * (nu * hh[0] * hh[1] + (1 - nu) * j[0] * j[1]));
      float w = bend * k2, slides = shear * sqrtf(k2); /* Thick, it shears more easily than it bends. */
      w /= sqrtf(1 + w * w / (slides * slides));
      if (!held && n == 1) w = hypotf(m * twist, m < 2 ? 0 : bend * 9.8696044f / (a * a) * g[0] * g[0]);
      if (w > 6.2831853f * 19000) break;
      if (w > 6.2831853f * 30) all[found++] = (Note){.hertz = w / 6.2831853f, .many = 1, .m = m, .n = n};
    }
    if (found == before && n > 2) break;
  }
  if (!held && h > b / 4) /* A bar bends the other way too. */
    for (int m = 2; m < 20 && found < 4096; m++) {
      float k2 = (m - 0.5f) * (m - 0.5f) * 9.8696044f / (a * a), w = bend * b / h * k2, slides = shear * sqrtf(k2);
      w /= sqrtf(1 + w * w / (slides * slides));
      if (w > 6.2831853f * 19000) break;
      all[found++] = (Note){.hertz = w / 6.2831853f, .many = 1, .m = m, .n = 0};
    }
  qsort(all, found, sizeof *all, rising);
  int own = found <= NOTES ? found : 16;
  memcpy(p->note, all, own * sizeof *all);
  p->notes = own;
  if (found > NOTES) { /* The lowest are themselves; above, one stands for all those in its band. */
    float low = all[own].hertz, high = all[found - 1].hertz * 1.0001f;
    for (int band = 0, i = own; band < NOTES - own; band++) {
      float end = low * powf(high / low, (band + 1.0f) / (NOTES - own));
      int from = i;
      while (i < found && all[i].hertz < end) i++;
      if (i == from) continue;
      p->note[p->notes] = all[from + (int)((i - from) * any())], p->note[p->notes++].many = sqrtf(i - from);
    }
  }
}
static const Plan *planned(const struck_thing *thing) {
  static unsigned turn;
  unsigned key = 2166136261u;
  struck_thing t;
  memset(&t, 0, sizeof t);
  t.stuff = thing->stuff, t.hold = thing->hold, t.wall = thing->wall, memcpy(t.size, thing->size, sizeof t.size);
  for (unsigned i = 0; i < sizeof t; i++) key = (key ^ ((const unsigned char *)&t)[i]) * 16777619u;
  key = (key ^ key >> 15) % (PLANS / 4) * 4;
  for (int i = 0; i < 4; i++) if (plans[key + i].plate > 0 && !memcmp(&plans[key + i].thing, &t, sizeof t)) return &plans[key + i];
  Plan *p = &plans[key + turn++ % 4];
  plan(p, &t);
  return p;
}

/* A push of `push` newton seconds that lasts `lasts` seconds and has so many joules to give. Called with the gate held. */
static void sound(unsigned id, const Plan *p, const float *where, float push, float lasts, float energy, const float at[3], float when) {
  unsigned slot = atomic_load_explicit(&put, memory_order_relaxed);
  if (slot - atomic_load_explicit(&got, memory_order_acquire) >= WAITING) { lost++; return; }
  Hit *hit = &queue[slot % WAITING];
  float to[3] = {at[0] - ear[0], at[1] - ear[1], at[2] - ear[2]}, r = fmaxf(0.3f, sqrtf(to[0] * to[0] + to[1] * to[1] + to[2] * to[2]));
  float x = 0.8f * (to[0] * side[0] + to[1] * side[1] + to[2] * side[2]) / r;
  const typeof(stuffs[0]) *s = &stuffs[p->thing.stuff];
  int held = p->thing.hold == STRUCK_HELD || p->thing.wall > 0, vessel = p->thing.hold == STRUCK_VESSEL;
  float even = AIR * AIR / (1.8f * sqrtf(s->young / s->density) * p->thick), wide = sqrtf(p->face / 3.14159265f);
  float spot[2] = {where ? where[0] : any() < 0.5f ? -0.96f : 0.96f, where ? where[1] : any() < 0.5f ? -0.96f : 0.96f};
  /* A corner of a held plate doesn't move. */
  if (!where && held) spot[0] *= 0.5f + 0.3f * any(), spot[1] *= 0.5f + 0.3f * any();
  hit->id = id, hit->notes = 0, hit->far = r, hit->left = sqrtf((1 - x) / 2), hit->right = sqrtf((1 + x) / 2);
  hit->time = STRUCK_NOW + when + r / AIR;
  float swings[NOTES], given = 0, own = id ? (id * 2654435761u >> 8) / 16777216.0f : any(); /* No two are quite alike. */
  for (int i = 0; i < p->notes; i++) {
    const Note *n = &p->note[i];
    float moves = vessel ? 3.1623f * (n->n ? sinf(n->m * 3.14159265f * spot[0]) : cosf(n->m * 3.14159265f * spot[0])) * (spot[1] + 1) * (spot[1] + 1) / 4
                         : swing(held, n->m, spot[0]) * swing(held, n->n, spot[1]);
    float soft = n->hertz * lasts / 0.9f;
    swings[i] = n->many * push / p->mass * moves / sqrtf(1 + soft * soft * soft * soft), given += 0.5f * p->mass * swings[i] * swings[i];
  }
  float spare = given > 0.05f * energy ? sqrtf(0.05f * energy / given) : 1; /* A twentieth at most goes into its ringing. */
  for (int i = 0; i < p->notes; i++) {
    float f = p->note[i].hertz * (0.98f + 0.04f * own), w = 6.2831853f * f, ka = w / AIR * wide, over = f / even;
    /* How well its face moves the air: badly where its waves are shorter than the air's, or the air can run round it. */
    float gives = (over * over / (1 + over * over) + 0.01f) * ka * ka / (1 + ka * ka) * (held ? 1 : ka * ka / (1 + ka * ka));
    float loss = s->loss + (p->thing.hold == STRUCK_HELD ? 0.006f : p->thing.hold == STRUCK_LYING ? 0.03f : p->thing.wall > 0 && !vessel ? 0.01f : 0) + 412 * gives * 2 * p->face / (w * p->plate);
    float loud = swings[i] * spare * 412 * sqrtf(2 * p->face * gives / 12.566371f) / r;
    if (fabsf(loud) < FLOOR && !id) continue;
    float fades = expf(-3.14159265f * f * loss / RATE);
    hit->turn[hit->notes] = fades * cosf(w / RATE), hit->tilt[hit->notes] = fades * sinf(w / RATE), hit->loud[hit->notes++] = loud;
  }
  /* A small thing makes most of its noise by being stopped: it pushes the air as a whole. */
  hit->click = 0;
  if (p->thing.hold != STRUCK_HELD) {
    float t = fmaxf(lasts, p->least / AIR);
    hit->wide = fminf(t * RATE, 4000), hit->click = 1.2f * 1.5f * p->volume * 0.58f / (12.566371f * AIR) * push / p->mass * 6.2831853f / (t * t) / r;
  }
  if (!hit->notes && hit->click < FLOOR) return;
  atomic_store_explicit(&put, slot + 1, memory_order_release);
}
static float weighs(const Plan *p, float lasts) { /* What of it takes part in so short a push: of a held plate, as far as its waves get. */
  const typeof(stuffs[0]) *s = &stuffs[p->thing.stuff];
  if (p->thing.hold != STRUCK_HELD) return p->mass;
  return fminf(p->mass, 8 * lasts * p->thick * p->thick * sqrtf(s->young * s->density / (12 * (1 - s->poisson * s->poisson))));
}
void struck_hit(unsigned id, const struck_thing *thing, const float *where, unsigned by_id, const struck_thing *by, const float *there, float speed, const float at[3], float when) {
  if (!(speed > 1e-3f)) return;
  pthread_mutex_lock(&gate);
  const Plan *a = planned(thing), *b = planned(by);
  if (a->thing.stuff != thing->stuff || memcmp(a->thing.size, thing->size, sizeof thing->size)) a = planned(thing); /* b took its place. */
  float give = 0, curve = 0, lasts = 1e-4f, both = 0;
  for (int i = 0; i < 2; i++) {
    const Plan *p = i ? b : a;
    give += (1 - stuffs[p->thing.stuff].poisson * stuffs[p->thing.stuff].poisson) / stuffs[p->thing.stuff].skin;
    curve += p->thing.hold == STRUCK_HELD ? 0 : 1 / ((i ? there : where) ? fmaxf(0.0015f, fminf(0.03f, 0.3f * p->least)) : 0.0015f);
  }
  curve = fmaxf(curve, 5);
  for (int i = 0; i < 3; i++) { /* Hertz: how long two round bodies touch. */
    float m = weighs(a, lasts), n = weighs(b, lasts);
    both = m * n / (m + n);
    lasts = fminf(0.05f, 2.87f * powf(both * both * curve * give * give / speed, 0.2f));
  }
  float push = both * speed * 1.5f, energy = 0.5f * both * speed * speed;
  sound(id, a, where, push, lasts, energy, at, when);
  sound(by_id, b, there, push, lasts, energy, at, when);
  pthread_mutex_unlock(&gate);
}

void struck_break(const struck_thing *thing, int pieces, const float at[3], float when) {
  static const struct { float speed, takes, lasts; } cracks[STRUCK_STUFFS] = { /* How fast the edges part, how long the cracks take, how long each lets go. */
    [STRUCK_GLASS] = {1.6f, 0.012f, 6e-6f}, [STRUCK_PORCELAIN] = {1.2f, 0.006f, 1e-5f}, [STRUCK_DOMINO] = {1.0f, 0.004f, 2e-5f}, [STRUCK_STONE] = {0.8f, 0.012f, 3e-5f},
    [STRUCK_CONCRETE] = {0.7f, 0.03f, 1e-4f}, [STRUCK_WOOD] = {1.8f, 0.16f, 6e-5f}, [STRUCK_CHIPBOARD] = {1.2f, 0.07f, 1.4e-4f}, [STRUCK_PLASTERBOARD] = {1.0f, 0.05f, 2.5e-4f}, [STRUCK_PLASTIC] = {1.4f, 0.02f, 5e-5f},
  };
  const typeof(cracks[0]) *c = &cracks[thing->stuff];
  if (c->speed == 0 || pieces < 1) return;
  pthread_mutex_lock(&gate);
  const Plan *whole = planned(thing);
  float area = whole->thing.wall > 0 ? whole->mass / (stuffs[thing->stuff].density * whole->thick) : whole->face, h = whole->thick, reach = sqrtf(area);
  int fibres = thing->stuff == STRUCK_WOOD || thing->stuff == STRUCK_CHIPBOARD, cries = fibres ? 6 * pieces : pieces + 2;
  cries = cries < 60 ? cries : 60;
  for (int i = 0; i < cries; i++) {
    /* Few sizes, so that a plan serves many pieces. */
    float size = sqrtf(area / pieces) * powf(1.32f, (int)(any() * 7) - 4), s = fmaxf(size, h * 1.5f), u = any();
    struck_thing piece = {thing->stuff, STRUCK_LOOSE, {fibres ? s * 2 : s * 1.3f, fibres ? s * 0.5f : s * 0.8f, h}, 0};
    const Plan *p = planned(&piece);
    float late = i < 2 ? 0 : c->takes * u * u * (fibres ? 1 : 0.4f + 0.6f * any());
    float place[3] = {at[0] + (any() - 0.5f) * reach, at[1] + (any() - 0.5f) * reach * 0.3f, at[2] + (any() - 0.5f) * reach};
    float speed = c->speed * (0.3f + 1.4f * any() * any());
    sound(0, p, NULL, p->mass * speed, c->lasts * (0.7f + any()), p->mass * speed * speed, place, when + late);
  }
  pthread_mutex_unlock(&gate);
}

/* The room: eight echoes that feed each other. */
static struct { float *line[8], keep[8], dull[8], loud; int length[8], at; } room;
static void echo(float in, float *left, float *right) {
  float x[8], sum = 0;
  for (int i = 0; i < 8; i++) {
    float v = room.line[i][room.at % room.length[i]];
    room.dull[i] += 0.62f * (v - room.dull[i]);
    x[i] = room.dull[i] * room.keep[i], sum += x[i];
  }
  *left = x[0] - x[1] + x[2] - x[3], *right = x[4] - x[5] + x[6] - x[7];
  for (int i = 0; i < 8; i++) room.line[i][room.at % room.length[i]] = x[i] - sum / 4 + (i % 2 ? in : -in) * 0.35f;
  room.at++;
}
void struck_room(const float size[3], float seconds) {
  static const float spread[8] = {0.61f, 0.73f, 0.87f, 1.0f, 1.13f, 1.29f, 1.47f, 1.71f};
  float volume = size[0] * size[1] * size[2], walls = 2 * (size[0] * size[1] + size[1] * size[2] + size[0] * size[2]), mean = 4 * volume / walls / AIR * RATE;
  room.loud = 0;
  if (!(seconds > 0)) return;
  for (int i = 0; i < 8; i++) {
    room.length[i] = (int)(mean * spread[i]) | 1;
    room.line[i] = realloc(room.line[i], room.length[i] * sizeof(float));
    if (!room.line[i]) return;
    memset(room.line[i], 0, room.length[i] * sizeof(float)), room.dull[i] = 0;
    room.keep[i] = powf(10, -3 * room.length[i] / (seconds * RATE));
  }
  /* As loud as the sound that has gone round such a room is: at 0.057 sqrt(V / T) metres it equals what comes straight. */
  float l, r, energy = 0;
  for (int i = 0; i < seconds * RATE; i++) echo(i == 0, &l, &r), energy += l * l + r * r;
  for (int i = 0; i < 8; i++) memset(room.line[i], 0, room.length[i] * sizeof(float)), room.dull[i] = 0;
  room.loud = 1 / (0.057f * sqrtf(volume / seconds)) / sqrtf(energy);
}
void struck_loudness(float pascals) { full = fmaxf(pascals, 1e-3f); }
void struck_ear(const float at[3], const float right[3]) {
  pthread_mutex_lock(&gate);
  memcpy(ear, at, sizeof ear), memcpy(side, right, sizeof side);
  pthread_mutex_unlock(&gate);
}

static Thing things[THINGS];
static int ringing, notes;
static void rings(Thing *t, float *left, float *right, float *wet, int from, int to) {
  if (from >= to) return;
  float add_left = (t->to_left - t->left) / TICK, add_right = (t->to_right - t->right) / TICK;
  Four out[TICK] = {0};
  for (int k = 0; k < t->fours; k++) {
    Four re = t->re[k], im = t->im[k], turn = t->turn[k], tilt = t->tilt[k];
    for (int i = from; i < to; i++) {
      Four next = re * turn - im * tilt;
      im = re * tilt + im * turn, re = next, out[i] += im;
    }
    t->re[k] = re, t->im[k] = im;
  }
  for (int i = from; i < to; i++) {
    float v = out[i][0] + out[i][1] + out[i][2] + out[i][3];
    t->left += add_left, t->right += add_right;
    left[i] += v * t->left, right[i] += v * t->right, wet[i] += v * t->far;
  }
}
static void joins(const Hit *hit) {
  Thing *t = NULL;
  if (hit->id) for (int i = 0; i < ringing && !t; i++) if (things[i].id == hit->id) t = &things[i];
  int fours = (hit->notes + 3) / 4;
  if (!t || memcmp(t->turn, hit->turn, hit->notes * sizeof(float))) {
    if (!t) {
      if (ringing == THINGS) {
        int quiet = 0;
        for (int i = 1; i < ringing; i++) if (things[i].energy < things[quiet].energy) quiet = i;
        t = &things[quiet], notes -= 4 * t->fours, lost++;
      } else t = &things[ringing++];
    } else notes -= 4 * t->fours;
    memset(t, 0, sizeof *t);
    t->id = hit->id, t->left = hit->left, t->right = hit->right;
    memcpy(t->turn, hit->turn, hit->notes * sizeof(float)), memcpy(t->tilt, hit->tilt, hit->notes * sizeof(float));
  } else notes -= 4 * t->fours;
  float *im = (float *)t->im, *re = (float *)t->re;
  for (int i = 4 * t->fours; i < NOTES; i++) re[i] = im[i] = 0;
  for (int i = 0; i < hit->notes; i++) re[i] += hit->loud[i] * 0.02f, im[i] += hit->loud[i];
  t->fours = fours > t->fours ? fours : t->fours;
  notes += 4 * t->fours;
  t->to_left = hit->left, t->to_right = hit->right, t->far = hit->far, t->energy = 1e9f;
}
void struck_mix(float *stereo, int frames) {
  static double heard;  /* Frames made so far. */
  static double began;  /* The clock at frame zero, evened out. */
  static int waits, started;
  static struct { float at, step, loud, left, right, far; int from; } click[256];
  static int clicks;
  static float gain = 1;
  double time = STRUCK_NOW, zero = time - heard / RATE;
  if (!started || fabs(zero - began) > 0.12) began = zero, started = 1;
  else began += 0.03 * (zero - began);
  for (unsigned from = atomic_load_explicit(&got, memory_order_relaxed); from != atomic_load_explicit(&put, memory_order_acquire);) {
    if (waits == WAITING) { lost++; waits--; }
    waiting[waits] = queue[from % WAITING], waiting[waits].time = (waiting[waits].time - began) * RATE + LAG, waits++;
    atomic_store_explicit(&got, ++from, memory_order_release);
  }
  for (int block = 0; block < frames; block += TICK) {
    int length = frames - block < TICK ? frames - block : TICK;
    float left[TICK] = {0}, right[TICK] = {0}, wet[TICK] = {0};
    int done[THINGS] = {0};
    /* Each hit at its own eighth of the block, those of one place in their order. */
    for (int from = 0; from < length; from += 8)
      for (int i = 0; i < waits; i++) {
        Hit *hit = &waiting[i];
        double in = hit->time - heard;
        if (in >= from + 8) continue;
        if (hit->notes) {
          for (int k = 0; hit->id && k < ringing; k++) if (things[k].id == hit->id) { rings(&things[k], left, right, wet, done[k], from), done[k] = from; break; }
          int before = ringing;
          if (ringing == THINGS) for (int k = 0; k < ringing; k++) rings(&things[k], left, right, wet, done[k], from), done[k] = from;
          joins(hit);
          if (ringing > before) done[before] = from;
        }
        if (hit->click > FLOOR && clicks < 256) {
          int start = in < 0 ? 0 : in >= length ? length - 1 : (int)in;
          click[clicks].at = 0, click[clicks].step = 6.2831853f / hit->wide, click[clicks].loud = hit->click;
          click[clicks].left = hit->left, click[clicks].right = hit->right, click[clicks].far = hit->far, click[clicks++].from = start;
        }
        waiting[i--] = waiting[--waits];
      }
    int alive = 0;
    for (int i = 0; i < ringing; i++) {
      Thing *t = &things[i];
      rings(t, left, right, wet, done[i], length);
      notes -= 4 * t->fours, t->energy = 0;
      for (int k = t->fours - 1; k >= 0; k--) {
        Four e = t->re[k] * t->re[k] + t->im[k] * t->im[k];
        float sum = e[0] + e[1] + e[2] + e[3];
        if (sum < FLOOR * FLOOR && k == t->fours - 1) t->fours--;
        t->energy += sum;
      }
      if (t->fours) { notes += 4 * t->fours; if (alive != i) things[alive] = *t; alive++; }
    }
    ringing = alive;
    while (notes > MOST_NOTES) {
      int quiet = 0;
      for (int i = 1; i < ringing; i++) if (things[i].energy < things[quiet].energy) quiet = i;
      notes -= 4 * things[quiet].fours, things[quiet] = things[--ringing], lost++;
    }
    for (int i = 0; i < clicks; i++) {
      int over = 0;
      for (int k = click[i].from; k < length && !over; k++) {
        click[i].at += click[i].step;
        if (click[i].at >= 6.2831853f) { over = 1; break; }
        float v = click[i].loud * (click[i].step > 3 ? (click[i].at < 4 ? 1 : -1) : sinf(click[i].at));
        left[k] += v * click[i].left, right[k] += v * click[i].right, wet[k] += v * click[i].far;
      }
      click[i].from = 0;
      if (over) click[i--] = click[--clicks];
    }
    float peak = 0, scale = 1 / full;
    for (int i = 0; i < length; i++) {
      if (room.loud > 0) {
        float l, r;
        echo(wet[i] * room.loud, &l, &r);
        left[i] += l, right[i] += r;
      }
      left[i] *= scale, right[i] *= scale, peak = fmaxf(peak, fmaxf(fabsf(left[i]), fabsf(right[i])));
    }
    /* Loud things push everything down for a moment, as they do an ear. */
    float want = peak > 0.8f ? 0.8f / peak : 1, next = want < gain ? want : gain + (want - gain) * 0.006f, step = (next - gain) / length;
    for (int i = 0; i < length; i++) {
      gain += step;
      float l = left[i] * gain, r = right[i] * gain;
      stereo[2 * (block + i)] = fabsf(l) < 0.8f ? l : copysignf(1 - 0.04f / (fabsf(l) - 0.6f), l), stereo[2 * (block + i) + 1] = fabsf(r) < 0.8f ? r : copysignf(1 - 0.04f / (fabsf(r) - 0.6f), r);
    }
    heard += length;
  }
  said_things = ringing;
  said_notes = notes;
}
struck_report struck_said(void) { return (struck_report){said_things, said_notes, lost}; }
int struck_notes(const struck_thing *thing, float *hertz, int most) {
  pthread_mutex_lock(&gate);
  const Plan *p = planned(thing);
  int n = p->notes < most ? p->notes : most;
  for (int i = 0; i < n; i++) hertz[i] = p->note[i].hertz;
  pthread_mutex_unlock(&gate);
  return n;
}
