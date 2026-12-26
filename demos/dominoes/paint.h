// paint.h: pixels, boxes and letters.
#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <map>
#include <string>
#include <vector>

#define STB_TRUETYPE_IMPLEMENTATION
#include "stb_truetype.h"
#undef STB_TRUETYPE_IMPLEMENTATION

inline uint32_t mixed(uint32_t a, uint32_t b, double share) {
  const int t = int(std::clamp(share, 0.0, 1.0) * 256);
  if (!(a >> 24)) return (b & 0xffffff) | uint32_t(t < 256 ? t : 255) << 24;   // On nothing: so much of it.
  uint32_t made = 0xff000000u;
  for (int shift = 0; shift < 24; shift += 8) made |= uint32_t((int(a >> shift & 255) * (256 - t) + int(b >> shift & 255) * t) >> 8) << shift;
  return made;
}

struct Canvas {
  int width = 0, height = 0;
  std::vector<uint32_t> pixels;
  void box(int x, int y, int across, int down, uint32_t colour) {
    for (int row = std::max(0, y); row < std::min(height, y + down); row++)
      std::fill_n(pixels.begin() + row * width + std::max(0, x), std::max(0, std::min(width, x + across) - std::max(0, x)), colour);
  }
};

// The letters of a text in UTF-8, as numbers.
inline std::u32string spelled(const std::string &text) {
  std::u32string all;
  for (size_t i = 0; i < text.size();) {
    const unsigned char c = text[i++];
    int more = c < 0xc0 ? 0 : c < 0xe0 ? 1 : c < 0xf0 ? 2 : 3;
    char32_t letter = more ? c & (0x3f >> more) : c;
    for (; more && i < text.size(); more--) letter = letter << 6 | (text[i++] & 63);
    all += letter;
  }
  return all;
}
class Letters {
 public:
  Letters() {
    const char *path = getenv("LETTERS");
    std::ifstream file(path ? path : "/usr/share/fonts/IosevkaTerm-SemiBold.ttf", std::ios::binary);
    bytes.assign(std::istreambuf_iterator<char>(file), {});
    ready = !bytes.empty() && stbtt_InitFont(&font, reinterpret_cast<const unsigned char *>(bytes.data()), 0);
  }
  int width(int size, const std::string &text) { int sum = 0; for (const char32_t c : spelled(text)) sum += glyph(c, size).advance; return sum; }
  int draw(Canvas &onto, int x, int y, int size, const std::string &text, uint32_t colour) {
    for (const char32_t c : spelled(text)) {
      const Glyph &g = glyph(c, size);
      for (int row = 0; row < g.height; row++) for (int column = 0; column < g.width; column++) {
        const int px = x + g.left + column, py = y + g.top + row, cover = g.cover[size_t(row * g.width + column)];
        if (!cover || px < 0 || py < 0 || px >= onto.width || py >= onto.height) continue;
        uint32_t &pixel = onto.pixels[size_t(py) * size_t(onto.width) + size_t(px)];
        pixel = mixed(pixel, colour, cover / 255.0);
      }
      x += g.advance;
    }
    return x;
  }

 private:
  struct Glyph { int width = 0, height = 0, left = 0, top = 0, advance = 0; std::vector<unsigned char> cover; };
  std::string bytes;
  stbtt_fontinfo font;
  bool ready = false;
  std::map<std::pair<int, int>, Glyph> glyphs;
  const Glyph &glyph(char32_t letter, int size) {
    const int c = int(letter);
    auto [at, fresh] = glyphs.try_emplace({c, size});
    Glyph &g = at->second;
    if (!fresh || !ready) return g;
    const float scale = stbtt_ScaleForPixelHeight(&font, float(size));
    int ascent, descent, gap, advance, bearing, x0, y0, x1, y1;
    stbtt_GetFontVMetrics(&font, &ascent, &descent, &gap);
    stbtt_GetCodepointHMetrics(&font, c, &advance, &bearing);
    stbtt_GetCodepointBitmapBox(&font, c, scale, scale, &x0, &y0, &x1, &y1);
    g.width = x1 - x0; g.height = y1 - y0; g.left = x0; g.top = int(float(ascent) * scale) + y0; g.advance = int(float(advance) * scale + 0.5f);
    g.cover.resize(size_t(g.width * g.height));
    if (!g.cover.empty()) stbtt_MakeCodepointBitmap(&font, g.cover.data(), g.width, g.height, g.width, scale, scale, c);
    return g;
  }
};
