/* What the hand holds and what it does with it. Part of furor.c. */
#pragma once
/* The tools, held upright at the origin: the grip about the y axis, the head up, the face towards -z. */
enum { HAMMER, BAT, EXTINGUISHER, SAW, BALL, REMOTE, BELL, TOOLS };
typedef struct { const char *name, *does; int item, hand[2], sleeve[2]; float grip[2]; float head[4][3]; int heads; float hard, size, reach, fast; int hands; float sweet, past; } tool; /* SWEET: how far up its shaft it should meet. */
static tool tools[TOOLS] = {
  [HAMMER] = {.name = "Hammer", .does = "click to strike, hold to strike harder", .heads = 1, .head = {{0, 0.262f, -0.068f}}, .hard = 1, .size = 0.014f, .reach = 1.45f, .fast = 1},
  [BAT] = {.name = "Bat", .does = "click to swing, hold to swing harder", .grip = {0.05f, -0.045f}, .hands = 2, .sweet = 0.56f, .past = 0.30f, .heads = 4, .head = {{0, 0.66f, 0}, {0, 0.52f, 0}, {0, 0.38f, 0}, {0, 0.24f, 0}}, .hard = 2.1f, .size = 0.033f, .reach = 1.75f, .fast = 1.25f},
  [EXTINGUISHER] = {.name = "Extinguisher", .does = "click to strike, hold to spray", .sweet = 0.40f, .past = 0.12f, .heads = 3, .head = {{0, 0.44f, 0}, {0, 0.40f, -0.07f}, {0, 0.28f, -0.07f}}, .hard = 2.7f, .size = 0.06f, .reach = 1.55f, .fast = 1.7f},
  [SAW] = {.name = "Chainsaw", .does = "hold it to a thing and draw it along", .grip = {-0.13f, 0.05f}, .hands = 2, .reach = 1.35f, .fast = 1},
  [BALL] = {.name = "Bowling ball", .does = "hold and let go to throw", .reach = 9, .fast = 1.3f},
  [REMOTE] = {.name = "Wrecking ball", .does = "hold, and it goes where you look", .reach = 9, .fast = 1},
  [BELL] = {.name = "Room service", .does = "ring, and wait a moment", .reach = 9, .fast = 1},
};
static int held_tool;
static void skin_corner(vec at, vec normal) { put_corner(at, normal, 0); }
static int ghost_cell(int s, int t, int stuff, hull h) {
  if (cell_count == MOST_CELLS) return -1;
  const int n = new_cell(&h, t, stuff, s);
  cells[n].ghost = 1, put_cell(&solids[s], n);
  return n;
}
static hull rod(float y0, float y1, float r0, float r1, int sides, float sx, float sz) { /* Not a true bar: its ends may differ. */
  float loop[18][2];
  for (int i = 0; i < sides; i++) loop[i][0] = cosf(i * 6.28319f / sides) * r0 * sz, loop[i][1] = sinf(i * 6.28319f / sides) * r0 * sx;
  hull h = bar_hull(loop, sides, 1, y0, y1);
  for (int i = sides; i < 2 * sides; i++) h.corner[i].x *= r1 / r0, h.corner[i].z *= r1 / r0;
  return h;
}
static void lathe(int s, int t, int stuff, const float (*profile)[2], int count, int sides) {
  /* Drawn as one smooth skin; it takes no part in the physics. */
  hull bound = rod(profile[0][0], profile[count - 1][0], 0.001f, 0.001f, 4, 1, 1); const int n = ghost_cell(s, t, stuff, bound);
  const int from = corners_used; emitting = n, emit_glass = 0;
  for (int k = 0; k + 1 < count; k++) for (int i = 0; i < sides; i++) {
    vec p[4], m[4];
    for (int q = 0; q < 4; q++) {
      const int row = k + (q == 1 || q == 2), before = row ? row - 1 : 0, after = row + 1 < count ? row + 1 : row; const float a = (i + (q >= 2)) * 6.28319f / sides, dy = profile[after][0] - profile[before][0], dr = profile[after][1] - profile[before][1];
      p[q] = at3(sinf(a) * profile[row][1], profile[row][0], cosf(a) * profile[row][1]), m[q] = unit(at3(sinf(a) * dy, -dr, cosf(a) * dy));
    }
    put_three(p[0], m[0], p[2], m[2], p[1], m[1], 0), put_three(p[0], m[0], p[3], m[3], p[2], m[2], 0);
  }
  TOUCH(fresh_corners, from, corners_used);
}
static void skinned(int s, int t, distance_to f, vec low, vec top, float each, int mirrored) {
  const int n = ghost_cell(s, t, SKIN, box_hull(at3(0, 0, 0), at3(0.0005f, 0.0005f, 0.0005f))), from = corners_used;
  emitting = n, emit_glass = 0, skin(f, low, top, each, mirrored, skin_corner);
  TOUCH(fresh_corners, from, corners_used);
}
static void block(int s, int t, vec at, vec half) { ghost_cell(s, t, PLASTIC, box_hull(at, half)); }
static int ball_paint;
static void build_other(int k, int s) {
  const int black = begin_thing(4, 1, 0.025f, 0.025f, 0.028f, 0.8f), steel = begin_thing(14, 1, 0.42f, 0.42f, 0.44f, 1);
  if (k == EXTINGUISHER) {
    const int red = begin_thing(10, 1, 0.50f, 0.012f, 0.010f, 1), paper = begin_thing(22, 1, 0.75f, 0.74f, 0.68f, 0.3f), brass = begin_thing(14, 1, 0.62f, 0.44f, 0.16f, 1);
    static const float body_[][2] = {{0.055f, 0.0005f}, {0.055f, 0.020f}, {0.062f, 0.034f}, {0.085f, 0.060f}, {0.11f, 0.0715f}, {0.14f, 0.074f}, {0.43f, 0.074f}, {0.448f, 0.071f}, {0.456f, 0.062f}, {0.456f, 0.0005f}}, neck[][2] = {{-0.070f, 0.0005f}, {-0.070f, 0.0155f}, {0.045f, 0.0155f}, {0.056f, 0.019f}, {0.057f, 0.0005f}}, label[][2] = {{0.20f, 0.0745f}, {0.201f, 0.0748f}, {0.349f, 0.0748f}, {0.35f, 0.0745f}}, foot[][2] = {{0.425f, 0.0745f}, {0.425f, 0.0775f}, {0.462f, 0.0775f}, {0.462f, 0.070f}}, dial[][2] = {{0.030f, 0.0005f}, {0.030f, 0.030f}, {0.040f, 0.030f}, {0.040f, 0.0005f}};
    lathe(s, red, METAL, body_, 10, 36), lathe(s, black, RUBBER, neck, 5, 18), lathe(s, paper, PAPER, label, 4, 36), lathe(s, black, RUBBER, foot, 4, 36), (void)dial;
    block(s, steel, at3(0, -0.02f, -0.050f), at3(0.009f, 0.075f, 0.004f)), block(s, brass, at3(0.026f, 0.045f, 0), at3(0.014f, 0.012f, 0.012f)), block(s, black, at3(0, 0.047f, 0.05f), at3(0.009f, 0.009f, 0.05f));
    for (int i = 0; i < 9; i++) { const float a = i * 0.17f; block(s, black, at3(0.004f, 0.05f + 0.045f * i, 0.095f - 0.012f * sinf(a * 2)), at3(0.009f, 0.0235f, 0.009f)); }
  } else if (k == SAW) {
    const int orange = begin_thing(10, 1, 0.75f, 0.17f, 0.010f, 0.9f), chain = begin_thing(14, 1, 0.16f, 0.16f, 0.17f, 1);
    block(s, orange, at3(0, -0.015f, 0.055f), at3(0.055f, 0.085f, 0.055f)), block(s, orange, at3(0, -0.02f, 0.115f), at3(0.040f, 0.060f, 0.012f)), block(s, black, at3(0.057f, 0.0f, 0.055f), at3(0.006f, 0.06f, 0.035f));
    block(s, black, at3(0, -0.13f, 0.012f), at3(0.013f, 0.05f, 0.013f)), block(s, black, at3(0, 0.05f, 0), at3(0.045f, 0.010f, 0.010f)), block(s, black, at3(0, 0.085f, -0.03f), at3(0.045f, 0.004f, 0.045f));
    block(s, steel, at3(0.02f, 0.29f, 0.055f), at3(0.0022f, 0.215f, 0.030f)), block(s, steel, at3(0.02f, 0.51f, 0.055f), at3(0.0022f, 0.012f, 0.018f));
    for (int e = -1; e < 2; e += 2) for (int i = 0; i < 24; i++) block(s, i % 3 ? chain : steel, at3(0.02f, 0.085f + i * 0.0178f, 0.055f + e * 0.033f), at3(i % 3 ? 0.0038f : 0.0050f, 0.0078f, i % 3 ? 0.0035f : 0.0058f));
  } else if (k == BALL) {
    ball_paint = begin_thing(10, 1, 0.030f, 0.055f, 0.30f, 1);
    float profile[19][2]; for (int i = 0; i < 19; i++) profile[i][0] = 0.122f - cosf(i * 0.1745329f) * 0.108f, profile[i][1] = fmaxf(0.0005f, sinf(i * 0.1745329f) * 0.108f);
    lathe(s, ball_paint, METAL, profile, 19, 36);
  } else if (k == REMOTE) {
    const int yellow = begin_thing(10, 1, 0.80f, 0.50f, 0.02f, 0.8f), red = begin_thing(10, 1, 0.65f, 0.01f, 0.01f, 1);
    block(s, yellow, at3(0, 0.030f, 0), at3(0.020f, 0.095f, 0.015f)), block(s, yellow, at3(0, 0.150f, 0.002f), at3(0.034f, 0.036f, 0.021f)), block(s, black, at3(0, 0.150f, 0.0235f), at3(0.024f, 0.026f, 0.002f)), block(s, red, at3(0, 0.150f, 0.030f), at3(0.015f, 0.015f, 0.007f));
    block(s, black, at3(0.022f, 0.245f, 0), at3(0.0025f, 0.060f, 0.0025f)), block(s, red, at3(0.022f, 0.308f, 0), at3(0.004f, 0.004f, 0.004f));
  } else {
    const int brass = begin_thing(14, 1, 0.78f, 0.55f, 0.18f, 1), wood = begin_thing(15, 1, 0.20f, 0.09f, 0.045f, 1);
    static const float grip_[][2] = {{-0.062f, 0.0005f}, {-0.062f, 0.012f}, {-0.050f, 0.0175f}, {-0.020f, 0.0150f}, {0.010f, 0.0160f}, {0.045f, 0.0110f}, {0.060f, 0.0100f}, {0.061f, 0.0005f}};
    static const float bell_[][2] = {{0.060f, 0.0005f}, {0.060f, 0.012f}, {0.070f, 0.021f}, {0.085f, 0.027f}, {0.105f, 0.032f}, {0.125f, 0.041f}, {0.135f, 0.052f}, {0.138f, 0.052f}, {0.134f, 0.048f}, {0.120f, 0.036f}, {0.085f, 0.022f}, {0.070f, 0.0005f}};
    lathe(s, wood, WOOD, grip_, 8, 20), lathe(s, brass, METAL, bell_, 12, 32), block(s, steel, at3(0, 0.125f, 0), at3(0.006f, 0.010f, 0.006f));
  }
}
static void build_tools(void) {
  const int flesh_ = begin_thing(13, 1, 0.62f, 0.36f, 0.25f, 0.8f), cloth = begin_thing(18, 1, 0.62f, 0.66f, 0.72f, 0);
  for (int k = 0; k < TOOLS; k++) {
    tool *t = &tools[k];
    t->item = begin_solid(1);
    if (k == HAMMER) {
      const int ash = begin_thing(15, 1, 0.62f, 0.42f, 0.22f, 0.9f), steel = begin_thing(14, 1, 0.30f, 0.30f, 0.31f, 1);
      static const float shaft[][2] = {{-0.075f, 0.0005f}, {-0.075f, 0.014f}, {-0.066f, 0.0175f}, {-0.03f, 0.0172f}, {0.05f, 0.0150f}, {0.13f, 0.0125f}, {0.225f, 0.0118f}, {0.288f, 0.0122f}, {0.289f, 0.0005f}};
      lathe(t->item, ash, WOOD, shaft, 9, 20);
      things[steel].round = 1;
      float head[10][2];
#define HEAD(R, Z0, Z1, N) do { for (int i = 0; i < N; i++) head[i][0] = sinf(6.28319f * (i + 0.5f) / N) * (R), head[i][1] = 0; hull h_ = {0}; float loop[18][2]; for (int i = 0; i < N; i++) loop[i][0] = cosf(6.28319f * (i + 0.5f) / N) * (R), loop[i][1] = sinf(6.28319f * (i + 0.5f) / N) * (R); h_ = bar_hull(loop, N, 2, Z0, Z1); for (int i = 0; i < h_.corners; i++) h_.corner[i].y += 0.262f; ghost_cell(t->item, steel, METAL, h_); } while (0)
      HEAD(0.0190f, -0.072f, -0.046f, 16); HEAD(0.0138f, -0.046f, -0.020f, 16); HEAD(0.0200f, -0.020f, 0.022f, 8);
      /* The claw: two bent prongs. */
      for (int e = -1; e < 2; e += 2) for (int i = 0; i < 5; i++) {
        const float a = 0.022f + i * 0.015f, b = a + 0.015f, da = -0.014f * i * i / 8, db = -0.014f * (i + 1) * (i + 1) / 8, ta = 0.013f - i * 0.0022f, tb = ta - 0.0022f;
        hull h_ = box_hull(at3(e * 0.0068f, 0.262f, (a + b) / 2), at3(0.0048f, 0.008f, (b - a) / 2));
        for (int c = 0; c < 8; c++) { const int far = c >> 2, up_ = c >> 1 & 1; h_.corner[c].y = 0.264f + (far ? db : da) + (up_ ? 1 : -1) * (far ? tb : ta) * 0.7f; h_.corner[c].x = e * (0.0014f + (far ? i + 1 : i) * 0.0009f) + (c & 1 ? 1 : 0) * 0.0085f - (e < 0) * 0.0085f; }
        ghost_cell(t->item, steel, METAL, h_);
      }
      (void)head;
    } else if (k == BAT) {
      const int ash = begin_thing(15, 1, 0.70f, 0.50f, 0.28f, 1), tape = begin_thing(16, 1, 0.045f, 0.045f, 0.05f, 0.4f);
      things[tape].paint_half = at3(0.02f, 0.14f, 0.02f);
      static const float bat[][2] = {{0.13f, 0.0150f}, {0.20f, 0.0158f}, {0.28f, 0.0185f}, {0.36f, 0.0235f}, {0.44f, 0.0285f}, {0.52f, 0.0318f}, {0.62f, 0.0330f}, {0.70f, 0.0325f}, {0.735f, 0.0290f}, {0.748f, 0.019f}, {0.750f, 0.0005f}};
      static const float grip_[][2] = {{-0.125f, 0.0005f}, {-0.125f, 0.021f}, {-0.118f, 0.0245f}, {-0.110f, 0.022f}, {-0.100f, 0.0162f}, {0.0f, 0.0158f}, {0.125f, 0.0158f}, {0.132f, 0.0150f}};
      lathe(t->item, ash, WOOD, bat, 11, 32), lathe(t->item, tape, RUBBER, grip_, 8, 24);
    } else build_other(k, t->item);
    if (!k) for (int side_ = 0; side_ < 2; side_++) {
      t->hand[side_] = begin_solid(1), skinned(t->hand[side_], flesh_, hand_shape, at3(-0.055f, -0.062f, -0.055f), at3(0.092f, 0.070f, 0.105f), 0.0026f, side_);
      t->sleeve[side_] = begin_solid(1), skinned(t->sleeve[side_], cloth, sleeve_shape, at3(-0.092f, -0.025f, -0.092f), at3(0.092f, 0.95f, 0.092f), 0.0085f, side_);
    } else memcpy(t->hand, tools[0].hand, sizeof t->hand), memcpy(t->sleeve, tools[0].sleeve, sizeof t->sleeve); /* One pair of hands takes them all. */
  }
}
static void turn_from(vec x, vec y, vec z, float *q) { /* The turn that takes the axes there. */
  const float t = x.x + y.y + z.z;
  if (t > 0) { const float s = sqrtf(t + 1) * 2; q[3] = s / 4, q[0] = (y.z - z.y) / s, q[1] = (z.x - x.z) / s, q[2] = (x.y - y.x) / s; }
  else if (x.x > y.y && x.x > z.z) { const float s = sqrtf(1 + x.x - y.y - z.z) * 2; q[3] = (y.z - z.y) / s, q[0] = s / 4, q[1] = (y.x + x.y) / s, q[2] = (z.x + x.z) / s; }
  else if (y.y > z.z) { const float s = sqrtf(1 + y.y - x.x - z.z) * 2; q[3] = (z.x - x.z) / s, q[0] = (y.x + x.y) / s, q[1] = s / 4, q[2] = (z.y + y.z) / s; }
  else { const float s = sqrtf(1 + z.z - x.x - y.y) * 2; q[3] = (x.y - y.x) / s, q[0] = (z.x + x.z) / s, q[1] = (z.y + y.z) / s, q[2] = s / 4; }
}
/* In the eye's frame: where the grip is, where the head points, where its face looks. */
typedef struct { vec at, up, face; } stance;
static stance blend(stance a, stance b, float t) {
  stance s = {add(scale(a.at, 1 - t), scale(b.at, t)), add(scale(a.up, 1 - t), scale(b.up, t)), add(scale(a.face, 1 - t), scale(b.face, t))};
  s.up = unit(s.up), s.face = unit(sub(s.face, scale(s.up, dot(s.face, s.up))));
  return s;
}
static vec eye_at(vec p) { return add(eye, add(scale(right, p.x), add(scale(up, p.y), scale(back, p.z)))); }
static vec eye_way(vec p) { return add(scale(right, p.x), add(scale(up, p.y), scale(back, p.z))); }
static enum { READY, RAISED, STRIKES, THROUGH, RETURNS } swing;
static float swing_time, charge, energy; static int swing_hits; static stance from_, goal; static vec target; /* In the eye's frame. */
#define STANCE(X, Y, Z, UX, UY, UZ, FX, FY, FZ) (stance){{X, Y, Z}, unit((vec){UX, UY, UZ}), {FX, FY, FZ}}
static stance rests_at(int k) {
  switch (k) {
    case HAMMER: return STANCE(0.235f, -0.225f, -0.45f, -0.10f, 0.93f, -0.32f, 0, 0, -1);
    case BAT: return STANCE(0.16f, -0.27f, -0.46f, 0.10f, 0.93f, -0.05f, -0.5f, 0, -1);
    case EXTINGUISHER: return STANCE(0.30f, -0.13f, -0.55f, -0.16f, -0.94f, -0.16f, -0.3f, 0, -1);
    case SAW: return STANCE(0.20f, -0.27f, -0.42f, -0.22f, 0.20f, -1, 0, -1, -0.2f);
    case BALL: return STANCE(0.27f, -0.47f, -0.58f, -0.05f, 1, -0.05f, 0, 0, -1);
    case REMOTE: return STANCE(0.20f, -0.26f, -0.42f, -0.10f, 0.92f, 0.10f, 0, -0.2f, -1);
    default: return STANCE(0.22f, -0.22f, -0.45f, -0.05f, 0.35f, -0.9f, 0, -1, -0.3f);
  }
}
static stance at_rest(int k) { stance s = rests_at(k); if (wide > 0) s.at.x *= fminf(1, wide / 0.68f); return s; } /* An upright picture is narrow. */
static stance raised(int k) {
  switch (k) {
    case HAMMER: return STANCE(0.27f, 0.02f, -0.36f, 0.16f, 0.62f, 0.78f, 0, 0.75f, -0.6f);
    case BAT: return STANCE(0.24f, -0.10f, -0.34f, 0.72f, 0.42f, 0.56f, -0.6f, 0.1f, -0.6f);
    case EXTINGUISHER: return STANCE(0.26f, 0.04f, -0.40f, 0.30f, 0.75f, 0.55f, 0, 0.5f, -0.8f);
    case BALL: return STANCE(0.36f, -0.36f, -0.34f, 0, 1, 0.35f, 0, 0.3f, -1);
    case REMOTE: return STANCE(0.13f, -0.17f, -0.36f, -0.06f, 0.95f, 0.10f, 0, -0.2f, -1);
    case BELL: return STANCE(0.20f, -0.06f, -0.42f, 0.35f, 0.80f, -0.35f, 0, -1, -0.3f);
    default: return at_rest(k);
  }
}
static stance meeting(int k, vec to, float past) { /* The head at TO and PAST metres beyond it. */
  const vec shoulder = {0.16f, -0.12f, 0.05f}, way = unit(sub(to, shoulder));
  if (k == HAMMER) {
    const vec up_ = unit(sub((vec){-0.06f, 1, 0.12f}, scale(way, dot((vec){-0.06f, 1, 0.12f}, way))));
    const float *h = tools[k].head[0]; const vec place_ = add(to, scale(way, past));
    return (stance){sub(sub(place_, scale(up_, h[1])), scale(way, -h[2])), up_, way};
  }
  const vec grip = k == BAT ? at3(0.02f, -0.24f, -0.30f) : at3(0.14f, 0.02f, -0.30f); const float a = k == BAT ? past * 1.6f : 0; vec up_ = unit(sub(to, grip));
  up_ = unit((vec){up_.x * cosf(a) + up_.z * sinf(a), up_.y, up_.z * cosf(a) - up_.x * sinf(a)});
  const float far = length_of(sub(to, grip)), lean = far - tools[k].sweet; /* The sweet spot meets it. */
  return (stance){add(grip, scale(unit(sub(to, grip)), lean + (k == BAT ? 0 : past))), up_, unit(k == BAT ? at3(-1, 0, -0.35f) : at3(0, -1, -0.3f))};
}
static stance held_as; /* Where it was put last: between two steps it goes with the eye. */
static void hold_tool(stance s, int steps_) { /* Puts tool, hands and sleeves there; STEPS_: also into the traces. */
  held_as = s;
  tool *t = &tools[held_tool]; float q[4];
  const vec y = unit(eye_way(s.up)), z = unit(scale(eye_way(s.face), -1)), x = cross(y, z);
  turn_from(x, y, cross(x, y), q);
  const vec at = eye_at(s.at);
#define PUT(N, AT, Q) do { solid *s_ = &solids[N]; was_at[N] = s_->at, s_->at = (AT), memcpy(s_->turn, Q, 16); write_pose(N, s_->at, s_->turn); if (steps_) trace_solid(N); } while (0)
  PUT(t->item, at, q);
  for (int i = 0; i < (t->hands == 2 ? 2 : 1); i++) {
    /* The hand turns about the grip as an arm would have it. */
    const vec grip = add(at, scale(y, t->grip[i])), elbow = eye_at(i ? (vec){-0.20f, -0.52f, -0.16f} : (vec){0.40f, -0.50f, -0.12f}); vec to = sub(elbow, grip); to = unit(sub(to, scale(y, dot(to, y))));
    vec hx, hz; const float lean = i ? -0.75f : 0.75f; /* In the hand's own frame the wrist lies between +x (or -x) and +z. */
    const vec side_ = cross(y, to); /* So that the wrist looks at the elbow. */
    hz = unit(add(scale(to, cosf(lean)), scale(side_, -sinf(lean)))), hx = cross(y, hz);
    float hq[4]; turn_from(hx, y, hz, hq); PUT(t->hand[i], grip, hq);
    const vec wrist = add(grip, turned(hq, (vec){i ? -0.057f : 0.057f, -0.010f, 0.058f})), sy = unit(sub(elbow, wrist)), sx = unit(cross(sy, z)); float sq[4];
    turn_from(sx, sy, cross(sx, sy), sq); PUT(t->sleeve[i], wrist, sq);
  }
}
static void put_away(int n) { solids[n].at = at3(0, -9, 0), write_pose(n, solids[n].at, solids[n].turn), trace_solid(n); }
/* While all goes back, the one who watches keeps in hand what is there now. */
static void keep_in_hand(void) {
  const vec gone = at3(0, -9, 0); const tool *t = &tools[held_tool];
  for (int i = 0; i < TOOLS; i++) if (i != held_tool) write_pose(tools[i].item, gone, solids[tools[i].item].turn);
  if (t->hands != 2) write_pose(t->hand[1], gone, solids[t->hand[1]].turn), write_pose(t->sleeve[1], gone, solids[t->sleeve[1]].turn);
  hold_tool(at_rest(held_tool), 0);
}
static void choose(int k) {
  for (int i = 0; i < TOOLS; i++) if (i != k) put_away(tools[i].item);
  if (tools[k].hands != 2) put_away(tools[k].hand[1]), put_away(tools[k].sleeve[1]);
  saw_runs = saw_bites = sprays = 0;
  held_tool = k, swing = READY, from_ = at_rest(k), from_.at.y -= 0.35f, swing_time = 0, swing = RETURNS;
}

