/* The tools in a row, each as it is seen from its broad side: drawn from the thing's own triangles, kept as a letter is. */
static int pictured_at[TOOLS], picture_size;
static float side_of(vec p, int k) { return k == 0 ? p.x : k == 1 ? p.y : p.z; }
static void picture_tools(int size) {
  enum { FINE = 3 }; /* Samples to a pixel, along each side. */
  const int wide = size * FINE; float *depth = malloc(wide * wide * sizeof *depth), *bright = malloc(wide * wide * sizeof *bright);
  picture_size = size;
  for (int t = 0; t < TOOLS; t++) {
    float low[3] = {9, 9, 9}, top[3] = {-9, -9, -9};
#define EACH_CORNER(P) for (int n = 0; n < corners_used; n++) if (cells[corners[n].cell].body == tools[t].item) { const vec P = corners[n].at;
    EACH_CORNER(p) for (int a = 0; a < 3; a++) low[a] = fminf(low[a], side_of(p, a)), top[a] = fmaxf(top[a], side_of(p, a)); }
    int away = 0; for (int a = 1; a < 3; a++) if (top[a] - low[a] < 0.95f * (top[away] - low[away])) away = a;
    const int across = away == 2 ? 0 : 2, up = away == 1 ? 0 : 1;
    const float lean = (top[across] - low[across] < 0.62f * (top[up] - low[up]) ? 0.72f : 0) + (t == EXTINGUISHER || t == BELL ? 3.14159f : 0), c = cosf(lean), z = sinf(lean); /* What is long lies aslant; two are held upside down. */
    float from[2] = {9, 9}, to[2] = {-9, -9};
#define TURNED(P) {side_of(P, across) * c + side_of(P, up) * z, side_of(P, up) * c - side_of(P, across) * z}
    EACH_CORNER(p) const float q[2] = TURNED(p); for (int j = 0; j < 2; j++) from[j] = fminf(from[j], q[j]), to[j] = fmaxf(to[j], q[j]); }
    const float each = fmaxf(to[0] - from[0], to[1] - from[1]) / (wide - 2 * FINE), midst[2] = {(from[0] + to[0]) / 2, (from[1] + to[1]) / 2};
    for (int i = 0; i < wide * wide; i++) depth[i] = -99, bright[i] = 0;
    for (int n = 0; n + 2 < corners_used; n += 3) {
      const cell_ *own = &cells[corners[n].cell]; if (own->body != tools[t].item) continue;
      const float *paint = things[own->thing].colour, pale = sqrtf(0.3f * paint[0] + 0.6f * paint[1] + 0.1f * paint[2]);
      float x[3], y[3], d[3], light[3];
      for (int k = 0; k < 3; k++) {
        const corner *o = &corners[n + k]; const float q[2] = TURNED(o->at);
        const vec m = {(int8_t)(o->normal & 255) / 127.f, (int8_t)(o->normal >> 8 & 255) / 127.f, (int8_t)(o->normal >> 16 & 255) / 127.f};
        x[k] = (q[0] - midst[0]) / each + wide / 2.f, y[k] = wide / 2.f - (q[1] - midst[1]) / each, d[k] = side_of(o->at, away);
        light[k] = fminf(1, fmaxf(0.20f, (0.45f + 0.35f * side_of(m, away) + 0.45f * (side_of(m, up) * c - side_of(m, across) * z)) * (0.65f + 0.75f * pale)));
      }
      const float area = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0]); if (fabsf(area) < 1e-6f) continue;
      for (int v = (int)fmaxf(0, fminf(y[0], fminf(y[1], y[2]))); v < wide && v <= fmaxf(y[0], fmaxf(y[1], y[2])); v++) for (int u = (int)fmaxf(0, fminf(x[0], fminf(x[1], x[2]))); u < wide && u <= fmaxf(x[0], fmaxf(x[1], x[2])); u++) {
        const float b = ((u + 0.5f - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (v + 0.5f - y[0])) / area, g = ((x[1] - x[0]) * (v + 0.5f - y[0]) - (u + 0.5f - x[0]) * (y[1] - y[0])) / area, a = 1 - b - g;
        if (a < 0 || b < 0 || g < 0 || a * d[0] + b * d[1] + g * d[2] <= depth[v * wide + u]) continue;
        depth[v * wide + u] = a * d[0] + b * d[1] + g * d[2], bright[v * wide + u] = a * light[0] + b * light[1] + g * light[2];
      }
    }
    if (ink_used + size * size > INK) die("pictures");
    pictured_at[t] = ink_used + 1;
    for (int y = 0; y < size; y++) for (int x = 0; x < size; x++) {
      float sum = 0; for (int k = 0; k < FINE * FINE; k++) sum += bright[(y * FINE + k / FINE) * wide + x * FINE + k % FINE];
      ink[ink_used++] = (uint8_t)(255 * sum / (FINE * FINE));
    }
  }
  free(depth), free(bright);
}
/* Seven places in a row; the one that is held is framed. Tells which was pressed at X, Y, or -1. */
static int show_tools(const writing *w, float middle, float y, float slot, float apart, int numbers, int pressed, float at_x, float at_y) {
  static const float quiet[] = {0.72f, 0.63f, 0.40f}; int found = -1; const float edge = fmaxf(2, roundf(slot * 0.035f)), in = roundf((slot - picture_size) / 2);
  float x = roundf(middle - (TOOLS * slot + (TOOLS - 1) * apart) / 2);
  for (int t = 0; t < TOOLS; t++, x += slot + apart) {
    const button b = {"", x, y, slot, slot};
    if (t == held_tool) slab(x, y, slot, slot, PALE, 0), slab(x + edge, y + edge, slot - 2 * edge, slot - 2 * edge, DARK, 0); else slab(x, y, slot, slot, DARK, 0);
    slab(x + in, y + in, picture_size, picture_size, t == held_tool ? PALE : quiet, pictured_at[t]);
    if (numbers) write_words(w, (char[]){(char)('1' + t), 0}, x + edge * 2 + w->advance * 0.7f, y + slot - w->size - edge);
    if (pressed && inside(&b, at_x, at_y)) found = t;
  }
  return found;
}
