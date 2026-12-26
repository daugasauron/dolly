/* Things that break where they are struck. A thing is made of convex cells held together by bonds; a blow cuts the cells near
 * it, as its material cracks, weakens the bonds, and what no longer hangs together goes its own way as a body of Box3D.
 * Nothing is cut before it is struck. Every change is written down by step, so that all of it can run backwards. */
#pragma once
#include <box3d/box3d.h>
enum { CORNERS = 44, SIDES = 26, ROUND = 18 };
enum { FACE = 0, BROKEN = 1, BARE = 2 }; /* BARE: a wall's face whose plaster is off. */
typedef struct { vec normal; uint8_t count, kind, at[ROUND]; } side;
typedef struct { int corners, sides; vec corner[CORNERS]; side side[SIDES]; } hull;
enum { GLASS, PLASTER, WOOD, PLASTIC, METAL, CERAMIC, SCREEN, CLOTH, ALU, CONCRETE, RUBBER, SKIN, PAPER, LAMP, LACQUERED, BRICK, CARD, PILE, MATERIALS };
/* REACH: how far a blow of 1 cracks it, metres. TOUGH: what a square metre of bond stands. SMALLEST: a cell under this is not cut again.
 * FRAGILE: the speed of a fall that breaks it. */
typedef struct { float density, friction, bounce, reach, tough, smallest, fragile; } material;
static const material materials[MATERIALS] = {
  [GLASS] = {2500, .35f, .05f, 1.6f, 60, .035f, 2.2f}, [PLASTER] = {700, .7f, .02f, .30f, 900, .03f, 4.5f}, [WOOD] = {650, .5f, .1f, .34f, 5200, .03f, 1e9f},
  [PLASTIC] = {900, .45f, .2f, .16f, 3000, .03f, 5.5f}, [METAL] = {2400, .4f, .1f, 0, 1e9f, 9, 1e9f}, [CERAMIC] = {2200, .4f, .1f, .2f, 500, .015f, 2.6f},
  [SCREEN] = {2500, .4f, .05f, .5f, 2600, .02f, 3.5f}, [CLOTH] = {300, .8f, 0, 0, 1e9f, 9, 1e9f}, [ALU] = {900, .4f, .1f, 0, 700, 9, 1e9f},
  [CONCRETE] = {2300, .8f, 0, 0, 1e9f, 9, 1e9f}, [RUBBER] = {1100, .9f, .3f, 0, 1e9f, 9, 1e9f}, [SKIN] = {1000, .8f, 0, 0, 1e9f, 9, 1e9f}, [PAPER] = {400, .6f, 0, 0, 1e9f, 9, 1e9f}, [LAMP] = {300, .5f, 0, .2f, 60, .02f, 2}, [LACQUERED] = {2100, .45f, .08f, .34f, 1700, .10f, 2.8f}, [PILE] = {260, .8f, 0, 0, 30, 9, 1e9f}, [CARD] = {220, .6f, .02f, 0, 500, 9, 3.f}, [BRICK] = {1700, .75f, .04f, .2f, 2500, .1f, 3.4f},
};
typedef struct { vec at, half; } room_box;
/* PATTERN is what the shader paints on it; AXIS the way of the grain or through a plate: 0 x, 1 y, 2 z. */
typedef struct { int pattern, axis; float colour[3], shine; vec struck; float since; int anchors; room_box anchor[6]; float front; vec paint_at, paint_half; int round; float bends; vec swept; } thing; /* SWEPT: which way its shards fall. */ /* FRONT: which way along AXIS its good side looks. PAINT: the rectangle its picture fills. ROUND: 1 rounded, 2 about an upright axis through PAINT_AT. */
typedef struct { hull *h; int thing, body, material, first, count, alive, ghost; b3ShapeId shape; vec middle, low, top; float volume; } cell_;
typedef struct { int a, b; float area; vec at; float fuse, hurt; } bond; /* HURT: what earlier blows took of its strength. */ /* B -1: the building itself. FUSE: steps it still holds, or 0. */
typedef struct { b3BodyId id; int *cells, count, room, held; bond *bonds; int bond_count, bond_room; vec at; float turn[4]; int moved; vec rests, stays; int rests_since, stays_since, calmed; /* Where it has been within two centimetres and within twelve, and since when. */ } solid;
enum { MOST_CELLS = 40000, MOST_SOLIDS = 20000, MOST_THINGS = 2048 };
static cell_ cells[MOST_CELLS]; static int cell_count;
static solid solids[MOST_SOLIDS]; static int solid_count;
static thing things[MOST_THINGS]; static int thing_count;
static b3WorldId world;
static uint32_t dice = 77;
static float any(void) { dice = dice * 1664525u + 1013904223u; return (dice >> 8) / 16777216.f; }
static vec add(vec a, vec b) { return (vec){a.x + b.x, a.y + b.y, a.z + b.z}; }
static vec sub(vec a, vec b) { return (vec){a.x - b.x, a.y - b.y, a.z - b.z}; }
static vec scale(vec a, float k) { return (vec){a.x * k, a.y * k, a.z * k}; }
static float length_of(vec a) { return sqrtf(dot(a, a)); }
static vec turned(const float *q, vec v) {
  const vec u = {q[0], q[1], q[2]}, t = add(cross(u, v), scale(v, q[3]));
  return add(v, scale(cross(u, t), 2));
}
static vec unturned(const float *q, vec v) { return turned((float[]){-q[0], -q[1], -q[2], q[3]}, v); }
static vec onto(const solid *s, vec p) { return add(s->at, turned(s->turn, p)); }
static vec into(const solid *s, vec p) { return unturned(s->turn, sub(p, s->at)); }
static b3Vec3 b3(vec a) { return (b3Vec3){a.x, a.y, a.z}; }
static vec from3(b3Vec3 a) { return (vec){a.x, a.y, a.z}; }

