// snow-globe: a globe one takes in the hand and shakes. A village in water behind real glass; the snow follows the hand,
// sinks and lies on roofs; and what the visitor writes or cuts out stands in it.
#include <array>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include "globe.hpp"
#include "own.hpp"
#include "sound.hpp"
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_JPEG
#define STBI_NO_THREAD_LOCALS
#include "stb_image.h"
#ifdef __wasm__
#include <dolly/touch.h>
#endif
using namespace globe;
extern char **environ;
using bench::V2; using bench::V3;

struct Quat { float x = 0, y = 0, z = 0, w = 1; };
static Quat operator*(Quat a, Quat b) { return {a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x, a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z}; }
static Quat about(V3 n, float a) { const float s = sinf(a / 2); return {n.x * s, n.y * s, n.z * s, cosf(a / 2)}; }
static V3 turned(Quat q, V3 v) { const V3 u{q.x, q.y, q.z}, c = cross(u, v) + v * q.w; return v + cross(u, c) * 2.0f; }
static V3 back(Quat q, V3 v) { return turned({-q.x, -q.y, -q.z, q.w}, v); }
template <class A> static void put(A &to, V3 v, float w) { to[0] = v.x, to[1] = v.y, to[2] = v.z, to[3] = w; }

// What stands in the globe and which scene it is, for the page that keeps it (public/main.mjs): `snow-globe keep` says it.
static const char *const KEPT = "/usr/share/snow-globe/kept", *const SHOWN = "/tmp/snow-globe-shown";

struct Keepsake : App {
  Globe globe; Sound sound; Own own; bool warm = false, works = true, narrow = false, writing = false, figures = false; std::vector<uint32_t> over; double clock = 0, quiet = 0; float dt = 1 / 60.0f, owed = 0; uint32_t frames = 0; int rate = 0; double rated = 0;
  // The hand: where it holds the globe, or how far it has turned the foot. World places, the ball's middle at rest at 0.
  V3 at{}, go{}, aim{}, lag{}, twist{0, 1.8f, 0}; float yaw = 0, wound = 0, clicked = 0, tilt = 0, tilting = 0, storm = 1.0f, close = 0, closeTo = 0, hush = 0; V3 knock{}; float knocked = 0;
  struct Finger { char what; V2 from, last; V3 off; double since; bool moved; }; std::map<int, Finger> fingers; bool shaken = false, turnedOnce = false; float apart = 0;
  struct Button { std::string name; float x, y, w, h; }; std::vector<Button> buttons, keys; Button pane{}; std::string said; double saidFor = 0; int scene = 0; std::vector<Thing> things;
  V3 eye{}, ahead{}, right{}, up{}; float focal = 1, midY = 0; bool dirty = true; pid_t offer = 0;

