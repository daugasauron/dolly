/* What carries the building. A post cracks at a heavy blow and gives way at the second or third; then the slab about its head comes down piece by piece, and rails,
 * panels and lamps with it. Above the top storey is the sky. Part of furor.c. */
enum { MOST_SAGS = 7, GROANS = 26 }; /* Sixtieths between the post and the first piece. */
static struct { vec at; float wide; int since, post, went; } sags[MOST_SAGS]; static int sag_count;
static void frame_new(void) { sag_count = 0, floor_.count = slab_.count = 0; }
static int posts_gone(void) { int n = 0; for (int i = 0; i < 7; i++) n += frame_[i].gone; return n; }
static void post_cracks(post *p, vec at, vec v) {
  enum { SEEDS = 26 }; static hull made[SEEDS]; const hull whole = *cells[p->cell].h; const vec low = cells[p->cell].low, top = cells[p->cell].top, m = cells[p->cell].middle; vec seed[SEEDS]; int many = 0;
  for (int i = 0; i < SEEDS; i++) { const int near_ = i >= 11; seed[i] = at3(low.x + (top.x - low.x) * any(), near_ ? at.y + 0.75f * (any() - 0.5f) : low.y + (top.y - low.y) * (i + 0.5f) / 11, low.z + (top.z - low.z) * any()); }
  for (int i = 0; i < SEEDS; i++) {
    made[many] = whole; int left = 1;
    for (int j = 0; j < SEEDS && left; j++) if (j != i) { const vec d = sub(seed[j], seed[i]); left = length_of(d) > 1e-3f; if (left) cut(&made[many], unit(d), dot(unit(d), scale(add(seed[i], seed[j]), 0.5f)) - 0.002f, &made[many]); }
    many += left && made[many].sides > 3;
  }
  const int first = cell_count, body = cells[p->cell].body; replace_cell(p->cell, made, many); p->cell = first;
  /* What sat on its edges where it was struck flies off. */
  solid *s = &solids[body]; int kept = 0; const vec side = scale(unit(at3(v.x, 0, v.z)), -0.09f);
#define FLIES(C) (cells[C].volume < 0.0022f && length_of(sub(cells[C].middle, add(at3(m.x, at.y, m.z), side))) < 0.30f)
  for (int i = 0; i < s->bond_count; i++) { const bond b = s->bonds[i]; if (FLIES(b.a) || (b.b >= 0 && FLIES(b.b))) s->held -= b.b < 0; else s->bonds[kept++] = b; }
#undef FLIES
  s->bond_count = kept, blown = 0, part(body, at, scale(v, -0.4f), 1);
}
static void post_gives(post *p, vec at, vec v) {
  const int body = cells[p->cell].body; solid *s = &solids[body]; int kept = 0; p->gone = 1;
  for (int i = 0; i < s->bond_count; i++) { const bond b = s->bonds[i]; if (b.at.y < 0.35f || b.at.y > 2.75f || (b.b >= 0 && any() < 0.35f)) s->bonds[kept++] = b; else s->held -= b.b < 0; }
  s->bond_count = kept, blown = 0, part(body, at, scale(v, 0.5f), 1.2f), wall_struck = step_now;
  if (sag_count < MOST_SAGS) sags[sag_count].at = at, sags[sag_count].wide = p == &frame_[6] ? 1.8f : 2.2f, sags[sag_count].post = p - frame_, sags[sag_count].went = 0, sags[sag_count++].since = step_now;
}
/* 1 when it gave way. */
static int post_struck(int i, vec at, vec v) {
  post *p = &frame_[i]; const float fast = length_of(v); if (p->gone || step_now - p->struck < 25 || cell_count > MOST_CELLS - 2000) return 0;
  const vec on = at3(posts[i][0], fminf(2.2f, fmaxf(0.5f, at.y)), posts[i][1]), back_ = scale(unit(at3(-v.x, 0.4f, -v.z)), 0.15f); const int first = p->hurt == 0;
  p->struck = step_now, p->hurt += fast > 5 ? 0.5f : 0.34f; thuds = 1, shake_speed[1] += 0.7f, shake_speed[0] += 0.5f * (any() - 0.5f);
  fling(add(on, back_), scale(back_, 9), 60, 0.011f, grey_, 0, 1.6f), puff(add(on, back_), 0.35f);
  if (first) post_cracks(p, on, v); else for (int k = 0; k < 2; k++) puff(at3(on.x, 2.9f, on.z), 0.2f);
  if (talks) fprintf(stderr, "  ball: strikes post %d at %.1f m/s, it is hurt %.2f\n", i, fast, p->hurt);
  if (p->hurt < 0.99f) return 0;
  post_gives(p, on, v); return 1;
}
/* Its head hung on the slab. */
static void head_falls(const post *p) {
  for (int c = 0, all = cell_count; c < all; c++) if (cells[c].alive && cells[c].thing == cells[p->cell].thing && cells[c].middle.y > 2 && solids[cells[c].body].held) {
    const int body = cells[c].body; solid *s = &solids[body]; int kept = 0;
    for (int i = 0; i < s->bond_count; i++) { const bond b = s->bonds[i]; if (b.b < 0 && b.at.y > 2) s->held--; else s->bonds[kept++] = b; }
    s->bond_count = kept, blown = 0, part(body, cells[c].middle, at3(0, -0.4f, 0), 0.5f);
  }
}
/* The brick beside a corner's post goes with it, from there outward. */
static void wall_follows(const post *p, int nth) {
  const float *at = posts[p - frame_], off = 0.35f + 0.42f * (nth / 2); const vec on = nth & 1 ? at3(at[0], 0, at[1] + (at[1] < -1 ? off : -off)) : at3(at[0] + (at[0] < 0 ? off : -off), 0, at[1]);
  for (int up = 0; up < 2; up++) for (int i = 0, all = cell_count; i < all; i++) { const cell_ *c = &cells[i]; const vec q = add(on, at3(0, up ? 1.5f : 2.55f, 0));
    if (c->alive && c->material == BRICK && solids[c->body].held && off_cell(c, q) < 0.26f) { blow(i, q, at3(0.6f * (any() - 0.5f), -2.2f, (any() - 0.5f)), 1.2f, up ? 0.30f : 0.40f, 0); return; } }
}
static void frame_step(void) {
  for (int k = 0; k < sag_count; k++) {
    const int since = step_now - sags[k].since; const vec at = sags[k].at; if (since > 240) continue;
    if (since < 90) groans = 1; else if (since < 100) groans = 0;
    if (since < GROANS) { if (since % 3 == 0) { fling(at3(at.x + 2 * (any() - 0.5f), 2.66f, at.z + 2 * (any() - 0.5f)), at3(0, -0.3f, 0), 3, 0.009f, grey_, 0, 0.3f); } shake_speed[1] += 0.2f * (any() - 0.5f); continue; }
    if (!slab_.count) { crack_slab(&slab_, slab_cell, at, 0.004f); continue; }
    if (cell_count > MOST_CELLS - 1500) continue;
    if (since >= GROANS + 8 + 7 * sags[k].went && sags[k].went < (sags[k].post == 6 ? 1 : 12)) { if (sags[k].went) wall_follows(&frame_[sags[k].post], sags[k].went - 1); else head_falls(&frame_[sags[k].post]); sags[k].went++; continue; }
    /* The nearest first, one in a step; what is right over him stays. */
    int next = -1; float least = fminf(sags[k].wide, 0.3f + 0.035f * (since - GROANS));
    for (int i = 0; i < slab_.count; i++) if (!slab_.gone[i]) { const float off = hypotf(slab_.seed[i].x - at.x, slab_.seed[i].z - at.z); if (off < least && hypotf(slab_.seed[i].x - feet.x, slab_.seed[i].z - feet.z) > 0.85f) least = off, next = i; }
    if (next < 0) continue;
    open_ceiling(at3(slab_.seed[next].x, 0, slab_.seed[next].z), 0.50f), let_go(&slab_, next, 0.3f, 6);
    if (since % 4 < 2) thuds = 0.5f, shake_speed[1] += 0.35f;
  }
}