/* What happened, in order. */
typedef enum { WAS_BORN, HAS_DIED, WENT_OVER, WAS_STRUCK } deed_kind;
typedef struct { int step, what, which, from, to; } deed;
static deed *deeds; static int deed_count, deed_room, step_now;
static void tell(deed_kind what, int which, int from, int to) {
  if (deed_count == deed_room) deeds = realloc(deeds, (deed_room = deed_room * 2 + 4096) * sizeof *deeds);
  deeds[deed_count++] = (deed){step_now, what, which, from, to};
}
static void show_cell(int which); /* The picture's: its corners go to the card. */

/* The part of H on the inner side of the plane N X = D. 0: nothing is left, 1: cut, 2: it was all inside. */
static int cut(const hull *h, vec n, float d, hull *out) {
  float off[CORNERS]; int in = 0, over = 0;
  const float slack = 2e-5f;
  for (int i = 0; i < h->corners; i++) off[i] = dot(n, h->corner[i]) - d, in += off[i] < -slack, over += off[i] > slack;
  if (!in) return 0;
  if (!over) { if (out != h) *out = *h; return 2; }
  hull made = {0};
  int now_at[CORNERS]; short between[CORNERS][CORNERS];
  memset(now_at, -1, sizeof now_at), memset(between, -1, sizeof between);
  for (int f = 0; f < h->sides; f++) {
    const side *s = &h->side[f];
    side t = {.normal = s->normal, .kind = s->kind};
    int real = 0;
    for (int k = 0; k < s->count; k++) {
      const int a = s->at[k], b = s->at[(k + 1) % s->count];
      if (off[a] <= slack) {
        if (now_at[a] < 0) { if (made.corners == CORNERS) return 0; now_at[a] = made.corners, made.corner[made.corners++] = h->corner[a]; }
        if (t.count < ROUND) t.at[t.count++] = now_at[a];
        real |= off[a] < -slack;
      }
      if ((off[a] < -slack && off[b] > slack) || (off[a] > slack && off[b] < -slack)) {
        const int lo = a < b ? a : b, hi = a < b ? b : a;
        if (between[lo][hi] < 0) {
          if (made.corners == CORNERS) return 0;
          between[lo][hi] = made.corners;
          const float t_ = off[lo] / (off[lo] - off[hi]);
          made.corner[made.corners++] = add(h->corner[lo], scale(sub(h->corner[hi], h->corner[lo]), t_));
        }
        if (t.count < ROUND) t.at[t.count++] = between[lo][hi];
      }
    }
    if (t.count >= 3 && real) { if (made.sides == SIDES) return 0; made.side[made.sides++] = t; }
  }
  /* The new side: all corners on the plane, in order round their middle. */
  int on[CORNERS], count = 0; vec middle = {0};
  for (int i = 0; i < made.corners; i++) if (fabsf(dot(n, made.corner[i]) - d) <= 3 * slack) on[count++] = i, middle = add(middle, made.corner[i]);
  if (count < 3 || count > ROUND || made.sides == SIDES || made.sides < 3) return 0;
  middle = scale(middle, 1.f / count);
  const vec x = unit(cross(fabsf(n.y) < 0.8f ? (vec){0, 1, 0} : (vec){1, 0, 0}, n)), y = cross(n, x);
  float angle[CORNERS];
  for (int i = 0; i < count; i++) { const vec o = sub(made.corner[on[i]], middle); angle[i] = atan2f(dot(o, y), dot(o, x)); }
  for (int i = 1; i < count; i++) for (int j = i; j && angle[j] < angle[j - 1]; j--) { const float a = angle[j]; angle[j] = angle[j - 1], angle[j - 1] = a; const int k = on[j]; on[j] = on[j - 1], on[j - 1] = k; }
  side t = {.normal = n, .kind = BROKEN, .count = count};
  for (int i = 0; i < count; i++) t.at[i] = on[i];
  made.side[made.sides++] = t;
  *out = made;
  return 1;
}
static hull box_hull(vec at, vec half) {
  hull h = {.corners = 8, .sides = 6};
  for (int i = 0; i < 8; i++) h.corner[i] = add(at, (vec){i & 1 ? half.x : -half.x, i & 2 ? half.y : -half.y, i & 4 ? half.z : -half.z});
  static const uint8_t round_[6][4] = {{0, 4, 6, 2}, {1, 3, 7, 5}, {0, 1, 5, 4}, {2, 6, 7, 3}, {0, 2, 3, 1}, {4, 5, 7, 6}};
  for (int f = 0; f < 6; f++) {
    h.side[f].normal = (vec){f / 2 == 0 ? (f & 1 ? 1 : -1) : 0, f / 2 == 1 ? (f & 1 ? 1 : -1) : 0, f / 2 == 2 ? (f & 1 ? 1 : -1) : 0};
    h.side[f].count = 4, memcpy(h.side[f].at, round_[f], 4);
  }
  return h;
}
/* Eight corners placed as box_hull's: bit 0, 1 and 2 of the number say which side. */
static hull eight_hull(const vec *q) {
  hull h = box_hull((vec){0}, (vec){1, 1, 1}); vec middle = {0};
  for (int i = 0; i < 8; i++) h.corner[i] = q[i], middle = add(middle, scale(q[i], 0.125f));
  for (int f = 0; f < 6; f++) {
    side *s = &h.side[f]; s->normal = unit(cross(sub(q[s->at[2]], q[s->at[0]]), sub(q[s->at[3]], q[s->at[1]])));
    if (dot(s->normal, sub(q[s->at[0]], middle)) < 0) { const uint8_t t = s->at[1]; s->at[1] = s->at[3], s->at[3] = t, s->normal = scale(s->normal, -1); }
  }
  return h;
}
/* COUNT corners in a loop about AXIS, as low and as high as LOW and TOP: bars, blades, rings' pieces. */
static hull bar_hull(const float (*loop)[2], int count, int axis, float low, float top) {
  hull h = {.corners = 2 * count, .sides = count + 2}; float round_ = 0;
  for (int i = 0; i < count; i++) round_ += loop[i][0] * loop[(i + 1) % count][1] - loop[(i + 1) % count][0] * loop[i][1];
  for (int i = 0; i < 2 * count; i++) { /* Whichever way round the loop is given. */
    const int k = round_ < 0 ? count - 1 - i % count : i % count; const float a = loop[k][0], b = loop[k][1], c = i < count ? low : top;
    h.corner[i] = axis == 0 ? (vec){c, a, b} : axis == 1 ? (vec){b, c, a} : (vec){a, b, c};
  }
  for (int i = 0; i < count; i++) {
    side *s = &h.side[i]; const int j = (i + 1) % count;
    s->count = 4, s->at[0] = i, s->at[1] = j, s->at[2] = j + count, s->at[3] = i + count;
    s->normal = unit(cross(sub(h.corner[j], h.corner[i]), sub(h.corner[i + count], h.corner[i])));
  }
  side *under = &h.side[count], *over = &h.side[count + 1];
  under->count = over->count = count, under->normal = scale(over->normal = axis == 0 ? (vec){1, 0, 0} : axis == 1 ? (vec){0, 1, 0} : (vec){0, 0, 1}, -1);
  for (int i = 0; i < count; i++) under->at[i] = count - 1 - i, over->at[i] = count + i;
  return h;
}
static float volume_of(const hull *h, vec *middle) {
  float all = 0; vec sum = {0}; const vec o = h->corner[0];
  for (int f = 0; f < h->sides; f++) for (int k = 2; k < h->side[f].count; k++) {
    const vec a = sub(h->corner[h->side[f].at[0]], o), b = sub(h->corner[h->side[f].at[k - 1]], o), c = sub(h->corner[h->side[f].at[k]], o);
    const float v = dot(a, cross(b, c)) / 6;
    all += v, sum = add(sum, scale(add(a, add(b, c)), v / 4));
  }
  *middle = all > 1e-12f ? add(o, scale(sum, 1 / all)) : o;
  return all;
}