static float yaw, pitch = -0.2f, bob, shake[3], shake_speed[3]; static vec feet = {0.20f, 0, 1.55f}, pace; static float lifted; /* The eye, by a fall. */
static void look_from(unsigned width, unsigned height, float seconds) {
  for (int i = 0; i < 3; i++) shake_speed[i] += (-shake[i] * 420 - shake_speed[i] * 26) * fminf(seconds, 0.02f), shake[i] += shake_speed[i] * fminf(seconds, 0.02f);
  const float a = yaw + shake[0], b = pitch + shake[1], roll = shake[2];
  const vec ahead = {sinf(a) * cosf(b), sinf(b), -cosf(a) * cosf(b)};
  back = scale(ahead, -1), right = unit(cross((vec){0, 1, 0}, back)), up = cross(back, right);
  const vec r = add(scale(right, cosf(roll)), scale(up, sinf(roll))); up = sub(scale(up, cosf(roll)), scale(right, sinf(roll))), right = r;
  eye = (vec){feet.x, 1.62f + lifted + 0.012f * sinf(bob * 2), feet.z}, eye = add(eye, scale(right, 0.008f * sinf(bob)));
  high = tanf(0.52f), wide = high * width / height;
  if (width < height) wide = tanf(0.40f), high = wide * height / width;
}
static void send_view(void) {
  const float a = 1 / wide, b = 1 / high;
  set(0, right.x * a, up.x * b, 0, -back.x), set(1, right.y * a, up.y * b, 0, -back.y), set(2, right.z * a, up.z * b, 0, -back.z);
  set(3, -dot(right, eye) * a, -dot(up, eye) * b, 0.04f, dot(back, eye));
}
static struct { int cell; vec at, normal; float far; } sees;
static float nearest_hit(b3ShapeId shape, b3Pos point, b3Vec3 normal, float fraction, uint64_t m, int tri, int child, void *context) {
  (void)m, (void)tri, (void)child;
  const int c = (int)(intptr_t)b3Shape_GetUserData(shape) - 1;
  if (c < 0) return -1;
  *(int *)context = c, sees.at = from3(point), sees.normal = from3(normal), sees.far = fraction;
  return fraction;
}
static int cast(vec from, vec way) { int c = -1; b3World_CastRay(world, b3(from), b3(way), b3DefaultQueryFilter(), nearest_hit, &c); return sees.cell = c; }

