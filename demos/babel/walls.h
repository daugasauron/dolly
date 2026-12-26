/* Walls of brick, laid in courses. A blow takes out the bricks near it one by one and leaves the rest of the wall in larger parts that end in teeth; what then
 * hangs with nothing under it lets go a moment later, and with it what hung on that wall. The building's steel stands on its own. Part of cells.h's world. */
#pragma once
enum { MOST_WALLS = 48, MOST_HUNG = 400, LAID = 700 };
static const float COURSE = 0.08f, LONG = 0.24f, SPANS = 0.80f; /* SPANS: how far a course reaches out over nothing. */
static int walls[MOST_WALLS], wall_count, hung[MOST_HUNG], hung_count, wall_struck = -1; /* The step of the last blow that opened one. */
typedef struct { float u0, u1, y0, y1; } slab_part;
/* A part of the wall as a hull: U along it, Y up, D0 to D1 through it. The old one's faces stay painted, but about the blow the plaster has come off. */
static hull laid(int axis, slab_part p, float d0, float d1, const float *deep, const uint8_t *kinds, int bare) {
  const vec m = axis == 0 ? (vec){(d0 + d1) / 2, (p.y0 + p.y1) / 2, (p.u0 + p.u1) / 2} : (vec){(p.u0 + p.u1) / 2, (p.y0 + p.y1) / 2, (d0 + d1) / 2};
  const vec half = axis == 0 ? (vec){(d1 - d0) / 2, (p.y1 - p.y0) / 2, (p.u1 - p.u0) / 2} : (vec){(p.u1 - p.u0) / 2, (p.y1 - p.y0) / 2, (d1 - d0) / 2};
  hull h = box_hull(m, half);
  for (int f = 0; f < 6; f++) h.side[f].kind = BROKEN;
  if (d0 < deep[0] + 1e-4f) h.side[2 * axis].kind = bare && kinds[0] == FACE ? BARE : kinds[0];
  if (d1 > deep[1] - 1e-4f) h.side[2 * axis + 1].kind = bare && kinds[1] == FACE ? BARE : kinds[1];
  return h;
}
static int split_wall(const cell_ *c, int axis, vec p, float reach, hull *out) {
  const float low[3] = {c->low.x, c->low.y, c->low.z}, top[3] = {c->top.x, c->top.y, c->top.z}, u = axis ? p.x : p.z, deep[2] = {low[axis], top[axis]};
  const uint8_t kinds[2] = {c->h->side[2 * axis].kind, c->h->side[2 * axis + 1].kind}; const slab_part all = {low[2 - axis], top[2 - axis], low[1], top[1]}; int made = 0;
#define LAY(U0, U1, Y0, Y1, BARE_) do { const slab_part s_ = {U0, U1, Y0, Y1}; if (made < LAID && s_.u1 - s_.u0 > 0.004f && s_.y1 - s_.y0 > 0.004f) out[made++] = laid(axis, s_, deep[0], deep[1], deep, kinds, BARE_); } while (0)
  const int first = (int)floorf(fmaxf(all.y0, p.y - reach) / COURSE / 3 + 1e-3f) * 3, last = (int)ceilf(fminf(all.y1, p.y + reach) / COURSE / 3 - 1e-3f) * 3;
  const float under = fmaxf(all.y0, first * COURSE), over = fminf(all.y1, last * COURSE);
  if (over <= under) return 0;
  for (float x = all.u0; x < all.u1 - 0.004f; x = all.u1 - x < 1.8f ? all.u1 : x + 1.2f) { const float to = all.u1 - x < 1.8f ? all.u1 : x + 1.2f; LAY(x, to, all.y0, under, 0); LAY(x, to, over, all.y1, 0); } /* Nothing longer than two strides falls in one piece. */
  for (int j = first; j < last; j += 3) { /* Three courses at a time. */
    float left[3], right_[3], l = 1e9f, r = -1e9f; const float y0 = fmaxf(under, j * COURSE), y1 = fminf(over, (j + 3) * COURSE);
    for (int k = 0; k < 3; k++) {
      const float off = (j + k + 0.5f) * COURSE - p.y, w = reach * reach > off * off ? sqrtf(reach * reach - off * off) : 0, begins = (j + k) & 1 ? LONG / 2 : 0;
      left[k] = floorf((u - w * (0.80f + 0.35f * any()) - begins) / LONG) * LONG + begins, right_[k] = ceilf((u + w * (0.80f + 0.35f * any()) - begins) / LONG) * LONG + begins, l = fminf(l, left[k]), r = fmaxf(r, right_[k]);
    }
    l = fmaxf(all.u0, l), r = fminf(all.u1, r);
    if (r <= l) { LAY(all.u0, all.u1, y0, y1, 0); continue; }
    for (int side_ = 0; side_ < 2; side_++) { /* What stays, the nearest two feet of it a part of its own. */
      const float a = side_ ? r : all.u0, b = side_ ? all.u1 : l, near_ = 0.36f + LONG * (int)(2 * any());
      if (b - a > near_ + 0.3f) { if (side_) { LAY(a, a + near_, y0, y1, any() < 0.4f); LAY(a + near_, b, y0, y1, 0); } else { LAY(a, b - near_, y0, y1, 0); LAY(b - near_, b, y0, y1, any() < 0.4f); } } else LAY(a, b, y0, y1, any() < 0.4f);
    }
    for (int k = 0; k < 3; k++) {
      const float v0 = fmaxf(y0, (j + k) * COURSE), v1 = fminf(y1, (j + k + 1) * COURSE), begins = (j + k) & 1 ? LONG / 2 : 0, mid = (v0 + v1) / 2; if (v1 - v0 < 0.004f) continue;
      for (float x = floorf((l - begins) / LONG + 1e-3f) * LONG + begins; x < r - 0.004f; x += LONG) {
        const float a = fmaxf(l, x), b = fminf(r, x + LONG), off = hypotf((a + b) / 2 - u, mid - p.y); if (b - a < 0.004f || made > LAID - 2) continue;
        const slab_part s = {a, b, v0, v1}; const float through = deep[1] - deep[0];
        if (through > 0.17f && off < 0.62f * reach) { const float m = (deep[0] + deep[1]) / 2; out[made++] = laid(axis, s, deep[0], m, deep, kinds, any() < 0.75f), out[made++] = laid(axis, s, m, deep[1], deep, kinds, any() < 0.75f); }
        else out[made++] = laid(axis, s, deep[0], deep[1], deep, kinds, any() < 0.6f);
      }
    }
  }
#undef LAY
  return made;
}
/* What carries what: downwards to the floor or a beam all is firm; sideways a course reaches SPANS far. What nothing carries lets go, the lowest first. */
static void wall_stands(solid *s, vec p) {
  static float far[MOST_CELLS]; int moved = 1;
  for (int i = 0; i < s->count; i++) far[s->cells[i]] = 99;
  for (int i = 0; i < s->bond_count; i++) if (s->bonds[i].b < 0) far[s->bonds[i].a] = 0;
  for (int turns = 0; moved && turns < 60; turns++) {
    moved = 0;
    for (int i = 0; i < s->bond_count; i++) {
      const bond *b = &s->bonds[i]; if (b->b < 0 || b->fuse) continue;
      const cell_ *x = &cells[b->a], *y = &cells[b->b]; const float dy = y->middle.y - x->middle.y, across = hypotf(y->middle.x - x->middle.x, y->middle.z - x->middle.z);
      const int up_ = fabsf(b->at.y - x->top.y) < 0.004f || fabsf(b->at.y - x->low.y) < 0.004f; /* They lie on each other. */
      const float to_y = up_ ? (dy > 0 ? 0 : 0.7f) : fminf(across, 0.6f), to_x = up_ ? (dy < 0 ? 0 : 0.7f) : fminf(across, 0.6f);
      if (far[b->a] + to_y < far[b->b] - 1e-4f) far[b->b] = far[b->a] + to_y, moved = 1;
      if (far[b->b] + to_x < far[b->a] - 1e-4f) far[b->a] = far[b->b] + to_x, moved = 1;
    }
  }
  for (int i = 0; i < s->bond_count; i++) {
    bond *b = &s->bonds[i]; if (b->fuse || b->b < 0) continue;
    const int a = far[b->a] > SPANS, c = far[b->b] > SPANS; if (!a && !c) continue;
    if (a != c || any() < 0.55f) b->fuse = 5 + 22 * any() + 16 * fmaxf(0, b->at.y - p.y) + 9 * hypotf(b->at.x - p.x, b->at.z - p.z); /* It comes as parts, not as one, and from the blow outward. */
  }
}
/* What hung on it has nothing to hang on. */
static void unhang(void) {
  for (int h = 0; h < hung_count; h++) {
    solid *s = &solids[hung[h]]; int kept = 0, went = 0; if (!s->held) continue;
    for (int i = 0; i < s->bond_count; i++) {
      const bond b = s->bonds[i]; int stands = b.b >= 0;
      for (int w = 0; w < wall_count && !stands; w++) for (int k = 0; k < solids[walls[w]].count && !stands; k++) { const cell_ *c = &cells[solids[walls[w]].cells[k]]; stands = off_cell(c, b.at) < 0.06f; }
      if (stands) s->bonds[kept++] = b; else went++, s->held--;
    }
    if (went) s->bond_count = kept, blown = 0, part(hung[h], onto(s, cells[s->cells[0]].middle), (vec){0, -0.3f, 0}, 1);
  }
}
static int strike_wall(int which, vec at, vec push, float hard, float size) {
  const int body = cells[which].body, thing_ = cells[which].thing, axis = things[thing_].axis; solid *s = &solids[body]; const vec p = into(s, at);
  const float reach = 0.07f + 1.25f * size + 0.10f * hard; static hull made[LAID]; blown = 0;
  if (cell_count > MOST_CELLS - 1200 || solid_count > MOST_SOLIDS - 1200) return 0;
  thing *t = &things[thing_]; if (t->since < 0) t->struck = p, t->since = step_now, tell(WAS_STRUCK, thing_, 0, 0);
  int struck[256], strucks = 0;
  for (int i = 0; i < s->count && strucks < 256; i++) { const cell_ *c = &cells[s->cells[i]]; const vec d = sub(c->top, c->low); if (c->material == BRICK && off_cell(c, p) < reach && fmaxf(d.x, fmaxf(d.y, d.z)) > LONG + 0.01f) struck[strucks++] = s->cells[i]; }
  for (int i = 0; i < strucks; i++) { const int many = split_wall(&cells[struck[i]], axis, p, reach, made); if (many > 1) replace_cell(struck[i], made, many); }
  int left = 0;
  for (int i = 0; i < s->bond_count; i++) {
    bond b = s->bonds[i]; const vec o = sub(b.at, p); const float d = length_of(o) / reach, load_ = hypotf(axis ? o.x : o.z, o.y) < 1.25f * size ? 9 : fminf(1.6f, hard) * expf(-1.35f * d * d); /* As wide as what comes, nothing holds. */
    if (d < 1.4f && (cells[b.a].material == BRICK || b.b < 0)) { if (load_ > (0.40f + 0.35f * any()) * fminf(1, b.area / 0.012f)) { s->held -= b.b < 0; continue; } b.area *= 1 - 0.7f * fminf(1, load_); } /* A second blow finds it weaker. */
    s->bonds[left++] = b;
  }
  s->bond_count = left, wall_struck = step_now;
  if (s->held && b3Body_GetType(s->id) == b3_staticBody) wall_stands(s, p);
  carries = fminf(1.4f, 0.4f * fmaxf(hard, 0.4f)), part(body, at, push, fmaxf(reach * 0.7f, 0.15f)), carries = 0.06f;
  return blown;
}
