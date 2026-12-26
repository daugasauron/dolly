/* Rounded things given by how far a place is from them: their skin as triangles, for hands and sleeves. */
#pragma once
typedef float (*distance_to)(vec);
static float melt(float a, float b, float k) { const float h = fmaxf(k - fabsf(a - b), 0) / k; return fminf(a, b) - h * h * k / 4; }
static float stick(vec p, vec a, vec b, float ra, float rb) {
  const vec pa = sub(p, a), ba = sub(b, a); const float t = fminf(1, fmaxf(0, dot(pa, ba) / dot(ba, ba)));
  return length_of(sub(pa, scale(ba, t))) - (ra + (rb - ra) * t);
}
/* A right hand that holds a bar about the y axis; knuckles look along -z. */
static float hand_shape(vec p) {
  float d = stick(p, (vec){0.041f, 0.026f, -0.006f}, (vec){0.040f, -0.030f, 0.002f}, 0.0145f, 0.0140f);
  d = melt(d, stick(p, (vec){0.050f, 0.020f, 0.020f}, (vec){0.048f, -0.026f, 0.024f}, 0.0155f, 0.0145f), 0.022f);
  d = melt(d, stick(p, (vec){0.047f, 0.000f, 0.026f}, (vec){0.060f, -0.012f, 0.070f}, 0.0215f, 0.0225f), 0.026f); /* The wrist. */
  for (int i = 0; i < 4; i++) {
    const float y = 0.034f - 0.0215f * i, r = i == 3 ? 0.0093f : 0.0108f, c = 0.0272f; float finger = 1;
    vec was = {0.044f, y - 0.001f, -0.012f};
    static const float at[] = {-0.62f, -1.75f, -2.75f, -3.65f};
    for (int k = 0; k < 4; k++) { const vec now_ = {cosf(at[k]) * c * (k == 0 ? 1.28f : 1), y - 0.0012f * k, sinf(at[k]) * c * (k == 0 ? 1.25f : 1)}; finger = melt(finger, stick(p, was, now_, r * (1 - 0.05f * k), r * (0.98f - 0.05f * k)), 0.004f), was = now_; }
    d = melt(d, finger, i ? 0.0042f : 0.005f);
  }
  float thumb = stick(p, (vec){0.050f, 0.018f, 0.018f}, (vec){0.022f, 0.044f, 0.026f}, 0.0135f, 0.0112f);
  thumb = melt(thumb, stick(p, (vec){0.022f, 0.044f, 0.026f}, (vec){-0.012f, 0.047f, 0.019f}, 0.0108f, 0.0098f), 0.004f);
  thumb = melt(thumb, stick(p, (vec){-0.012f, 0.047f, 0.019f}, (vec){-0.027f, 0.044f, -0.002f}, 0.0098f, 0.0085f), 0.004f);
  return melt(d, thumb, 0.012f);
}
/* From the wrist at 0 up along y to the elbow, with a cuff. */
static float sleeve_shape(vec p) {
  /* Folds go askew round it, more of them where the arm bends. */
  const float turn = atan2f(p.x, p.z), folds = fminf(1, fmaxf(0, p.y * 6)), wave = 0.0016f * folds * sinf(p.y * 60 + 1.7f * sinf(turn + p.y * 9) + 1.1f * sinf(2 * turn - p.y * 23)) + 0.0014f * folds * sinf(p.y * 23 - 2 * turn);
  const float arm = stick(p, (vec){0, 0.035f, 0}, (vec){0, 0.86f, 0}, 0.037f, 0.074f) + wave; /* Up to the shoulder, or its end would be seen. */
  const float cuff = stick(p, (vec){0, 0.022f, 0}, (vec){0, 0.050f, 0}, 0.0385f, 0.0392f);
  return melt(arm, cuff, 0.004f);
}
static void skin(distance_to f, vec low, vec top, float each, int mirrored, void (*corner_)(vec at, vec normal)) {
  const int nx = (int)((top.x - low.x) / each) + 2, ny = (int)((top.y - low.y) / each) + 2, nz = (int)((top.z - low.z) / each) + 2;
  float *d = malloc(sizeof(float) * nx * ny * nz); vec *at = malloc(sizeof(vec) * nx * ny * nz);
#define AT(X, Y, Z) (((Y) * nz + (Z)) * nx + (X))
  for (int y = 0; y < ny; y++) for (int z = 0; z < nz; z++) for (int x = 0; x < nx; x++) d[AT(x, y, z)] = f((vec){low.x + x * each, low.y + y * each, low.z + z * each});
  for (int y = 0; y + 1 < ny; y++) for (int z = 0; z + 1 < nz; z++) for (int x = 0; x + 1 < nx; x++) {
    vec sum = {0}; int n = 0;
    for (int a = 0; a < 8; a++) for (int b = 1; b < 8; b <<= 1) if (!(a & b)) {
      const float p = d[AT(x + (a & 1), y + (a >> 1 & 1), z + (a >> 2))], q = d[AT(x + ((a | b) & 1), y + ((a | b) >> 1 & 1), z + ((a | b) >> 2))];
      if ((p < 0) == (q < 0)) continue;
      const float t = p / (p - q);
      sum = add(sum, (vec){(a & 1) + (b == 1) * t, (a >> 1 & 1) + (b == 2) * t, (a >> 2) + (b == 4) * t}), n++;
    }
    if (n) at[AT(x, y, z)] = (vec){low.x + (x + sum.x / n) * each, low.y + (y + sum.y / n) * each, low.z + (z + sum.z / n) * each};
  }
  for (int y = 1; y + 1 < ny; y++) for (int z = 1; z + 1 < nz; z++) for (int x = 1; x + 1 < nx; x++) for (int a = 0; a < 3; a++) {
    const float p = d[AT(x, y, z)], q = d[AT(x + (a == 0), y + (a == 1), z + (a == 2))];
    if ((p < 0) == (q < 0)) continue;
    int four[4];
    for (int k = 0; k < 4; k++) { const int u = k == 1 || k == 2, w = k >= 2; four[k] = a == 0 ? AT(x, y - 1 + u, z - 1 + w) : a == 1 ? AT(x - 1 + w, y, z - 1 + u) : AT(x - 1 + u, y - 1 + w, z); }
    const int flip = (p < 0) == !!mirrored;
    static const int order[2][6] = {{0, 1, 2, 0, 2, 3}, {0, 2, 1, 0, 3, 2}};
    for (int k = 0; k < 6; k++) {
      vec c = at[four[order[flip][k]]]; const float e = each * 0.7f;
      vec n = unit((vec){f((vec){c.x + e, c.y, c.z}) - f((vec){c.x - e, c.y, c.z}), f((vec){c.x, c.y + e, c.z}) - f((vec){c.x, c.y - e, c.z}), f((vec){c.x, c.y, c.z + e}) - f((vec){c.x, c.y, c.z - e})});
      if (mirrored) c.x = -c.x, n.x = -n.x;
      corner_(c, n);
    }
  }
  free(d), free(at);
}