/* The saw: its bar goes through what it is held to, along the way the hand is drawn. */
static vec drag = {0, -1, 0}; /* Which way the eye turned last, in the eye's frame. */
static int cable_cut; static float saw_leans; /* 0 at rest, 1 held to something. */
static void saw_on(float seconds, int button, vec wish) {
  static int cell = -1; static float through, pushed; /* PUSHED: metres one leans in until it bites. */ static vec edge = {0, -1, 0};
  swing = READY, swing_time += seconds, cable_cut &= button;
  saw_runs = button ? 1.f : 0.28f; saw_leans += ((button ? 1 : 0) - saw_leans) * fminf(1, seconds * 11);
  edge = unit(add(scale(edge, 0.9f), scale(drag, 0.1f)));
  float stoops = 0; /* Metres he bends down to a cable. */
  if (button) { int link; vec there; const vec to = eye_at(wish), d = sub(to, eye); if (cable_near(add(eye, scale(unit(d), 0.35f)), add(eye, scale(unit(d), 2.1f)), 0.28f, &link, &there) != NOBODY) { stoops = 0.45f; const vec o = sub(there, eye); wish = (vec){dot(o, right), dot(o, up), dot(o, back)}; } }
  const vec from = {0.36f, -0.42f, -0.30f}, way = unit(sub(wish, from)); float far = fminf(0.95f + stoops, length_of(sub(wish, from))) + pushed;
  const vec hip = eye_at(from); const int before = cast(hip, scale(eye_way(way), far)); const vec before_at = sees.at; if (before >= 0) far = length_of(sub(before_at, hip)) + 0.02f; /* What lies between is met first; an arm is so long. */
  wish = add(from, scale(way, far));
  const vec shake_ = scale((vec){any() - 0.5f, any() - 0.5f, any() - 0.5f}, 0.0022f + 0.0050f * saw_leans);
  stance to = {add(add(wish, scale(way, -0.42f)), shake_), way, edge}, rest = at_rest(SAW); rest.at = add(rest.at, shake_);
  stance s = blend(rest, to, saw_leans); hold_tool(s, 1);
  int met = -1; vec at = {0};
  if (saw_leans > 0.75f && button) { const solid *item = &solids[tools[SAW].item]; const vec root = onto(item, at3(0.02f, 0.06f, 0.055f)), tip = onto(item, at3(0.02f, 0.53f, 0.055f)); met = cast(root, scale(sub(tip, root), 1.12f)), at = sees.at; if (met < 0) met = before, at = before_at; } /* A bar that is in the wood already sees none. */
  if (button && saw_leans > 0.6f) { /* A cable: thin, and it swings; what comes within a hand's breadth of the bar is caught by its teeth. */
    const solid *item = &solids[tools[SAW].item]; const vec root = onto(item, at3(0.02f, 0.02f, 0.055f)), tip = onto(item, at3(0.02f, 0.60f, 0.055f)); int link; vec there; const int c = cable_near(root, tip, 0.075f, &link, &there);
    static float bitten; bitten = c != NOBODY && !cable_cut ? bitten + seconds : 0; /* One cut, then the hand lets go first. */
    if (c != NOBODY && !cable_cut) {
      static const float black_[] = {0.03f, 0.03f, 0.035f}, copper[] = {1, 0.55f, 0.22f}; saw_bites = 1, fling(there, eye_way(scale(edge, 2)), 6, 0.0022f, black_, 0, 1.2f), fling(there, eye_way(scale(edge, 3)), 5, 0.0013f, copper, 1, 1.2f);
      if (bitten > 0.16f) { const vec m = there; sever(c, link + (link == 0)), bitten = 0, cable_cut = 1, swing_hits++, clicks(m, 3), fling(m, at3(0, 0.8f, 0.4f), 90, 0.0016f, spark_, 1, 2.4f); }
      return;
    }
  }
  if (met >= 0 && (cells[met].material == CONCRETE || cells[met].ghost)) { saw_bites = 0.5f; if (step_now % 3 == 0) { static const float chalk_[] = {0.6f, 0.58f, 0.54f}; fling(at, eye_way(at3(0.3f, 0.9f, 1.2f)), 3, 0.003f, chalk_, 0, 1); } met = -1; cell = -1; return; }
  saw_bites = met >= 0 ? 1.f : 0.f;
  pushed = !button ? 0 : met < 0 && saw_leans > 0.75f ? fminf(0.6f, pushed + seconds * 1.1f) : pushed;
  if (met < 0) { cell = -1; return; }
  if (met != cell) cell = met, through = 0;
  const cell_ *c = &cells[met]; const int stuff = c->material; const vec d = sub(c->top, c->low), ejected = add(eye_way(scale(edge, 2.4f)), eye_way(at3(0.4f * (any() - 0.5f), 0.8f, 1.0f)));
  if (stuff == GLASS || stuff == SCREEN || stuff == CERAMIC || stuff == LAMP) { blow(met, at, scale(eye_way(way), 3), 0.5f, 0.015f, 1), cell = -1; return; }
  static const float dust_[] = {0.80f, 0.60f, 0.36f}, white_[] = {0.86f, 0.85f, 0.80f}, dark_[] = {0.05f, 0.05f, 0.055f}, hot[] = {1, 1, 1};
  if (stuff == METAL || stuff == ALU) fling(at, scale(ejected, 1.6f), 7, 0.0015f, hot, 1, 0.8f);
  else fling(at, ejected, 5, 0.0034f, stuff == WOOD || stuff == LACQUERED ? dust_ : stuff == PLASTER || stuff == PAPER ? white_ : dark_, 0, 0.8f);
  if (step_now % 6 == 0 && stuff != METAL) puff(at, 0.05f);
  shake_speed[0] += (any() - 0.5f) * 0.10f, shake_speed[1] += (any() - 0.5f) * 0.10f;
  /* The longer the cut, the longer it takes; steel four times. */
  const vec normal = unit(turned(solids[tools[SAW].item].turn, at3(1, 0, 0))), n = unturned(solids[c->body].turn, normal);
  const float a = d.x * d.y * fabsf(n.z) + d.y * d.z * fabsf(n.x) + d.z * d.x * fabsf(n.y), area = fminf(a, 0.5f) * 0 + fminf(fminf(d.x * d.y, d.y * d.z), d.z * d.x);
  through += seconds * (stuff == METAL ? 0.35f : 1.4f) / (0.35f + 14 * area);
  if (through < 0.62f) return;
  cell = -1;
  const int on = machine_of(cells[met].thing); if (on != NOBODY) hurt_machine(met, 1); if (things[cells[met].thing].pattern == 30) wall_breaks(0);
  if (saw_cell(met, at, normal, 0.006f)) swing_hits++;
  else blow(met, at, scale(eye_way(way), 3), 0.3f, 0.01f, 1); /* Too small to be cut in two. */
}
/* Held, the extinguisher sprays: white, cold, and with force. */
static int spray_on(float seconds, int button, vec wish) {
  static float held; static int spraying;
  held = button ? held + seconds : 0;
  if (!spraying && (held < 0.30f || (swing != RAISED && swing != READY))) return 0;
  if (!spraying) spraying = 1, from_ = at_rest(EXTINGUISHER), swing_time = 0;
  if (!button) { spraying = 0, sprays = 0, swing = RETURNS, swing_time = 0, from_ = STANCE(0.20f, -0.10f, -0.48f, -0.10f, -0.95f, 0.10f, 0, 0, -1); return 0; }
  swing_time += seconds, sprays = 1;
  hold_tool(blend(from_, STANCE(0.20f + 0.003f * any(), -0.10f + 0.003f * any(), -0.48f, -0.10f, -0.95f, 0.10f, 0, 0, -1), fminf(1, swing_time * 6)), 1);
  const vec from = eye_at(at3(0.18f, -0.16f, -0.62f)), to = eye_at(wish), way = unit(sub(to, from)); static const float white_[] = {0.93f, 0.94f, 0.95f};
  fling(from, scale(way, 7.5f), 9, 0.0045f, white_, 0, 0.35f);
  if (step_now % 2) puff(add(from, scale(way, 0.3f + 1.6f * any())), 0.14f); else puff(add(to, at3(0.4f * (any() - 0.5f), 0.3f * (any() - 0.2f), 0.4f * (any() - 0.5f))), 0.16f);
  for (int i = 0; i < 7; i++) {
    const vec aside = scale((vec){any() - 0.5f, any() - 0.5f, any() - 0.5f}, 0.42f); const int c = cast(from, scale(unit(add(way, aside)), 3.2f));
    if (c < 0 || solids[cells[c].body].held || b3Body_GetType(solids[cells[c].body].id) != b3_dynamicBody) continue;
    const float heavy = b3Body_GetMass(solids[cells[c].body].id); b3Body_ApplyLinearImpulse(solids[cells[c].body].id, b3(scale(way, fminf(heavy * 0.9f, 0.22f))), b3(sees.at), true);
  }
  return 1;
}
/* What is sent: a ball that is thrown, one that swings in through the window, and a piano from the floor above. */
static int round_body(vec at, vec speed, float r, float density, int paint) {
  const int s = new_solid(at, (float[]){0, 0, 0, 1}, 0, speed, (vec){0}); if (s < 0) return -1;
  float profile[19][2]; for (int i = 0; i < 19; i++) profile[i][0] = -cosf(i * 0.1745329f) * r, profile[i][1] = fmaxf(0.0005f, sinf(i * 0.1745329f) * r);
  lathe(s, paint, METAL, profile, 19, 36);
  b3ShapeDef def = b3DefaultShapeDef(); def.density = density, def.baseMaterial.friction = 0.25f, def.baseMaterial.restitution = 0.08f, def.enableHitEvents = true, def.userData = (void *)(intptr_t)(solids[s].cells[0] + 1), def.filter.categoryBits = 16, def.filter.maskBits = ~2ull; /* Splinters do not hold it. */
  b3CreateSphereShape(solids[s].id, &def, &(b3Sphere){{0, 0, 0}, r}), trace_solid(s), write_pose(s, at, solids[s].turn);
  if (ball_count == MOST_BALLS) memmove(balls, balls + 1, sizeof balls - sizeof *balls), memmove(ball_goes, ball_goes + 1, sizeof ball_goes - sizeof *ball_goes), ball_count--;
  ball_goes[ball_count] = 0, balls[ball_count++] = s;
  return s;
}
enum { LINKS = 60 };
#define CRANE_HIGH 13.f
static struct { int ball, links[LINKS]; vec goal, rest, over, cable; float pull, slow, since, winds, stuck; vec wound; int steered, aims; } crane = {.ball = -1, .aims = -1}; /* GOAL: where the hand draws it for PULL seconds more; REST: where it hangs then; OVER: the crane's own place. SLOW: seconds in which all goes slowly, SINCE the last such. WINDS: seconds it still draws back, to WOUND, for a blow. AIMS: the post it is to strike. */
static int crane_steel;
static vec cable_at(float y) { const vec at = solids[crane.ball].at; const float k = (y - at.y) / (CRANE_HIGH - at.y); return at3(at.x + (crane.over.x - at.x) * k, y, at.z + (crane.over.z - at.z) * k); }
/* A weight on a long cable: the hand draws it, and it has a will of its own. Its cable goes through what is in its way. */
static void crane_on(void) {
  if (crane.ball < 0) return;
  const float dt = (float)step_.steps / RATE; solid *s = &solids[crane.ball]; const float heavy = b3Body_GetMass(s->id); const vec at = s->at, v = from3(b3Body_GetLinearVelocity(s->id));
  const int drawn = crane.pull > 0; const int winds_ = drawn && crane.winds > 0; const vec to = winds_ ? crane.wound : drawn ? crane.goal : crane.rest; const float stiff = winds_ ? 9 : drawn ? 7.5f : 1.2f, slows = crane.pull > 0.95f ? 3.8f : drawn ? 1.5f : 0.22f; /* As it comes it is held back. */
  crane.pull -= dt, crane.since += dt, crane.winds = drawn ? crane.winds - dt : 0;
  vec a = at3(stiff * (to.x - at.x) - slows * v.x, 0, stiff * (to.z - at.z) - slows * v.z); const float much = length_of(a); if (much > 17) a = scale(a, 17 / much);
  if (drawn && crane.aims >= 0 && !frame_[crane.aims].gone) { /* Straight at the middle of a post, and after a blow back as far as it needs for the next. */
    const vec p = at3(posts[crane.aims][0], 0, posts[crane.aims][1]), o = at3(p.x - at.x, 0, p.z - at.z); const int since = step_now - frame_[crane.aims].struck; const float far = length_of(o);
    a = since < 34 && far < 2.2f ? scale(sub(scale(unit(o), -4.5f), at3(v.x, 0, v.z)), 7) : scale(sub(scale(unit(o), 7.5f), at3(v.x, 0, v.z)), 6); const float k = length_of(a); if (k > 26) a = scale(a, 26 / k);
  }
  const vec aside = at3(at.x - feet.x, 0, at.z - feet.z); const float near_ = length_of(aside); if (near_ < 1.05f) a = add(a, scale(unit(add(aside, at3(0.001f, 0, 0))), 60 * (1.05f - near_))); /* It passes beside him. */
  /* Left to itself it hangs clear of the posts. */
  for (int i = 0; i < 7; i++) { const vec o = at3(at.x - posts[i][0], 0, at.z - posts[i][1]); const float d = length_of(o); if (d < 0.85f && !drawn && !frame_[i].gone) a = add(a, add(scale(unit(o), 90 * (0.85f - d)), scale(unit(at3(-o.z, 0, o.x)), (dot(at3(-o.z, 0, o.x), sub(to, at)) > 0 ? 40 : -40) * (0.85f - d)))); }
  if (drawn && !winds_ && length_of(v) < 0.6f) crane.stuck += dt; else if (length_of(v) > 1.2f) crane.stuck = 0;
  a.y = 9.81f + 26 * (to.y + 0.02f * (near_ > 3) - at.y) - 8 * v.y;
  b3Body_ApplyForceToCenter(s->id, b3(scale(a, heavy)), true);
  const float gives = 1 - expf(-dt * 1.6f); crane.over = add(crane.over, scale(sub(to, crane.over), gives));
  int cuts = 0; const vec was = crane.cable; crane.cable = sub(cable_at(CEILING), at3(0, CEILING, 0));
  for (float y = at.y + 0.62f; y < 3.0f && cuts < 2; y += 0.42f) {
    const vec p = cable_at(y), q = at3(was.x, y, was.z), way = sub(p, q); if (length_of(way) < 1e-4f || length_of(way) > 1.5f) continue;
    const int c = cast(q, scale(way, 1.2f)); if (c >= 0 && solids[cells[c].body].held && cells[c].material != CONCRETE && cells[c].body != crane.ball) cuts++, blow(c, sees.at, scale(unit(way), 5), 1.6f, 0.13f, 0);
  }
}
static int crane_ball(void) { return crane.ball; }
static int crane_stuck(void) { const int is = crane.stuck > 0.4f; if (is) crane.stuck = 0.15f; return is; } /* Held fast and drawn on: every quarter of a second what holds it gives. */
static vec crane_wants(void) { const vec to = sub(crane.goal, solids[crane.ball].at); return unit(at3(to.x, 0, to.z)); }
static void crane_links(void) {
  if (crane.ball < 0) return;
  const vec from = solids[crane.ball].at, way = unit(sub(at3(crane.over.x, CRANE_HIGH, crane.over.z), from)), x = unit(cross(way, at3(0, 0, 1))), z = cross(x, way); float q[4]; turn_from(x, way, z, q);
  for (int i = 0; i < LINKS; i++) { solid *l = &solids[crane.links[i]]; l->at = add(from, scale(way, 0.45f + i * 0.20f)), memcpy(l->turn, q, 16), write_pose(crane.links[i], l->at, q), trace_solid(crane.links[i]); }
}
/* What a wall gives when it goes through: a moment to see it. */
static void crane_through(int made) { if (made > 25) { thuds = 1; if (crane.since > 2.5f) crane.slow = 0.9f, crane.since = 0, shake_speed[1] += 0.8f, shake_speed[0] += 0.6f * (any() - 0.5f), shake_speed[2] += 0.7f * (any() - 0.5f); } }
static vec crane_level(vec p) { p.y = fminf(2.15f, fmaxf(0.55f, p.y)); return p; }
/* It comes from outside, through the wall he looks at. */
static void call_crane(vec at) {
  vec way = unit(at3(at.x - eye.x, 0, at.z - eye.z)), side_ = at3(-way.z, 0, way.x), from = add(eye, scale(side_, 0.45f)); float t = 99;
  if (way.x) t = fminf(t, ((way.x > 0 ? 6.f : -4.24f) - from.x) / way.x);
  if (way.z) t = fminf(t, ((way.z > 0 ? 3.2f : -5.8f) - from.z) / way.z);
  for (int i = 0; i < 7; i++) { const vec o = sub(at3(posts[i][0], 0, posts[i][1]), add(from, scale(way, t))); const float off = dot(o, side_); if (hypotf(o.x, o.z) < 0.75f) from = add(from, scale(side_, off > 0 ? off - 0.75f : off + 0.75f)); } /* Not into a post. */
  crane_steel = begin_thing(10, 1, 0.085f, 0.075f, 0.07f, 0.12f), thing_row_of(crane_steel);
  const vec begins = crane_level(add(from, scale(way, t + 3)));
  crane.ball = round_body(at3(begins.x, 1.55f, begins.z), scale(way, -6), 0.40f, 2600, crane_steel), crane.goal = crane_level(add(from, scale(way, 1.2f))), crane.goal.y = 1.45f, crane.rest = crane.goal, crane.over = begins, crane.pull = 2.4f, crane.slow = 0, crane.since = 9, crane.aims = -1, crane.cable = sub(begins, at3(0, begins.y, 0));
  for (int i = 0; i < LINKS; i++) { const int l = crane.links[i] = new_solid(at3(0, -9, 0), (float[]){0, 0, 0, 1}, 1, (vec){0}, (vec){0}); ghost_cell(l, crane_steel, METAL, box_hull(at3(0, 0, 0), at3(i & 1 ? 0.007f : 0.024f, 0.115f, i & 1 ? 0.024f : 0.007f))), trace_solid(l), write_pose(l, solids[l].at, solids[l].turn); }
}
/* Where he looks there it goes, and on through. */
static void steer(vec at) {
  if (crane.ball < 0) return;
  vec way = unit(sub(at, eye)); int c = cast(eye, scale(way, 12)); vec hit = c >= 0 ? sees.at : add(eye, scale(way, 6));
  if (c >= 0 && cells[c].body == crane.ball) hit = cast(add(hit, scale(way, 0.86f)), scale(way, 12)) >= 0 ? sees.at : add(eye, scale(way, 6));
  const vec flat = unit(at3(way.x, 0, way.z)); int aims = -1; /* At a post: straight at its middle. */
  float least = 99; const float sees_to = hypotf(hit.x - eye.x, hit.z - eye.z) + 0.6f; /* What stands or flies before a post does not hide it; only the hall's two stand behind a wall. */
  for (int i = 0; i < 7; i++) if (!frame_[i].gone) { const vec o = at3(posts[i][0] - eye.x, 0, posts[i][1] - eye.z); const float along = dot(o, flat); if (along > 0.5f && along < least && (posts[i][0] < 5 || along < sees_to) && length_of(sub(o, scale(flat, along))) < 0.25f + 0.05f * along) aims = i, least = along; }
  if (aims >= 0) hit.x = posts[aims][0], hit.z = posts[aims][1];
  crane.goal = crane_level(add(hit, scale(flat, 1.5f))), crane.goal.y = crane_level(hit).y; crane.goal.x = fminf(7.2f, fmaxf(-5.4f, crane.goal.x)), crane.goal.z = fminf(4.5f, fmaxf(-7, crane.goal.z)); /* Not off into the town. */
  /* Too near or too slow to break what is before it: it draws back first, as one would. */
  const vec ball = solids[crane.ball].at, v = from3(b3Body_GetLinearVelocity(solids[crane.ball].id)), goes = at3(crane.goal.x - ball.x, 0, crane.goal.z - ball.z), on = unit(goes); int stops;
  if (talks && crane.aims != aims) fprintf(stderr, "  ball: aims at post %d, he looks %.2f at %.1f %.1f\n", aims, atan2f(flat.x, -flat.z), hit.x, hit.z);
  crane.aims = aims;
  if (aims < 0) if (crane.winds < -0.9f || !crane.winds) if (length_of(goes) > 0.8f && dot(v, on) < 1.5f && (stops = cast(add(ball, scale(on, 0.42f)), scale(on, 0.7f))) >= 0 && solids[cells[stops].body].held) {
    const vec to = sub(ball, scale(on, 2)); crane.winds = 0.7f, crane.wound = at3(fminf(3.4f, fmaxf(-3.4f, to.x)), crane.goal.y, fminf(2.5f, fmaxf(-5, to.z)));
  }
  crane.rest = at3(fminf(2.6f, fmaxf(-2.6f, hit.x - 1.2f * flat.x)), 1.35f, fminf(1.7f, fmaxf(-4.3f, hit.z - 1.2f * flat.z)));
}
static int pianos; static vec fell_at; /* How many came down in this room, and where the last. */
static void open_ceiling(vec at, float r) { /* Rails and all. */
  for (int i = 0, all = cell_count; i < all; i++) if (cells[i].alive && !cells[i].ghost && cells[i].material != CONCRETE) {
    const vec m = onto(&solids[cells[i].body], cells[i].middle); if (m.y < 2.55f) continue;
    const vec d = sub(cells[i].top, cells[i].low), near_ = {fminf(m.x + d.x / 2, fmaxf(m.x - d.x / 2, at.x)), m.y, fminf(m.z + d.z / 2, fmaxf(m.z - d.z / 2, at.z))};
    const float off = d.x > d.z ? near_.z - at.z : near_.x - at.x, reach_ = r * r - off * off;
    if (cells[i].material == METAL && fmaxf(d.x, d.z) > 1) { if (reach_ > 0) bite_out(i, d.x > d.z ? 0 : 2, (d.x > d.z ? at.x : at.z) - sqrtf(reach_), (d.x > d.z ? at.x : at.z) + sqrtf(reach_)); continue; }
    if (hypotf(near_.x - at.x, near_.z - at.z) < r - 0.07f) blow(i, near_, at3(0, -5, 0), 60, 0.05f, 1);
  }
}
static int opened; /* For the one that is about to come: hole and piano in one step would hold up the picture. */
static vec piano_place(vec at) { return at3(fminf(2.9f, fmaxf(-2.9f, at.x)), at.y, fminf(2.0f, fmaxf(-4.4f, at.z))); }
static void call_piano(vec at, int counts) {
  if (cell_count > MOST_CELLS - 1500 || thing_count > MOST_THINGS - 8) return;
  at = piano_place(at); if (!opened) open_ceiling(at, 1.02f);
  opened = 0, pianos += counts, fell_at = counts ? at : fell_at; /* The ceiling below it gives way first. */
  const float turn = 0.5f + 5 * any(); const int s = new_solid(at3(at.x, counts ? 2.80f : at.y, at.z), (float[]){0, sinf(turn / 2), 0, cosf(turn / 2)}, 0, at3(0, -5.5f, 0), at3(0.5f * (any() - 0.5f), 0, 0.7f * (any() - 0.5f)));
  if (s < 0) return;
  const int black = begin_thing(24, 0, 0.012f, 0.011f, 0.011f, 1), white = begin_thing(10, 1, 0.82f, 0.80f, 0.72f, 0.8f), ebony = begin_thing(4, 1, 0.012f, 0.012f, 0.012f, 1), gold = begin_thing(14, 1, 0.62f, 0.42f, 0.14f, 1), felt = begin_thing(12, 1, 0.30f, 0.02f, 0.02f, 0), first = black;
#define BOX(T, M, X, Y, Z, HX, HY, HZ) add_cell(s, T, M, box_hull(at3(X, Y, Z), at3(HX, HY, HZ)))
  for (int i = 0; i < 3; i++) { const float x = i == 2 ? -0.42f : i ? 0.60f : -0.60f, z = i == 2 ? -0.62f : 0.42f; BOX(black, LACQUERED, x, 0.33f, z, 0.045f, 0.29f, 0.045f); BOX(gold, METAL, x, 0.02f, z, 0.022f, 0.02f, 0.022f); }
  /* Its case in three parts: straight on the left, the bow on the right. */
  static const float shape[3][4][2] = {{{0.50f, -0.73f}, {0.50f, 0.73f}, {-0.05f, 0.73f}, {-0.05f, -0.73f}}, {{-0.05f, -0.73f}, {-0.05f, 0.73f}, {-0.48f, 0.40f}, {-0.48f, -0.73f}}, {{-0.48f, -0.73f}, {-0.48f, 0.40f}, {-0.92f, -0.02f}, {-0.92f, -0.73f}}};
  for (int i = 0; i < 3; i++) add_cell(s, black, LACQUERED, bar_hull(shape[i], 4, 1, 0.62f, 0.66f)), add_cell(s, black, LACQUERED, bar_hull(shape[i], 4, 1, 0.945f, 0.965f));
  static const float round_[][2] = {{0.50f, 0.73f}, {-0.05f, 0.73f}, {-0.48f, 0.40f}, {-0.92f, -0.02f}, {-0.92f, -0.73f}, {-0.48f, -0.73f}, {-0.05f, -0.73f}, {0.50f, -0.73f}};
  for (int i = 0; i < 7; i++) {
    const float az = round_[i][0], ax = round_[i][1], bz = round_[i + 1][0], bx = round_[i + 1][1], l = hypotf(bz - az, bx - ax), nz = -(bx - ax) / l * 0.03f, nx = (bz - az) / l * 0.03f; const int in_ = (nz * (-0.2f - az) + nx * (-0.2f - ax)) > 0 ? 1 : -1;
    const float q[4][2] = {{az, ax}, {bz, bx}, {bz + in_ * nz, bx + in_ * nx}, {az + in_ * nz, ax + in_ * nx}}; add_cell(s, black, LACQUERED, bar_hull(q, 4, 1, 0.66f, 0.945f));
  }
  /* The iron plate, and over it the strings. */
  static const float plate[4][2] = {{0.36f, -0.66f}, {0.36f, 0.66f}, {-0.05f, 0.64f}, {-0.82f, -0.64f}};
  add_cell(s, gold, METAL, bar_hull(plate, 4, 1, 0.76f, 0.775f)); BOX(felt, CLOTH, 0, 0.79f, 0.40f, 0.62f, 0.008f, 0.02f);
  for (int i = 0; i < 26; i++) { const float x = -0.60f + i * 0.046f, l = 0.50f - i * 0.014f; BOX(gold, METAL, x, 0.812f, 0.30f - l, 0.0012f, 0.0012f, l); }
  BOX(black, LACQUERED, 0, 0.64f, 0.61f, 0.73f, 0.02f, 0.11f); BOX(black, LACQUERED, 0, 0.80f, 0.512f, 0.68f, 0.09f, 0.010f); for (int e = -1; e < 2; e += 2) BOX(black, LACQUERED, e * 0.705f, 0.74f, 0.61f, 0.025f, 0.08f, 0.11f);
  BOX(felt, CLOTH, 0, 0.664f, 0.61f, 0.665f, 0.004f, 0.095f);
  for (int i = 0; i < 52; i++) BOX(white, PLASTIC, -0.650f + i * 0.0255f, 0.679f, 0.625f, 0.0120f, 0.011f, 0.076f);
  for (int i = 0; i < 51; i++) { const int k = i % 7; if (k != 1 && k != 4) BOX(ebony, PLASTIC, -0.637f + i * 0.0255f, 0.696f, 0.598f, 0.0062f, 0.0068f, 0.046f); }
#undef BOX
  for (int t = first; t < thing_count; t++) thing_row_of(t);
  weigh(solids[s].id), trace_solid(s), write_pose(s, solids[s].at, solids[s].turn);
}
static void fall_on(float seconds); /* fall.h */
static float coming; static vec asked; /* The piano, once rung for, comes whatever the hand holds by then. */
static void send_on(float seconds, int button, vec wish) {
  if (held_tool == REMOTE && button && crane.ball >= 0 && crane.since < 1e6f && !(crane.pull > 0.95f)) steer(eye_at(wish)), crane.pull = 0.25f, crane.steered += crane.steered < 40;
  const float k = tools[held_tool].fast; float u; stance s;
  swing_time += seconds;
  switch (swing) {
    case READY: s = at_rest(held_tool); break;
    case RAISED: u = fminf(1, swing_time / (0.20f * k)), s = blend(from_, raised(held_tool), u * (2 - u)), charge = fminf(1, charge + seconds * (u >= 1) * 1.4f);
      if (held_tool == BELL) s.up = unit(add(s.up, at3(0.5f * sinf(swing_time * 42), 0, 0)));
      if (u >= 1 && !(button && held_tool == BALL)) {
        const vec at = eye_at(wish); swing_hits++;
        if (held_tool == BALL) { const vec from = eye_at(at3(0.10f, -0.16f, -0.52f)), to = unit(sub(at, from)); ball_paint = begin_thing(10, 1, 0.030f, 0.055f, 0.30f, 1), thing_row_of(ball_paint); round_body(from, add(scale(to, 8.5f + 6 * charge), at3(0, 1.0f, 0)), 0.108f, 1250, ball_paint); if (talks) fprintf(stderr, "  hand: the ball leaves\n"); }
        if (held_tool == REMOTE) crane.ball < 0 ? call_crane(at) : (steer(at), crane.pull = fmaxf(crane.pull, 0.9f), (void)0), struck_hit(3, &(struck_thing){STRUCK_PLASTIC, STRUCK_LOOSE, {0.04f, 0.07f, 0.03f}}, NULL, 0, &(struck_thing){STRUCK_RUBBER, STRUCK_LOOSE, {0.02f, 0.02f, 0.02f}}, NULL, 0.6f, (float[]){at.x, at.y, at.z}, 0);
        if (held_tool == BELL) { bell_rung++; if (coming <= 0) coming = 0.75f, asked = at; } /* Who rings again meanwhile does not start the wait anew. */
        swing = THROUGH, swing_time = 0, from_ = s;
      }
      break;
    case THROUGH: u = fminf(1, swing_time / (0.24f * k)), s = held_tool == BALL ? blend(from_, STANCE(0.08f, 0.02f, -0.62f, 0, 1, -0.4f, 0, 0.3f, -1), u) : from_;
      if (held_tool == BELL) s.up = unit(add(s.up, at3(0.6f * sinf(swing_time * 42), 0, 0)));
      if (u >= 1) swing = RETURNS, swing_time = 0, from_ = held_tool == BALL ? STANCE(0.22f, -0.95f, -0.40f, -0.05f, 1, -0.05f, 0, 0, -1) : s;
      break;
    default: u = fminf(1, swing_time / (0.42f * k)), s = blend(from_, at_rest(held_tool), u * u * (3 - 2 * u)); if (u >= 1) swing = READY, swing_time = charge = 0;
  }
  hold_tool(s, 1);
}
/* The swing, one step of the world at a time. */
static int talks; static vec heads_were[4]; static int heads_known;
static int heavy_one(int c) { const solid *s = &solids[cells[c].body]; return s->held > 0 || b3Body_GetMass(s->id) > 6; }
/* A tool that comes down on a table has a width: loose things that stand about the place are hit too. */
static void beside(vec there, vec way, float fast, float hard, float wide) {
  for (int i = 0, many = 0, last = solid_count; i < last && many < 4; i++) {
    if (!solids[i].count || solids[i].held || b3Body_GetType(solids[i].id) != b3_dynamicBody || !b3Body_IsEnabled(solids[i].id)) continue;
    const float heavy = b3Body_GetMass(solids[i].id); if (heavy > 3 || heavy < 0.02f) continue;
    float least = wide; int which = -1; vec at = {0};
    for (int k = 0; k < solids[i].count; k++) { const int c = solids[i].cells[k]; const vec o = unturned(solids[i].turn, sub(there, solids[i].at)), l = cells[c].low, h = cells[c].top, m = onto(&solids[i], at3(fmaxf(l.x, fminf(h.x, o.x)), fmaxf(l.y, fminf(h.y, o.y)), fmaxf(l.z, fminf(h.z, o.z)))); const float far = length_of(sub(m, there)); /* To its nearest side, not its middle. */ if (cells[c].alive && far < least) least = far, which = c, at = m; }
    if (which >= 0) many++, blow(which, at, scale(way, fast * 0.6f), hard, 0.02f, 1);
  }
}
/* The tool meets what SEES saw, in the stance S. */
static void land(stance s, vec way, float speed, float full) {
  const tool *t = &tools[held_tool]; int c = sees.cell; vec there = sees.at;
  if (!swing_hits && heavy_one(c)) { /* The arc caught a wall or a desk on its way: the eye decides where the blow falls. */
    const vec to = sub(eye_at(target), eye); const float far = length_of(to);
    if (cast(eye, scale(to, 1 + 0.1f / far)) >= 0) c = sees.cell, there = sees.at, way = unit(to);
  }
  const int stuff = cells[c].material;
  const float fast = fminf(speed, 15) * full, hard = t->hard * energy * fminf(1.2f, fast / 9);
  if (talks) fprintf(stderr, "  blow: at step %d of the swing, %.1f m/s, hard %.2f, material %d\n", (int)(swing_time * RATE), speed, hard, stuff);
  const int made = blow(c, there, scale(way, fminf(fast, 11)), hard, t->size, 1);
  swing_hits++;
  if (heavy_one(c)) beside(there, way, fminf(fast, 11), hard * 0.6f, t->size + (held_tool == BAT ? 0.11f : 0.05f));
  const float felt = stuff == GLASS || stuff == ALU ? 0.35f : stuff == PLASTER ? 0.6f : 1;
  shake_speed[1] += (0.5f + any()) * 0.55f * felt * energy, shake_speed[0] += (any() - 0.6f) * 0.7f * felt * energy, shake_speed[2] += (any() - 0.5f) * 0.9f * felt * energy;
  stop = 0.045f * felt;
  energy *= stuff == GLASS ? 0.8f : made ? 0.55f : 0.4f;
  if (heavy_one(c) && !made && stuff != GLASS) energy = 0, swing = RETURNS, swing_time = 0, from_ = blend(s, raised(held_tool), 0.18f);
}
static void swing_on(float seconds, int button, vec wish) {
  fall_on(seconds);
  if (coming > 0 && (coming -= seconds) <= 0) call_piano(asked, 1), swing_hits++;
  else if (coming > 0 && coming < 2.5f * seconds && !opened && cell_count < MOST_CELLS - 1500) open_ceiling(piano_place(asked), 1.02f), opened = 1;
  if (held_tool == SAW) { saw_on(seconds, button, wish); return; }
  if (held_tool == EXTINGUISHER && spray_on(seconds, button, wish)) return;
  if (held_tool >= BALL) { send_on(seconds, button, wish); return; }
  const tool *t = &tools[held_tool]; stance s;
  if (stop > 0) { stop -= seconds; return; }
  swing_time += seconds;
  const float k = t->fast; float u;
  switch (swing) {
    case READY: s = at_rest(held_tool), heads_known = 0; break;
    case RAISED: u = fminf(1, swing_time / (0.15f * k)); s = blend(from_, raised(held_tool), u * (2 - u)); s.at.z += 0.02f * charge;
      charge = fminf(1, charge + seconds * (u >= 1) * 1.6f);
      if (u >= 1 && !button) swing = STRIKES, swing_time = 0, from_ = s, target = wish, goal = meeting(held_tool, target, held_tool == HAMMER ? 0.10f : t->past), energy = 1 + 1.2f * charge, swing_hits = heads_known = 0;
      break;
    case STRIKES: if (!swing_hits) target = wish, goal = meeting(held_tool, target, held_tool == HAMMER ? 0.10f : t->past);
      u = fminf(1, swing_time / (0.10f * k)); s = blend(from_, goal, u * u * (1.6f - 0.6f * u));
      if (u >= 1 && !swing_hits) { /* Its arc went through a hole: it lands where the eye had it. */
        const vec way = sub(eye_at(target), eye); const float far = length_of(way);
        if (cast(eye, scale(way, 1 + 0.1f / far)) >= 0) { land(s, unit(way), 12, 1); if (swing == RETURNS) break; }
        else if (talks) fprintf(stderr, "  met nothing: aimed %.2f m away, at %.2f %.2f %.2f\n", far, eye_at(target).x, eye_at(target).y, eye_at(target).z);
      }
      if (u >= 1) swing = THROUGH, swing_time = 0, from_ = s, goal = held_tool != BAT ? (stance){{0.05f, -0.34f, -0.50f}, unit((vec){-0.35f, 0.25f, -0.9f}), {-0.2f, -0.9f, -0.4f}} : (stance){{-0.10f, -0.16f, -0.42f}, unit((vec){-0.93f, 0.25f, -0.05f}), {-0.1f, 0, 1}};
      break;
    case THROUGH: u = fminf(1, swing_time / (0.17f * k)); s = blend(from_, goal, u * (2 - u));
      if (u >= 1) swing = RETURNS, swing_time = 0, from_ = s;
      break;
    default: u = fminf(1, swing_time / (0.34f * k)); s = blend(from_, at_rest(held_tool), u * u * (3 - 2 * u)); if (u >= 1) swing = button ? RAISED : READY, swing_time = charge = 0, from_ = s;
  }
  hold_tool(s, 1);
  if (swing != STRIKES && swing != THROUGH) { heads_known = 0; return; }
  for (int i = 0; i < t->heads && energy > 0.12f && swing_hits < 7; i++) {
    const solid *item = &solids[t->item]; const vec at = onto(item, (vec){t->head[i][0], t->head[i][1], t->head[i][2]}), was = heads_were[i];
    if (heads_known > i) {
      const vec way = sub(at, was); const float far = length_of(way);
      if (far > 1e-4f && cast(was, scale(way, 1 + t->size / far)) >= 0) {
        land(s, unit(way), far * RATE, i ? 0.8f : 1);
        heads_were[i] = at;
        break;
      }
    }
    heads_were[i] = at;
  }
  heads_known = t->heads;
}