  // ---- What stands in it ----
  void add(Kind kind, float x, float z, float turn, V3 size, uint32_t tint, float seed, float up = 0) {
    Thing t = {}; put(t.at, {x, Globe::ground(x, z) + up, z}, turn), put(t.size, size, (float)kind); const auto part = [&](int s) { const float c = (float)(tint >> s & 255) / 255; return c * c; }; put(t.tint, {part(16), part(8), part(0)}, seed); things.push_back(t);
  }
  void lamp(int i, float x, float up, float z, V3 power) { put(globe.frame.lamps[i].at, {x, Globe::ground(x, z) + up * Globe::K, z}, 0), put(globe.frame.lamps[i].power, power, 0); }
  void firs(std::initializer_list<std::array<float, 4>> list) { float n = 0; for (auto &a : list) add(FIR, a[0], a[1], n, {a[2], a[3], 0}, 0, n * 1.7f), n++; }
  void furnish() {
    things.clear(); const V3 warmth{0.085f, 0.044f, 0.0145f}; const float low = -0.02f; const bool mine = own.there;
    if (scene == 0) {
      add(CHURCH, -0.18f, -0.50f, 0.25f, {0.062f, 0.095f, 0.105f}, 0xc9bda8, 0.9f, low), add(HOUSE, 0.27f, -0.32f, -0.35f, {0.080f, 0.125f, 0.095f}, 0xe0c79a, 0.2f, low), add(HOUSE, -0.55f, -0.08f, 0.75f, {0.075f, 0.064f, 0.105f}, 0xd9a07a, 0.3f, low), add(HOUSE, 0.58f, 0.04f, -0.85f, {0.080f, 0.126f, 0.090f}, 0xb9c4b4, 0.5f, low), add(HOUSE, -0.40f, 0.35f, 1.0f, {0.070f, 0.063f, 0.090f}, 0xe6dcc4, 0.1f, low);
      add(TREE, 0.04f, 0.10f, 0, {0.115f, 0.30f, 0.1f}, 0, 1.3f); firs({{-0.48f, -0.46f, 0.085f, 0.26f}, {0.08f, -0.70f, 0.08f, 0.27f}, {0.55f, -0.42f, 0.085f, 0.28f}, {0.74f, -0.24f, 0.06f, 0.17f}, {-0.76f, 0.16f, 0.06f, 0.18f}, {0.74f, 0.32f, 0.055f, 0.16f}, {-0.70f, -0.36f, 0.06f, 0.17f}, {0.56f, 0.50f, 0.04f, 0.11f}});
      add(POST, -0.19f, 0.02f, 0.1f, {0, 0.135f, 0}, 0, 0), add(POST, 0.28f, -0.03f, 0.7f, {0, 0.135f, 0}, 0, 0); if (!mine) add(POST, 0.27f, 0.36f, 0.3f, {0, 0.135f, 0}, 0, 0), add(SNOWMAN, 0.12f, 0.56f, 0.2f, {}, 0, 0);
      lamp(0, 0.04f, 0.16f, 0.32f, V3{0.075f, 0.036f, 0.0135f}), lamp(1, 0.27f, 0.149f, 0.36f, warmth), lamp(2, -0.19f, 0.149f, 0.02f, warmth), lamp(3, 0.28f, 0.149f, -0.03f, warmth), lamp(4, -0.08f, 0.10f, -0.26f, warmth * 0.7f), lamp(5, -0.40f, 0.08f, 0.12f, warmth * 0.5f);
    } else if (scene == 1) {
      add(HOUSE, 0.02f, -0.10f, 0.45f, {0.115f, 0.075f, 0.135f}, 0x7a4a2c, 0.3f, low); firs({{-0.42f, -0.28f, 0.115f, 0.36f}, {-0.66f, -0.05f, 0.08f, 0.23f}, {-0.20f, -0.55f, 0.11f, 0.34f}, {0.18f, -0.66f, 0.10f, 0.33f}, {0.46f, -0.40f, 0.12f, 0.38f}, {0.68f, -0.08f, 0.09f, 0.26f}, {0.52f, 0.22f, 0.07f, 0.19f}, {-0.50f, 0.26f, 0.075f, 0.21f}, {-0.70f, 0.24f, 0.05f, 0.14f}, {0.70f, 0.34f, 0.05f, 0.14f}, {-0.48f, -0.62f, 0.07f, 0.22f}, {0.02f, -0.78f, 0.07f, 0.20f}, {0.72f, -0.36f, 0.06f, 0.19f}, {-0.36f, 0.52f, 0.045f, 0.12f}});
      if (!mine) add(SNOWMAN, 0.30f, 0.42f, -0.2f, {}, 0, 0), add(POST, -0.12f, 0.36f, 0.4f, {0, 0.135f, 0}, 0, 0); add(POST, 0.34f, 0.10f, 0.7f, {0, 0.135f, 0}, 0, 0);
      lamp(0, 0.10f, 0.07f, 0.20f, warmth), lamp(1, -0.12f, 0.149f, 0.36f, warmth), lamp(2, 0.34f, 0.149f, 0.10f, warmth), lamp(3, -0.24f, 0.07f, -0.02f, warmth * 0.7f), lamp(4, 0.27f, 0.07f, -0.17f, warmth * 0.6f), lamp(5, 0.02f, 0.36f, -0.1f, warmth * 0.1f);
    } else {
      add(BEACON, -0.16f, -0.44f, 0, {}, 0, 0, low), add(HOUSE, 0.18f, -0.34f, -0.2f, {0.070f, 0.066f, 0.095f}, 0xa8402c, 0.3f, low), add(HOUSE, -0.50f, 0.02f, 0.9f, {0.065f, 0.062f, 0.085f}, 0xd8b04c, 0.4f, low), add(HOUSE, 0.52f, 0.02f, -0.7f, {0.065f, 0.120f, 0.080f}, 0x5d8296, 0.2f, low), add(HOUSE, 0.10f, 0.08f, 0.15f, {0.060f, 0.060f, 0.070f}, 0xe0d6c0, 0.5f, low);
      firs({{0.50f, -0.46f, 0.07f, 0.2f}, {-0.56f, -0.42f, 0.07f, 0.2f}, {0.72f, 0.26f, 0.05f, 0.14f}, {-0.72f, 0.24f, 0.05f, 0.14f}}); add(POST, -0.20f, 0.14f, 0.2f, {0, 0.135f, 0}, 0, 0), add(POST, 0.34f, 0.20f, 0.2f, {0, 0.135f, 0}, 0, 0); if (!mine) add(SNOWMAN, -0.12f, 0.50f, 0.2f, {}, 0, 0);
      lamp(0, -0.16f, 0.388f, -0.36f, V3{0.20f, 0.13f, 0.055f}), lamp(1, -0.20f, 0.149f, 0.14f, warmth), lamp(2, 0.34f, 0.149f, 0.20f, warmth), lamp(3, 0.12f, 0.06f, 0.30f, warmth * 0.5f), lamp(4, 0.20f, 0.06f, -0.12f, warmth * 0.5f), lamp(5, -0.36f, 0.06f, 0.16f, warmth * 0.4f);
    }
    if (mine) { for (Lamp &l : globe.frame.lamps) for (int i = 0; i < 3; i++) l.power[i] *= 0.45f; const float half = 0.62f; add(OWN, 0, 0.54f, 0, {}, 0, 0, 0.034f); globe.frame.own[0] = half / Globe::K, globe.frame.own[1] = half / Globe::K, globe.frame.own[2] = 0.020f; lamp(1, 0.18f, 0.20f, 0.80f, warmth * 0.75f), lamp(5, -0.22f, 0.20f, 0.80f, warmth * 0.75f); }
    globe.fresh = true;
  }
  void keep() const { if (!writeFile(KEPT, "scene " + std::to_string(scene) + "\n" + own.text())) perror(KEPT); }
  void recall() { const std::string was = readFile(KEPT); if (sscanf(was.c_str(), "scene %d", &scene) != 1 || scene < 0 || scene > 2) scene = 0; const size_t at = was.find('\n'); if (at == std::string::npos) return; const std::string mine = was.substr(at + 1); own.read(mine.substr(0, mine.find('\n'))); }
  void place() { // what was written or drawn goes in, and the storm hides the hands that do it
    own.there = own.any(); if (own.there) globe.own(own.field(0.62f / Globe::K * 2 / Own::W)); writing = false, shaken = true, lastShake = clock, storm = 1.25f, twist = {0, 2.2f, 0}, yaw = wound = 0, sound.swash(0.6f, 0), furnish(), layout(), keep();
  }