/* How much of A lies flat against B. */
static float touching(const hull *a, const hull *b, vec *where) {
  for (int f = 0; f < a->sides; f++) for (int g_ = 0; g_ < b->sides; g_++) {
    const side *s = &a->side[f], *t = &b->side[g_];
    if (dot(s->normal, t->normal) > -0.9985f || fabsf(dot(s->normal, sub(b->corner[t->at[0]], a->corner[s->at[0]]))) > 0.002f) continue;
    vec loop[40], next[40]; int count = s->count;
    for (int i = 0; i < count; i++) loop[i] = a->corner[s->at[i]];
    for (int e = 0; e < t->count && count; e++) {
      const vec from = b->corner[t->at[e]], to = b->corner[t->at[(e + 1) % t->count]], out = cross(sub(to, from), t->normal);
      int n = 0;
      for (int i = 0; i < count; i++) {
        const vec p = loop[i], q = loop[(i + 1) % count]; const float dp = dot(sub(p, from), out), dq = dot(sub(q, from), out);
        if (dp <= 0) next[n++] = p;
        if (dp * dq < 0) next[n++] = add(p, scale(sub(q, p), dp / (dp - dq)));
      }
      memcpy(loop, next, n * sizeof *loop), count = n > 38 ? 38 : n;
    }
    if (count < 3) continue;
    vec sum = {0}, middle = {0};
    for (int i = 0; i < count; i++) middle = add(middle, scale(loop[i], 1.f / count));
    for (int i = 2; i < count; i++) sum = add(sum, cross(sub(loop[i - 1], loop[0]), sub(loop[i], loop[0])));
    *where = middle;
    const float area = length_of(sum) / 2;
    if (area > 1e-7f) return area;
  }
  return 0;
}

