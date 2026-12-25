// paint.h: pixels, boxes and letters.
#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <functional>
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

// The letters of a text in UTF-8, as numbers; and one as text.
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
inline std::string written(const std::u32string &letters) {
  std::string text;
  for (const char32_t c : letters) {
    if (c < 0x80) { text += char(c); continue; }
    const int more = c < 0x800 ? 1 : c < 0x10000 ? 2 : 3;
    text += char((0xff80 >> more & 0xff) | c >> (6 * more));
    for (int k = more - 1; k >= 0; k--) text += char(0x80 | (c >> (6 * k) & 63));
  }
  return text;
}

class Letters {
 public:
  Letters() {
    const char *path = getenv("LETTERS");
    std::ifstream file(path ? path : "/usr/share/fonts/IosevkaTerm-SemiBold.ttf", std::ios::binary);
    bytes.assign(std::istreambuf_iterator<char>(file), {});
    ready = !bytes.empty() && stbtt_InitFont(&font, reinterpret_cast<const unsigned char *>(bytes.data()), 0);
  }
  bool has(char32_t c) const { return ready && stbtt_FindGlyphIndex(&font, int(c)); }
  int top(int size, const std::string &text) { int least = size; for (const char32_t c : spelled(text)) if (const Glyph &g = glyph(c, size); g.height) least = std::min(least, g.top); return least; }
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

