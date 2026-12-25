// The drawing that is there from the start: a king in wax crayon. It goes through the scissors like any photograph.
#pragma once
#include "bench.hpp"
#include "cut.hpp"
namespace king {
using namespace bench;
inline float grain(int x, int y) { uint32_t h = (uint32_t)x * 374761393u + (uint32_t)y * 668265263u; h = (h ^ h >> 13) * 1274126177u; return (float)((h ^ h >> 16) & 1023) / 1023; }
inline float tooth(float x, float y) { // the paper's own, where wax catches
  auto smooth = [](float x, float y) { const int i = (int)floorf(x), j = (int)floorf(y); const float a = x - (float)i, b = y - (float)j; return (grain(i, j) * (1 - a) + grain(i + 1, j) * a) * (1 - b) + (grain(i, j + 1) * (1 - a) + grain(i + 1, j + 1) * a) * b; };
  return 0.6f * smooth(x / 3.1f, y / 3.1f) + 0.4f * smooth(x / 7.7f + 9, y / 7.7f);
}
struct Sheet {
  Canvas page, stencil; int strokes = 0;
  Sheet(int w, int h) { page.size(w, h), std::fill(page.pixels.begin(), page.pixels.end(), rgb(0xf6f3ec)); stencil.size(w, h); }
  void wax(uint32_t colour, float lean, float cover, bool hatched) { // what the stencil shows, rubbed on
    const uint32_t c = rgb(colour); const float s = sinf(lean), k = cosf(lean);
    together(page.height, [&](int y) { for (int x = 0; x < page.width; x++) { const size_t i = (size_t)y * page.width + x; const float in = (float)(stencil.pixels[i] & 255) / 255; if (in <= 0) continue;
      const float across = (float)x * k + (float)y * s, along = (float)y * k - (float)x * s, rub = hatched ? 0.5f + 0.5f * sinf(across * 0.42f + 2.2f * sinf(along * 0.011f + across * 0.017f)) : 0.8f;
      page.pixels[i] = mix(page.pixels[i], c, in * std::clamp(cover * (0.62f + 0.55f * rub) - 0.62f * tooth((float)x, (float)y) + 0.22f, 0.0f, 1.0f)); } });
    std::fill(stencil.pixels.begin(), stencil.pixels.end(), 0xff000000u);
  }
  std::vector<V2> shaky(const std::vector<V2> &line, bool closed) {
    std::vector<V2> out; const float p = (float)++strokes * 1.7f;
    for (size_t i = 0; i + (closed ? 0 : 1) < line.size(); i++) { const V2 a = line[i], b = line[(i + 1) % line.size()]; const int n = std::max(2, (int)(length(b - a) / 14)); for (int k = 0; k < n; k++) { const V2 q = a + (b - a) * ((float)k / (float)n); out.push_back(q + V2{sinf(q.y * 0.021f + p) * 4 + sinf(q.y * 0.07f + p * 3) * 1.6f, cosf(q.x * 0.023f + p) * 4 + cosf(q.x * 0.066f + p * 2) * 1.6f}); } }
    if (!closed) out.push_back(line.back());
    return out;
  }
  void rub(const std::vector<V2> &shape, uint32_t colour, float lean) { stencil.polygon({shaky(shape, true)}, ~0u); for (size_t i = 0; i < page.pixels.size(); i++) if ((stencil.pixels[i] & 255) > 127) page.pixels[i] = rgb(0xf6f3ec); wax(colour, lean, 1.05f, true); }
  void line(const std::vector<V2> &through, uint32_t colour, float thick, bool closed = false) { stencil.line(shaky(through, closed), thick, ~0u, closed), wax(colour, 0.3f, 1.25f, false); }
  void shape(const std::vector<V2> &s, uint32_t fill, float lean, uint32_t edge = 0x33302e, float thick = 11) { rub(s, fill, lean), line(s, edge, thick, true); }
};
inline std::vector<V2> round(V2 at, float a, float b, int n = 26) { std::vector<V2> r; for (int i = 0; i < n; i++) r.push_back(at + V2{a * cosf((float)i * 6.28319f / (float)n), b * sinf((float)i * 6.28319f / (float)n)}); return r; }

inline Photo drawn() {
  Sheet s(1200, 1600); std::fill(s.stencil.pixels.begin(), s.stencil.pixels.end(), 0xff000000u);
  const uint32_t RED = 0xd8433a, GOLD = 0xf2bd2c, SKIN = 0xf3b58d, BLUE = 0x3b6fc4, GREEN = 0x4aa35a, VIOLET = 0x7d4fa8, BROWN = 0x8a5630;
  auto mirrored = [](std::vector<V2> v) { for (V2 &p : v) p.x = 1200 - p.x; return v; };
  for (bool right : {false, true}) { auto side = [&](std::vector<V2> v) { return right ? mirrored(v) : v; };
    s.shape(side({{428, 1075}, {556, 1080}, {548, 1360}, {436, 1356}}), BLUE, 0.5f);
    s.shape(side({{432, 1345}, {552, 1345}, {560, 1470}, {330, 1474}, {322, 1424}, {425, 1398}}), VIOLET, -0.4f);
    for (float f : {-1.0f, -0.45f, 0.1f, 0.65f, 1.15f}) { const float a = 2.75f + f * 0.62f; const V2 o{168, 858}; s.line(side({o, o + V2{cosf(a), -sinf(a)} * (f > 1 ? 82.0f : 104.0f)}), 0xe39a6c, 24); }
    s.shape(side(round({176, 858}, 54, 50)), SKIN, 0.2f);
    s.shape(side({{432, 672}, {470, 800}, {232, 924}, {186, 812}}), right ? GREEN : GOLD, right ? 0.9f : -0.9f);
  }
  s.shape({{430, 640}, {770, 640}, {860, 1088}, {340, 1088}}, RED, 0.85f);
  s.shape({{334, 1052}, {866, 1052}, {872, 1120}, {328, 1120}}, 0xfaf7f0, 0.2f); for (int i = 0; i < 8; i++) s.line({{372.0f + (float)i * 66, 1072}, {378.0f + (float)i * 66, 1096}}, 0x33302e, 13);
  for (float y : {740.0f, 840.0f, 940.0f}) s.shape(round({600, y}, 26, 26, 14), GOLD, 0.1f, 0x33302e, 8);
  s.shape(round({600, 440}, 206, 194), SKIN, 0.6f);
  s.shape({{404, 372}, {372, 120}, {492, 232}, {600, 84}, {708, 232}, {828, 120}, {796, 372}}, GOLD, 0.3f);
  for (V2 at : {V2{372, 116}, {600, 80}, {828, 116}}) s.shape(round(at, 27, 27, 14), RED, 0.4f, 0x33302e, 8);
  for (V2 at : {V2{480, 316}, {600, 300}, {720, 316}}) s.shape(round(at, 24, 28, 12), at.x == 600 ? GREEN : BLUE, 1.0f, 0x33302e, 7);
  for (float x : {522.0f, 678.0f}) s.rub(round({x, 432}, 17, 24, 14), 0x26221f, 0.3f), s.rub(round({x < 600 ? 462.0f : 738.0f, 506}, 36, 28, 16), 0xee7f78, 0.3f);
  s.shape(round({600, 478}, 28, 24, 14), 0xe8785a, 0.2f, 0x33302e, 7);
  s.line({{506, 548}, {546, 584}, {600, 596}, {654, 584}, {694, 548}}, 0xb8322c, 14), s.line({{600, 512}, {560, 532}, {505, 520}}, BROWN, 20), s.line({{600, 512}, {640, 532}, {695, 520}}, BROWN, 20);
  Photo photo{1200, 1600, std::vector<unsigned char>((size_t)1200 * 1600 * 4)}; memcpy(photo.rgba.data(), s.page.pixels.data(), photo.rgba.size()); return photo;
}
inline const std::vector<std::pair<double, double>> PINS = {{402, 768}, {798, 768}, {490, 1136}, {710, 1136}, {600, 656}};
} // namespace king
