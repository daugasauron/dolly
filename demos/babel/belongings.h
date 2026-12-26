/* What somebody left behind: things one might be sorry for. Part of room.h. */
#pragma once
/* A picture behind glass in a wooden frame, looking along +z. It hangs by its top, or stands when HANGS is 0. */
static void framed(vec at, float hw, float hh, int hangs, int pattern, float r, float g_, float b, float wr, float wg, float wb_) {
  const float w = hangs ? 0.016f : 0.008f, d = hangs ? 0.012f : 0.007f; const int s = begin_solid(hangs);
  const int wood = begin_thing(3, 0, wr, wg, wb_, 0.8f), sheet = begin_thing(pattern, 2, r, g_, b, 0.1f), glass = begin_thing(7, 2, 1, 1, 1, 1);
  things[sheet].paint_at = at, things[sheet].paint_half = at3(hw, hh, 1);
  if (hangs) hung[hung_count++] = s, hold(wood, at3(at.x, at.y + hh + w, at.z - d), at3(0.03f, 0.004f, 0.006f));
  for (int e = -1; e < 2; e += 2) add_cell(s, wood, WOOD, box_hull(at3(at.x, at.y + e * (hh + w / 2), at.z), at3(hw + w, w / 2, d))), add_cell(s, wood, WOOD, box_hull(at3(at.x + e * (hw + w / 2), at.y, at.z), at3(w / 2, hh, d)));
  add_cell(s, sheet, PAPER, box_hull(at3(at.x, at.y, at.z - d / 2), at3(hw, hh, 0.0016f))), add_cell(s, glass, GLASS, box_hull(at3(at.x, at.y, at.z + d / 2), at3(hw, hh, 0.0014f)));
  if (!hangs) add_cell(s, wood, WOOD, box_hull(at3(at.x, at.y - hh - w / 2, at.z - 0.035f), at3(0.02f, w / 2, 0.028f))), end_solid(s);
}
/* On the wall at +x, looking into the room. */
static void clock_(vec at, float r) {
  enum { ROUND_ = 18 }; const int s = begin_solid(1), face = begin_thing(27, 0, 0.78f, 0.77f, 0.72f, 0.6f), ring_ = begin_thing(4, 0, 0.03f, 0.03f, 0.033f, 0.9f); float loop[ROUND_][2];
  things[face].paint_at = at, things[face].paint_half = at3(1, r, r), hung[hung_count++] = s, hold(face, at3(at.x + 0.012f, at.y, at.z), at3(0.003f, 0.02f, 0.02f));
  for (int i = 0; i < ROUND_; i++) loop[i][0] = at.y + cosf(i * 6.28319f / ROUND_) * r, loop[i][1] = at.z + sinf(i * 6.28319f / ROUND_) * r;
  add_cell(s, face, PLASTIC, bar_hull(loop, ROUND_, 0, at.x - 0.006f, at.x + 0.014f));
  for (int i = 0; i < ROUND_; i++) {
    const float a = i * 6.28319f / ROUND_, b = (i + 1) * 6.28319f / ROUND_, o = r + 0.014f;
    add_cell(s, ring_, PLASTIC, bar_hull((float[4][2]){{at.y + cosf(a) * r, at.z + sinf(a) * r}, {at.y + cosf(a) * o, at.z + sinf(a) * o}, {at.y + cosf(b) * o, at.z + sinf(b) * o}, {at.y + cosf(b) * r, at.z + sinf(b) * r}}, 4, 0, at.x - 0.016f, at.x + 0.014f));
  }
}
static void glass_board(vec at, float hz, float hy) {
  const int s = begin_solid(1), t = begin_thing(26, 0, 0.80f, 0.82f, 0.80f, 1), steel = begin_thing(14, 0, 0.45f, 0.45f, 0.46f, 1);
  things[t].paint_at = at, things[t].paint_half = at3(1, hy, hz), hung[hung_count++] = s;
  for (int i = 0; i < 4; i++) {
    const vec pin = at3(at.x + 0.004f, at.y + (i & 1 ? 1 : -1) * (hy - 0.05f), at.z + (i & 2 ? 1 : -1) * (hz - 0.05f)); hold(t, pin, at3(0.003f, 0.012f, 0.012f));
    plain_box(14, METAL, 0, at3(at.x - 0.010f, pin.y, pin.z), at3(0.005f, 0.012f, 0.012f), 0.45f, 0.45f, 0.46f, 1);
  }
  (void)steel, add_cell(s, t, GLASS, box_hull(at, at3(0.004f, hy, hz)));
}
/* Paper in cartons on steel shelves: ten years of it. */
static void carton(vec at, vec half, float shade) {
  const int s = begin_solid(0), t = begin_thing(12, 1, 0.42f * shade, 0.28f * shade, 0.15f * shade, 0.1f), label = begin_thing(22, 1, 0.80f, 0.79f, 0.75f, 0); const float th = 0.004f;
  add_cell(s, t, CARD, box_hull(at3(at.x, at.y + th, at.z), at3(half.x, th, half.z)));
  for (int i = -1; i < 2; i += 2) add_cell(s, t, CARD, box_hull(at3(at.x + i * (half.x - th), at.y + half.y + th, at.z), at3(th, half.y - th, half.z))), add_cell(s, t, CARD, box_hull(at3(at.x, at.y + half.y + th, at.z + i * (half.z - th)), at3(half.x - 2 * th, half.y - th, th)));
  add_cell(s, t, CARD, box_hull(at3(at.x, at.y + 2 * half.y + th, at.z), at3(half.x, th, half.z)));
  for (int i = 0; i < 3; i++) add_cell(s, label, PAPER, box_hull(at3(at.x, at.y + 2 * th + 0.0225f + 0.046f * i, at.z), at3(half.x - 0.03f, 0.0225f, half.z - 0.03f)));
  end_solid(s);
}
static void shelves(vec at, float long_) { /* Along z. */
  const int s = begin_solid(0), steel = begin_thing(6, 1, 0.10f, 0.16f, 0.26f, 0.7f); static const float high_[] = {0.10f, 0.62f, 1.14f, 1.66f}; const float hx = 0.20f, hz = long_ / 2, w = 0.017f;
  things[steel].bends = 0;
  for (int i = 0; i < 4; i++) add_cell(s, steel, METAL, box_hull(at3(at.x + (i & 1 ? 1 : -1) * (hx + w), 0.95f, at.z + (i & 2 ? 1 : -1) * (hz - w)), at3(w, 0.95f, w)));
  for (int i = 0; i < 4; i++) add_cell(s, steel, METAL, box_hull(at3(at.x, high_[i], at.z), at3(hx, 0.011f, hz)));
  end_solid(s);
  for (int i = 0; i < 4; i++) { const int many = 3; for (int k = 0; k < many; k++) if (any() < 0.85f) carton(at3(at.x - 0.01f, high_[i] + 0.0115f, at.z + (k - 1) * (long_ - 0.06f) / many), at3(0.165f, 0.13f + 0.05f * any(), (long_ / many - 0.07f) / 2), 0.75f + 0.5f * any()); }
}
static void basket(vec at) {
  const int s = begin_solid(0); static const float grey[] = {0.10f, 0.10f, 0.11f}; vessel(s, 6, METAL, at, 0.135f, 0.130f, 0.80f, 0.31f, 16, grey, 0.7f), end_solid(s);
  for (int i = 0; i < 5; i++) { /* What was not good enough. */
    const int p = begin_solid(0), t = begin_thing(22, 1, 0.80f, 0.79f, 0.75f, 0); const vec c = i == 4 ? at3(at.x + 0.27f, 0.0005f, at.z + 0.16f) : at3(at.x + (i & 1 ? 0.045f : -0.045f), at.y + 0.016f + 0.062f * (i / 2), at.z + (i & 1 ? 0.03f : -0.03f)); float loop[7][2];
    for (int k = 0; k < 7; k++) { const float r = 0.026f + 0.010f * any(), a = k * 6.28319f / 7; loop[k][0] = c.z + cosf(a) * r, loop[k][1] = c.x + sinf(a) * r; }
    add_cell(p, t, CLOTH, bar_hull(loop, 7, 1, c.y, c.y + 0.055f)), end_solid(p);
  }
}
/* It says that tray 2 is empty. */
static void copier(vec at) {
  const int s = begin_solid(0), white = begin_thing(4, 1, 0.60f, 0.60f, 0.57f, 0.5f), dark = begin_thing(4, 1, 0.05f, 0.05f, 0.055f, 0.8f), lamp = begin_thing(17, 1, 0.9f, 0.35f, 0.05f, 2.5f), bed = begin_thing(7, 1, 1, 1, 1, 1);
#define PIECE(T, M, X, Y, Z, HX, HY, HZ) add_cell(s, T, M, box_hull(add(at, at3(X, Y, Z)), at3(HX, HY, HZ)))
  for (int i = 0; i < 3; i++) { PIECE(white, PLASTIC, 0, 0.14f + 0.20f * i, 0, 0.30f, 0.097f, 0.29f); PIECE(dark, PLASTIC, 0, 0.19f + 0.20f * i, 0.296f, 0.09f, 0.010f, 0.006f); }
  PIECE(dark, PLASTIC, 0, 0.0215f, 0, 0.27f, 0.0215f, 0.26f); PIECE(dark, PLASTIC, 0, 0.6385f, 0, 0.28f, 0.0015f, 0.27f);
  PIECE(white, PLASTIC, 0, 0.80f, -0.02f, 0.31f, 0.06f, 0.28f); PIECE(white, PLASTIC, 0, 0.69f, -0.16f, 0.30f, 0.05f, 0.13f); PIECE(white, PLASTIC, -0.27f, 0.69f, 0.10f, 0.03f, 0.05f, 0.13f); PIECE(white, PLASTIC, 0.27f, 0.69f, 0.10f, 0.03f, 0.05f, 0.13f);
  PIECE(bed, GLASS, 0, 0.862f, -0.03f, 0.25f, 0.002f, 0.20f); PIECE(white, PLASTIC, 0, 0.89f, -0.05f, 0.30f, 0.025f, 0.24f);
  PIECE(dark, PLASTIC, 0.16f, 0.875f, 0.225f, 0.13f, 0.015f, 0.032f); PIECE(lamp, PLASTIC, 0.25f, 0.892f, 0.225f, 0.008f, 0.002f, 0.008f);
#undef PIECE
  end_solid(s);
}
