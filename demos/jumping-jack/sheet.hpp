// The puppet as a sheet of A4: every part with its round end and its holes, as large as they all fit.
#pragma once
#include "stage.hpp"
namespace sheet {
using namespace bench;
constexpr float DOT = 8; // to a millimetre
constexpr float WIDE = 210, HIGH = 297, EDGE = 9, FOOT = 34;
struct Box { int part; float x, y, w, h; float left, top; }; // in millimetres on the page; its corner in the drawing

inline bool laid(const Puppet &p, float scale, std::vector<Box> &boxes) { // shelves, the highest parts first
  boxes.clear();
  for (size_t k = 0; k < p.parts.size(); k++) { const auto &paper = p.parts[k].paper; int x0 = p.cut.width, x1 = 0, y0 = p.cut.height, y1 = 0; for (int y = 0; y < p.cut.height; y++) for (int x = 0; x < p.cut.width; x++) if (paper[(size_t)(y * p.cut.width + x)]) x0 = std::min(x0, x), x1 = std::max(x1, x), y0 = std::min(y0, y), y1 = std::max(y1, y); const float u = (float)p.unit(); boxes.push_back({(int)k, 0, 0, (float)(x1 - x0 + 2) / u * scale, (float)(y1 - y0 + 2) / u * scale, (float)x0 / u, (float)y0 / u}); }
  std::sort(boxes.begin(), boxes.end(), [](const Box &a, const Box &b) { return a.h > b.h; });
  struct Shelf { float x, y, w, left; }; std::vector<Shelf> shelves{{EDGE, EDGE, WIDE - 2 * EDGE, HIGH - EDGE - FOOT}}; // free rectangles: corner, width, height
  for (Box &b : boxes) { bool put = false; std::sort(shelves.begin(), shelves.end(), [](const Shelf &a, const Shelf &b) { return a.w * a.left < b.w * b.left; });
    for (size_t i = 0; i < shelves.size(); i++) { const Shelf s = shelves[i]; if (b.w > s.w || b.h > s.left) continue; b.x = s.x, b.y = s.y, put = true; shelves.erase(shelves.begin() + (long)i); const float gap = 3;
      const float right = s.w - b.w - gap, below = s.left - b.h - gap; if (right * s.left > below * s.w) { shelves.push_back({s.x + b.w + gap, s.y, right, s.left}), shelves.push_back({s.x, s.y + b.h + gap, b.w, below}); } else { shelves.push_back({s.x + b.w + gap, s.y, right, b.h}), shelves.push_back({s.x, s.y + b.h + gap, s.w, below}); } break; }
    if (!put) return false; }
  return true;
}
// How high the puppet is that fits, in millimetres for the drawing's longer side; 0: nothing fits.
inline float largest(const Puppet &p, std::vector<Box> &boxes) { float good = 0; for (float s = 60; s <= 420; s += 4) if (laid(p, s, boxes)) good = s; if (good > 0) laid(p, good, boxes); return good; }

inline void page(const Puppet &p, const stage::Stage &light, Canvas &c, float &height) {
  c.size((int)(WIDE * DOT), (int)(HIGH * DOT)), c.scale = DOT * 25.4f / 96; std::fill(c.pixels.begin(), c.pixels.end(), 0xffffffffu);
  std::vector<Box> boxes; const float scale = largest(p, boxes); height = scale; if (scale <= 0) return;
  const auto order = p.order(); std::vector<int> layer(p.parts.size()); for (size_t k = 0; k < order.size(); k++) layer[(size_t)order[k]] = (int)k;
  for (const Box &b : boxes) { const int k = layer[(size_t)b.part]; if (k >= light.parts) continue; const Part &part = p.parts[(size_t)b.part];
    const int x0 = (int)((b.x - 1) * DOT), x1 = (int)((b.x + b.w + 1) * DOT), y0 = (int)((b.y - 1) * DOT), y1 = (int)((b.y + b.h + 1) * DOT);
    together(y1 - y0, [&](int row) { const int y = y0 + row; for (int x = x0; x < x1; x++) { if (x < 0 || y < 0 || x >= c.width || y >= c.height) continue; const P2 q{((double)x / DOT - b.x) / scale + b.left, ((double)y / DOT - b.y) / scale + b.top}; const float e = light.edge(k, (float)q.x, (float)q.y) * scale; if (e > 0.25f) continue;
      uint32_t at = 0xffffffffu; const P2 from = p.seen(b.part, q); if (from.x >= 0) if (const V3 v = light.colour((float)from.x, (float)from.y); v.x >= 0) { auto one = [](float n) { return (uint32_t)(sqrtf(std::clamp(n, 0.0f, 1.0f)) * 255); }; at = 0xff000000u | one(v.z) << 16 | one(v.y) << 8 | one(v.x); }
      c.pixels[(size_t)y * c.width + x] = mix(at, rgb(0x8a8a8a), std::clamp(1.2f - fabsf(e) * 7, 0.0f, 1.0f)); } });
    auto hole = [&](P2 at, float wide, const std::string &name) { const V2 o{(float)((at.x - b.left) * scale + b.x) * DOT, (float)((at.y - b.top) * scale + b.y) * DOT}; c.disc(o, wide / 2 * DOT + 2, rgb(0x333333)), c.disc(o, wide / 2 * DOT - 1, 0xffffffffu), c.line({o - V2{wide / 2 * DOT, 0}, o + V2{wide / 2 * DOT, 0}}, 1.5f, rgb(0x333333)), c.line({o - V2{0, wide / 2 * DOT}, o + V2{0, wide / 2 * DOT}}, 1.5f, rgb(0x333333)); if (!name.empty()) { const float s = 4.2f * DOT, w = Canvas::textWidth(name, s); c.fill(o.x + wide * DOT * 0.62f, o.y - s * 0.45f, w + 4, s * 0.9f, 0xffffffffu), c.text(o.x + wide * DOT * 0.62f + 2, o.y - s / 2, name, s, rgb(0x222222)); } };
    if (b.part) { hole(part.pin, 3.2f, std::string(1, (char)('A' + b.part - 1))); if (part.parent == 0 && !part.stiff) hole(part.knot, 1.8f, ""); if (part.parent == 0 && light.edge(k, (float)p.nail.x, (float)p.nail.y) < 0) hole(p.nail, 1.8f, ""); } else hole(p.nail, 1.8f, "");
    for (size_t q = 1; q < p.parts.size(); q++) if (p.parts[q].parent == b.part) hole(p.parts[q].pin, 3.2f, std::string(1, (char)('A' + q - 1)));
  }
  float y = (HIGH - FOOT + 3) * DOT; const float s = 4.1f * DOT; for (const char *line : {"Print at 100 % on stiff paper, or glue it to card. Cut along the grey line; make the holes.", "Put each limb behind the body, letter on letter, with a paper fastener; not too tight.", "Behind: with the limbs hanging, tie the two arms' small holes together with a thread, and the two legs'.", "Tie a long string to the middle of each thread and let it hang. Pull. The body's small hole hangs on the wall."}) c.text(EDGE * DOT, y, line, s, rgb(0x222222)), y += s * 1.25f;
  c.line({{WIDE * DOT - 59 * DOT, (HIGH - 6) * DOT}, {WIDE * DOT - 9 * DOT, (HIGH - 6) * DOT}}, 2, rgb(0x222222)), c.text((WIDE - 84) * DOT, (HIGH - 8.2f) * DOT, "This is 50 mm:", s, rgb(0x222222));
}
inline std::string pdf(const Canvas &c) {
  std::string rows; // red, green and blue, runs of bytes packed (RunLengthDecode)
  for (int y = 0; y < c.height; y++) { std::string row; for (int x = 0; x < c.width; x++) row.append((const char *)&c.pixels[(size_t)y * c.width + x], 3);
    for (size_t i = 0; i < row.size();) { size_t run = 1; while (i + run < row.size() && run < 128 && row[i + run] == row[i]) run++; if (run > 2) { rows += (char)(257 - run), rows += row[i], i += run; continue; } size_t n = i; while (n < row.size() && n - i < 128 && !(n + 2 < row.size() && row[n] == row[n + 1] && row[n] == row[n + 2])) n++; rows += (char)(n - i - 1), rows.append(row, i, n - i), i = n; } }
  rows += (char)128;
  std::string out = "%PDF-1.4\n"; std::vector<size_t> places; char text[256]; const float w = WIDE * 72 / 25.4f, h = HIGH * 72 / 25.4f; auto object = [&](const std::string &body) { places.push_back(out.size()), out += std::to_string(places.size()) + " 0 obj\n" + body + "\nendobj\n"; };
  object("<</Type/Catalog/Pages 2 0 R>>"), object("<</Type/Pages/Kids[3 0 R]/Count 1>>");
  snprintf(text, sizeof text, "<</Type/Page/Parent 2 0 R/MediaBox[0 0 %.2f %.2f]/Contents 4 0 R/Resources<</XObject<</I 5 0 R>>>>>>", w, h), object(text);
  snprintf(text, sizeof text, "%.2f 0 0 %.2f 0 0 cm /I Do\n", w, h); object("<</Length " + std::to_string(strlen(text)) + ">>\nstream\n" + std::string(text) + "endstream");
  snprintf(text, sizeof text, "<</Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/RunLengthDecode/Length %zu>>\nstream\n", c.width, c.height, rows.size()); object(text + rows + "\nendstream");
  const size_t table = out.size(); out += "xref\n0 6\n0000000000 65535 f \n"; for (size_t place : places) snprintf(text, sizeof text, "%010zu 00000 n \n", place), out += text;
  return out + "trailer\n<</Size 6/Root 1 0 R>>\nstartxref\n" + std::to_string(table) + "\n%%EOF\n";
}
} // namespace sheet
