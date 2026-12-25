// A drawing cut from the photograph of its paper. Light falls off slowly, also into a phone's shadow; a stroke is a sudden
// change. So the paper is what one can walk over without crossing a sudden change, and the drawing is all it encloses.
#pragma once
#include <algorithm>
#include <cmath>
#include <vector>
#include <cstdio>
#include <cstdlib>

struct Photo { int width = 0, height = 0; std::vector<unsigned char> rgba; };
struct Mark { char what = 'l'; std::vector<std::pair<double, double>> through; unsigned colour = 0x33302e; }; // what a finger adds, in parts of the longer side: a line, a cut, or a tap that fills what lines nearly close
struct Cut { int width = 0, height = 0; std::vector<unsigned char> inside, stroke; double share = 0; }; // of a smaller picture: SIDE along its longer side

namespace cutting {
constexpr int SIDE = 640;
constexpr double RIM = 0.007; // of the longer side: 2 mm on A4
using Plane = std::vector<float>;
inline Plane blurred(const Plane &from, int w, int h, int r) { // a box, twice
  Plane now = from, next(from.size());
  for (int pass = 0; pass < 4; pass++) {
    const bool across = pass % 2 == 0; const int lines = across ? h : w, along = across ? w : h, step = across ? 1 : w, skip = across ? w : 1;
    for (int l = 0; l < lines; l++) { double sum = 0; int count = 0; auto at = [&](int i) { return (size_t)(l * skip + i * step); };
      for (int i = 0; i < std::min(r, along); i++) sum += now[at(i)], count++;
      for (int i = 0; i < along; i++) { if (i + r < along) sum += now[at(i + r)], count++; if (i - r - 1 >= 0) sum -= now[at(i - r - 1)], count--; next[at(i)] = (float)(sum / count); } }
    std::swap(now, next);
  }
  return now;
}
// Where a disc of radius r around some set pixel reaches: by the distance to the nearest one, rows then columns.
inline std::vector<unsigned char> grown(const std::vector<unsigned char> &set, int w, int h, double r) {
  const int far = (int)ceil(r); std::vector<int> side(set.size(), 1 << 14); std::vector<unsigned char> out(set.size());
  for (int y = 0; y < h; y++) { int last = -(1 << 14); for (int x = 0; x < w; x++) { if (set[(size_t)(y * w + x)]) last = x; side[(size_t)(y * w + x)] = x - last; } last = 1 << 14; for (int x = w - 1; x >= 0; x--) { if (set[(size_t)(y * w + x)]) last = x; side[(size_t)(y * w + x)] = std::min(side[(size_t)(y * w + x)], last - x); } }
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int v = std::max(0, y - far); v <= std::min(h - 1, y + far); v++) { const double d = side[(size_t)(v * w + x)]; if (d * d + (v - y) * (v - y) <= r * r) { out[(size_t)(y * w + x)] = 1; break; } }
  return out;
}
// The lines printed on the paper, taken out of `change`: straight, evenly spaced, equally pale, from one side of the page to
// the other. A line's paleness is subtracted along it, so a pen that crosses it stays. Paper seen askew keeps its lines.
inline bool unruled(Plane &change, int w, int h, bool upright) {
  const int length = upright ? h : w, count = upright ? w : h; const float most = 0.22f;
  auto profile = [&](double lean) { std::vector<double> sum((size_t)count), n((size_t)count); for (int a = 0; a < length; a += 2) for (int d = 0; d < count; d++) { const int c = (int)lround(d + lean * (a - length / 2)); if (c < 0 || c >= count) continue; sum[(size_t)d] += std::min(most, change[(size_t)(upright ? a * w + c : c * w + a)]), n[(size_t)d]++; } for (int d = 0; d < count; d++) sum[(size_t)d] = n[(size_t)d] > length / 6 ? sum[(size_t)d] / n[(size_t)d] : 0; return sum; };
  double best = 0, lean = 0; for (double l = -0.12; l <= 0.12; l += 0.0015) { double all = 0; for (double v : profile(l)) all += v * v; if (all > best) best = all, lean = l; }
  std::vector<double> lines = profile(lean), sorted = lines; std::sort(sorted.begin(), sorted.end()); const double quiet = sorted[sorted.size() / 4];
  // Evenly spaced? The distance at which the profile is most like itself.
  double mean = 0; for (double v : lines) mean += v / count; double own = 0; for (double v : lines) own += (v - mean) * (v - mean); double like = 0; int apart = 0; bool parted = false; // like itself again, after it was not
  for (int gap = 2; gap < count / 6; gap++) { double all = 0; for (int d = 0; d + gap < count; d++) all += (lines[(size_t)d] - mean) * (lines[(size_t)(d + gap)] - mean); all /= own * (count - gap) / count; if (all < 0.15) parted = true; if (parted && gap > 6 && all > like) like = all, apart = gap; }
  if (getenv("RULED")) fprintf(stderr, "%s lean %.4f like %.2f apart %d highest %.3f quiet %.3f\n", upright ? "down" : "across", lean, like, apart, sorted.back(), quiet);
  if (like < 0.45 || !apart) return false;
  for (int a = 0; a < length; a++) for (int d = 0; d < count; d++) { const int c = (int)lround(d + lean * (a - length / 2)); if (c < 0 || c >= count) continue; double pale = 0; for (int k = -1; k <= 1; k++) if (d + k >= 0 && d + k < count) pale = std::max(pale, lines[(size_t)(d + k)] - quiet); float &at = change[(size_t)(upright ? a * w + c : c * w + a)]; at = std::max(0.0f, at - (float)pale * 1.5f); }
  return true;
}
struct Patch { int area = 0; bool rim = false; double light = 0; };
inline std::vector<int> patches(const std::vector<unsigned char> &open, int w, int h, std::vector<Patch> &found, const Plane *light) {
  std::vector<int> of(open.size(), -1), todo; found.clear();
  for (size_t s = 0; s < open.size(); s++) if (open[s] && of[s] < 0) {
    Patch p; todo = {(int)s}; of[s] = (int)found.size();
    while (!todo.empty()) { const int i = todo.back(), x = i % w, y = i / w; todo.pop_back(); p.area++; if (light) p.light += (*light)[(size_t)i]; if (!x || !y || x == w - 1 || y == h - 1) p.rim = true;
      for (auto [dx, dy] : {std::pair{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) { const int u = x + dx, v = y + dy; if (u < 0 || v < 0 || u >= w || v >= h) continue; const size_t j = (size_t)(v * w + u); if (open[j] && of[j] < 0) of[j] = (int)found.size(), todo.push_back((int)j); } }
    p.light /= p.area; found.push_back(p);
  }
  return of;
}
} // namespace cutting

inline Cut cutOut(const Photo &photo, const std::vector<Mark> &marks = {}) {
  using namespace cutting;
  const double by = std::max(1.0, std::max(photo.width, photo.height) / (double)SIDE); const int w = (int)(photo.width / by), h = (int)(photo.height / by); const size_t n = (size_t)(w * h);
  Plane channel[3]; Plane light(n);
  for (int c = 0; c < 3; c++) channel[c].resize(n);
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
    const int x0 = (int)(x * by), x1 = std::max(x0 + 1, (int)((x + 1) * by)), y0 = (int)(y * by), y1 = std::max(y0 + 1, (int)((y + 1) * by)); double sum[3] = {};
    for (int v = y0; v < y1; v++) for (int u = x0; u < x1; u++) for (int c = 0; c < 3; c++) sum[c] += photo.rgba[(size_t)((v * photo.width + u) * 4 + c)];
    for (int c = 0; c < 3; c++) channel[c][(size_t)(y * w + x)] = (float)log(4 + sum[c] / ((x1 - x0) * (y1 - y0))), light[(size_t)(y * w + x)] += channel[c][(size_t)(y * w + x)] / 3; // in logs, so that a shadow is a sum
  }
  Plane change(n);
  for (auto &plane : channel) { const Plane fine = blurred(plane, w, h, 1), broad = blurred(plane, w, h, 6); for (size_t i = 0; i < n; i++) change[i] = std::max(change[i], broad[i] - fine[i]); }
  // How rough the paper itself is: a stroke is well above it.
  Plane sorted = change; std::nth_element(sorted.begin(), sorted.begin() + (long)(n * 3 / 4), sorted.end()); float rough = std::max(0.030f, sorted[n * 3 / 4] * 3.5f);
  unruled(change, w, h, false), unruled(change, w, h, true);
  std::vector<unsigned char> stroke(n), open(n), body(n); std::vector<Patch> found; std::vector<int> of; int paper = -1;
  const double gap = SIDE * 0.011, wider = SIDE * 0.026;
  std::vector<unsigned char> added(n), taken(n);
  for (auto &m : marks) if (m.what != 'f') for (size_t i = 0; i + 1 < m.through.size(); i++) { const auto [ax, ay] = m.through[i]; const auto [bx, by2] = m.through[i + 1]; const int steps = 2 + (int)(hypot(bx - ax, by2 - ay) * SIDE * 2); for (int k = 0; k <= steps; k++) { const int x = (int)((ax + (bx - ax) * k / steps) * std::max(w, h)), y = (int)((ay + (by2 - ay) * k / steps) * std::max(w, h)); if (x >= 0 && y >= 0 && x < w && y < h) (m.what == 'c' ? taken : added)[(size_t)(y * w + x)] = 1; } }
  added = grown(added, w, h, 1.5), taken = grown(taken, w, h, SIDE * RIM * 0.8);
  auto walk = [&](double reach) { // the paper one can walk over where every stroke is `reach` wider each way, given back that width
    const auto wide = grown(stroke, w, h, reach); for (size_t i = 0; i < n; i++) open[i] = !wide[i] || taken[i]; // through a cut the paper comes in
    of = patches(open, w, h, found, &light), paper = -1;
    for (int i = 0; i < (int)found.size(); i++) if (found[(size_t)i].area > (int)n / 14 && (paper < 0 || found[(size_t)i].light > found[(size_t)paper].light)) paper = i;
  };
  // Lines and squares printed on the paper cut it to pieces: they are paler than the pen, so only darker strokes count until it is whole.
  for (int turn = 0; turn < 14; turn++, rough *= 1.2f) { for (size_t i = 0; i < n; i++) stroke[i] = change[i] > rough || added[i]; walk(gap); if (paper >= 0 && found[(size_t)paper].area > (int)(n * 0.3)) break; }
  Cut cut; cut.width = w, cut.height = h, cut.inside.resize(n);
  if (paper < 0) return cut;
  for (size_t i = 0; i < n; i++) open[i] = of[i] == paper;
  auto outside = grown(open, w, h, gap);
  for (size_t i = 0; i < n; i++) body[i] = !outside[i];
  // An outline that does not close: with wider strokes it does, and what it then encloses is the drawing's too.
  walk(wider);
  if (paper >= 0) { std::vector<unsigned char> held(n); for (size_t i = 0; i < n; i++) held[i] = of[i] >= 0 && of[i] != paper && !found[(size_t)of[i]].rim && found[(size_t)of[i]].area > (int)n / 1200; held = grown(held, w, h, wider); for (size_t i = 0; i < n; i++) body[i] = body[i] || held[i]; }
  // A tap inside: the lines are widened until they close round it, and what they then hold is filled.
  for (auto &m : marks) if (m.what == 'f' && !m.through.empty()) { const int x = std::clamp((int)(m.through[0].first * std::max(w, h)), 0, w - 1), y = std::clamp((int)(m.through[0].second * std::max(w, h)), 0, h - 1);
    for (double reach = gap; reach < SIDE * 0.09; reach *= 1.2) { walk(reach); const int in = of[(size_t)(y * w + x)]; if (in < 0) break; if (in == paper || found[(size_t)in].rim) continue; std::vector<unsigned char> held(n); for (size_t i = 0; i < n; i++) held[i] = of[i] == in; held = grown(held, w, h, reach); for (size_t i = 0; i < n; i++) body[i] = body[i] || held[i]; break; } }
  // Scissors leave a rim of paper, and hold together what almost touches. The largest such piece is the figure; the table reaches the picture's edge.
  body = grown(body, w, h, SIDE * RIM);
  for (size_t i = 0; i < n; i++) if (taken[i]) body[i] = 0;
  of = patches(body, w, h, found, nullptr); int best = -1;
  for (int i = 0; i < (int)found.size(); i++) if (!found[(size_t)i].rim && (best < 0 || found[(size_t)i].area > found[(size_t)best].area)) best = i;
  if (best < 0) return cut;
  for (size_t i = 0; i < n; i++) cut.inside[i] = of[i] == best;
  cut.share = found[(size_t)best].area / (double)n;
  cut.stroke = stroke;
  return cut;
}

