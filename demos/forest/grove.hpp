// What a repository's history is as a felled forest: each file a trunk, each line it ever had a ray, each change a ring. Read from
// the files of demos/forest/weave.py: files, text, rows, lives, commits.
#pragma once
#include <cmath>
#include "card.hpp"
#include <array>
#include <ctime>
namespace wood {
constexpr uint32_t NEVER = 0xffffffff; constexpr float PI = 3.14159265f;
struct Commit { long long when; std::string who, what; };
struct Event { int commit; float before, after; }; // how much of all that was ever written in the file was there then
struct File { std::string name; int from, count, born, gone, group; std::vector<Event> events; float x, y, r, h; uint32_t cells; };
struct Grove { std::string name; std::vector<int> files; float x, y, r; };
struct Trunk { float x, y, r, h; uint32_t first, count, cells, rings; float now, dead, seed, kind; }; // as the shaders have it

// The colours of wood by the day a line was written: from old heartwood to a green shoot.
inline V3 hue(float t) {
  static const V3 woods[] = {{0.115f, 0.060f, 0.075f}, {0.27f, 0.075f, 0.075f}, {0.47f, 0.135f, 0.050f}, {0.66f, 0.27f, 0.055f}, {0.80f, 0.45f, 0.11f}, {0.86f, 0.63f, 0.30f}, {0.83f, 0.76f, 0.50f}, {0.52f, 0.66f, 0.24f}};
  t = std::clamp(t, 0.0f, 0.9999f) * 7; const int i = (int)t; return woods[i] + (woods[i + 1] - woods[i]) * (t - (float)i);
}

// Circles laid one by one round those before, each as near the middle as it can be (d3's front chain).
struct Ball { float x = 0, y = 0, r = 0; Ball *next = nullptr, *back = nullptr; };
inline void lay(Ball *b, Ball *a, Ball *c) {
  const double dx = b->x - a->x, dy = b->y - a->y, d2 = dx * dx + dy * dy; if (d2 == 0) { c->x = a->x + c->r, c->y = a->y; return; }
  const double a2 = ((double)a->r + c->r) * ((double)a->r + c->r), b2 = ((double)b->r + c->r) * ((double)b->r + c->r); const bool first = a2 > b2; const Ball *o = first ? b : a; const double s = first ? 1 : -1, x = (d2 + (first ? b2 - a2 : a2 - b2)) / (2 * d2), y = sqrt(std::max(0.0, (first ? b2 : a2) / d2 - x * x));
  c->x = (float)(o->x - s * x * dx - y * dy), c->y = (float)(o->y - s * x * dy + y * dx);
}
inline bool meet(const Ball *a, const Ball *b) { const double r = a->r + b->r - 1e-3, x = b->x - a->x, y = b->y - a->y; return r > 0 && r * r > x * x + y * y; }
inline float pack(std::vector<Ball> &c, float wide) {
  const size_t n = c.size(); if (n > 1) c[0].x = -c[1].r, c[1].x = c[0].r;
  if (n > 2) {
    lay(&c[1], &c[0], &c[2]); Ball *a = &c[0], *b = &c[1], *k = &c[2]; a->next = k->back = b, b->next = a->back = k, k->next = b->back = a;
    const auto far = [&](Ball *m) { const Ball *o = m->next; const double all = m->r + o->r, x = (m->x * o->r + o->x * m->r) / all / wide, y = (m->y * o->r + o->y * m->r) / all; return x * x + y * y; };
    for (size_t i = 3; i < n; i++) {
      for (k = &c[i];;) {
        lay(a, b, k); Ball *j = b->next, *q = a->back; double sj = b->r, sq = a->r; bool again = false;
        do { if (sj <= sq) { if (meet(j, k)) { b = j, again = true; break; } sj += j->r, j = j->next; } else { if (meet(q, k)) { a = q, again = true; break; } sq += q->r, q = q->back; } } while (j != q->next);
        if (!again) break; a->next = b, b->back = a;
      }
      k->back = a, k->next = b, a->next = b->back = k, b = k; double best = far(a); for (Ball *m = b->next; m != b; m = m->next) if (const double d = far(m); d < best) a = m, best = d; b = a->next;
    }
  }
  float r = 0; for (auto &o : c) r = std::max(r, sqrtf(o.x * o.x + o.y * o.y) + o.r); return r;
}

// When each part of the start was done, by the clock on the wall, for the page's log.
struct Laps { std::string said; void lap(const char *what) { timespec t; clock_gettime(CLOCK_REALTIME, &t); said += std::string(what) + " " + std::to_string((long long)t.tv_sec * 1000 + t.tv_nsec / 1000000) + "\n"; } };
struct History {
  Laps laps;
  static constexpr int BINS = 48, EACH = 8, RINGS = 256; static constexpr float CELL = 12; // a cell of the forest seen from afar: EACH lines, BINS steps from the pith to the bark
  std::string text; std::vector<uint32_t> rows, lives, lines, cells, grid; std::vector<Commit> commits; std::vector<File> files; std::vector<Grove> groves; std::vector<Trunk> trunks; std::vector<std::array<int, 2>> alive; // lines and files after each commit
  float x0 = 0, y0 = 0; int nx = 0, ny = 0; float halfX = 1, halfY = 1; uint32_t ringsAt = 0, glyphsAt = 0;
  static std::vector<uint32_t> words(const std::string &path) { const std::string s = readFile(path); std::vector<uint32_t> w(s.size() / 4); memcpy(w.data(), s.data(), w.size() * 4); return w; }
  int total() const { return (int)commits.size(); }
  uint32_t born(int row) const { return lives[(size_t)row * 2]; }
  uint32_t gone(int row) const { return lives[(size_t)row * 2 + 1]; }
  std::string line(int row) const { std::string s = text.data() + (size_t)(rows[row] & 0xfffffff) * 4; for (char &c : s) c &= 127; return s; }
  // How far out from the pith the bark was after commit T: by the days and by what was written, so a ring is as thick as the change that made it.
  float out(const File &f, float t, float written) const { const float end = (float)std::min(f.gone, total()); return sqrtf(std::clamp(0.30f * std::clamp((t - (float)f.born) / std::max(end - (float)f.born, 1.0f), 0.0f, 1.0f) + 0.70f * written, 0.0f, 1.0f)); }
  float now(const File &f, float t) const { if (t <= (float)f.born) return 0; float written = 0; for (auto &e : f.events) { if ((float)e.commit >= t) break; const float k = std::clamp((t - (float)e.commit) / 24, 0.0f, 1.0f); written = e.before + (e.after - e.before) * k * k * (3 - 2 * k); if (t >= (float)total() - 0.01f) written = e.after; } return out(f, t, written); }