  // ---- The page ----
  bool phone() const { return canvas.scale > 1.9f || (float)std::min(canvas.width, canvas.height) / canvas.scale < 500; }
  void sized() override { narrow = canvas.height > canvas.width; layout(); }
  void layout() {
    dirty = true, buttons.clear(), keys.clear(); const std::vector<std::string> names = writing ? std::vector<std::string>{"Back", "Clear", "Into the snow"} : std::vector<std::string>{"Your own", "Scene", closeTo > 0.5f ? "Farther" : "Closer", "Picture"}; const float W = (float)canvas.width, H = (float)canvas.height, gap = css(6), h = css(phone() ? 44 : 54), w = std::min(css(phone() ? 116 : 200), (W - gap * (float)(names.size() + 1)) / (float)names.size()); float x = W - (w + gap) * (float)names.size(); for (auto &n : names) buttons.push_back({n, x, gap, w, h}), x += w + gap;
    if (!writing) return; const std::vector<std::string> rows{"QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"}; const float side = std::min({css(74), (W - gap * 11) / 10, (H * 0.40f) / 4}), tall = narrow ? side * 1.25f : side, foot = css(phone() && !narrow ? 34 : 80); float y = H - foot - (tall + gap) * 4;
    pane = {"", 0, h + gap * 3, std::min(W - css(24), css(900)), 0}, pane.x = (W - pane.w) / 2, pane.h = y - gap * 2 - pane.y;
    for (size_t r = 0; r < 4; r++) { std::vector<std::string> list; if (r < 3) for (char c : rows[r]) list.push_back(std::string(1, c)); if (r == 1) list.push_back("Å"); if (r == 2) list.insert(list.end(), {"Ä", "Ö", "&"}); if (r == 3) list = {"♥", "★", "Space", "Rub out"}; float all = -gap; const auto wide = [&](const std::string &k) { return k == "Space" ? side * 3.2f : k == "Rub out" ? side * 2.6f : side; }; for (auto &k : list) all += wide(k) + gap; float at = (W - all) / 2; for (auto &k : list) keys.push_back({k, at, y, wide(k), tall}), at += wide(k) + gap; y += tall + gap; }
  }
  static bool on(const Button &b, V2 p) { return p.x >= b.x && p.y >= b.y && p.x < b.x + b.w && p.y < b.y + b.h; }
  void say(const std::string &t, double s = 5) { said = t, saidFor = s, dirty = true; }
  void help(const std::string &text) { const float s = css(phone() ? 17 : 30), most = (float)canvas.width - css(28); std::vector<std::string> lines{""}; for (size_t at = 0; at < text.size();) { size_t to = text.find(' ', at); if (to == std::string::npos) to = text.size(); const std::string word = text.substr(at, to - at); if (!lines.back().empty() && Canvas::textWidth(lines.back() + " " + word, s) > most) lines.push_back(word); else lines.back() += (lines.back().empty() ? "" : " ") + word; at = to + 1; } float y = (float)canvas.height - css(10) - s * 1.4f * (float)lines.size(); for (auto &l : lines) { const float w = Canvas::textWidth(l, s), x = ((float)canvas.width - w) / 2; canvas.fill(x - css(8), y - css(3), w + css(16), s * 1.4f, GROUND, 0.72f), canvas.text(x, y, l, s, INK), y += s * 1.4f; } }
  void label(const Button &b, bool lit, float size) { canvas.fill(b.x, b.y, b.w, b.h, lit ? YELLOW : GROUND), canvas.frame(b.x, b.y, b.w, b.h, YELLOW, std::max(1.0f, roundf(canvas.scale))); const float big = css(size), s = std::min(big, big * (b.w - css(6)) / Canvas::textWidth(b.name, big)); canvas.text(b.x + (b.w - Canvas::textWidth(b.name, s)) / 2, b.y + (b.h - s) / 2, b.name, s, lit ? GROUND : YELLOW); }
  void ringAt(V2 p, float r, const std::string &word) { std::vector<V2> ring; for (int i = 0; i < 48; i++) ring.push_back(p + V2{cosf((float)i * PI / 24), sinf((float)i * PI / 24)} * r); canvas.line(ring, css(3), YELLOW, true); const float s = css(phone() ? 18 : 30), w = Canvas::textWidth(word, s); const float x = std::clamp(p.x - w / 2, css(10), (float)canvas.width - w - css(10)), y = p.y - s * 0.55f; canvas.fill(x - css(8), y - css(4), w + css(16), s + css(8), GROUND, 0.75f), canvas.text(x, y, word, s, YELLOW); }
  static constexpr float PI = 3.14159265f;
  void paint() { // what lies over the picture, only when it changes
    canvas.pixels = over; if (!works) { std::fill(canvas.pixels.begin(), canvas.pixels.end(), GROUND); help("The snow globe is lit by the graphics card, and that did not work here: " + globe.card.why); return; }
    if (writing) { std::fill(canvas.pixels.begin(), canvas.pixels.end(), 0xc8000000u | (GROUND & 0xffffff)); canvas.fill(pane.x, pane.y, pane.w, pane.h, rgb(0x1a1e2a), 0.9f), canvas.frame(pane.x, pane.y, pane.w, pane.h, YELLOW, css(1.5f)); const float m = css(16); if (!own.word.empty()) own.ink(canvas, pane.x + m, pane.y + m, pane.w - m * 2, pane.h - m * 2 - pane.h * 0.18f, pane.h * 0.5f, YELLOW); else if (own.brought && own.any()) own.ink(canvas, pane.x + m, pane.y + m, pane.w - m * 2, pane.h - m * 2, pane.h * 0.5f, YELLOW); else if (own.line.size() > 1) { if (drawing) canvas.line(own.line, css(4), YELLOW); else canvas.polygon({own.line}, YELLOW); } else { const std::string t = "Draw here"; const float s = css(phone() ? 24 : 36); canvas.text(pane.x + (pane.w - Canvas::textWidth(t, s)) / 2, pane.y + pane.h / 2 - s / 2, t, s, QUIET); } for (auto &k : keys) label(k, false, phone() ? 20 : 26); }
    for (auto &b : buttons) label(b, b.name == "Into the snow" && own.any(), phone() ? 16 : 27);
    if (writing) help("Type a word, or draw a figure in one go. It will stand in the snow, in gold."); else if (!said.empty()) help(said); else help(closeTo > 0.5f ? "Drag: the globe turns. Tap the glass: the snow leaps up." : "Shake it. Tap the glass. Turn the wooden foot: it plays, and something flies.");
    if (!writing && close == 0 && closeTo == 0 && clock > 2.5) { if (!shaken && wound <= 0) ringAt(page({0, 0.42f, 0.9f}), css(narrow ? 62 : phone() ? 40 : 70), "shake me"); else if (!turnedOnce && clock > lastShake + 6) ringAt(page({0, phone() && !narrow ? -0.80f : -0.93f, 0.92f}), css(narrow ? 46 : phone() ? 34 : 60), "turn me"); }
    if (figures) { char t[120]; snprintf(t, sizeof t, "%d frames a second; from its start: still shown %.0f ms, first picture asked for %.0f ms", rate, (times[1] - times[0]) * 1000, (times[2] - times[0]) * 1000); canvas.text(css(8), css(70), t, css(phone() ? 11 : 16), YELLOW); }
  }
  double lastShake = 0; bool drawing = false, ringed = false;
  // The globe's first picture as it was once made, until the card is ready: laid where the globe will stand.
  // The first frame is answered at once; the answer to the second says that the first is on the screen.
  bool told = false; double stood = 0, times[3] = {now()}; int seen = 0; int stillW = 0, stillH = 0; bool bare = false;
  void still() {
    const char *path = narrow ? "/usr/share/snow-globe/upright.jpg" : "/usr/share/snow-globe/wide.jpg"; int w, h, parts; unsigned char *from = stbi_load(path, &w, &h, &parts, 3); if (!from) perror(path); over = canvas.pixels; const int W = canvas.width, H = canvas.height;
    if (from) { const float k = narrow ? (float)w / (float)W : (float)h / (float)H, mid = narrow ? 0.47f : 0.52f; over.resize((size_t)W * H);
      for (int y = 0; y < H; y++) { const float v = std::clamp(mid * (float)h + ((float)y - mid * (float)H) * k, 0.0f, (float)h - 1.01f); const int j = (int)v, b = (int)((v - (float)j) * 256); for (int x = 0; x < W; x++) { const float u = std::clamp((float)w / 2 + ((float)x - (float)W / 2) * k, 0.0f, (float)w - 1.01f); const int i = (int)u, a = (int)((u - (float)i) * 256); const unsigned char *p = from + (j * w + i) * 3, *q = p + w * 3; const auto part = [&](int c) { return (uint32_t)(((p[c] * (256 - a) + p[c + 3] * a) * (256 - b) + (q[c] * (256 - a) + q[c + 3] * a) * b) >> 16); }; over[(size_t)y * W + x] = 0xff000000u | part(2) << 16 | part(1) << 8 | part(0); } }
      stbi_image_free(from); paint(), over = canvas.pixels; }
    stood = now(), seen = canvas.seen, stillW = W, stillH = H, dirty = true;
  }
  void show() {
    if (!warm) { warm = true, works = globe.begin(260000), clock = quiet = 0, owed = 0; if (works && own.there) globe.own(own.field(0.62f / Globe::K * 2 / Own::W)); if (works) furnish(); } if (clock > 2.5 && !ringed) ringed = dirty = true; if (dirty) { dirty = false, over.assign((size_t)canvas.width * canvas.height, 0); if (!bare) paint(), over.swap(canvas.pixels); }
    auto &f = globe.frame; const float W = (float)canvas.width, H = (float)canvas.height, k = close * close * (3 - 2 * close), D = 6.0f + (1.95f - 6.0f) * k, wide = narrow ? W * 0.44f * 6 : H * 0.335f * 6, tight = narrow ? H * 0.52f : H * 0.86f;
    focal = wide * powf(tight / wide, k); eye = {0, 0.62f + (0.12f - 0.62f) * k, D}; ahead = unit(V3{0, (narrow ? -0.20f : -0.17f) + 0.05f * k, 0} - eye), right = unit(cross(ahead, {0, 1, 0})), up = cross(right, ahead), midY = H * (narrow ? 0.47f : 0.52f); if (k > 0) midY += (H * 0.5f - midY) * k;
    put(f.cam, eye, focal), put(f.ahead, ahead, 0), put(f.right, right, W / 2), put(f.up, up, midY); const Quat q = pose(); put(f.at, at, 0), f.turn[0] = q.x, f.turn[1] = q.y, f.turn[2] = q.z, f.turn[3] = q.w;
    const float flick = 1 + 0.05f * sinf((float)clock * 9.1f) * sinf((float)clock * 3.7f); put(f.candle, narrow ? V3{-0.44f, -0.92f, 2.35f} : V3{-1.75f, -0.18f, -0.7f}, narrow ? flick * 0.62f : flick); const bool moving = length2(go) > 1e-5f || fabsf(close - closeTo) > 0.002f || hush > 0; const bool turning = fabsf(turnedBy) > 1e-5f; f.mood[0] = (float)clock, f.mood[1] = storm, f.mood[2] = moving ? 0.6f : turning ? 0.4f : 0.10f, f.mood[3] = fabsf(close - closeTo) > 0.0f ? 0.6f : 0.12f; turnedBy = 0, hush = std::max(0.0f, hush - dt); f.sleigh[0] = angle, f.sleigh[1] = 0.40f + 0.025f * sinf((float)clock * 1.3f), f.sleigh[2] = flying * flying * (3 - 2 * flying) * 1.45f, f.sleigh[3] = (float)clock * 9;
    put(f.down, back(q, {0, -1, 0}), std::min(owed, 1 / 15.0f)), owed = 0, put(f.slosh, back(q, most(lag, 2.5f)), 0), put(f.swirl, back(q, most(twist, 3.5f)), 0), lag = twist = {}, put(f.knock, knock, knocked), knocked = knocked > 0.05f ? knocked * expf(-4.5f * dt) : 0; f.pane[0] = narrow ? 0.12f : 0.33f, f.pane[1] = narrow ? 0.27f : 0.10f, f.pane[2] = narrow ? 0.055f : 0.085f, f.pane[3] = narrow ? 0.09f : 0.14f; f.tune[1] = narrow ? -0.10f : -0.33f, f.tune[2] = narrow ? 0.40f : 0.20f, f.tune[3] = 0.0045f;
    f.page[3] = (uint32_t)things.size(); std::copy(things.begin(), things.end(), f.things); canvas.surface = works ? globe.shoot(over, canvas.width, canvas.height) : 0; if (works && !globe.card.well()) works = false, dirty = true;
  }
  void draw() override {
#ifdef __wasm__
    if (!warm && (stillW != canvas.width || stillH != canvas.height)) still(); if (!warm && now() - stood < 1.0 && canvas.seen < seen + 2) { canvas.pixels = over; return; } if (!warm) times[1] = now();
#endif
    const bool first = !warm; frames++; show(); if (first) times[2] = now(); if (!told && (!works || globe.frames > 2)) told = writeFile(SHOWN, "\n"); if (!canvas.surface) canvas.pixels = over; }
  static V3 most(V3 a, float n) { const float l = sqrtf(length2(a)); return l > n ? a * (n / l) : a; }
  static float length2(V3 a) { return dot(a, a); }
  Quat pose() const { return about({0, 0, 1}, tilt) * about({0, 1, 0}, yaw); }
  V2 page(V3 w) const { const V3 d = w - eye; const float z = std::max(dot(d, ahead), 0.1f); return {(float)canvas.width / 2 + dot(d, right) * focal / z, midY - dot(d, up) * focal / z}; }
  V3 ray(V2 p) const { return unit(ahead * focal + right * (p.x - (float)canvas.width / 2) + up * (midY - p.y)); }
  V3 world(V2 p) const { const V3 d = ray(p); return eye + d * (-eye.z / d.z); } // on the upright plane through the ball's middle