// The drawing in even light: every place divided by what the bare paper around it gives, so that the phone's shadow stays behind.
inline Photo evenly(const Photo &photo, const Cut &cut) {
  using namespace cutting;
  const int w = cut.width, h = cut.height; const size_t n = (size_t)(w * h); const double by = std::max(photo.width, photo.height) / (double)std::max(w, h);
  Plane colour[3]; for (auto &c : colour) c.resize(n);
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { const int x0 = (int)(x * by), y0 = (int)(y * by), k = std::max(1, (int)by); double sum[3] = {}; int count = 0;
    for (int v = y0; v < std::min(photo.height, y0 + k); v++) for (int u = x0; u < std::min(photo.width, x0 + k); u++, count++) for (int c = 0; c < 3; c++) sum[c] += photo.rgba[(size_t)((v * photo.width + u) * 4 + c)];
    for (int c = 0; c < 3; c++) colour[c][(size_t)(y * w + x)] = (float)(sum[c] / std::max(1, count)); }
  const auto ink = cut.stroke.empty() ? std::vector<unsigned char>(n) : grown(cut.stroke, w, h, 2.5);
  auto spread = [&](const std::vector<unsigned char> &bare, Plane (&paper)[3]) { // from the bare places into the rest, the nearest first
    std::vector<unsigned char> known(n); for (auto &c : paper) c.assign(n, 230);
    for (int r : {3, 8, 20, 50, 120, 300}) {
      Plane weight(n); for (size_t i = 0; i < n; i++) weight[i] = bare[i]; weight = blurred(weight, w, h, r); Plane sums[3];
      for (int c = 0; c < 3; c++) { Plane part(n); for (size_t i = 0; i < n; i++) part[i] = bare[i] ? colour[c][i] : 0; sums[c] = blurred(part, w, h, r); }
      for (size_t i = 0; i < n; i++) if (!known[i] && weight[i] > 0.12f) { known[i] = 1; for (int c = 0; c < 3; c++) paper[c][i] = sums[c][i] / weight[i]; }
    }
  };
  std::vector<unsigned char> bare(n); for (size_t i = 0; i < n; i++) bare[i] = !cut.inside[i] && !ink[i];
  Plane paper[3]; spread(bare, paper);
  // Inside the outline bare paper is what has the paper's own tint, only darker.
  for (size_t i = 0; i < n; i++) if (cut.inside[i] && !ink[i]) { float low = 9, high = 0; for (int c = 0; c < 3; c++) { const float share = colour[c][i] / std::max(1.0f, paper[c][i]); low = std::min(low, share), high = std::max(high, share); } bare[i] = high < 1.3f && low > 0.35f && high < low * 1.09f; }
  spread(bare, paper);
  Photo even = photo;
  for (int y = 0; y < photo.height; y++) for (int x = 0; x < photo.width; x++) {
    const double fx = std::clamp((x + 0.5) / by - 0.5, 0.0, w - 1.001), fy = std::clamp((y + 0.5) / by - 0.5, 0.0, h - 1.001); const int u = (int)fx, v = (int)fy; const float a = (float)(fx - u), b = (float)(fy - v); const size_t i = (size_t)(v * w + u), right = i + (w > 1), down = i + (h > 1 ? (size_t)w : 0), both = down + (w > 1);
    for (int c = 0; c < 3; c++) { const Plane &p = paper[c]; const float here = (p[i] * (1 - a) + p[right] * a) * (1 - b) + (p[down] * (1 - a) + p[both] * a) * b; unsigned char &at = even.rgba[(size_t)((y * photo.width + x) * 4 + c)]; at = (unsigned char)std::clamp(at / std::max(8.0f, here) * 245, 0.0f, 255.0f); }
  }
  return even;
}