  void times(const std::string &all) {
    for (size_t at = 0; at < all.size();) { const size_t end = std::min(all.find('\n', at), all.size()), a = all.find(' ', at), b = all.find(' ', a + 1); commits.push_back({atoll(all.c_str() + at), all.substr(a + 1, b - a - 1), all.substr(b + 1, end - b - 1)}), at = end + 1; }
  }
  // Where everything will stand, from how many lines each file ever had: the clearing is there before the history is read.
  bool plan(const std::string &folder) {
    times(readFile(folder + "/commits")); const std::string all = readFile(folder + "/files"); int row = 0;
    for (size_t at = 0; at < all.size();) { const size_t end = std::min(all.find('\n', at), all.size()), a = all.find(' ', at); const int count = atoi(all.c_str() + at); files.push_back({all.substr(a + 1, end - a - 1), row + 2, count, 0, total() + 1, 0, {}, 0, 0, 0, 0, 0}), row += count + 2, at = end + 1; }
    if (commits.empty() || files.empty()) return false; alive.assign(total(), {0, 0}), lines.assign(3, 0), text.assign(4, 0); stand(), root(), ground(); return true;
  }
  bool read(const std::string &folder) {
    laps.lap("reading"), text = readFile(folder + "/text"), laps.lap("text"), rows = words(folder + "/rows"), lives = words(folder + "/lives"); std::string all = readFile(folder + "/commits"); if (text.empty() || rows.size() < 2 || lives.size() < (rows.size() - 1) * 2 || all.empty()) return false;
    times(all); const int n = (int)rows.size() - 1; for (int i = 0; i < n; i++) if (rows[i] >> 31) { if (!files.empty()) files.back().count = i - 1 - files.back().from; files.push_back({line(i), i + 1, 0, (int)born(i), (int)std::min(gone(i), (uint32_t)total() + 1), 0, {}, 0, 0, 0, 0, 0}); } files.back().count = n - files.back().from;
    std::vector<std::array<int, 2>> change((size_t)total() + 2); for (auto &f : files) { change[f.born][1]++, change[std::min(f.gone, total() + 1)][1]--; for (int i = f.from; i < f.from + f.count; i++) { change[born(i)][0]++; if (gone(i) != NEVER) change[gone(i)][0]--; } }
    alive.resize(total()); for (int i = 0, a = 0, b = 0; i < total(); i++) a += change[i][0], b += change[i][1], alive[i] = {a, b};
    laps.lap("files"), stand(), root(), laps.lap("laid out"), rays(), laps.lap("lines"), blur(), ground(), laps.lap("cells"); return true;
  }
  void stand() { // where each trunk is: a grove for each folder, the groves together
    std::map<std::string, int> known; for (int i = 0; i < (int)files.size(); i++) { File &f = files[i]; const std::string &n = f.name; size_t cut = n.find('/'); if (cut != std::string::npos && (n.rfind("demos/", 0) == 0 || n.rfind("src/", 0) == 0)) if (const size_t next = n.find('/', cut + 1); next != std::string::npos) cut = next; const std::string top = cut == std::string::npos ? "beside them" : n.substr(0, cut); auto [at, fresh] = known.try_emplace(top, (int)groves.size()); if (fresh) groves.push_back({top, {}, 0, 0, 0}); groves[at->second].files.push_back(i); f.r = sqrtf((float)f.count + 6); }
    // Equals by their place or name: each C++ library sorts them in an order of its own, and the page's film is made natively.
    for (auto &g : groves) { std::sort(g.files.begin(), g.files.end(), [&](int a, int b) { return files[a].r != files[b].r ? files[a].r > files[b].r : a < b; }); std::vector<Ball> balls; for (int i : g.files) { Ball b; b.r = files[i].r * 1.12f + 1.6f, balls.push_back(b); } g.r = pack(balls, 1) + 7; for (size_t i = 0; i < balls.size(); i++) files[g.files[i]].x = balls[i].x, files[g.files[i]].y = balls[i].y; }
    std::sort(groves.begin(), groves.end(), [](const Grove &a, const Grove &b) { return a.r != b.r ? a.r > b.r : a.name < b.name; }); std::vector<Ball> balls; for (auto &g : groves) { Ball b; b.r = g.r + 3, balls.push_back(b); } pack(balls, 1.9f);
    float l = 1e9f, r = -1e9f, t = 1e9f, b = -1e9f; for (auto &o : balls) l = std::min(l, o.x - o.r), r = std::max(r, o.x + o.r), t = std::min(t, o.y - o.r), b = std::max(b, o.y + o.r);
    for (size_t g = 0; g < groves.size(); g++) { groves[g].x = balls[g].x - (l + r) / 2, groves[g].y = balls[g].y - (t + b) / 2; for (int i : groves[g].files) files[i].x += groves[g].x, files[i].y += groves[g].y, files[i].group = (int)g; } halfX = (r - l) / 2, halfY = (b - t) / 2;
  }
  void rays() { // each line: from where to where it goes out, its colour and its letters
    lines.assign((rows.size() - 1) * 3, 0); std::vector<uint32_t> tint((size_t)total()); for (int c = 0; c < total(); c++) { const V3 h = hue((float)c / (float)total()); tint[c] = (uint32_t)(sqrtf(h.x) * 31 + 0.5f) | (uint32_t)(sqrtf(h.y) * 63 + 0.5f) << 5 | (uint32_t)(sqrtf(h.z) * 31 + 0.5f) << 11; }
    for (auto &f : files) {
      std::map<int, int> count; for (int i = f.from; i < f.from + f.count; i++) { count[(int)born(i)]++; if (gone(i) != NEVER) count.try_emplace((int)gone(i), 0); } float sum = 0; std::map<int, float> begins; for (auto &[c, n] : count) { const float next = sum + (float)n / (float)f.count; f.events.push_back({c, sum, next}), begins[c] = c == f.born ? 0 : out(f, (float)c, sum), sum = next; }
      for (int i = f.from; i < f.from + f.count; i++) { const uint32_t a = (uint32_t)(begins[(int)born(i)] * 65534), b = gone(i) == NEVER ? 65535 : (uint32_t)(begins[(int)gone(i)] * 65534), where = rows[i] & 0xfffffff; size_t long_ = strnlen(text.data() + (size_t)where * 4, 100); lines[(size_t)i * 3] = a | b << 16, lines[(size_t)i * 3 + 1] = where | (uint32_t)long_ << 24, lines[(size_t)i * 3 + 2] = tint[born(i)] | ((uint32_t)i * 2654435761u >> 16) << 16; }
    }
  }
  void root() { // the trunks as the card has them, and where the cells of each begin
    trunks.clear(); uint32_t at = 0; for (auto &f : files) {
      f.cells = at; for (int n = (f.count + EACH - 1) / EACH;; n = (n + 1) / 2) { at += (uint32_t)(n * BINS); if (n <= 4) break; } f.h = 4.0f + 0.42f * f.r; trunks.push_back({f.x, f.y, f.r, f.h, (uint32_t)f.from, (uint32_t)f.count, f.cells, (uint32_t)(trunks.size() * RINGS / 4), 0, 0, (float)(trunks.size() * 37 % 1000) / 1000, kind(f.name)});
    }
    cells.assign(at + files.size() * RINGS / 4, 0), ringsAt = at; for (auto &g : groves) trunks.push_back({g.x, g.y, g.r, 0, 0, 0, 0, 0, 0, 0, 0, 0});
  }
  static float kind(const std::string &n) { const auto ends = [&](const char *s) { return n.size() > strlen(s) && n.compare(n.size() - strlen(s), strlen(s), s) == 0; }; return ends(".md") ? 1 : ends(".c") || ends(".h") || ends(".cpp") || ends(".hpp") || ends(".cc") ? 0 : ends(".js") || ends(".mjs") || ends(".ts") ? 2 : 3; } // birch, oak, pine, beech
  void blur() { // the same from afar: some lines together
    constexpr int part = 64; together((int)files.size() / part + 1, [&](int job) { std::vector<std::array<float, 4>> sum; for (int n = job * part; n < std::min((job + 1) * part, (int)files.size()); n++) { const File &f = files[n]; int have = (f.count + EACH - 1) / EACH; sum.assign((size_t)have * BINS, {});
      for (int i = 0; i < f.count; i++) { const uint32_t w = lines[(size_t)(f.from + i) * 3], c = lines[(size_t)(f.from + i) * 3 + 2]; const float a = (float)(w & 65535) / 65535 * BINS, b = (float)(w >> 16) / 65535 * BINS, r = (float)(c & 31) / 31, g = (float)(c >> 5 & 63) / 63, u = (float)(c >> 11 & 31) / 31; for (int k = (int)a; k < BINS && (float)k < b; k++) { const float much = std::min(b, (float)(k + 1)) - std::max(a, (float)k); if (much <= 0) continue; auto &s = sum[(size_t)(i / EACH * BINS + k)]; s[0] += r * r * much, s[1] += g * g * much, s[2] += u * u * much, s[3] += much; } }
      uint32_t at = f.cells; float each = EACH; for (;;) { for (int c = 0; c < have; c++) for (int k = 0; k < BINS; k++) { const auto &s = sum[(size_t)(c * BINS + k)]; const float full = std::min(each, (float)f.count - (float)c * each), m = std::max(s[3], 1e-6f); const auto byte = [](float v) { return (uint32_t)(std::clamp(v, 0.0f, 1.0f) * 255 + 0.5f); }; cells[at + (size_t)(c * BINS + k)] = byte(sqrtf(s[0] / m)) | byte(sqrtf(s[1] / m)) << 8 | byte(sqrtf(s[2] / m)) << 16 | byte(s[3] / full) << 24; }
        at += (uint32_t)(have * BINS); if (have <= 4) break; const int next = (have + 1) / 2; for (int c = 0; c < next; c++) for (int k = 0; k < BINS; k++) for (int v = 0; v < 4; v++) sum[(size_t)(c * BINS + k)][v] = sum[(size_t)(2 * c * BINS + k)][v] + (2 * c + 1 < have ? sum[(size_t)((2 * c + 1) * BINS + k)][v] : 0); have = next, each *= 2; }
      unsigned char *ring = (unsigned char *)&cells[ringsAt + (size_t)n * RINGS / 4]; const float dark = 230 / (1 + (float)f.events.size() / 110); for (auto &e : f.events) if (e.commit != f.born) { const int k = std::clamp((int)(out(f, (float)e.commit, e.before) * RINGS), 0, RINGS - 1); ring[k] = (unsigned char)std::min(255.0f, (float)ring[k] + dark), ring[std::min(k + 1, RINGS - 1)] = (unsigned char)std::min(255.0f, (float)ring[std::min(k + 1, RINGS - 1)] + dark * 0.4f); }
    } });
  }
  void ground() { // which trunks a piece of the ground may meet: where its list begins and how long it is, its grove, then the lists
    x0 = -halfX - 40, y0 = -halfY - 40, nx = (int)((halfX + 40) * 2 / CELL) + 1, ny = (int)((halfY + 40) * 2 / CELL) + 1; std::vector<std::vector<uint32_t>> on((size_t)nx * ny);
    for (uint32_t i = 0; i < files.size(); i++) { const File &f = files[i]; const float r = f.r * 1.12f + 1.5f; for (int y = std::max(0, (int)((f.y - r - y0) / CELL)); y <= std::min(ny - 1, (int)((f.y + r - y0) / CELL)); y++) for (int x = std::max(0, (int)((f.x - r - x0) / CELL)); x <= std::min(nx - 1, (int)((f.x + r - x0) / CELL)); x++) { const float dx = std::max(fabsf(f.x - x0 - ((float)x + 0.5f) * CELL) - CELL / 2, 0.0f), dy = std::max(fabsf(f.y - y0 - ((float)y + 0.5f) * CELL) - CELL / 2, 0.0f); if (dx * dx + dy * dy < r * r) on[(size_t)y * nx + x].push_back(i); } }
    grid.assign((size_t)nx * ny * 2, 0); for (int y = 0; y < ny; y++) for (int x = 0; x < nx; x++) { const size_t c = (size_t)y * nx + x; grid[c * 2] = (uint32_t)grid.size() | (uint32_t)std::min<size_t>(on[c].size(), 255) << 24; grid.insert(grid.end(), on[c].begin(), on[c].end()); float best = 1e9f; for (uint32_t g = 0; g < groves.size(); g++) { const float dx = x0 + ((float)x + 0.5f) * CELL - groves[g].x, dy = y0 + ((float)y + 0.5f) * CELL - groves[g].y, d = sqrtf(dx * dx + dy * dy) - groves[g].r; if (d < best) best = d, grid[c * 2 + 1] = (uint32_t)files.size() + g; } }
  }
};
} // namespace wood