/* Cells and bodies. */
static int new_cell(const hull *h, int thing_, int material_, int body) {
  if (cell_count == MOST_CELLS) return -1;
  const int n = cell_count++;
  cell_ *c = &cells[n];
  *c = (cell_){.h = malloc(sizeof *h), .thing = thing_, .material = material_, .body = body, .alive = 1};
  *c->h = *h, c->volume = volume_of(h, &c->middle), c->low = c->top = h->corner[0];
  for (int i = 1; i < h->corners; i++) {
    const vec p = h->corner[i];
    c->low = (vec){fminf(c->low.x, p.x), fminf(c->low.y, p.y), fminf(c->low.z, p.z)}, c->top = (vec){fmaxf(c->top.x, p.x), fmaxf(c->top.y, p.y), fmaxf(c->top.z, p.z)};
  }
  show_cell(n), tell(WAS_BORN, n, body, body);
  return n;
}
static void put_cell(solid *s, int which) {
  if (s->count == s->room) s->cells = realloc(s->cells, (s->room = s->room * 2 + 4) * sizeof *s->cells);
  s->cells[s->count++] = which;
}
static void put_bond(solid *s, bond b) {
  if (s->bond_count == s->bond_room) s->bonds = realloc(s->bonds, (s->bond_room = s->bond_room * 2 + 8) * sizeof *s->bonds);
  s->bonds[s->bond_count++] = b, s->held += b.b < 0;
}
static int meets(const cell_ *a, const cell_ *b) {
  const float s = 0.002f;
  return a->low.x < b->top.x + s && b->low.x < a->top.x + s && a->low.y < b->top.y + s && b->low.y < a->top.y + s && a->low.z < b->top.z + s && b->low.z < a->top.z + s;
}
static void bind_cell(solid *s, int which, int before) { /* To those before place BEFORE in the body's list, and to the building. */
  cell_ *c = &cells[which];
  for (int i = 0; i < before; i++) {
    const int o = s->cells[i];
    if (o == which || !cells[o].alive || !meets(c, &cells[o])) continue;
    vec at; const float area = touching(c->h, cells[o].h, &at);
    if (area > 0) put_bond(s, (bond){which, o, area, at, 0});
  }
  if (b3Body_GetType(s->id) != b3_staticBody) return; /* What has come loose stays loose, wherever it once hung. */
  const thing *t = &things[c->thing];
  for (int i = 0; i < t->anchors; i++) {
    const room_box *a = &t->anchor[i];
    if (c->low.x > a->at.x + a->half.x || c->top.x < a->at.x - a->half.x || c->low.y > a->at.y + a->half.y || c->top.y < a->at.y - a->half.y || c->low.z > a->at.z + a->half.z || c->top.z < a->at.z - a->half.z) continue;
    const vec lo = {fmaxf(c->low.x, a->at.x - a->half.x), fmaxf(c->low.y, a->at.y - a->half.y), fmaxf(c->low.z, a->at.z - a->half.z)}, hi = {fminf(c->top.x, a->at.x + a->half.x), fminf(c->top.y, a->at.y + a->half.y), fminf(c->top.z, a->at.z + a->half.z)};
    const vec d = sub(hi, lo);
    put_bond(s, (bond){which, -1, fmaxf(d.x * d.y, fmaxf(d.y * d.z, d.x * d.z)), scale(add(lo, hi), 0.5f), 0});
  }
}
#ifndef CRUMB
#define CRUMB 0.40f
#define DUST 0.30f
#define MUCH 250
#define CALM 0.08f
#endif
#ifndef JOINED
#define JOINED 0.25f
#endif
static int much_falls; /* Then larger pieces than usual let each other through: nobody follows one of a thousand, and a step has to be short. */
static void give_shape(int which) {
  cell_ *c = &cells[which];
  if (c->ghost) return;
  const material *m = &materials[c->material];
  b3ShapeDef def = b3DefaultShapeDef();
  def.density = m->density, def.baseMaterial.friction = m->friction, def.baseMaterial.restitution = m->bounce, def.updateBodyMass = false;
  def.enableHitEvents = true, def.userData = (void *)(intptr_t)(which + 1);
  def.filter.categoryBits = 1; /* Box3D means every category by default. */
  /* Splinters and shards let each other through: wedged in heaps they would never come to rest. */
  const vec d = sub(c->top, c->low);
  if ((c->material == GLASS || c->material == SCREEN || c->material == LAMP) && fmaxf(d.x, fmaxf(d.y, d.z)) < 0.30f) def.filter.categoryBits = 2, def.filter.maskBits = ~2ull;
  const float long_ = fmaxf(d.x, fmaxf(d.y, d.z)); const int fixed = b3Body_GetType(solids[c->body].id) == b3_staticBody;
  if (fixed) def.filter.categoryBits |= 32;
  else if (c->material != PAPER && long_ < (much_falls ? CRUMB : 0.20f) && solids[c->body].count <= 1) def.filter.categoryBits = 2, def.filter.maskBits = long_ < (much_falls ? DUST : 0.10f) ? 32 : ~2ull; /* The smallest are caught by what stands fast alone. */
  if (!fixed && solids[c->body].count > 40 && long_ < JOINED) def.filter.categoryBits = 64, def.filter.maskBits = 32 | 16; /* Of a cracked piano its larger parts do the touching; a ball meets them all. */
  if (c->material == PAPER && fminf(d.x, fminf(d.y, d.z)) < 0.003f) def.filter.categoryBits = 4, def.filter.maskBits = ~4ull; /* Sheets of paper. */
  if (fixed && c->material == CONCRETE && c->low.y > 3) def.filter.categoryBits = 8, def.filter.maskBits = 16; /* The slab above: what comes from the next floor falls through it, what is thrown stays. */
  b3HullData *h = b3CreateHull((const b3Vec3 *)c->h->corner, c->h->corners, c->h->corners);
  c->shape = h ? b3CreateHullShape(solids[c->body].id, &def, h) : (b3ShapeId){0};
  if (h) b3DestroyHull(h);
}
/* What it weighs by its shapes; a splinter counts as two grams and a centimetre thick, or the least touch would spin it beyond all numbers. */
static void weigh(b3BodyId id) {
  b3Body_ApplyMassFromShapes(id); b3MassData m = b3Body_GetMassData(id); m.mass = fmaxf(m.mass, 0.002f); const float least = m.mass * 6e-5f;
  m.inertia.cx.x += least, m.inertia.cy.y += least, m.inertia.cz.z += least, b3Body_SetMassData(id, m);
}
static int new_solid(vec at, const float *turn, int fixed, vec speed, vec spin) {
  if (solid_count == MOST_SOLIDS) return -1;
  solid *s = &solids[solid_count];
  *s = (solid){.at = at, .moved = 1, .rests = at, .stays = at, .rests_since = step_now, .stays_since = step_now}, memcpy(s->turn, turn, 16);
  b3BodyDef def = b3DefaultBodyDef();
  def.type = fixed ? b3_staticBody : b3_dynamicBody, def.position = b3(at), def.rotation = (b3Quat){{turn[0], turn[1], turn[2]}, turn[3]};
  def.linearVelocity = b3(speed), def.angularVelocity = b3(spin), def.userData = (void *)(intptr_t)(solid_count + 1), def.angularDamping = 0.15f, def.linearDamping = 0.02f; def.sleepThreshold = CALM;
  s->id = b3CreateBody(world, &def);
  return solid_count++;
}

