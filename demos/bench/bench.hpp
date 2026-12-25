// bench: what the workbenches share. A window of cher's (tina), drawn on the CPU: shapes with smooth edges, text, a
// picture worked out by the processors together, fingers and the mouse alike, and a file watched for the agent's changes.
// Included by one file of a program, which is a bench::App. Built natively (without __wasm__) the same program
// plays a script of touches from standard input and writes PNG files: a drawing board, not a port.
#pragma once
#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#include <algorithm>
#include <atomic>
#include <functional>
#include <map>
#include <string>
#include <vector>

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb_truetype.h"

namespace bench {
// ---- Vectors ----
struct V2 { float x = 0, y = 0; };
struct V3 { float x = 0, y = 0, z = 0; };
inline V2 operator+(V2 a, V2 b) { return {a.x + b.x, a.y + b.y}; }
inline V2 operator-(V2 a, V2 b) { return {a.x - b.x, a.y - b.y}; }
inline V2 operator*(V2 a, float k) { return {a.x * k, a.y * k}; }
inline float length(V2 a) { return sqrtf(a.x * a.x + a.y * a.y); }
inline V3 operator+(V3 a, V3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
inline V3 operator-(V3 a, V3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline V3 operator*(V3 a, float k) { return {a.x * k, a.y * k, a.z * k}; }
inline float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline V3 cross(V3 a, V3 b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
inline V3 unit(V3 a) { return a * (1.0f / sqrtf(std::max(dot(a, a), 1e-20f))); }

// Colours are RGBA words, red in the low byte, as a window's pixels are; written 0xRRGGBB in the sources.
constexpr uint32_t rgb(uint32_t hex) { return 0xff000000u | (hex & 0xff) << 16 | (hex & 0xff00) | hex >> 16; }
constexpr uint32_t GROUND = rgb(0x262626), PANEL = rgb(0x30302e), LINE = rgb(0x77736c), INK = rgb(0xe8e3d7), QUIET = rgb(0xb7b1a6), YELLOW = rgb(0xf2d45c), RED = rgb(0xe98773);
inline uint32_t mix(uint32_t under, uint32_t over, float k) {
  if (under >> 24 != 255) { // drawn over a picture that is still to come: what covers how much of it
    const float had = (float)(under >> 24) / 255, all = k + (1 - k) * had; if (all <= 0) return 0;
    uint32_t out = (uint32_t)(all * 255 + 0.5f) << 24; for (int s = 0; s < 24; s += 8) out |= (uint32_t)(((float)(over >> s & 255) * k + (float)(under >> s & 255) * had * (1 - k)) / all + 0.5f) << s;
    return out;
  }
  uint32_t out = 0xff000000u;
  for (int s = 0; s < 24; s += 8) { const float a = (float)(under >> s & 255), b = (float)(over >> s & 255); out |= (uint32_t)(a + (b - a) * k + 0.5f) << s; }
  return out;
}

// ---- The processors together ----
// The work's parts, 0 to count, shared out among up to four threads; back once all are done.
inline void together(int count, const std::function<void(int)> &work) {
  static const int threads = std::min(4, std::max(1, (int)sysconf(_SC_NPROCESSORS_ONLN)));
  struct Job { const std::function<void(int)> *work; std::atomic<int> next{0}; int count; } job;
  job.work = &work, job.count = count;
  auto run = [](void *at) -> void * { Job *job = (Job *)at; for (int i; (i = job->next++) < job->count;) (*job->work)(i); return nullptr; };
  pthread_t helpers[3]; int helping = 0;
  while (helping < threads - 1 && helping < count - 1 && pthread_create(&helpers[helping], nullptr, run, &job) == 0) helping++;
  run(&job);
  for (int i = 0; i < helping; i++) pthread_join(helpers[i], nullptr);
}

inline double now() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (double)t.tv_sec + (double)t.tv_nsec * 1e-9; }

// ---- Drawing ----
struct Canvas {
  int width = 0, height = 0;
  float scale = 1; // pixels to a CSS pixel
  std::vector<uint32_t> pixels;
  bool window = false; uint64_t surface = 0; double shown = 0; int seen = 0; // seen: how many frames the screen has had; in a window; the graphics card's buffer that has this frame, if one has; how long the last one took

  void size(int w, int h) { width = w, height = h; pixels.assign((size_t)w * h, GROUND); }
  void dot(int x, int y, uint32_t colour, float k) {
    if (x < 0 || y < 0 || x >= width || y >= height || k <= 0) return;
    uint32_t &at = pixels[(size_t)y * width + x];
    at = k >= 1 ? colour : mix(at, colour, k);
  }
  void fill(float x, float y, float w, float h, uint32_t colour, float k = 1) {
    const int l = std::max(0, (int)roundf(x)), t = std::max(0, (int)roundf(y)), r = std::min(width, (int)roundf(x + w)), b = std::min(height, (int)roundf(y + h));
    for (int row = t; row < b; row++) for (int column = l; column < r; column++) dot(column, row, colour, k);
  }
  void frame(float x, float y, float w, float h, uint32_t colour, float line = 1) {
    fill(x, y, w, line, colour), fill(x, y + h - line, w, line, colour), fill(x, y, line, h, colour), fill(x + w - line, y, line, h, colour);
  }
  // A polygon by its outline's winding, edges smooth: four rows of samples a pixel, coverage exact along each.
  void polygon(const std::vector<std::vector<V2>> &rings, uint32_t colour, float k = 1, bool evenOdd = false) {
    float top = 1e9f, bottom = -1e9f;
    for (auto &ring : rings) for (V2 p : ring) top = std::min(top, p.y), bottom = std::max(bottom, p.y);
    const int first = std::max(0, (int)floorf(top)), last = std::min(height - 1, (int)ceilf(bottom));
    std::vector<float> cover((size_t)width + 2);
    struct Cross { float x; int way; };
    std::vector<Cross> crosses;
    for (int row = first; row <= last; row++) {
      std::fill(cover.begin(), cover.end(), 0.0f);
      int low = width, high = 0;
      for (int sub = 0; sub < 4; sub++) {
        const float y = (float)row + ((float)sub + 0.5f) / 4;
        crosses.clear();
        for (auto &ring : rings) for (size_t i = 0, n = ring.size(); i < n; i++) {
          const V2 a = ring[i], b = ring[(i + 1) % n];
          if ((a.y <= y) != (b.y <= y)) crosses.push_back({a.x + (y - a.y) / (b.y - a.y) * (b.x - a.x), a.y < b.y ? 1 : -1});
        }
        std::sort(crosses.begin(), crosses.end(), [](Cross a, Cross b) { return a.x < b.x; });
        int winding = 0;
        for (size_t i = 0; i + 1 < crosses.size(); i++) {
          winding += crosses[i].way;
          if (evenOdd ? (i & 1) : winding == 0) continue;
          const float l = std::clamp(crosses[i].x, 0.0f, (float)width), r = std::clamp(crosses[i + 1].x, 0.0f, (float)width);
          if (r <= l) continue;
          const int a = (int)l, b = (int)r;
          low = std::min(low, a), high = std::max(high, b);
          if (a == b) cover[a] += (r - l) / 4;
          else { cover[a] += ((float)(a + 1) - l) / 4; for (int x = a + 1; x < b; x++) cover[x] += 0.25f; cover[b] += (r - (float)b) / 4; }
        }
      }
      for (int x = low; x <= std::min(high, width - 1); x++) if (cover[x] > 0) dot(x, row, colour, std::min(1.0f, cover[x]) * k);
    }
  }
  void line(const std::vector<V2> &points, float thick, uint32_t colour, bool closed = false, float k = 1) {
    std::vector<std::vector<V2>> parts;
    const size_t n = points.size();
    for (size_t i = 0; i + (closed ? 0 : 1) < n; i++) {
      const V2 a = points[i], b = points[(i + 1) % n], d = b - a;
      const float far = length(d);
      if (far < 1e-4f) continue;
      const V2 side = V2{-d.y, d.x} * (thick / 2 / far);
      parts.push_back({a + side, a - side, b - side, b + side});
    }
    if (thick > 2.5f) for (V2 p : points) { // round joins and ends, wound as the sides are
      std::vector<V2> round;
      for (int i = 0; i < 12; i++) round.push_back(p + V2{cosf((float)i * 0.5236f), sinf((float)i * 0.5236f)} * (thick / 2));
      parts.push_back(round);
    }
    polygon(parts, colour, k);
  }
  void disc(V2 at, float radius, uint32_t colour, float k = 1) {
    std::vector<V2> round;
    const int n = std::max(12, (int)(radius * 1.5f));
    for (int i = 0; i < n; i++) round.push_back(at + V2{cosf(6.28319f * (float)i / (float)n), sinf(6.28319f * (float)i / (float)n)} * radius);
    polygon({round}, colour, k);
  }

  // ---- Text, in the terminal's font ----
  struct Font {
    stbtt_fontinfo info;
    std::vector<unsigned char> bytes;
    bool open(const char *path) {
      FILE *file = fopen(path, "rb");
      if (!file) return false;
      fseek(file, 0, SEEK_END), bytes.resize((size_t)ftell(file)), rewind(file);
      const bool read = fread(bytes.data(), 1, bytes.size(), file) == bytes.size();
      fclose(file);
      return read && stbtt_InitFont(&info, bytes.data(), 0);
    }
  };
  static Font &font() {
    static Font font;
    static bool tried = false;
    if (!tried) { tried = true; const char *own = getenv("BENCH_FONT"); if (!font.open(own ? own : "/usr/share/fonts/IosevkaTerm-SemiBold.ttf")) font.bytes.clear(); }
    return font;
  }
  static int codepoint(const char *&at) {
    const unsigned char *p = (const unsigned char *)at;
    const int n = p[0] >= 0xf0 ? 4 : p[0] >= 0xe0 ? 3 : p[0] >= 0xc0 ? 2 : 1;
    int c = n == 1 ? p[0] : p[0] & (0x7f >> n);
    for (int i = 1; i < n; i++) { if ((p[i] & 0xc0) != 0x80) return at++, p[0]; c = c << 6 | (p[i] & 0x3f); }
    return at += n, c;
  }
  static float textWidth(const std::string &text, float size) {
    if (font().bytes.empty()) return 0;
    const float k = stbtt_ScaleForPixelHeight(&font().info, size);
    float wide = 0;
    for (const char *at = text.c_str(); *at;) { int advance, bearing; stbtt_GetCodepointHMetrics(&font().info, codepoint(at), &advance, &bearing); wide += (float)advance * k; }
    return wide;
  }
  // The text with its line's top at y; the x after it.
  float text(float x, float y, const std::string &text, float size, uint32_t colour) {
    struct Glyph { int w, h, left, top; float advance; std::vector<unsigned char> cover; };
    static std::map<std::pair<int, int>, Glyph> glyphs;
    if (font().bytes.empty()) return x;
    const float k = stbtt_ScaleForPixelHeight(&font().info, size);
    int ascent; stbtt_GetFontVMetrics(&font().info, &ascent, nullptr, nullptr);
    const int base = (int)roundf(y + (float)ascent * k);
    for (const char *at = text.c_str(); *at;) {
      const int c = codepoint(at);
      auto found = glyphs.find({c, (int)(size * 4)});
      if (found == glyphs.end()) {
        Glyph g; int advance, bearing, x1, y1;
        stbtt_GetCodepointHMetrics(&font().info, c, &advance, &bearing);
        stbtt_GetCodepointBitmapBox(&font().info, c, k, k, &g.left, &g.top, &x1, &y1);
        g.w = x1 - g.left, g.h = y1 - g.top, g.advance = (float)advance * k;
        g.cover.resize((size_t)std::max(0, g.w * g.h));
        if (!g.cover.empty()) stbtt_MakeCodepointBitmap(&font().info, g.cover.data(), g.w, g.h, g.w, k, k, c);
        found = glyphs.emplace(std::make_pair(c, (int)(size * 4)), g).first;
      }
      const Glyph &g = found->second;
      for (int row = 0; row < g.h; row++) for (int column = 0; column < g.w; column++)
        if (const int cover = g.cover[(size_t)(row * g.w + column)]) dot((int)roundf(x) + g.left + column, base + g.top + row, colour, (float)cover / 255);
      x += g.advance;
    }
    return x;
  }
};

// ---- A program ----
struct App {
  Canvas canvas;
  bool stale = true; // draw again
  virtual ~App() = default;
  virtual void draw() = 0;
  // A finger, or the mouse (0): where, and which of them; phase 'd'own, 'm'ove, 'u'p.
  virtual void touch(int, char, V2) {}
  virtual void wheel(V2, float) {}
  virtual void key(const std::string &) {}
  virtual void sized() {}
  // Called some sixty times a second while it answers true, else four times.
  virtual bool tick(double) { return false; }
  float css(float n) const { return n * canvas.scale; }
};

inline std::string readFile(const std::string &path) {
  std::string text;
  if (FILE *file = fopen(path.c_str(), "rb")) { char part[65536]; for (size_t n; (n = fread(part, 1, sizeof part, file)) > 0;) text.append(part, n); fclose(file); }
  return text;
}
// Whole or not at all: whoever reads it meanwhile has the old one.
inline bool writeFile(const std::string &path, const std::string &text) {
  const std::string part = path + ".part";
  FILE *file = fopen(part.c_str(), "wb");
  if (!file) return false;
  const bool wrote = fwrite(text.data(), 1, text.size(), file) == text.size();
  return fclose(file) == 0 && wrote && rename(part.c_str(), path.c_str()) == 0;
}
// When a file is not what it was: its time to the nanosecond, its length and its number.
struct Watch {
  std::string path, was;
  bool changed() {
    struct stat s; char text[96] = "none";
    if (stat(path.c_str(), &s) == 0) snprintf(text, sizeof text, "%lld.%09ld %lld %lld", (long long)s.st_mtim.tv_sec, (long)s.st_mtim.tv_nsec, (long long)s.st_size, (long long)s.st_ino);
    if (was == text) return false;
    return was = text, true;
  }
};

// ---- PNG, stored (for a picture to look at) ----
inline bool writePng(const std::string &path, const uint32_t *pixels, int width, int height) {
  static uint32_t table[256];
  if (!table[1]) for (uint32_t i = 0; i < 256; i++) { uint32_t c = i; for (int k = 0; k < 8; k++) c = c & 1 ? 0xedb88320u ^ c >> 1 : c >> 1; table[i] = c; }
  std::string raw, out("\x89PNG\r\n\x1a\n", 8);
  for (int y = 0; y < height; y++) { raw += '\0'; for (int x = 0; x < width; x++) raw.append((const char *)&pixels[(size_t)y * width + x], 3); }
  auto big = [](uint32_t v) { return std::string{(char)(v >> 24), (char)(v >> 16), (char)(v >> 8), (char)v}; };
  auto chunk = [&](const char *type, const std::string &data) {
    const std::string body = std::string(type, 4) + data;
    uint32_t c = ~0u; for (unsigned char b : body) c = table[(c ^ b) & 255] ^ c >> 8;
    out += big((uint32_t)data.size()) + body + big(~c);
  };
  std::string z("\x78\x01", 2);
  for (size_t at = 0; at < raw.size(); at += 65535) {
    const size_t n = std::min<size_t>(65535, raw.size() - at);
    z += (char)(at + n == raw.size()), z += (char)(n & 255), z += (char)(n >> 8), z += (char)(~n & 255), z += (char)(~n >> 8 & 255), z.append(raw, at, n);
  }
  uint32_t a = 1, b = 0; for (unsigned char c : raw) a = (a + c) % 65521, b = (b + a) % 65521;
  z += big(b << 16 | a);
  chunk("IHDR", big((uint32_t)width) + big((uint32_t)height) + std::string("\x08\x02\0\0\0", 5)), chunk("IDAT", z), chunk("IEND", "");
  return writeFile(path, out);
}
} // namespace bench

#ifdef __wasm__
#include <poll.h>
#include <tina.h>
namespace bench {
inline int run(App &app, const char *title, int width, int height) {
  tina_window window;
  if (tina_window_open(&window, title, (uint32_t)width, (uint32_t)height) != 0) return perror(title), 1;
  app.canvas.size(width, height), app.sized();
  bool shown = true, moving = false, resized = false; uint64_t named = 0; double given = 0; // a frame on the card is given to the window and the next waits until it is seen
  const std::string device = readFile(std::string(getenv("HOME") ? getenv("HOME") : "") + "/.config/tina/device"); // where windows are composed by the processors, they take rows alone
  app.canvas.window = device.find("cpu") == std::string::npos;
  for (double last = now();;) {
    pollfd ready = {window.events, POLLIN, 0};
    tina_record records[64];
    for (int wait = given > 0 ? 8 : app.stale ? 0 : moving ? 12 : 250; poll(&ready, 1, wait) > 0; wait = 0) {
      const int got = tina_window_read_contacts(&window, records, 64);
      if (got < 0) return perror("events"), 1;
      if (got == 0) break;
      for (int i = 0; i < got; i++) {
        const tina_record &r = records[i];
        const V2 at = {(float)r.x, (float)r.y};
        if (r.type == DOLLY_ARETHA_CLOSE) return fputs("closed by the window manager\n", stderr), tina_window_close(&window), 0;
        if (r.type == DOLLY_ARETHA_POINTER) app.touch((int)r.a, r.action == DOLLY_ARETHA_PRESS ? 'd' : r.action == DOLLY_ARETHA_RELEASE ? 'u' : 'm', at);
        if (r.type == DOLLY_ARETHA_SCROLL) app.wheel(at, (float)r.y / (r.action == 0 ? 100000.0f : 1000.0f));
        if (r.type == DOLLY_ARETHA_KEY && r.action != DOLLY_ARETHA_RELEASE) app.key(std::string((const char *)r.data, r.key_length));
        if (r.type == DOLLY_ARETHA_FRAME) app.canvas.seen++;
        if (r.type == DOLLY_ARETHA_FRAME && given > 0) app.canvas.shown = now() - given, given = 0;
        if (r.type == DOLLY_ARETHA_SHOWN) shown = r.action != 0, app.stale = true;
        if (r.type == DOLLY_ARETHA_RESIZE && r.x > 0 && r.y > 0) {
          if (r.a > 0) app.canvas.scale = (float)r.a / 1000;
          // The card's buffer has the old size until the next frame: that frame says both.
          if (named) window.width = (uint32_t)r.x, window.height = (uint32_t)r.y, resized = true;
          else if (tina_window_resize(&window, (uint32_t)r.x, (uint32_t)r.y) != 0) return perror("size"), 1;
          app.canvas.size(r.x, r.y), app.sized(), app.stale = true, given = 0;
        }
      }
    }
    const double time = now();
    moving = app.tick(time - last), last = time;
    if (given > 0 && time - given > 0.25) given = 0;
    if (!app.stale || !shown || given > 0) continue;
    app.stale = false, app.canvas.surface = 0, app.draw();
    if (resized || app.canvas.surface != named) {
      char line[96]; named = app.canvas.surface, resized = false;
      snprintf(line, sizeof line, "size %u %u\nsurface %llu", window.width, window.height, (unsigned long long)named);
      if (tina_window_command(&window, line) != 0) return perror("surface"), 1;
    }
    if (named) { tina_window_damage(&window, 0, 0, window.width, window.height), given = now(); continue; }
    if (tina_window_rows(&window, 0, window.height, app.canvas.pixels.data()) != 0) return perror("frame"), 1;
    tina_window_damage(&window, 0, 0, window.width, window.height);
  }
}
} // namespace bench
#else
namespace bench {
// The script: "size W H SCALE", "d ID X Y", "m ID X Y", "u ID X Y", "key NAME", "wait SECONDS", "shot FILE.png", a line each.
inline int run(App &app, const char *, int width, int height) {
  app.canvas.size(width, height), app.sized();
  char line[512], word[256];
  auto step = [&](double seconds) { for (double t = 0; t < seconds; t += 1 / 60.0) app.tick(1 / 60.0); };
  while (fgets(line, sizeof line, stdin)) {
    int id; float x, y, s;
    if (sscanf(line, "size %f %f %f", &x, &y, &s) == 3) app.canvas.scale = s, app.canvas.size((int)x, (int)y), app.sized();
    else if (strchr("dmu", line[0]) && sscanf(line + 1, " %d %f %f", &id, &x, &y) == 3) app.touch(id, line[0], {x, y}), step(1 / 60.0);
    else if (sscanf(line, "key %255s", word) == 1) app.key(word);
    else if (sscanf(line, "wait %f", &x) == 1) step(x);
    else if (sscanf(line, "shot %255s", word) == 1) {
      const double began = now();
      app.draw();
      fprintf(stderr, "%s: drawn in %.0f ms\n", word, (now() - began) * 1000);
      if (!writePng(word, app.canvas.pixels.data(), app.canvas.width, app.canvas.height)) return perror(word), 1;
    }
  }
  return 0;
}
} // namespace bench
#endif