  // The 95 letters from the space on and the sign for Enter, each 32 by 64 bytes.
  std::vector<uint8_t> cells() {
    constexpr int W = 32, H = 64;
    std::vector<uint8_t> all(96 * W * H);
    if (!ready) return all;
    int ascent, descent, gap, advance, bearing;
    stbtt_GetFontVMetrics(&font, &ascent, &descent, &gap);
    stbtt_GetCodepointHMetrics(&font, 'n', &advance, &bearing);
    const float tall = float(H) / (ascent - descent), wide = std::min(tall, float(W) / advance);
    for (int k = 0; k < 96; k++) {
      const int c = k < 95 ? ' ' + k : 0x21b5;
      int x0, y0, x1, y1;
      stbtt_GetCodepointBitmapBox(&font, c, wide, tall, &x0, &y0, &x1, &y1);
      const int x = std::clamp(x0, 0, W - 1), y = std::clamp(y0 + int(ascent * tall), 0, H - 1);
      if (x1 > x0) stbtt_MakeCodepointBitmap(&font, all.data() + k * W * H + y * W + x, std::min(W - x, x1 - x0), std::min(H - y, y1 - y0), W, wide, tall, c);
    }
    return all;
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

// What stands round the picture: in a wide window in one line, on a phone held upright one below the other.
struct Button { int x, y, width, height, what; };
struct Act { const char *name; int what; };
struct Panel {
  static constexpr int Key = 1000;                        // + a letter: a key of its own, '<' takes one back
  bool tall = false, fine = false;                        // fine: a screen of small pixels, so perhaps a finger
  double one = 1;                                         // pixels a point
  Panel(int width, int height, double scale) : tall(height > width * 1.1), fine(scale >= 2), one(std::min({scale, width / (tall ? 540.0 : 1300.0), height / 720.0})), wide(width) {}
  int px(double points) const { return int(points * one + 0.5); }
  bool hand() const { return tall || fine; }
  int letter(double points) const { return px(std::max(points, tall ? 24.0 : fine ? 25.0 : 28.0)); }   // letters: large enough on a phone, and from a chair
  // Draws, unless `onto` is null, and says where the picture may begin.
  int head(Canvas *onto, Letters &letters, const std::string &title, const std::string &text, const std::vector<Act> &acts, int main, std::vector<Button> &buttons, bool said_elsewhere = false) const {
    const int edge = px(24), size = letter(20), high = px(tall ? 70 : fine ? 60 : 50), gap = px(8);
    auto breadth = [&](const Act &a) { return letters.width(size, a.name) + px(28); };
    int room = wide - 2 * edge, large = px(tall ? 40 : 44);
    if (!tall) for (const auto &a : acts) room -= breadth(a) + gap;
    while (large > px(24) && letters.width(large, title) > room) large -= px(2);
    if (onto) letters.draw(*onto, edge, px(14), large, title, 0xff5cd4f2);
    if (onto) lines(*onto, letters, edge, px(tall ? 62 : 80), fits(letters, text), wide - 2 * edge, tall ? 3 : 1, text, 0xffd7e3e8);
    int x = edge, y = px(!tall ? fine ? 8 : 20 : said_elsewhere ? 70 : 152);
    if (!tall) { x = wide - edge + gap; for (const Act &a : acts) x -= breadth(a) + gap; }
    for (const Act &a : acts) {
      if (tall && x > edge && x + breadth(a) > wide - edge) x = edge, y += high + gap;
      if (onto) button(*onto, letters, x, y, breadth(a), high, size, a.name, a.what, a.what == main, buttons);
      x += breadth(a) + gap;
    }
    return tall ? y + high + px(14) : px(116);
  }
  // As large as one line of it can be; upright it is broken.
  int fits(Letters &letters, const std::string &text) const { int size = letter(22); while (!tall && size > px(14) && letters.width(size, text) > wide - px(48)) size--; return size; }
  // Letters to touch: capitals for a word, more of them for a name, all that a command takes for one.
  enum Keys { Capitals, Names, Commands };
  static std::vector<std::u32string> rows(Keys keys) {
    if (keys == Commands) return {U"1234567890", U"qwertyuiop", U"asdfghjkl", U"zxcvbnm.<", U"-+%:/|$=* "};
    if (keys == Names) return {U"QWERTYUIOP", U"ASDFGHJKL", U"ZXCVBNM-<", U"ÄÅÆÇÉÑÖØÜ "};
    return {U"QWERTYUIOP", U"ASDFGHJKL", U"ZXCVBNM<"};
  }
  int keys_high(Keys keys) const { return hand() ? px(rows(keys).size() * 84 + 6) : 0; }
  void keys(Canvas &onto, Letters &letters, int y, std::vector<Button> &buttons, Keys keys) const {
    const int each = wide / 10;
    for (const std::u32string &row : rows(keys)) {
      int x = (wide - each * int(row.size())) / 2;
      for (const char32_t c : row) button(onto, letters, x + px(3), y, each - px(6), px(78), px(c == ' ' ? 20 : 34), c == ' ' ? "space" : written({c}), Key + int(c), false, buttons), x += each;
      y += px(84);
    }
  }
  // Broken between words.
  static void lines(Canvas &onto, Letters &letters, int x, int y, int size, int across, int most, const std::string &text, uint32_t colour) {
    broken(letters, size, across, most, text, [&](const std::string &line) { letters.draw(onto, x, y, size, line, colour), y += size * 5 / 4; });
  }
  static int broken(Letters &letters, int size, int across, int most, const std::string &text, const std::function<void(const std::string &)> &line = {}) {
    int many = 0;
    const size_t fit = size_t(std::max(8, across / std::max(1, letters.width(size, "n"))));
    for (size_t from = 0; from < text.size() && most > 0; most--, many++) {
      size_t to = std::min(text.size(), from + fit);
      if (to < text.size() && most > 1) if (const size_t space = text.rfind(' ', to); space != std::string::npos && space > from) to = space;
      if (line) line(text.substr(from, to - from));
      from = to + (to < text.size() && text[to] == ' ');
    }
    return many;
  }

  int wide;
  static void button(Canvas &onto, Letters &letters, int x, int y, int across, int high, int size, const std::string &name, int what, bool main, std::vector<Button> &buttons) {
    onto.box(x, y, across, high, main ? 0xff5cd4f2 : 0xff333636);
    letters.draw(onto, x + (across - letters.width(size, name)) / 2, y + (high - size) / 2, size, name, main ? 0xff262626 : 0xffd7e3e8);
    buttons.push_back({x, y, across, high, what});
  }
};
