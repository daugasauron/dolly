/* The office: what stands in it, laid before anything is struck. Metres; x to the right, y up, the eye looks along -z. */
#pragma once
static const float WINDOW_X = -4, WALL_X = 4, GLASS_Z = -2, HALL_Z = -5.6f, BACK_Z = 3, CEILING = 2.7f;
typedef struct { int cell, gone, struck; float hurt; } post;
static post frame_[7]; /* How each of these stands. */
static const float posts[7][2] = {{-4.12f, -5.7f}, {-4.12f, 3.1f}, {5.9f, -5.7f}, {5.9f, 3.1f}, {4.1f, -5.7f}, {4.1f, 3.1f}, {4.04f, -1.94f}};
static int plain_box(int pattern, int stuff, int axis, vec at, vec half, float r, float g_, float b, float shine) { /* Of the building; it stands for ever. */
  const int t = begin_thing(pattern, axis, r, g_, b, shine), s = begin_solid(1);
  hold(t, at, half);
  add_cell(s, t, stuff, box_hull(at, half));
  return s;
}
/* Of brick, on the floor, painted towards FRONT and bare towards the town. */
static int brick_wall(int axis, float front, vec at, vec half, float r, float g_, float b) {
  const int t = begin_thing(33, axis, r, g_, b, 0.2f), s = begin_solid(1); things[t].front = front;
  hold(t, at3(at.x, at.y - half.y, at.z), at3(half.x, 0.01f, half.z)), add_cell(s, t, BRICK, box_hull(at, half)), walls[wall_count++] = s;
  return s;
}
static int strut(int pattern, int stuff, int along_, vec at, vec half, float r, float g_, float b, float shine) { /* Held by its two ends. */
  const int t = begin_thing(pattern, 1, r, g_, b, shine), s = begin_solid(1); const float e = 0.012f;
  for (int i = -1; i < 2; i += 2) hold(t, along_ == 0 ? at3(at.x + i * (half.x - e), at.y, at.z) : along_ == 1 ? at3(at.x, at.y + i * (half.y - e), at.z) : at3(at.x, at.y, at.z + i * (half.z - e)), along_ == 0 ? at3(e, half.y, half.z) : along_ == 1 ? at3(half.x, e, half.z) : at3(half.x, half.y, e));
  add_cell(s, t, stuff, box_hull(at, half)), walls[wall_count++] = s;
  return s;
}
static void hangs(int s) { if (hung_count < MOST_HUNG) hung[hung_count++] = s; }
static void rim(int t, int axis, vec at, vec half) { /* Held along its four edges. */
  const float w = 0.012f;
  for (int i = 0; i < 4; i++) {
    float o[3] = {at.x, at.y, at.z}, h[3] = {half.x, half.y, half.z}; const float full[3] = {half.x, half.y, half.z};
    const int along = (axis + 1 + (i >> 1)) % 3;
    o[along] += (i & 1 ? 1 : -1) * (full[along] - w / 2), h[along] = w / 2;
    hold(t, at3(o[0], o[1], o[2]), at3(h[0], h[1], h[2]));
  }
}
static void pane(int axis, vec at, vec half) {
  const int t = begin_thing(7, axis, 1, 1, 1, 1), s = begin_solid(1);
  rim(t, axis, at, half), add_cell(s, t, GLASS, box_hull(at, half)), hangs(s);
}
static int cup_body;
static void mug(vec at) {
  const int t = begin_thing(10, 1, 0.80f, 0.79f, 0.75f, 1), s = begin_solid(0), n = 18;
  things[t].round = 2, things[t].paint_at = at, cup_body = s;
  const float out = 0.041f, in = 0.0365f, tall = 0.095f;
  float foot[18][2];
  for (int i = 0; i < n; i++) foot[i][0] = at.z + cosf(i * 6.28319f / n) * out, foot[i][1] = at.x + sinf(i * 6.28319f / n) * out;
  add_cell(s, t, CERAMIC, bar_hull(foot, n, 1, at.y, at.y + 0.006f));
  for (int i = 0; i < n; i++) {
    const float a = i * 6.28319f / n, b = (i + 1) * 6.28319f / n;
    const float q[4][2] = {{at.z + cosf(a) * in, at.x + sinf(a) * in}, {at.z + cosf(a) * out, at.x + sinf(a) * out}, {at.z + cosf(b) * out, at.x + sinf(b) * out}, {at.z + cosf(b) * in, at.x + sinf(b) * in}};
    add_cell(s, t, CERAMIC, bar_hull(q, 4, 1, at.y + 0.006f, at.y + tall));
  }
  /* The handle: a bow of short pieces beside it. */
  for (int i = 0; i < 7; i++) {
    const float a = -1.45f + i * 2.9f / 7, b = -1.45f + (i + 1) * 2.9f / 7, cx = at.x + out - 0.003f, cy = at.y + 0.052f, r = 0.028f, w = 0.007f;
    const float q[4][2] = {{cx + cosf(a) * (r - w), cy + sinf(a) * (r - w)}, {cx + cosf(a) * r, cy + sinf(a) * r}, {cx + cosf(b) * r, cy + sinf(b) * r}, {cx + cosf(b) * (r - w), cy + sinf(b) * (r - w)}};
    hull h = bar_hull(q, 4, 2, at.z - 0.006f, at.z + 0.006f);
    const int c = add_cell(s, t, CERAMIC, h);
    if (i == 0 || i == 6) put_bond(&solids[s], (bond){c, solids[s].cells[5], 8e-5f, h.corner[0], 0});
  }
  end_solid(s);
}
/* A round vessel, its wall in pieces; what is in it is a cell of its own. */
static int vessel(int s, int pattern, int stuff, vec at, float out, float in, float narrow, float tall, int n, const float *c, float shine) { /* NARROW: its foot's part of the width. */
  const int t = begin_thing(pattern, 1, c[0], c[1], c[2], shine);
  things[t].round = 2, things[t].paint_at = at;
  float foot[18][2]; for (int i = 0; i < n; i++) foot[i][0] = at.z + cosf(i * 6.28319f / n) * out * narrow, foot[i][1] = at.x + sinf(i * 6.28319f / n) * out * narrow;
  const float low = 0.03f * tall + 0.004f;
  add_cell(s, t, stuff, bar_hull(foot, n, 1, at.y, at.y + low));
  for (int i = 0; i < n; i++) {
    const float a = i * 6.28319f / n, b = (i + 1) * 6.28319f / n; hull h = bar_hull((float[4][2]){{at.z + cosf(a) * in, at.x + sinf(a) * in}, {at.z + cosf(a) * out, at.x + sinf(a) * out}, {at.z + cosf(b) * out, at.x + sinf(b) * out}, {at.z + cosf(b) * in, at.x + sinf(b) * in}}, 4, 1, at.y + low, at.y + tall);
    add_cell(s, t, stuff, h);
  }
  return t;
}
/* Something that stands turned by quarters: O and HALF as if it looked along +z. */
static hull turned_box(vec at, int quarters, vec o, vec half) {
  for (int i = 0; i < (quarters & 3); i++) o = at3(o.z, o.y, -o.x), half = at3(half.z, half.y, half.x);
  return box_hull(add(at, o), half);
}
/* Steel: a case, and in it drawers of their own that slide out when it falls. */
static void cabinet(vec at, int quarters, int drawers, float r, float g_, float b) {
  const float w = 0.23f, d = 0.29f, each = 0.30f, high_ = each * drawers + 0.05f, th = 0.004f;
  const int s = begin_solid(0), t = begin_thing(6, 1, r, g_, b, 0.8f), dark = begin_thing(6, 1, 0.55f, 0.55f, 0.56f, 0.9f);
  things[t].bends = 1;
  for (int i = -1; i < 2; i += 2) add_cell(s, t, METAL, turned_box(at, quarters, at3(i * (w - th), high_ / 2, 0), at3(th, high_ / 2, d)));
  add_cell(s, t, METAL, turned_box(at, quarters, at3(0, high_ / 2, -d + th), at3(w - 2 * th, high_ / 2, th)));
  add_cell(s, t, METAL, turned_box(at, quarters, at3(0, high_ - th, th), at3(w - 2 * th, th, d - th)));
  add_cell(s, t, METAL, turned_box(at, quarters, at3(0, 0.015f, th), at3(w - 2 * th, 0.015f, d - th)));
  for (int i = 1; i < drawers; i++) add_cell(s, t, METAL, turned_box(at, quarters, at3(0, 0.0335f + each * i, 0), at3(w - 2 * th, 0.002f, d - 0.02f)));
  end_solid(s);
  for (int i = 0; i < drawers; i++) {
    const int q = begin_solid(0), f = begin_thing(6, 2, r, g_, b, 0.8f); const float y = 0.036f + each * i, hw = w - 2 * th - 0.004f, hh = each / 2 - 0.004f; things[f].bends = 1;
    add_cell(q, f, METAL, turned_box(at, quarters, at3(0, y + hh, d - 0.006f), at3(hw, hh, 0.006f)));
    add_cell(q, f, METAL, turned_box(at, quarters, at3(0, y + 0.004f, -0.004f), at3(hw, 0.004f, d - 0.016f)));
    for (int k = -1; k < 2; k += 2) add_cell(q, f, METAL, turned_box(at, quarters, at3(k * (hw - 0.003f), y + 0.09f, -0.004f), at3(0.003f, 0.082f, d - 0.016f)));
    add_cell(q, f, METAL, turned_box(at, quarters, at3(0, y + 0.09f, -d + 0.022f), at3(hw - 0.006f, 0.082f, 0.003f)));
    add_cell(q, dark, METAL, turned_box(at, quarters, at3(0, y + hh * 1.35f, d + 0.012f), at3(0.055f, 0.007f, 0.012f)));
    end_solid(q);
  }
}
static int sheets[96], sheet_count; /* Paper: bodies that the air carries. */
static void papers(vec at, int many, float turn) { /* A stack, and on it loose sheets. */
  const int ream = begin_solid(0), r = begin_thing(22, 1, 0.80f, 0.79f, 0.75f, 0); const float rc = cosf(turn), rn = sinf(turn);
  float loop_[4][2]; for (int i = 0; i < 4; i++) { const float px = (i == 1 || i == 2 ? 1 : -1) * 0.105f, pz = (i > 1 ? 1 : -1) * 0.1485f; loop_[i][0] = at.z + pz * rc - px * rn, loop_[i][1] = at.x + px * rc + pz * rn; }
  add_cell(ream, r, PAPER, bar_hull(loop_, 4, 1, at.y, at.y + 0.022f)), end_solid(ream), at.y += 0.0222f;
  for (int i = 0; i < many && sheet_count < 96; i++) {
    const int s = begin_solid(0), t = begin_thing(22, 1, 0.80f, 0.79f, 0.75f, 0); const float a = turn + 0.10f * (any() - 0.5f) * (i > many / 2 ? 3 : 1), c = cosf(a), n = sinf(a), w = 0.105f, d = 0.1485f, y = at.y + i * 0.0021f;
    const float x = at.x + 0.01f * (any() - 0.5f), z = at.z + 0.01f * (any() - 0.5f);
    const float loop[4][2] = {{z - c * d + n * w, x - c * w - n * d}, {z + c * d + n * w, x - c * w + n * d}, {z + c * d - n * w, x + c * w + n * d}, {z - c * d - n * w, x + c * w - n * d}};
    things[t].paint_at = at3(x, y, z), things[t].paint_half = at3(w, 1, d);
    add_cell(s, t, PAPER, bar_hull(loop, 4, 1, y, y + 0.0016f)), end_solid(s);
    b3Body_SetLinearDamping(solids[s].id, 2.6f), b3Body_SetAngularDamping(solids[s].id, 1.6f), sheets[sheet_count++] = s;
  }
}
static void chair(vec at, float turn) {
  const int s = begin_solid(0), dark = begin_thing(4, 1, 0.03f, 0.03f, 0.033f, 0.8f), steel = begin_thing(6, 1, 0.5f, 0.5f, 0.52f, 1), cloth = begin_thing(12, 1, 0.09f, 0.13f, 0.18f, 0);
  things[cloth].round = 1;
  for (int i = 0; i < 5; i++) {
    const float a = turn + i * 1.25664f, c = cosf(a), n = sinf(a), w = 0.018f, l = 0.29f;
    const float loop[4][2] = {{at.z - n * w * 1.4f, at.x + c * w * 1.4f}, {at.z + c * l - n * w, at.x + n * l + c * w}, {at.z + c * l + n * w, at.x + n * l - c * w}, {at.z + n * w * 1.4f, at.x - c * w * 1.4f}};
    float loop_[4][2]; for (int k = 0; k < 4; k++) loop_[k][0] = loop[3 - k][0], loop_[k][1] = loop[3 - k][1];
    add_cell(s, dark, PLASTIC, bar_hull(loop_, 4, 1, at.y + 0.055f, at.y + 0.085f));
    const vec foot = at3(at.x + n * (l - 0.02f), at.y + 0.028f, at.z + c * (l - 0.02f)); add_cell(s, dark, RUBBER, box_hull(foot, at3(0.022f, 0.028f, 0.022f)));
  }
  add_cell(s, steel, METAL, box_hull(at3(at.x, at.y + 0.24f, at.z), at3(0.022f, 0.165f, 0.022f)));
  const float c = cosf(turn), n = sinf(turn);
#define PART(X, Z, W, D, Y0, Y1, T, M) do { float q_[4][2]; const float px_[4] = {(X) - (W), (X) - (W), (X) + (W), (X) + (W)}, pz_[4] = {(Z) - (D), (Z) + (D), (Z) + (D), (Z) - (D)}; for (int k_ = 0; k_ < 4; k_++) q_[k_][0] = at.z + pz_[k_] * c - px_[k_] * n, q_[k_][1] = at.x + px_[k_] * c + pz_[k_] * n; add_cell(s, T, M, bar_hull(q_, 4, 1, at.y + (Y0), at.y + (Y1))); } while (0)
  PART(0, 0, 0.225f, 0.22f, 0.405f, 0.425f, dark, PLASTIC); PART(0, 0, 0.24f, 0.235f, 0.425f, 0.485f, cloth, CLOTH);
  PART(0, 0.235f, 0.03f, 0.015f, 0.38f, 0.62f, dark, PLASTIC); PART(0, 0.228f, 0.21f, 0.008f, 0.60f, 0.98f, dark, PLASTIC); PART(0, 0.195f, 0.225f, 0.026f, 0.56f, 1.02f, cloth, CLOTH);
  for (int i = -1; i < 2; i += 2) { PART(i * 0.262f, 0.02f, 0.012f, 0.02f, 0.41f, 0.64f, dark, PLASTIC); PART(i * 0.235f, 0.02f, 0.016f, 0.02f, 0.405f, 0.425f, dark, PLASTIC); PART(i * 0.262f, 0.0f, 0.03f, 0.13f, 0.64f, 0.665f, dark, PLASTIC); }
  end_solid(s);
}
static int bottle_thing; static float water;
static void cooler(vec at) {
  const int s = begin_solid(0), white = begin_thing(4, 1, 0.62f, 0.63f, 0.62f, 0.8f), dark = begin_thing(4, 1, 0.03f, 0.03f, 0.035f, 0.9f), red = begin_thing(4, 1, 0.55f, 0.03f, 0.02f, 0.9f), blue = begin_thing(4, 1, 0.02f, 0.12f, 0.55f, 0.9f);
  for (int i = 0; i < 3; i++) add_cell(s, white, PLASTIC, box_hull(at3(at.x, at.y + 0.15f + 0.3f * i, at.z), at3(0.15f, 0.15f, 0.15f)));
  add_cell(s, dark, PLASTIC, box_hull(at3(at.x - 0.153f, at.y + 0.70f, at.z), at3(0.003f, 0.09f, 0.10f)));
  for (int i = -1; i < 2; i += 2) add_cell(s, i < 0 ? red : blue, PLASTIC, box_hull(at3(at.x - 0.171f, at.y + 0.755f, at.z + i * 0.05f), at3(0.015f, 0.016f, 0.012f)));
  add_cell(s, dark, PLASTIC, box_hull(at3(at.x - 0.186f, at.y + 0.59f, at.z), at3(0.036f, 0.008f, 0.09f)));
  end_solid(s);
  const int b = begin_solid(0); bottle_thing = vessel(b, 7, PLASTIC, at3(at.x, at.y + 0.902f, at.z), 0.128f, 0.122f, 0.9f, 0.36f, 16, (float[]){0.30f, 0.62f, 0.95f}, 1);
  float lid[16][2]; for (int i = 0; i < 16; i++) lid[i][0] = at.z + cosf(i * 0.3926991f) * 0.128f, lid[i][1] = at.x + sinf(i * 0.3926991f) * 0.128f;
  add_cell(b, bottle_thing, PLASTIC, bar_hull(lid, 16, 1, at.y + 0.902f + 0.36f, at.y + 0.902f + 0.375f)), end_solid(b), water = 1;
}
static void plant(vec at) {
  const int s = begin_solid(0); vessel(s, 10, CERAMIC, at, 0.15f, 0.135f, 0.94f, 0.28f, 14, (float[]){0.60f, 0.56f, 0.48f}, 0.6f);
  const int earth = begin_thing(18 + 2, 1, 0.055f, 0.035f, 0.022f, 0), leaf = begin_thing(21, 1, 0.07f, 0.20f, 0.05f, 0.7f);
  float round_[14][2]; for (int i = 0; i < 14; i++) round_[i][0] = at.z + cosf(i * 0.448799f) * 0.132f, round_[i][1] = at.x + sinf(i * 0.448799f) * 0.132f;
  things[earth].pattern = 0; const int e = add_cell(s, earth, RUBBER, bar_hull(round_, 14, 1, at.y + 0.02f, at.y + 0.24f));
  /* Sword leaves: tall, narrow, each held in the earth. */
  for (int i = 0; i < 17; i++) {
    const float a = i * 2.39996f, far = 0.012f + 0.0062f * i, lean = 0.10f + 0.022f * i, tall = 0.85f - 0.030f * i + 0.10f * any(), c = cosf(a), n = sinf(a), w = 0.024f;
    vec q[2][8]; const vec foot = at3(at.x + n * far, at.y + 0.22f, at.z + c * far), side_ = at3(c * w, 0, -n * w), thin = at3(n * 0.0022f, 0, c * 0.0022f), knee = add(foot, at3(n * tall * lean * 0.45f, tall * 0.55f, c * tall * lean * 0.45f)), tip = add(foot, at3(n * tall * lean * 1.25f, tall, c * tall * lean * 1.25f));
    int last = e;
    for (int k = 0; k < 2; k++) {
      const vec from = k ? knee : foot, to = k ? tip : knee; const float w0 = k ? 1.15f : 0.55f, w1 = k ? 0.12f : 1.15f;
      for (int j = 0; j < 8; j++) q[k][j] = add(add(j & 4 ? to : from, scale(side_, (j & 1 ? 1 : -1) * (j & 4 ? w1 : w0))), scale(thin, j & 2 ? 1 : -1));
      const int cell = add_cell(s, leaf, CLOTH, eight_hull(q[k])); put_bond(&solids[s], (bond){cell, last, 4e-5f, from, 0}), last = cell;
    }
  }
  end_solid(s);
}
static int desk_screen; /* The thing that is its face. */
static void screen(vec at, float wide_, float high_) { /* AT: the foot's middle on the desk. It looks along +z. */
  const int s = begin_solid(0), dark = begin_thing(4, 2, 0.018f, 0.018f, 0.020f, 0.8f), face = begin_thing(5, 2, 0, 0, 0, 1), foot = begin_thing(6, 1, 0.42f, 0.43f, 0.45f, 0.9f);
  const float up_ = at.y + 0.13f + high_ / 2, z = at.z;
  const vec m = at3(at.x, up_, z);
  things[face].paint_at = m, things[face].paint_half = at3(wide_ / 2, high_ / 2, 1), things[face].front = 1;
  add_cell(s, face, SCREEN, box_hull(at3(m.x, m.y, z + 0.004f), at3(wide_ / 2, high_ / 2, 0.004f)));
  /* The case behind it in a few parts, so that it is no single lump. */
  for (int i = 0; i < 3; i++) for (int j = 0; j < 2; j++) add_cell(s, dark, PLASTIC, box_hull(at3(m.x + (i - 1) * wide_ / 3, m.y + (j - 0.5f) * high_ / 2, z - 0.009f), at3(wide_ / 6, high_ / 4, 0.009f)));
  add_cell(s, dark, PLASTIC, box_hull(at3(m.x, m.y - 0.02f, z - 0.031f), at3(wide_ * 0.24f, high_ * 0.27f, 0.013f)));
  const float b = 0.007f;
  add_cell(s, dark, PLASTIC, box_hull(at3(m.x, m.y + high_ / 2 + b / 2, z - 0.004f), at3(wide_ / 2 + b, b / 2, 0.014f)));
  add_cell(s, dark, PLASTIC, box_hull(at3(m.x, m.y - high_ / 2 - b, z - 0.004f), at3(wide_ / 2 + b, b, 0.014f)));
  for (int i = -1; i < 2; i += 2) add_cell(s, dark, PLASTIC, box_hull(at3(m.x + i * (wide_ / 2 + b / 2), m.y, z - 0.004f), at3(b / 2, high_ / 2, 0.014f)));
  add_cell(s, foot, METAL, box_hull(at3(m.x, at.y + 0.012f + 0.10f, z - 0.052f), at3(0.032f, 0.10f, 0.008f)));
  add_cell(s, foot, METAL, box_hull(at3(m.x, at.y + 0.006f, z - 0.03f), at3(0.125f, 0.006f, 0.095f)));
  end_solid(s);
}
static void keyboard(vec at) {
  const int s = begin_solid(0), base = begin_thing(4, 1, 0.025f, 0.025f, 0.028f, 0.8f);
  for (int i = 0; i < 3; i++) add_cell(s, base, PLASTIC, box_hull(at3(at.x + (i - 1) * 0.146f, at.y + 0.007f, at.z), at3(0.073f, 0.007f, 0.066f)));
  static const float widths[5][15] = {{1,1,1,1,1,1,1,1,1,1,1,1,1,2}, {1.5f,1,1,1,1,1,1,1,1,1,1,1,1,1.5f}, {1.75f,1,1,1,1,1,1,1,1,1,1,1,2.25f}, {2.25f,1,1,1,1,1,1,1,1,1,1,2.75f}, {1.25f,1.25f,1.25f,6.25f,1.25f,1.25f,1.25f,1.25f}};
  for (int r = 0; r < 5; r++) {
    float x = at.x - 0.214f;
    for (int i = 0; i < 15 && widths[r][i] > 0; i++) {
      const float w = widths[r][i] * 0.0285f, z = at.z - 0.048f + r * 0.0243f; /* A little wider than true, for the eye. */
      const int k = begin_thing(11, 1, r == 0 && i == 13 ? 0.30f : 0.050f, 0.050f, 0.055f, 0.7f);
      const vec m = at3(x + w / 2, at.y + 0.0185f, z), h = at3(w / 2 - 0.0016f, 0.0045f, 0.0106f);
      things[k].paint_at = m, things[k].paint_half = h;
      add_cell(s, k, PLASTIC, box_hull(m, h)), x += w;
    }
  }
  end_solid(s);
}
static void desk(vec at, float wide_, float deep) {
  const int s = begin_solid(0), top = begin_thing(3, 0, 0.56f, 0.36f, 0.19f, 0.9f), leg = begin_thing(3, 1, 0.50f, 0.32f, 0.17f, 0.7f);
  const float t = 0.014f, high_ = 0.735f;
  add_cell(s, top, WOOD, box_hull(at3(at.x, high_ - t, at.z), at3(wide_ / 2, t, deep / 2)));
  for (int i = -1; i < 2; i += 2) add_cell(s, leg, WOOD, box_hull(at3(at.x + i * (wide_ / 2 - 0.04f), high_ / 2 - t, at.z), at3(0.011f, high_ / 2 - t, deep / 2 - 0.03f)));
  add_cell(s, top, WOOD, box_hull(at3(at.x, high_ - 2 * t - 0.19f, at.z - deep / 2 + 0.11f), at3(wide_ / 2 - 0.051f, 0.19f, 0.009f)));
  end_solid(s);
}
static void sheet_wall(int s, int axis, float front, vec at, vec half, float r, float g_, float b) { /* Screwed to the studs of S. */
  const int t = begin_thing(1, axis, r, g_, b, 0.25f); things[t].front = front, add_cell(s, t, PLASTER, box_hull(at, half));
}
static int lamp_panels, floor_cell, slab_cell, pipes[24], pipe_count;
#include "belongings.h"
static void build_room(void) {
  pipe_count = sheet_count = wall_count = hung_count = 0, wall_struck = -1;
  /* Floor, slab, and the wall with the window. */
  const float z0 = HALL_Z, z1 = BACK_Z, mid = (z0 + z1) / 2, deep = (z1 - z0) / 2;
  floor_cell = cell_count, walls[wall_count++] = plain_box(2, CONCRETE, 1, at3(0.85f, -0.106f, mid), at3(5.15f, 0.1f, deep + 0.2f), 0.105f, 0.115f, 0.135f, 0); /* First, for most lies on it. */
  walls[wall_count++] = plain_box(0, CONCRETE, 1, at3(5.0f, -0.003f, mid), at3(0.8f, 0.003f, deep), 0.20f, 0.19f, 0.17f, 0.3f);
  slab_cell = cell_count, plain_box(34, CONCRETE, 1, at3(0.85f, 3.15f, mid), at3(5.15f, 0.1f, deep + 0.2f), 0.25f, 0.25f, 0.25f, 0);
  /* The building's steel, cased; between it all is brick. */
  const float high_ = 1.524f;
  for (int i = 0; i < 7; i++) frame_[i] = (post){cell_count, 0, -999, 0}, plain_box(34, CONCRETE, 1, at3(posts[i][0], high_, posts[i][1]), at3(i < 2 ? 0.12f : i == 6 ? 0.18f : 0.1f, high_, i == 6 ? 0.15f : 0.1f), 0.52f, 0.51f, 0.48f, 0.2f);
  brick_wall(2, -1, at3(0, high_, BACK_Z + 0.1f), at3(4, high_, 0.1f), 0.72f, 0.70f, 0.66f), brick_wall(2, 1, at3(0, high_, HALL_Z - 0.1f), at3(4, high_, 0.1f), 0.10f, 0.23f, 0.24f);
  const float sill = 0.82f, head = 2.42f, wa = -1.75f, wb = 2.45f, x = WINDOW_X;
  const int west = brick_wall(0, 1, at3(x - 0.12f, sill / 2, mid), at3(0.12f, sill / 2, deep), 0.74f, 0.72f, 0.67f), paint = cells[solids[west].cells[0]].thing;
  add_cell(west, paint, BRICK, box_hull(at3(x - 0.12f, (sill + head) / 2, (z0 + wa) / 2), at3(0.12f, (head - sill) / 2, (wa - z0) / 2))), add_cell(west, paint, BRICK, box_hull(at3(x - 0.12f, (sill + head) / 2, (z1 + wb) / 2), at3(0.12f, (head - sill) / 2, (z1 - wb) / 2)));
  walls[wall_count++] = plain_box(0, CONCRETE, 0, at3(x - 0.12f, head + 0.05f, mid), at3(0.12f, 0.05f, deep), 0.74f, 0.72f, 0.67f, 0.2f); /* The beam the blinds hang on, and what is over it. */
  brick_wall(0, 1, at3(x - 0.12f, (head + 0.1f + 2 * high_) / 2, mid), at3(0.12f, high_ - head / 2 - 0.05f, deep), 0.74f, 0.72f, 0.67f);
  const int board_ = begin_thing(3, 2, 0.52f, 0.34f, 0.18f, 0.8f), ledge = begin_solid(1); hold(board_, at3(x - 0.01f, sill + 0.002f, (wa + wb) / 2), at3(0.01f, 0.004f, (wb - wa) / 2 + 0.05f));
  add_cell(ledge, board_, WOOD, box_hull(at3(x + 0.05f, sill + 0.012f, (wa + wb) / 2), at3(0.07f, 0.012f, (wb - wa) / 2 + 0.05f))), hangs(ledge);
  const int lights = 3; const float each = (wb - wa) / lights;
  for (int i = 0; i <= lights; i++) hangs(strut(6, METAL, 1, at3(x - 0.14f, (sill + head) / 2, wa + i * each), at3(0.03f, (head - sill) / 2, 0.022f), 0.16f, 0.16f, 0.17f, 0.8f));
  for (int i = 0; i < lights; i++) {
    pane(0, at3(x - 0.14f, (sill + head) / 2, wa + (i + 0.5f) * each), at3(0.004f, (head - sill) / 2, each / 2 - 0.022f));
    /* Its blind: slats that let the low sun through in stripes. */
    const float z = wa + (i + 0.5f) * each, half = each / 2 - 0.035f;
    plain_box(6, METAL, 2, at3(x - 0.035f, head - 0.02f, z), at3(0.022f, 0.018f, half), 0.75f, 0.73f, 0.68f, 0.6f);
    const float lowest = i == 1 ? 1.42f : i == 0 ? 0.86f : 1.0f;
    for (float y = head - 0.075f; y > lowest; y -= 0.043f) {
      const int t = begin_thing(9, 0, 0.70f, 0.66f, 0.58f, 0.7f), s = begin_solid(1);
      const float a = 0.42f, w = 0.022f, th = 0.0009f, cx = x - 0.035f;
      const float q[4][2] = {{cx - cosf(a) * w + sinf(a) * th, y - sinf(a) * w - cosf(a) * th}, {cx + cosf(a) * w + sinf(a) * th, y + sinf(a) * w - cosf(a) * th}, {cx + cosf(a) * w - sinf(a) * th, y + sinf(a) * w + cosf(a) * th}, {cx - cosf(a) * w - sinf(a) * th, y - sinf(a) * w + cosf(a) * th}};
      for (int e = -1; e < 2; e += 2) hold(t, at3(cx, y, z + e * half * 0.72f), at3(0.02f, 0.02f, 0.004f));
      add_cell(s, t, ALU, bar_hull(q, 4, 2, z - half, z + half));
    }
  }
  /* The wall of glass towards the hall. */
  const int panes = 5; const float from = -4, step = 8.f / panes;
  for (int i = 0; i <= panes; i++) strut(6, METAL, 1, at3(from + i * step, CEILING / 2, GLASS_Z), at3(0.02f, CEILING / 2, 0.03f), 0.055f, 0.055f, 0.06f, 0.8f);
  strut(6, METAL, 0, at3(0, 0.02f, GLASS_Z), at3(4, 0.02f, 0.03f), 0.055f, 0.055f, 0.06f, 0.8f);
  strut(6, METAL, 0, at3(0, CEILING - 0.03f, GLASS_Z), at3(4, 0.03f, 0.03f), 0.055f, 0.055f, 0.06f, 0.8f);
  for (int i = 0; i < panes; i++) pane(2, at3(from + (i + 0.5f) * step, (0.04f + CEILING - 0.06f) / 2, GLASS_Z), at3(step / 2 - 0.02f, (CEILING - 0.10f) / 2, 0.005f));
  /* The wall to the next room: studs with a board on each side. */
  const int thin = begin_solid(1); walls[wall_count++] = thin;
  for (int i = 0; i <= 12; i++) {
    const int t = begin_thing(19, 1, 0.60f, 0.44f, 0.26f, 0); const vec at = at3(WALL_X + 0.048f, 1.4f, GLASS_Z + 0.02f + (i ? 0 : 0.10f) + i * (BACK_Z - GLASS_Z - 0.04f) / 12);
    const int over_door = at.z > 1.97f && at.z < 2.83f; const float foot = over_door ? 2.05f : 0;
    for (int e = over_door; e < 2; e++) hold(t, at3(at.x, e ? 2.79f : 0.01f, at.z), at3(0.0475f, 0.01f, 0.02f));
    add_cell(thin, t, WOOD, box_hull(at3(at.x, (2.8f + foot) / 2, at.z), at3(0.0475f, (2.8f - foot) / 2, 0.02f)));
  }
  for (int i = 0; i < 2; i++) { const int t = begin_thing(19, 1, 0.60f, 0.44f, 0.26f, 0); const vec at = at3(WALL_X + 0.048f, 1.4f, i ? 2.87f : 1.93f); for (int e = 0; e < 2; e++) hold(t, at3(at.x, e ? 2.79f : 0.01f, at.z), at3(0.0475f, 0.01f, 0.02f)); add_cell(thin, t, WOOD, box_hull(at, at3(0.0475f, 1.4f, 0.0195f))); }
  { /* Its frame, its leaf, two hinges and a latch. */
    const int frame = begin_solid(1), paint_ = begin_thing(3, 1, 0.42f, 0.27f, 0.14f, 0.7f), leaf = begin_solid(1), oak = begin_thing(3, 1, 0.55f, 0.36f, 0.20f, 0.8f), steel = begin_thing(14, 2, 0.5f, 0.5f, 0.52f, 1);
    hold(paint_, at3(4.0f, 1.0f, 1.94f), at3(0.02f, 0.5f, 0.02f)), hold(paint_, at3(4.0f, 1.0f, 2.86f), at3(0.02f, 0.5f, 0.02f)), hold(paint_, at3(4.0f, 2.09f, 2.4f), at3(0.02f, 0.02f, 0.3f));
    for (int i = 0; i < 2; i++) add_cell(frame, paint_, WOOD, box_hull(at3(4.048f, 1.0325f, i ? 2.855f : 1.945f), at3(0.066f, 1.0325f, 0.025f))); add_cell(frame, paint_, WOOD, box_hull(at3(4.048f, 2.085f, 2.4f), at3(0.066f, 0.02f, 0.48f))), hangs(frame);
    for (int i = 0; i < 2; i++) hold(oak, at3(4.02f, i ? 1.75f : 0.30f, 2.825f), at3(0.02f, 0.05f, 0.012f)); hold(oak, at3(4.02f, 1.02f, 1.975f), at3(0.02f, 0.03f, 0.012f));
    add_cell(leaf, oak, WOOD, box_hull(at3(4.02f, 1.034f, 2.4f), at3(0.019f, 1.026f, 0.427f))), hangs(leaf);
    for (int k = -1; k < 2; k += 2) add_cell(leaf, steel, METAL, box_hull(at3(4.02f + k * 0.024f, 1.02f, 2.06f), at3(0.005f, 0.07f, 0.02f))), add_cell(leaf, steel, METAL, box_hull(at3(4.02f + k * 0.046f, 1.04f, 2.10f), at3(0.017f, 0.009f, 0.055f)));
  }
  /* Its door, and the boards about it. */
  const float d0 = 1.95f, d1 = 2.85f, dh = 2.05f;
  for (int side = 0; side < 2; side++) for (int i = 0; i < 4; i++) {
    const float w = (BACK_Z - GLASS_Z) / 4;
    if (i == 3) {
      const float x_ = WALL_X + (side ? 0.1025f : -0.0065f), top_ = CEILING + 0.06f; const float part_[3][4] = {{GLASS_Z + 3 * w, d0, 0, top_}, {d1, BACK_Z - 0.002f, 0, top_}, {d0, d1, dh, top_}};
      for (int k = 0; k < 3; k++) sheet_wall(thin, 0, side ? 1 : -1, at3(x_, (part_[k][2] + part_[k][3]) / 2, (part_[k][0] + part_[k][1]) / 2), at3(0.00625f, (part_[k][3] - part_[k][2]) / 2, (part_[k][1] - part_[k][0]) / 2 - 0.0005f), side ? 0.50f : 0.76f, side ? 0.33f : 0.735f, side ? 0.24f : 0.68f);
      continue;
    }
    sheet_wall(thin, 0, side ? 1 : -1, at3(WALL_X + (side ? 0.1025f : -0.0065f), CEILING / 2 + 0.03f, GLASS_Z + (i + 0.5f) * w), at3(0.00625f, CEILING / 2 + 0.03f, w / 2 - 0.0005f), side ? 0.50f : 0.76f, side ? 0.33f : 0.735f, side ? 0.24f : 0.68f);
  }
  /* Behind it a narrow room of its own, and then the town. */
  brick_wall(0, -1, at3(5.9f, high_, mid), at3(0.1f, high_, deep), 0.50f, 0.34f, 0.07f), brick_wall(2, -1, at3(5.0f, high_, BACK_Z + 0.1f), at3(0.8f, high_, 0.1f), 0.50f, 0.34f, 0.07f), brick_wall(2, 1, at3(5.0f, high_, HALL_Z - 0.1f), at3(0.8f, high_, 0.1f), 0.50f, 0.34f, 0.07f);
  brick_wall(0, -1, at3(WALL_X + 0.1f, high_, (z0 + GLASS_Z) / 2), at3(0.1f, high_, (GLASS_Z - z0) / 2), 0.74f, 0.72f, 0.67f);
  shelves(at3(5.50f, 0, -0.75f), 1.5f), shelves(at3(5.50f, 0, 0.95f), 1.5f), shelves(at3(5.50f, 0, -3.6f), 1.5f), cabinet(at3(5.45f, 0, 2.45f), 3, 4, 0.40f, 0.12f, 0.08f);
  for (int k = 0; k < 2; k++) for (int i = 0; i < 9; i++) { /* Water, hot and cold, in lengths that lean on their brackets. */
    const int s = begin_solid(1), t = begin_thing(k ? 14 : 6, 2, k ? 0.62f : 0.55f, k ? 0.36f : 0.05f, k ? 0.22f : 0.04f, 0.9f), n = 10; const float z = HALL_Z + 0.48f + i * 0.955f, r = k ? 0.022f : 0.034f; float loop[10][2]; things[t].round = 1;
    for (int j = 0; j < n; j++) loop[j][0] = 5.73f + cosf(j * 0.6283185f) * r, loop[j][1] = 2.28f + 0.12f * k + sinf(j * 0.6283185f) * r;
    hold(t, at3(5.73f, 2.28f + 0.12f * k, z), at3(0.05f, 0.05f, 0.012f)), add_cell(s, t, METAL, bar_hull(loop, n, 2, z - 0.4775f, z + 0.4775f)), pipes[pipe_count++] = s;
  }
  /* Ceiling tiles in their grid. */
  const int nx = 13, nz = 14; const float tx = 8.f / nx, tz = (z1 - z0) / nz;
  for (int k = 0; k < 2; k++) for (int i = 0; i <= (k ? nz : nx); i++) for (int j = 0; j < 4; j++) { /* In lengths, each on a wire. */
    const int t = begin_thing(6, k ? 0 : 2, 0.72f, 0.71f, 0.68f, 0.3f), s = begin_solid(1); const float each_ = k ? 2.f : (z1 - z0) / 4, m = (k ? -4 : z0) + (j + 0.5f) * each_;
    const vec at = k ? at3(m, CEILING - 0.004f, z0 + i * tz) : at3(-4 + i * tx, CEILING - 0.004f, m); hold(t, at, at3(0.012f, 0.004f, 0.012f)), add_cell(s, t, METAL, box_hull(at, k ? at3(each_ / 2, 0.0035f, 0.012f) : at3(0.012f, 0.004f, each_ / 2)));
  }
  /* Carpet, in squares that come up. */
  for (int i = 0; i < 16; i++) for (int j = 0; j < 17; j++) {
    const vec at = at3(-3.75f + 0.5f * i, -0.0030f, z0 + 0.30f + 0.5f * j); if (at.z > z1 - 0.2f) continue;
    const int t = begin_thing(2, 1, 0.105f, 0.115f, 0.135f, 0), s = begin_solid(1); hold(t, at, at3(0.2f, 0.004f, 0.2f)), add_cell(s, t, PILE, box_hull(at, at3(0.2494f, 0.0030f, 0.2494f))), hangs(s);
  }
  { /* Under the window, warm. */
    const int s = begin_solid(1), t = begin_thing(6, 1, 0.70f, 0.69f, 0.65f, 0.6f); hold(t, at3(-3.995f, 0.45f, -1.0f), at3(0.02f, 0.3f, 0.03f)), hold(t, at3(-3.995f, 0.45f, 1.0f), at3(0.02f, 0.3f, 0.03f));
    for (int i = 0; i < 2; i++) add_cell(s, t, METAL, box_hull(at3(-3.90f, i ? 0.66f : 0.20f, 0), at3(0.024f, 0.024f, 1.2f))); for (int i = 0; i < 24; i++) add_cell(s, t, METAL, box_hull(at3(-3.90f, 0.43f, -1.15f + 0.1f * i), at3(0.03f, 0.206f, 0.038f)));
    for (int i = -1; i < 2; i += 2) add_cell(s, t, METAL, box_hull(at3(-3.962f, 0.66f, i * 1.0f), at3(0.038f, 0.015f, 0.02f))); hangs(s);
  }
  for (int i = 0; i < nx; i++) for (int j = 0; j < nz; j++) {
    const vec at = at3(-4 + (i + 0.5f) * tx, CEILING + 0.009f, z0 + (j + 0.5f) * tz), half = at3(tx / 2 - 0.003f, 0.008f, tz / 2 - 0.003f);
    const int light = (i % 4 == 2) && (j % 5 == 1), on = light && at.z < GLASS_Z, t = begin_thing(light ? 17 : 8, 1, light ? 1 : 0.72f, light ? 0.98f : 0.71f, light ? 0.92f : 0.68f, light ? (on ? 9 : 0.02f) : 0), s = begin_solid(1);
    things[t].front = -1, rim(t, 1, at, half), add_cell(s, t, light ? LAMP : PLASTER, box_hull(at, half));
    if (on && lamp_panels < 4) set(20 + 2 * lamp_panels, at.x, at.y - 0.02f, at.z, 0.32f), set(21 + 2 * lamp_panels++, 1.5f, 1.54f, 1.56f, 1);
  }
  /* The desk and what lies on it. */
  desk(at3(0.15f, 0, -0.85f), 1.7f, 0.78f);
  const float top = 0.735f;
  desk_screen = thing_count + 1, screen(at3(0.10f, top, -1.02f), 0.60f, 0.338f), keyboard(at3(0.08f, top, -0.63f)), mug(at3(0.62f, top, -0.70f));
  const int s = begin_solid(0), mouse = begin_thing(4, 1, 0.03f, 0.03f, 0.033f, 0.9f);
  add_cell(s, mouse, PLASTIC, box_hull(at3(0.42f, top + 0.014f, -0.62f), at3(0.029f, 0.014f, 0.048f))), end_solid(s);
  papers(at3(-0.28f, top, -0.60f), 6, 0.15f), papers(at3(0.72f, top, -1.00f), 5, -0.1f);
  chair(at3(-2.35f, 0, 0.75f), 2.3f), cooler(at3(3.55f, 0, -1.45f)), plant(at3(-3.3f, 0, -1.3f));
  cabinet(at3(3.68f, 0, 0.55f), 3, 4, 0.33f, 0.38f, 0.36f), cabinet(at3(3.68f, 0, 1.03f), 3, 3, 0.33f, 0.38f, 0.36f);
  framed(at3(-0.35f, top + 0.0835f, -0.96f), 0.052f, 0.0755f, 0, 25, 0.86f, 0.85f, 0.80f, 0.50f, 0.30f, 0.15f);
  clock_(at3(3.972f, 2.16f, 0.79f), 0.155f), glass_board(at3(3.976f, 1.52f, -0.42f), 0.56f, 0.40f), basket(at3(2.45f, 0, -0.75f)), copier(at3(-1.55f, 0, -5.22f)), plant(at3(3.45f, 0, -5.05f));
  static const float posters[3][3] = {{0.85f, 0.32f, 0.10f}, {0.08f, 0.30f, 0.36f}, {0.80f, 0.55f, 0.12f}};
  for (int i = 0; i < 3; i++) framed(at3(-0.35f + 1.15f * i, 1.55f, HALL_Z + 0.022f), 0.30f, 0.42f, 1, 28, posters[i][0], posters[i][1], posters[i][2], 0.10f, 0.07f, 0.05f);
  /* The hall's own two places, where the screens are still on. */
  for (int i = 0; i < 2; i++) {
    const vec d = at3(i ? 2.15f : 0.25f, 0, -4.35f);
    desk(d, 1.6f, 0.78f), screen(at3(d.x - 0.05f, top, d.z - 0.17f), 0.60f, 0.338f), keyboard(at3(d.x - 0.05f, top, d.z + 0.20f)), mug(at3(d.x + (i ? -0.55f : 0.50f), top, d.z + 0.10f));
    papers(at3(d.x + (i ? 0.55f : -0.55f), top, d.z), 5, i ? 0.2f : -0.25f), chair(at3(d.x + (i ? 0.25f : -0.15f), 0, d.z + 0.85f), i ? 2.7f : 3.6f);
  }
  /* Books that nobody opens. */
  float y = top;
  static const float covers[4][3] = {{0.34f, 0.05f, 0.04f}, {0.04f, 0.13f, 0.24f}, {0.62f, 0.44f, 0.10f}, {0.10f, 0.22f, 0.14f}};
  for (int i = 0; i < 4; i++) {
    const int b = begin_solid(0), t = begin_thing(0, 1, covers[i][0], covers[i][1], covers[i][2], 0.5f); const float th = 0.010f + 0.004f * (i * 7 % 3);
    const float turn = 0.12f * (i - 1.5f), c = cosf(turn), n = sinf(turn), w = 0.085f + 0.006f * (i & 1), d = 0.12f - 0.007f * i;
    const float loop[4][2] = {{-0.90f + c * -d + n * -w, -0.55f + c * -w - n * -d}, {-0.90f + c * d + n * -w, -0.55f + c * -w - n * d}, {-0.90f + c * d + n * w, -0.55f + c * w - n * d}, {-0.90f + c * -d + n * w, -0.55f + c * w - n * -d}};
    add_cell(b, t, PAPER, bar_hull(loop, 4, 1, y, y + 2 * th)), y += 2 * th + 0.0004f, end_solid(b);
  }
}
