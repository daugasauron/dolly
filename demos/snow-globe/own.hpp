// What a visitor puts into the snow: a word, or a shape drawn in one go; as distances to its edge, for the card.
#pragma once
#include "globe.hpp"
namespace globe {
struct Own {
  static constexpr int W = Globe::OWN_W, H = Globe::OWN_H;
  std::string word; std::vector<V2> line; bool there = false, brought = false; // brought: its line comes from an earlier visit, not from this page
  static size_t letters(const std::string &s) { size_t n = 0; for (char c : s) n += (c & 0xc0) != 0x80; return n; }
  void type(const std::string &c) { line.clear(); if (letters(word) < 10) word += c; }
  void rub() { line.clear(); while (!word.empty() && (word.back() & 0xc0) == 0x80) word.pop_back(); if (!word.empty()) word.pop_back(); }
  bool tailed() const { return word.find_first_of("gjpqyQ,;") != std::string::npos; }
  bool any() const { return word.find_first_not_of(' ') != std::string::npos || line.size() > 7; }
  // As a line of text and back; a drawn figure's points from 0 to 9999, however large it was drawn.
  std::string text() const {
    if (!any()) return ""; if (!word.empty()) return "word " + word + "\n"; V2 a{1e9f, 1e9f}, b{-1e9f, -1e9f}; for (V2 p : line) a = {std::min(a.x, p.x), std::min(a.y, p.y)}, b = {std::max(b.x, p.x), std::max(b.y, p.y)};
    const float k = 9999 / std::max({b.x - a.x, b.y - a.y, 1.0f}); std::string out = "line"; const size_t step = line.size() / 2000 + 1; for (size_t i = 0; i < line.size(); i += step) out += " " + std::to_string((int)((line[i].x - a.x) * k)) + " " + std::to_string((int)((line[i].y - a.y) * k)); return out + "\n";
  }
  void read(const std::string &from) {
    word.clear(), line.clear(); if (from.rfind("word ", 0) == 0) { word = from.substr(5); while (letters(word) > 10) rub(); }
    else if (from.rfind("line ", 0) == 0) { const char *at = from.c_str() + 5; for (char *x, *y;; at = y) { const float u = strtof(at, &x), v = strtof(x, &y); if (x == at || y == x || line.size() > 4000) break; line.push_back({std::clamp(u, 0.0f, 9999.0f), std::clamp(v, 0.0f, 9999.0f)}); } brought = true; }
    there = any();
  }
  // Black and white in a picture of its own, its foot on the lower edge; `mid` of the page and `big` place it there too.
  void ink(Canvas &c, float x, float y, float w, float h, float most, uint32_t colour) const {
    if (!word.empty()) { const float wide = Canvas::textWidth(word, 100) / 100, s = std::min(most * 1.32f, w / wide); const float left = x + (w - wide * s) / 2, foot = y + h - (tailed() ? s * 0.21f : 0);
      c.text(left, foot - s * 0.80f, word, s, colour); if (tailed()) { c.fill(left, foot, wide * s, s * 0.06f, colour); for (float at : {0.03f, wide - 0.10f}) c.fill(left + at * s, foot, s * 0.07f, y + h - foot, colour); } return; } // letters with tails stand on a rail, or the snow would hide the tails
    if (line.size() < 3) return; V2 a{1e9f, 1e9f}, b{-1e9f, -1e9f}; for (V2 p : line) a = {std::min(a.x, p.x), std::min(a.y, p.y)}, b = {std::max(b.x, p.x), std::max(b.y, p.y)};
    const float k = std::min(h * 0.80f / std::max(b.y - a.y, 1.0f), w / std::max(b.x - a.x, 1.0f)); std::vector<V2> ring; for (V2 p : line) ring.push_back({x + w / 2 + (p.x - (a.x + b.x) / 2) * k, y + h + (p.y - b.y) * k}); c.polygon({ring}, colour);
  }
  // Squared distances along one line of a picture (Felzenszwalb and Huttenlocher).
  static void along(const float *f, float *d, int n) { std::vector<int> v((size_t)n); std::vector<float> z((size_t)n + 1); int k = 0; z[0] = -1e20f, z[1] = 1e20f; const auto meet = [&](int q, int p) { return (f[q] + (float)(q * q) - f[p] - (float)(p * p)) / (float)(2 * q - 2 * p); };
    for (int q = 1; q < n; q++) { float s = meet(q, v[(size_t)k]); while (s <= z[(size_t)k]) s = meet(q, v[(size_t)--k]); v[(size_t)++k] = q, z[(size_t)k] = s, z[(size_t)k + 1] = 1e20f; } k = 0; for (int q = 0; q < n; q++) { while (z[(size_t)k + 1] < (float)q) k++; const int p = v[(size_t)k]; d[q] = (float)((q - p) * (q - p)) + f[p]; } }
  static std::vector<float> far(const std::vector<bool> &in, bool what) { std::vector<float> g((size_t)(W * H)), out(g.size()); for (size_t i = 0; i < g.size(); i++) g[i] = in[i] == what ? 0 : 1e8f; std::vector<float> a((size_t)H), b((size_t)H); for (int x = 0; x < W; x++) { for (int y = 0; y < H; y++) a[(size_t)y] = g[(size_t)(y * W + x)]; along(a.data(), b.data(), H); for (int y = 0; y < H; y++) g[(size_t)(y * W + x)] = b[(size_t)y]; } for (int y = 0; y < H; y++) along(&g[(size_t)(y * W)], &out[(size_t)(y * W)], W); return out; }
  // Distances in the globe's measure, `unit` to a pixel.
  std::vector<float> field(float unit) const {
    Canvas c; c.size(W, H), std::fill(c.pixels.begin(), c.pixels.end(), 0xff000000u); ink(c, 10, 4, W - 20, H - 6, 104, 0xffffffffu); std::vector<bool> in((size_t)(W * H)); for (size_t i = 0; i < in.size(); i++) in[i] = (c.pixels[i] & 255) > 127;
    const std::vector<float> to = far(in, true), from = far(in, false); std::vector<float> d(to.size()), soft(to.size()); for (size_t i = 0; i < d.size(); i++) d[i] = (sqrtf(to[i]) - sqrtf(from[i]) - 1.2f) * unit; // a little stouter than drawn
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { float sum = 0; for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) sum += d[(size_t)(std::clamp(y + j, 0, H - 1) * W + std::clamp(x + i, 0, W - 1))]; soft[(size_t)(y * W + x)] = sum / 9; } return soft;
  }
};
} // namespace globe