  // ---- The hand ----
  void press(const std::string &name) {
    if (name == "Your own") writing = true, fingers.clear(); else if (name == "Back") writing = false; else if (name == "Clear") own.word.clear(), own.line.clear(); else if (name == "Into the snow") { if (own.any()) return place(); own.there = false; return place(); }
    else if (name == "Scene") scene = (scene + 1) % 3, storm = 1.1f, twist = {0, -2, 0}, sound.swash(0.5f, 0), furnish(), keep(); else if (name == "Closer") closeTo = 1; else if (name == "Farther") closeTo = 0; else if (name == "Picture") picture();
    layout();
  }
  void strike(const std::string &k) { if (k == "Rub out") own.rub(); else own.type(k == "Space" ? " " : k); sound.glass(0.12f, 0), dirty = true; }
  void touch(int id, char phase, V2 p) override {
    quiet = 0; if (phase == 'd') {
      for (auto &b : buttons) if (on(b, p)) return sound.click(), press(std::string(b.name)); if (writing) { for (auto &k : keys) if (on(k, p)) return strike(k.name); if (on(pane, p)) own.word.clear(), own.line = {p}, own.brought = false, drawing = dirty = true, fingers[id] = {'p', p, p, {}, clock, false}; return; }
      const V3 w = world(p) - at; Finger f{'g', p, p, at - world(p), clock, false}; if (closeTo > 0.5f) f.what = 'y'; else if (w.y < -0.68f && w.y > -1.35f && fabsf(w.x) < 1.15f) f.what = 't'; fingers[id] = f; if (f.what == 'g') aim = at; if (fingers.size() == 2) apart = spread(); return; }
    const auto it = fingers.find(id); if (it == fingers.end()) return; Finger &f = it->second; if (length(p - f.from) > css(9)) f.moved = true;
    if (phase == 'm') {
      if (f.what == 'p') { if (length(p - own.line.back()) > css(3)) own.line.push_back({std::clamp(p.x, pane.x, pane.x + pane.w), std::clamp(p.y, pane.y, pane.y + pane.h)}), dirty = true; return; }
      const V2 d = p - f.last; f.last = p; if (fingers.size() == 2) { const float now = spread(); if (now > apart * 1.25f && closeTo < 0.5f) closeTo = 1, layout(); if (now < apart * 0.8f && closeTo > 0.5f) closeTo = 0, layout(); return; }
      if (f.what == 'g' && f.moved) { aim = world(p) + f.off; aim = {std::clamp(aim.x, narrow ? -0.75f : -1.9f, narrow ? 0.75f : 1.9f), std::clamp(aim.y, 0.0f, 0.95f), 0}; if (!shaken) shaken = dirty = true; lastShake = clock; }
      if (f.what == 't' || f.what == 'y') { const float by = d.x / focal * (f.what == 'y' ? 2.2f : 5.4f); turnBy(by); if (f.what == 't') { wound = std::min(wound + fabsf(by) * 3.5f, 9.0f); if (!turnedOnce && wound > 0.3f) turnedOnce = dirty = true; else if (!shaken && wound > 0) dirty = dirty || clicked == 0; clicked += fabsf(by); if (clicked > 0.17f) clicked = 0, sound.click(); } }
      return; }
    if (f.what == 'p') { drawing = false, dirty = true; if (own.line.size() < 8) own.line.clear(); } else if (!f.moved && clock - f.since < 0.6) tap(p); fingers.erase(it); aim = at;
  }
  float spread() const { return fingers.size() < 2 ? 1 : length(fingers.begin()->second.last - std::next(fingers.begin())->second.last); }
  float turnedBy = 0; void turnBy(float a) { yaw += a, turnedBy += a, twist.y -= a * 0.55f; } // the water stays behind
  bool held() const { for (auto &[id, f] : fingers) if (f.what == 'g' && f.moved) return true; return false; }
  void tap(V2 p) { const V3 d = ray(p), o = eye - at; const float b = dot(o, d), h = b * b - dot(o, o) + 1; if (h < 0) return; const V3 n = o + d * (-b - sqrtf(h)); knock = back(pose(), n * 0.55f + d * 0.35f), knocked = 1.0f, storm = std::max(storm, 0.18f), sound.glass(0.5f, n.x); if (saidFor > 0) saidFor = 0.01; }
  void wheel(V2, float by) override { quiet = 0; if (writing) return; const float to = by < 0 ? 1 : 0; if (to != closeTo) closeTo = to, layout(); }
  void key(const std::string &k) override { if (writing) { if (k == "BackSpace" || k == "Backspace") own.rub(), dirty = true; else if (k == "Return" || k == "Enter") press("Into the snow"); else if (k == "Escape") press("Back"); else if (k == "space" || k == "Space" || k == " ") strike("Space"); else if (Own::letters(k) == 1) strike(k); return; } if (k == "f") figures = !figures, dirty = true; }
  void picture() { // the page without its buttons, as a file
    std::vector<uint32_t> bare((size_t)canvas.width * canvas.height, 0), got(bare.size()); over.swap(bare), dirty = false, show(), over.swap(bare); dirty = true; if (!works || !globe.card.read(13, got.data(), got.size() * 4)) return say("The card did not give the picture back."); writePng("/tmp/snow-globe.png", got.data(), canvas.width, canvas.height); const char *args[] = {"download", "/tmp/snow-globe.png", nullptr}; posix_spawnp(&offer, "download", nullptr, nullptr, (char **)args, environ); say("Your picture is ready.", 8);
  }