/* Cuts by the material, all through AT in the thing's own frame. */
typedef struct { int count; vec at[48]; float stretch[3]; } seeds;
static int split_by_seeds(const hull *h, const seeds *s, hull *out, int most) {
  int made = 0;
  for (int i = 0; i < s->count && made < most; i++) {
    hull piece = *h; int left = 1;
    for (int j = 0; j < s->count && left; j++) if (j != i) {
      const vec a = s->at[i], b = s->at[j];
      vec n = {(b.x - a.x) * s->stretch[0], (b.y - a.y) * s->stretch[1], (b.z - a.z) * s->stretch[2]};
      const float k = length_of(n), d = ((b.x * b.x - a.x * a.x) * s->stretch[0] + (b.y * b.y - a.y * a.y) * s->stretch[1] + (b.z * b.z - a.z * a.z) * s->stretch[2]) / 2;
      if (k < 1e-9f) continue;
      left = cut(&piece, scale(n, 1 / k), d / k, &piece);
    }
    vec m;
    if (left && volume_of(&piece, &m) > 2e-9f) out[made++] = piece;
  }
  return made;
}
typedef struct { int rays, rings; float angle[20], far[8], offs[8][20]; int axis; vec at; } star; /* Glass: rays from the place struck, chords between them. */
static vec in_plate(int axis, float a, float b) { return axis == 0 ? (vec){0, a, b} : axis == 1 ? (vec){b, 0, a} : (vec){a, b, 0}; }
static int split_by_star(const hull *h, const star *s, hull *out, int most) {
  int made = 0;
  for (int r = 0; r < s->rays; r++) {
    const float from = s->angle[r], to = r + 1 < s->rays ? s->angle[r + 1] : s->angle[0] + 6.283185f, mid = (from + to) / 2;
    hull wedge;
    const vec left = in_plate(s->axis, sinf(from), -cosf(from)), right_ = in_plate(s->axis, -sinf(to), cosf(to)), out_ = in_plate(s->axis, cosf(mid), sinf(mid));
    if (!cut(h, left, dot(left, s->at), &wedge) || !cut(&wedge, right_, dot(right_, s->at), &wedge)) continue;
    for (int k = 0; k <= s->rings && made < most; k++) {
      hull piece = wedge;
      if (k < s->rings) { const float d = s->far[k] * s->offs[k][r]; if (!cut(&wedge, out_, dot(out_, s->at) + d, &piece)) continue; cut(&wedge, scale(out_, -1), -dot(out_, s->at) - d, &wedge); }
      vec m;
      if (volume_of(&piece, &m) > 2e-9f) out[made++] = piece;
      if (k < s->rings) { int left_ = 0; for (int i = 0; i < wedge.corners; i++) left_ |= dot(out_, sub(wedge.corner[i], s->at)) > s->far[k] * s->offs[k][r] + 1e-4f; if (!left_) break; }
    }
  }
  return made;
}
static float off_cell(const cell_ *c, vec p) {
  const vec d = {fmaxf(0, fmaxf(c->low.x - p.x, p.x - c->top.x)), fmaxf(0, fmaxf(c->low.y - p.y, p.y - c->top.y)), fmaxf(0, fmaxf(c->low.z - p.z, p.z - c->top.z))};
  return length_of(d);
}
/* The body's connected parts go their own ways; the one the building holds stays. PUSH acts from AT outwards, in the world. */
static int blown; /* Bodies made in this blow. */
static float carries = 0.06f; /* What weighs less than this many kilograms takes on the blow's whole speed; what weighs more, less. */
static void part(int body, vec at, vec push, float far) {
  solid *s = &solids[body];
  static int root[MOST_CELLS];
  for (int i = 0; i < s->count; i++) root[s->cells[i]] = s->cells[i];
#define ROOT(X) ({ int r_ = (X); while (root[r_] != r_) r_ = root[r_] = root[root[r_]]; r_; })
  for (int i = 0; i < s->bond_count; i++) if (s->bonds[i].b >= 0) { const int a = ROOT(s->bonds[i].a), b = ROOT(s->bonds[i].b); if (a != b) root[a] = b; }
  static uint8_t held[MOST_CELLS]; static int goes[MOST_CELLS]; static float much[MOST_CELLS];
  for (int i = 0; i < s->count; i++) held[s->cells[i]] = 0, goes[s->cells[i]] = -1, much[s->cells[i]] = 0;
  for (int i = 0; i < s->bond_count; i++) if (s->bonds[i].b < 0) held[ROOT(s->bonds[i].a)] = 1;
  const int fixed = s->held > 0 || b3Body_GetType(s->id) == b3_staticBody;
  int stays = -1; float most = 0;
  for (int i = 0; i < s->count; i++) { const int r = ROOT(s->cells[i]); much[r] += cells[s->cells[i]].volume; }
  if (!fixed) for (int i = 0; i < s->count; i++) { const int r = ROOT(s->cells[i]); if (much[r] > most) most = much[r], stays = r; } /* The largest keeps the body. */
  const vec speed = fixed ? (vec){0} : from3(b3Body_GetLinearVelocity(s->id)), spin = fixed ? (vec){0} : from3(b3Body_GetAngularVelocity(s->id)), centre = fixed ? s->at : from3(b3Body_GetWorldCenterOfMass(s->id));
  /* Every shape that goes over reads all contacts of the body it leaves: a wall with rubble against it has thousands. They end all at once, and the next step finds them anew. */
  int leave = 0; for (int i = 0; i < s->count; i++) { const int r = ROOT(s->cells[i]); leave += !(fixed ? held[r] : r == stays); }
  const int anew = leave > 4 && b3Body_IsEnabled(s->id) && leave * b3Body_GetContactCapacity(s->id) > 6000; if (anew) b3Body_Disable(s->id);
  const int first = solid_count;
  int kept = 0;
  for (int i = 0; i < s->count; i++) {
    const int which = s->cells[i], r = ROOT(which);
    if (fixed ? held[r] : r == stays) { s->cells[kept++] = which; continue; }
    if (goes[r] < 0) goes[r] = new_solid(s->at, s->turn, 0, speed, spin), s = &solids[body];
    if (goes[r] < 0) { s->cells[kept++] = which; continue; }
    if (cells[which].shape.index1) b3DestroyShape(cells[which].shape, false);
    tell(WENT_OVER, which, body, goes[r]), cells[which].body = goes[r], put_cell(&solids[goes[r]], which), give_shape(which);
  }
  s->count = kept;
  int bonds = 0; s->held = 0;
  for (int i = 0; i < s->bond_count; i++) {
    const bond b = s->bonds[i]; const int to = cells[b.a].body;
    if (to == body) s->bonds[bonds++] = b, s->held += b.b < 0; else if (b.b < 0 || cells[b.b].body == to) put_bond(&solids[to], b);
  }
  s->bond_count = bonds;
  if (anew) b3Body_Enable(s->id);
  if (!fixed) weigh(s->id);
  for (int n = first; n < solid_count; n++) {
    solid *o = &solids[n];
    weigh(o->id), blown++;
    const vec c = from3(b3Body_GetWorldCenterOfMass(o->id)), r = sub(c, centre), out = sub(c, at);
    const float off = length_of(out), near_ = expf(-off * off / (far * far)), heavy = b3Body_GetMass(o->id), light = fminf(1, carries / (heavy + 0.03f));
    const vec v = add(add(speed, cross(spin, r)), scale(add(push, scale(out, length_of(push) * 0.35f / fmaxf(0.05f, off))), near_ * light * (0.6f + 0.8f * any())));
    const thing *t = &things[cells[o->cells[0]].thing]; const int shard = fixed && cells[o->cells[0]].material == GLASS;
    const vec fall = shard ? scale(t->swept, (any() < 0.25f ? -0.6f : 1) * (0.12f + 0.75f * any())) : (vec){0};
    b3Body_SetLinearVelocity(o->id, b3(add(v, fall)));
    if (heavy < 0.03f) b3Body_SetLinearDamping(o->id, 1.6f); /* Air holds a chip back. */
    const float tumble = length_of(push) * near_ * light * 3;
    b3Body_SetAngularVelocity(o->id, b3(add(add(spin, shard ? cross((vec){0, -2.2f, 0}, fall) : (vec){0}), (vec){(any() - 0.5f) * tumble, (any() - 0.5f) * tumble, (any() - 0.5f) * tumble})));
  }
  if (!fixed && blown) b3Body_SetAwake(s->id, true);
}
static vec at3(float x, float y, float z) { return (vec){x, y, z}; }
/* What is thinner than 4 mm in two of its three directions is no longer a thing. */
static int is_dust(const hull *h) {
  vec low = h->corner[0], top = low;
  for (int i = 1; i < h->corners; i++) { const vec p = h->corner[i]; low = at3(fminf(low.x, p.x), fminf(low.y, p.y), fminf(low.z, p.z)), top = at3(fmaxf(top.x, p.x), fmaxf(top.y, p.y), fmaxf(top.z, p.z)); }
  const vec d = sub(top, low); return (d.x < 0.004f) + (d.y < 0.004f) + (d.z < 0.004f) > 1;
}
/* In the place of cell OLD come COUNT parts of it. */
static void replace_cell(int old, const hull *made, int count) {
  const int body = cells[old].body, thing_ = cells[old].thing, stuff = cells[old].material; solid *s = &solids[body];
  cells[old].alive = 0, tell(HAS_DIED, old, body, body);
  if (cells[old].shape.index1) b3DestroyShape(cells[old].shape, false);
  int k = 0;
  for (int j = 0; j < s->count; j++) if (s->cells[j] != old) s->cells[k++] = s->cells[j];
  s->count = k, k = 0;
  float burns = 0;
  for (int j = 0; j < s->bond_count; j++) if (s->bonds[j].a != old && s->bonds[j].b != old) s->bonds[k++] = s->bonds[j]; else s->held -= s->bonds[j].b < 0, burns = fmaxf(burns, s->bonds[j].fuse);
  s->bond_count = k;
  for (int j = 0; j < count; j++) { if (is_dust(&made[j])) continue; const int n = new_cell(&made[j], thing_, stuff, body); if (n < 0) break; put_cell(s, n), give_shape(n), bind_cell(s, n, s->count - 1); }
  if (burns > 0) for (int j = k; j < s->bond_count; j++) s->bonds[j].fuse = 1 + burns * any(); /* What was about to let go still is. */
}
/* What holds BODY to the building lets go, and it takes SPEED. */
static void tear_off(int body, vec speed) {
  solid *s = &solids[body]; int kept = 0; const int which = s->cells[0]; thing *t = &things[cells[which].thing];
  if (t->since < 0) t->struck = cells[which].middle, t->since = step_now, tell(WAS_STRUCK, cells[which].thing, 0, 0);
  for (int i = 0; i < s->bond_count; i++) if (s->bonds[i].b >= 0) s->bonds[kept++] = s->bonds[i];
  s->bond_count = kept, s->held = 0, blown = 0, part(body, onto(s, cells[which].middle), speed, 2);
}
/* A saw goes through it: the plane through AT with NORMAL, both in the world. Returns whether it fell apart. */
static int saw_cell(int which, vec at, vec normal, float kerf) {
  const int body = cells[which].body; const vec n = unturned(solids[body].turn, normal), p = into(&solids[body], at); hull two[2]; int count = 0;
  if (cut(cells[which].h, n, dot(n, p) - kerf / 2, &two[count]) == 1) count++;
  if (cut(cells[which].h, scale(n, -1), -dot(n, p) - kerf / 2, &two[count]) == 1) count++;
  if (count < 2) return 0;
  thing *t = &things[cells[which].thing];
  if (t->since < 0) t->struck = p, t->since = step_now, tell(WAS_STRUCK, cells[which].thing, 0, 0);
  const int first = cell_count; blown = 0, replace_cell(which, two, count);
  solid *s = &solids[body]; int kept = 0; /* The kerf parts them, thin as it is. */
  for (int i = 0; i < s->bond_count; i++) if (!(s->bonds[i].a >= first && s->bonds[i].b >= first)) s->bonds[kept++] = s->bonds[i];
  s->bond_count = kept, part(body, at, scale(normal, 0.25f), 0.3f), b3Body_SetAwake(solids[body].id, true);
  return 1;
}
/* Takes out of the bar WHICH what lies between LOW and TOP along AXIS (0 x, 2 z), in its own frame; that part falls. */
static void bite_out(int which, int axis, float low, float top) {
  const int body = cells[which].body, n = cell_count; const vec x = {axis == 0, axis == 1, axis == 2}; hull rest, made[3]; int count = 0, middle;
  thing *t = &things[cells[which].thing];
  if (t->since < 0) t->since = step_now, t->struck = scale(x, (low + top) / 2), tell(WAS_STRUCK, cells[which].thing, 0, 0);
  if (cut(cells[which].h, x, low, &made[count]) == 1) count++;
  if (cut(cells[which].h, scale(x, -1), -top, &made[count]) == 1) count++;
  if (!cut(cells[which].h, scale(x, -1), -low, &rest) || !cut(&rest, x, top, &made[count])) return;
  middle = n + count++, replace_cell(which, made, count);
  solid *s = &solids[body]; int kept = 0;
  for (int i = 0; i < s->bond_count; i++) if (s->bonds[i].a != middle && s->bonds[i].b != middle) s->bonds[kept++] = s->bonds[i]; else s->held -= s->bonds[i].b < 0;
  s->bond_count = kept, part(body, onto(s, cells[middle].middle), (vec){0, -4, 0}, 1);
}
#include "walls.h"
/* A blow at AT along PUSH, metres a second, both in the world. HARD: 1 is a hammer swung well. SIZE: half the tool's width. Returns the bodies it made. */
static int strike_cell(int which, vec at, vec push, float hard, float size) {
  if (cells[which].material == BRICK) return strike_wall(which, at, push, hard, size);
  const int body = cells[which].body, thing_ = cells[which].thing, stuff = cells[which].material;
  solid *s = &solids[body];
  thing *t = &things[thing_];
  const material *m = &materials[stuff];
  const vec p = into(s, at);
  const float reach = m->reach * fminf(2.2f, sqrtf(hard)) + (m->reach > 0) * size;
  blown = 0;
  if (cell_count > MOST_CELLS - 400 || solid_count > MOST_SOLIDS - 400) return 0;
  if (reach > 0) {
    star rays = {0}; seeds near_ = {0};
    if (stuff == GLASS || stuff == SCREEN || stuff == LAMP) {
      rays.axis = t->axis, rays.at = p, rays.rays = size < 0.01f ? 4 : 9 + (int)(any() * 5), rays.rings = 0; /* Struck by a falling thing it only splits. */
      for (int i = 0; i < rays.rays; i++) rays.angle[i] = 6.283185f * (i + 0.75f * any()) / rays.rays;
      for (float far = size * 0.6f + 0.012f; size >= 0.01f && far < reach && rays.rings < 7; far *= 1.55f + 0.5f * any()) {
        for (int i = 0; i < 20; i++) rays.offs[rays.rings][i] = 0.75f + 0.5f * any();
        rays.far[rays.rings++] = far;
      }
    } else {
      /* Seeds about the place struck, thick near it: cells between them. Wood's are long along the grain. */
      const float grain = stuff == WOOD ? 1 / 90.f : stuff == LACQUERED ? 1 / 12.f : 1;
      near_.stretch[0] = near_.stretch[1] = near_.stretch[2] = 1;
      if (grain < 1) near_.stretch[t->axis] = grain;
      const int through = grain < 1 ? -1 : t->axis;
      near_.count = stuff == CERAMIC ? 12 : stuff == WOOD ? 26 : 34;
      if (size < 0.01f) near_.count = 6;
      for (int i = 0; i < near_.count; i++) {
        const float far = i < near_.count * 2 / 3 ? (size + 0.02f) * 1.5f * sqrtf(any()) : reach * (0.5f + 0.9f * any()), angle = 6.283185f * any(), rise = 2 * any() - 1, flat = sqrtf(1 - rise * rise);
        float o[3] = {far * flat * cosf(angle), far * flat * sinf(angle), far * rise};
        if (through >= 0) { const float x = far * cosf(angle), y = far * sinf(angle); o[through] = 0, o[(through + 1) % 3] = x, o[(through + 2) % 3] = y; }
        else o[t->axis] = (2 * any() - 1) * (i < near_.count * 2 / 3 ? 0.10f + size : reach);
        near_.at[i] = add(p, (vec){o[0], o[1], o[2]});
      }
    }
    const int before = s->count;
    int struck[256], strucks = 0;
    for (int i = 0; i < before && strucks < 256; i++) {
      const cell_ *c = &cells[s->cells[i]];
      const vec d = sub(c->top, c->low);
      float a = fmaxf(d.x, fmaxf(d.y, d.z)), b = d.x + d.y + d.z - a - fminf(d.x, fminf(d.y, d.z)); /* Its longest two. */
      if (c->material != stuff || c->thing != thing_ || off_cell(c, p) > reach * 0.8f || (stuff == WOOD ? a : b) < m->smallest || a < 1.6f * m->smallest) continue;
      if (off_cell(c, p) > size * 1.2f && a < reach * 0.35f) continue; /* Small ones farther off have cracked enough. */
      struck[strucks++] = s->cells[i];
    }
    static hull made[320];
    for (int i = 0; i < strucks; i++) {
      const int old = struck[i];
      const int count = rays.rays ? split_by_star(cells[old].h, &rays, made, 320) : split_by_seeds(cells[old].h, &near_, made, 320);
      if (count < 2) continue;
      if (stuff == PLASTER && size > 0.012f) for (int j = 0; j < count; j++) if (any() < 0.4f) for (int f = 0; f < made[j].sides; f++) if (made[j].side[f].kind == FACE) made[j].side[f].kind = BARE; /* The paper comes off with it. */
      replace_cell(old, made, count);
    }
  }
  /* What the bonds near it stand. */
  int left = 0;
  const float far = fmaxf(reach, 0.12f);
  for (int i = 0; i < s->bond_count; i++) {
    bond b = s->bonds[i];
    const material *n = b.b >= 0 ? &materials[cells[b.b].material] : &materials[cells[b.a].material], *o = &materials[cells[b.a].material];
    const float d = length_of(sub(b.at, p)) / far, stands = fminf(fminf(n->tough, o->tough), 9000) * b.area * (0.5f + any());
    const int brittle = cells[b.a].material == GLASS || cells[b.a].material == LAMP;
    if (size > 0.2f && length_of(sub(b.at, p)) < 1.2f * size && n->tough < 9000) { s->held -= b.b < 0; continue; } /* As wide as what comes, nothing holds. */
    const float load_ = hard * (brittle ? 0.30f : 9) * expf(-3.f * d * d);
    if (d < 2.5f && load_ > stands) { s->held -= b.b < 0; continue; }
    /* What does not break bends at its holds: two or three blows anywhere on it, and it comes off. */
    const float bends = b.b < 0 && !m->reach && hard > 0.4f ? 0.45f * hard * (0.7f + 0.6f * any()) / (1 + 0.5f * length_of(sub(b.at, p))) : !m->reach && (b.a == which || b.b == which) && hard > 0.4f ? 0.33f * hard * (0.7f + 0.6f * any()) / (1 + length_of(sub(b.at, p))) : d < 2.5f && !brittle ? 2.5f * load_ / stands : 0;
    if (b.hurt > 0 && b.hurt + bends > 1) { s->held -= b.b < 0; continue; }
    b.hurt += bends;
    /* Cracked glass hangs together for a moment. */
    const float wide_ = length_of(sub(b.at, p)); /* Metres. */
    /* A tool's blow brings most of it down, the frame's foot keeps its teeth. */
    const float lets = b.b >= 0 ? 0.88f : b.at.y < p.y - 0.4f ? 0.3f : 0.86f;
    if (brittle && !b.fuse && wide_ < (hard > 0.5f ? 0.8f + 0.9f * hard : 0.3f) && any() < lets) b.fuse = 3 + 25 * any() + 45 * wide_ * any();
    s->bonds[left++] = b;
  }
  s->bond_count = left;
  if (t->since < 0 && stuff == GLASS) { const float across = t->axis == 0 ? push.x : t->axis == 1 ? push.y : push.z, side = across < 0 ? -1 : 1; t->swept = (vec){t->axis == 0 ? side : 0, t->axis == 1 ? side : 0, t->axis == 2 ? side : 0}; }
  if (t->since < 0) t->struck = p, t->since = step_now, tell(WAS_STRUCK, thing_, 0, 0);
  carries = fminf(1, 0.05f * fmaxf(hard, 0.4f)), part(body, at, push, fmaxf(far * 0.6f, 0.15f)), carries = 0.06f;
  /* What stayed whole takes the push as one. */
  if (!solids[body].held && b3Body_GetType(solids[body].id) == b3_dynamicBody) {
    const float heavy = b3Body_GetMass(solids[body].id), gives = fminf(heavy, 1.4f * hard) * 0.7f;
    if (heavy < 5 && push.y < -1) push = add(push, at3(1.5f * (any() - 0.5f), -1.35f * push.y, 1.5f * (any() - 0.5f))); /* A light thing on a desk jumps. */
    b3Body_ApplyLinearImpulse(solids[body].id, b3(scale(push, gives)), b3(at), true);
  }
  return blown;
}
/* Cracked glass lets go, piece by piece. */
static void burn_fuses(void) {
  for (int n = 0, count = solid_count; n < count; n++) {
    solid *s = &solids[n]; int left = 0, went = 0; vec at = {0};
    for (int i = 0; i < s->bond_count; i++) {
      bond b = s->bonds[i];
      if (b.fuse > 0 && --b.fuse <= 0) { went++, s->held -= b.b < 0, at = b.at; continue; }
      s->bonds[left++] = b;
    }
    if (went) s->bond_count = left, blown = 0, part(n, onto(s, at), (vec){0, -0.2f, 0}, 0.3f);
  }
}
/* A thing of its own: its cells are given in the world, where they stand; it is one body. */
static int begin_thing(int pattern, int axis, float r, float g_, float b, float shine) {
  things[thing_count] = (thing){.pattern = pattern, .axis = axis, .colour = {r, g_, b}, .shine = shine, .since = -1e6f};
  return thing_count++;
}
static void hold(int thing_, vec at, vec half) { thing *t = &things[thing_]; if (t->anchors < 6) t->anchor[t->anchors++] = (room_box){at, half}; }
static int begin_solid(int fixed) { return new_solid((vec){0}, (float[]){0, 0, 0, 1}, fixed, (vec){0}, (vec){0}); }
static int add_cell(int body, int thing_, int material_, hull h) {
  const int n = new_cell(&h, thing_, material_, body);
  solid *s = &solids[body];
  put_cell(s, n), give_shape(n), bind_cell(s, n, s->count - 1);
  return n;
}
static void end_solid(int body) { if (b3Body_GetType(solids[body].id) == b3_dynamicBody) weigh(solids[body].id), b3Body_SetAwake(solids[body].id, false); }
