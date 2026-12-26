/* The third piano is one too many: the floor cracks round it, lets go, and he who stands there goes down with it into the same office one storey below, later in the
 * evening. Two offices do not fit on the card, so the lower one is built on its own thread while the upper one, as the card last had it, recedes above. Part of furor.c. */
enum { MOST_PARTS = 400, CRACKS = 50, GIVES = 88 }; /* Sixtieths after the bell's third piano. */
static const vec HOLE = {0.50f, 0, 0.95f}, LANDS = {-0.30f, 0, 2.25f}; /* Where one arrives: the ceiling breaks between him and the desk. */
static struct {
  float speed, before, was, high; /* Of the feet above the floor they belong to: two steps ago, one, and now. */
  int storey, cracked, steps, hits;
  float drop, dark, lit, lid; /* How far has been fallen since the card stands still, for how long, and how much of the picture is seen. */
  double took; int between, warm; /* BETWEEN: two storeys, from go_dark() until the lower one is lit. */ atomic_int built; pthread_t builds; struct { int corners, glass, bits; } drawn; int landed; float dip, dip_speed;
} fall = {.lid = 1};
typedef struct { int count, parts[MOST_PARTS]; vec seed[MOST_PARTS]; unsigned char gone[MOST_PARTS]; } in_parts;
static in_parts floor_, slab_; /* What is under his feet, and what is over his head. */
static const float grey_[] = {0.33f, 0.32f, 0.30f};
static float beside_line(vec p, vec a, vec b) { const vec d = {b.x - a.x, 0, b.z - a.z}; const float l = d.x * d.x + d.z * d.z, t = l > 1e-6f ? fmaxf(0, fminf(1, ((p.x - a.x) * d.x + (p.z - a.z) * d.z) / l)) : 0; return hypotf(p.x - a.x - d.x * t, p.z - a.z - d.z * t); }
/* The slab in pieces that still lie where they lay; near MIDDLE the cracks gape. */
static void crack_slab(in_parts *in, int slab, vec middle, float gape) {
  static hull made[MOST_PARTS]; const hull whole = *cells[slab].h; const vec low = cells[slab].low, top = cells[slab].top; const float each = 0.70f; int count = 0;
  for (float x = low.x + each / 2; x < top.x; x += each) for (float z = low.z + each / 2; z < top.z; z += each)
    if (count < MOST_PARTS && any() > 0.24f) in->seed[count++] = at3(x + (any() - 0.5f) * 0.62f, 0, z + (any() - 0.5f) * 0.62f);
  for (int i = 0; i < count; i++) {
    made[i] = whole;
    for (int j = 0; j < count; j++) if (j != i) {
      const vec d = sub(in->seed[j], in->seed[i]), m = scale(add(in->seed[i], in->seed[j]), 0.5f); const float far = length_of(d); if (far > 2.4f) continue;
      const vec n = scale(d, 1 / far); const float off = hypotf(m.x - middle.x, m.z - middle.z); cut(&made[i], n, dot(n, m) - gape * expf(-off * off / 4), &made[i]);
    }
  }
  const int first = cell_count; replace_cell(slab, made, count);
  for (int i = 0; i < count; i++) in->parts[i] = first + i;
  in->count = cell_count - first == count ? count : 0, memset(in->gone, 0, sizeof in->gone);
}
/* One piece lets go. */
static void let_go(in_parts *in, int i, float speed, int much) {
  const int c = in->parts[i], body = cells[c].body; solid *s = &solids[body]; int kept = 0; in->gone[i] = 1, wall_struck = step_now;
  for (int k = 0; k < s->bond_count; k++) if (s->bonds[k].a != c && s->bonds[k].b != c) s->bonds[kept++] = s->bonds[k]; else s->held -= s->bonds[k].b < 0;
  s->bond_count = kept, blown = 0, part(body, onto(s, cells[c].middle), at3(0, -1, 0), 1);
  if (cells[c].body == body) return;
  b3Body_SetLinearVelocity(solids[cells[c].body].id, (b3Vec3){0.4f * (any() - 0.5f), -speed, 0.4f * (any() - 0.5f)}), b3Body_SetAngularVelocity(solids[cells[c].body].id, (b3Vec3){1.6f * (any() - 0.5f), 0.4f * (any() - 0.5f), 1.6f * (any() - 0.5f)});
  const vec m = cells[c].middle; for (int k = 0; k < 3; k++) fling(at3(m.x + 0.6f * (any() - 0.5f), m.y - 0.09f, m.z + 0.6f * (any() - 0.5f)), at3(0, -0.5f - speed, 0), much, 0.012f, grey_, 0, speed > 1 ? 0.18f : 0.6f);
  puff(at3(m.x, m.y, m.z), 0.5f);
}
/* What lies on a piece that goes, asleep, wakes. */
static void wake_above(vec at, float wide_) {
  for (int i = 0; i < solid_count; i++) if (solids[i].count && b3Body_GetType(solids[i].id) == b3_dynamicBody && b3Body_IsEnabled(solids[i].id) && !b3Body_IsAwake(solids[i].id)) {
    const vec m = from3(b3Body_GetWorldCenterOfMass(solids[i].id)); if (hypotf(m.x - at.x, m.z - at.z) < wide_) b3Body_SetAwake(solids[i].id, true);
  }
}
static void hands_gone(void) { const tool *t = &tools[held_tool]; const int all[] = {t->item, t->hand[0], t->hand[1], t->sleeve[0], t->sleeve[1]}; for (int i = 0; i < 5; i++) write_pose(all[i], at3(0, -9, 0), solids[all[i]].turn); }
static int falls(void) { return fall.high != 0; }
/* One sixtieth of it. */
static void fall_on(float seconds) {
  fall.before = fall.was, fall.was = fall.high;
  if (fall.high > 0) { /* Down through the ceiling. */
    fall.speed += 9.81f * seconds, fall.high -= fall.speed * seconds;
    if (fall.high <= 0) {
      fall.high = winds = 0, fall.landed = step_now, fall.dip_speed = 3.6f, shake_speed[1] -= 2.2f, shake_speed[2] += 1.1f, thuds = 1;
      for (int k = 0; k < 5; k++) puff(at3(feet.x + 0.9f * (any() - 0.5f), 0.15f, feet.z + 0.9f * (any() - 0.5f)), 0.6f);
    }
  }
  if (fall.landed) { /* It still rains, less and less; and one of them comes after. */
    const int since = step_now - fall.landed;
    if (since == 25) crumbs = 1;
    if (since == 100) call_piano(at3(HOLE.x, 3.9f, HOLE.z), 0);
    if (since < 420 && any() < 0.35f * expf(-since * 0.008f)) { const float a = any() * 6.28319f; fling(at3(HOLE.x + 0.95f * cosf(a), 3.02f, HOLE.z + 0.95f * sinf(a)), at3(0, -0.3f, 0), 2 + (int)(4 * any()), 0.013f, grey_, 0, 0.5f); }
  }
  if (pianos < 3 || fall.high > 0 || cell_count > MOST_CELLS - 1000) return;
  if (++fall.steps < CRACKS) return; /* Until then the pieces are those of the ceiling he came through. */
  if (talks && fall.steps == CRACKS) fprintf(stderr, "  falls: the floor cracks at step %d, under %d pianos\n", step_now, pianos);
  if (fall.steps == CRACKS) crack_slab(&floor_, floor_cell, fell_at, 0.006f), groans = 1, shake_speed[1] += 0.9f, shake_speed[2] -= 0.7f;
  if (!falls()) {
    shake_speed[0] += (any() - 0.5f) * 0.22f, shake_speed[1] += (any() - 0.5f) * 0.30f;
    if (fall.steps % 4 == 0) puff(at3(fell_at.x + 2.4f * (any() - 0.5f), 0.03f, fell_at.z + 2.4f * (any() - 0.5f)), 0.22f);
  }
  const float reach = (fall.steps - GIVES) / 60.f * 3.6f; int under = -1; float nearest = 99;
  for (int i = 0, went = 0; i < floor_.count && went < 6; i++) if (!floor_.gone[i] && hypotf(floor_.seed[i].x - fell_at.x, floor_.seed[i].z - fell_at.z) < reach && beside_line(floor_.seed[i], fell_at, feet) < 1.40f)
    went++, let_go(&floor_, i, 0.2f, 8), wake_above(floor_.seed[i], 1.1f);
  for (int i = 0; i < floor_.count; i++) { const float d = hypotf(floor_.seed[i].x - feet.x, floor_.seed[i].z - feet.z); if (d < nearest) nearest = d, under = i; }
  if (under >= 0 && floor_.gone[under]) {
    if (!falls()) fall.speed = 0.4f, winds = 1;
    fall.speed += 9.81f * seconds, fall.high -= fall.speed * seconds;
  }
}
static void *build_beside(void *unused) { const double t = now(); build_all(1), fall.took = now() - t, fall.built = 1; return unused; }
/* The card keeps what it has; until the room stands nothing but the eye and the clock moves in the picture. */
static void build_apart(void) {
  fall.drawn.corners = corners_used, fall.drawn.glass = glass_from, fall.drawn.bits = bits_used, fall.built = 0, send_all();
  pthread_attr_t wide_; pthread_attr_init(&wide_), pthread_attr_setstacksize(&wide_, 8 << 20);
  if (pthread_create(&fall.builds, &wide_, build_beside, NULL)) die("a thread for the next room");
  pthread_attr_destroy(&wide_);
}
/* All is put back and the room is built again; tool and hand still go with the eye. */
static struct { int row; vec at, x, y; } carried[5];
static vec from_eye(vec d) { return (vec){dot(d, right), dot(d, up), dot(d, back)}; }
static void remake(void) {
  const tool *t = &tools[held_tool]; const int all[] = {t->item, t->hand[0], t->hand[1], t->sleeve[0], t->sleeve[1]};
  for (int i = 0; i < 5; i++) { const pose_row *p = &pose_rows[all[i]]; carried[i].row = all[i], carried[i].at = from_eye(sub((vec){p->at[0], p->at[1], p->at[2]}, eye)), carried[i].x = from_eye(turned(p->turn, at3(1, 0, 0))), carried[i].y = from_eye(turned(p->turn, at3(0, 1, 0))); }
  build_apart();
}
static void carry(void) {
  for (int i = 0; i < 5; i++) {
    const vec at = eye_at(carried[i].at), x = eye_way(carried[i].x), y = eye_way(carried[i].y); pose_row p = {{at.x, at.y, at.z, 0}}; turn_from(x, y, cross(x, y), p.turn);
    upload(pose_buffer, carried[i].row * sizeof p, &p, sizeof p);
  }
}
static void go_dark(void) {
  fall.between = 1, fall.drop = fall.dark = 0, fall.warm = 0;
  for (int i = 0; i < cell_count; i++) if (cells[i].alive && onto(&solids[cells[i].body], cells[i].middle).y < -0.3f) cell_rows[i].alive = 2; /* These stay beside him. */
  fresh_cells.from = 0, fresh_cells.to = cell_count, build_apart();
}
static int in_dark(void) { return fall.between; }
enum { WARMS = 5 }; /* Pictures in which only the light goes round, black ones; up to three times as many where they are quick. */
/* Its room stands: he comes through its ceiling. */
static void arrive(void) {
  pthread_join(fall.builds, NULL);
  fall.storey++, feet = LANDS, pace = at3(0, 0, 0), yaw = atan2f(HOLE.x - feet.x, feet.z - HOLE.z) - 0.12f, pitch = -0.62f;
  crumbs = 0.08f; /* A whole ceiling breaks at once: all its crumbs would fill the room evenly and push the rubble's out of their list. */
  one_step(), crack_slab(&slab_, slab_cell, HOLE, 0);
  open_ceiling(HOLE, 1.15f), open_ceiling(feet, 0.75f);
  for (int i = 0; i < slab_.count; i++) if (beside_line(slab_.seed[i], HOLE, feet) < 0.80f) let_go(&slab_, i, 5.2f + 1.5f * any(), 20);
  for (int i = 0; i < 40; i++) fling(at3(HOLE.x + 1.8f * (any() - 0.5f), 3.1f + 2.2f * any(), HOLE.z + 1.8f * (any() - 0.5f)), at3(0, -3, 0), 9, 0.016f, grey_, 0, 0.16f); /* A stream below the hole, not a cloud through the room. */
  choose(held_tool), fall.speed = 4.2f, fall.landed = 0, groans = 0;
}
/* One goes down backwards: once the eye is below the floor it follows the hole, and the light in it, as they go away above. */
static void look_back_up(float passed) {
  const vec hole = {(fell_at.x + feet.x) / 2, 0, (fell_at.z + feet.z) / 2}; const float below = -fall.high - 1.62f, away = hypotf(hole.x - feet.x, hole.z - feet.z), keeps = expf(-passed * 7);
  if (below <= 0) return;
  if (away > 0.1f) yaw += remainderf(atan2f(hole.x - feet.x, feet.z - hole.z) - yaw, 6.2831853f) * (1 - keeps);
  pitch += (fminf(1.30f, atan2f(below, away)) - pitch) * (1 - keeps);
}
/* A picture's time in the dark. Returns 1 when all has to go to the card and be lit anew. */
static int darken(float passed) {
  fall.dark += passed, fall.speed = fminf(7.5f, fall.speed + 9.81f * passed);
  if (!fall.warm) {
    fall.high -= fall.speed * passed, fall.drop += fall.speed * passed, fall.was = fall.high;
    look_back_up(passed);
    if (fall.built && fall.dark > 0.9f) fall.lid = fmaxf(0, fall.lid - passed / 0.3f);
    if (fall.lid > 0) return 0;
    arrive(), fall.warm = 1; return 1;
  }
  if (++fall.warm > WARMS && ((fall.lit += passed) > 0.12f || fall.warm > 3 * WARMS)) fall.lit = 0, fall.high = fall.was = fall.before = 3.5f, fall.between = fall.warm = 0, fall.dark = 0, fall.drop = 0;
  return 0;
}