  // ---- How it moves ----
  float angle = 2.2f, flying = 0; // the sleigh that is about while the foot plays
  float slid = 0, before = 0; void move(float t) {
    V3 push; if (held()) push = (aim - at) * 260 - go * 25; else { push = V3{-at.x * 40 - go.x * 11, -9, 0}; if (at.y <= 0 && go.y <= 0) push.y = 0; }
    const V3 had = go; go = go + push * t, at = at + go * t; if (at.y < 0) { at.y = 0; if (go.y < -0.35f) sound.set(std::min(-go.y * 0.4f, 1.0f)); go.y = go.y < -0.6f ? -go.y * 0.22f : 0; } if (!held() && at.y == 0 && fabsf(at.x) < 0.002f && fabsf(go.x) < 0.01f) at.x = 0, go = {};
    const V3 got = go - had; lag = lag - got * 0.9f, twist = twist + cross(V3{0, -0.45f, 0}, got) * 0.7f + V3{0, got.x * 0.30f, 0}; // what the water gets of it, until the next picture
    storm = std::min(storm + sqrtf(length2(got)) * 0.07f, 1.4f) * expf(-0.75f * t); if (storm < 0.004f) storm = 0; tilting += ((held() ? std::clamp(-go.x * 0.055f, -0.42f, 0.42f) : 0) - tilt) * 160 * t - tilting * 17 * t, tilt += tilting * t; if (!held() && at.y == 0 && go.x == 0 && fabsf(tilt) < 0.001f) tilt = tilting = 0;
  }
  bool tick(double seconds) override {
    reads(); dt = (float)std::min(seconds, 0.1); clock += dt, owed += dt, quiet += dt; for (float left = dt; left > 1e-5f;) { const float t = std::min(left, 1 / 240.0f); move(t), left -= t; } if (!held() && fabsf(tilt) > 0) hush = 0.05f;
    if (held() && go.x * before < 0 && fabsf(go.x) > 0.5f && clock - slid > 0.12) slid = (float)clock, sound.swash(std::min(fabsf(go.x) * 0.22f + storm * 0.2f, 1.0f), std::clamp(at.x, -1.0f, 1.0f)); if (fabsf(go.x) > 0.1f) before = go.x;
    close += (closeTo - close) * (1 - expf(-3.2f * dt)); if (close != closeTo && fabsf(close - closeTo) < 0.002f) close = closeTo, dirty = true; bool turned = false; for (auto &[id, f] : fingers) turned |= f.what == 't'; if (wound > 0 && !turned && !writing) { const float by = std::min(0.30f * dt, wound); wound -= by, dirty = dirty || (wound <= 0 && !shaken), turnBy(-by), tune(dt); }
    flying = std::clamp(flying + (wound > 0.25f && !turned ? dt * 0.45f : wound > 0.25f ? 0 : -dt * 0.6f), 0.0f, 1.0f), angle -= dt * 0.62f; if (angle < -PI) angle += 2 * PI;
    if (saidFor > 0 && (saidFor -= dt) <= 0) said.clear(), dirty = true; if (shaken && !turnedOnce && lastShake > 0 && clock > lastShake + 6 && !hinted) hinted = dirty = true; if (quiet > 40 && !writing) quiet = 0, storm = 0.9f, twist = {0, 2.4f, 0}; // left alone it snows again
    if (offer > 0 && waitpid(offer, nullptr, WNOHANG) == offer) offer = 0; if (clock - rated > 1) { rate = (int)lround(frames / (clock - rated)), frames = 0, rated = clock; if (figures) dirty = true; } return stale = true;
  }
  bool hinted = false;
  // Stille Nacht (Gruber, 1818): semitones above C, and how many eighths; under it the chord's notes, one an eighth.
  size_t note = 0; float beat = 0; int eighth = 0; void tune(float t) {
    static const float song[][2] = {{7, 3}, {9, 1}, {7, 2}, {4, 6}, {7, 3}, {9, 1}, {7, 2}, {4, 6}, {14, 4}, {14, 2}, {11, 6}, {12, 4}, {12, 2}, {7, 6}, {9, 4}, {9, 2}, {12, 3}, {11, 1}, {9, 2}, {7, 3}, {9, 1}, {7, 2}, {4, 6}, {9, 4}, {9, 2}, {12, 3}, {11, 1}, {9, 2}, {7, 3}, {9, 1}, {7, 2}, {4, 6}, {14, 4}, {14, 2}, {17, 3}, {14, 1}, {11, 2}, {12, 6}, {16, 6}, {12, 2}, {7, 2}, {4, 2}, {7, 3}, {5, 1}, {2, 2}, {0, 12}};
    static const char chords[] = "CCCCGGCCFFCCFFCCGGCCCGCC"; static const float under[3][3] = {{-12, -5, 0}, {-17, -10, -5}, {-19, -12, -3}}; beat -= t; if (beat > 0) return; beat += 0.30f; static float left = 0; if (left <= 0) sound.tooth(song[note][0], 0.50f), left = song[note][1], note = (note + 1) % std::size(song); left--;
    const char c = chords[(size_t)(eighth / 6) % 24]; sound.tooth(under[c == 'C' ? 0 : c == 'G' ? 1 : 2][eighth % 3], eighth % 3 ? 0.13f : 0.24f), eighth = (eighth + 1) % 144;
  }
#ifdef __wasm__
  uint64_t hands = 0;
  void takeFingers() { if (dolly_touch_acquire(&hands) != 0) hands = 0; }
  void reads() { dolly_touch_record r[32]; for (int n; hands && (n = dolly_touch_read(hands, r, 32, 0)) > 0;) for (int i = 0; i < n; i++) if (r[i].phase != DOLLY_TOUCH_PRESS) touch((int)(r[i].id % 1000000) + 10, r[i].phase == DOLLY_TOUCH_DOWN ? 'd' : r[i].phase == DOLLY_TOUCH_MOVE ? 'm' : 'u', {(float)r[i].x, (float)r[i].y}); }
#else
  void reads() {}
#endif
};
#ifndef __wasm__
// The bench's script on the graphics card's tape; "swing X0 X1 Y SECONDS TIMES" shakes.
int main() {
  static Keepsake t; t.canvas.size(1600, 900), t.sized(); char line[512], word[256]; float x, y, s, z, n; int id; const auto step = [&] { t.tick(1 / 60.0), t.draw(); };
  while (fgets(line, sizeof line, stdin)) {
    if (sscanf(line, "size %f %f %f", &x, &y, &s) == 3) t.canvas.scale = s, t.canvas.size((int)x, (int)y), t.sized();
    else if (strchr("dmu", line[0]) && sscanf(line + 1, " %d %f %f", &id, &x, &y) == 3) t.touch(id, line[0], {x, y}), step();
    else if (sscanf(line, "swing %f %f %f %f %f", &x, &y, &z, &s, &n) == 5) { t.touch(1, 'd', {(x + y) / 2, z + 1}); for (float k = 0; k < s * n; k += 1 / 60.0f) t.touch(1, 'm', {(x + y) / 2 + (y - x) / 2 * sinf(k / s * 6.283f), z - 40}), step(); }
    else if (sscanf(line, "key %255s", word) == 1) t.key(word); else if (sscanf(line, "press %255[^\n]", word) == 1) t.press(word);
    else if (strncmp(line, "bare", 4) == 0) t.bare = true;
    else if (sscanf(line, "wait %f", &x) == 1) for (float n0 = 0; n0 < x; n0 += 1 / 60.0f) step();
    else if (sscanf(line, "shot %255s", word) == 1) t.globe.card.shot(word, t.canvas.width, t.canvas.height);
  }
}
#else
// What is kept, each time it changes, ended by a line "end"; "shown" once the globe is on the screen.
static int keeper() {
  struct stat was = {}, is; for (bool shown = false;; usleep(100000)) {
    if (!shown && access(SHOWN, F_OK) == 0) shown = true, puts("shown");
    if (stat(KEPT, &is) == 0 && (is.st_ino != was.st_ino || is.st_mtim.tv_sec != was.st_mtim.tv_sec || is.st_mtim.tv_nsec != was.st_mtim.tv_nsec)) was = is, printf("%send\n", readFile(KEPT).c_str());
    if (fflush(stdout) != 0) return 0;
  }
}
int main(int argc, char **argv) { if (argc > 1 && strcmp(argv[1], "keep") == 0) return keeper(); static Keepsake t; t.recall(); if (argc > 1) t.takeFingers(); t.sound.listen(); return bench::run(t, "Snow globe", 1200, 800); } // snow-globe fingers: with the page to itself it reads every finger
#endif
