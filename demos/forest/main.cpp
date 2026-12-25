// forest: every line a repository ever had, as a forest that was felled. forest FOLDER, with the files of demos/forest/weave.py.
#include "look.hpp"
#ifdef __wasm__
#include <dolly/touch.h>
#endif
#include <atomic>
#include <thread>
#include <sys/stat.h>
#include <unistd.h>
using namespace wood;
struct Mark { float x, y, w, h; uint32_t colour, letter; float size, dark; };
struct Frame { uint32_t page[4]; float cam[4], right[4], up[4], ahead[4], sun[4], grid[4], size[4], tune[4], mood[4]; uint32_t at[4], word[64]; };
template <class A> static void put(A &to, V3 v, float w) { to[0] = v.x, to[1] = v.y, to[2] = v.z, to[3] = w; }
static float ease(float a, float b, float x) { x = std::clamp((x - a) / (b - a), 0.0f, 1.0f); return x * x * (3 - 2 * x); }
static float nearest(float a) { return a - 2 * PI * roundf(a / (2 * PI)); }

struct Forest : App {
  History had; Card card; Frame f = {}; bool works = false, begun = false; std::string wrong;
  // The eye: what it looks at, how far off it is and which way is up on the page.
  struct Eye { float x = 0, y = 0, far = 900, turn = 0; } eye, from, to, first; float flying = 1, flight = 1, lift = 0, tilt = 0; bool pitched = false; float low = 0; // low: 1 at the ground, as it begins
  float day = 0, daySet = 0; bool growing = true; double clock = 0, still = 0; uint32_t frames = 0; int gathered = 0, spp = 3, hover = -1; float shown = -1, slow = 0; V2 pointer{-1, -1};
  std::vector<Mark> panels, boxes, letters; std::vector<std::array<float, 4>> sparks; std::vector<int> hits; int hit = -1, standing = 0; std::string word; bool writing = false; double sought = 0; int nearTrunk = -1; std::vector<float> dayOf; float glow = 0;
  int W() const { return canvas.width; } int H() const { return canvas.height; } bool upright() const { return H() > W(); }
  float whole() const { const bool u = upright(); return std::max((u ? had.halfY : had.halfX) * 2.10f / (float)W(), (u ? had.halfX : had.halfY) * 1.42f / ((float)H() - css(170))) * focal(); }
  float home() const { return upright() ? PI / 2 : 0; } // from how far the forest fills the page
  float focal() const { return 1.55f * (float)std::min(W(), H()); }

  // First the clearing, empty; the history is read beside it, and then the trunks grow.
  std::unique_ptr<History> full; std::atomic<int> arrived{0}; std::thread reader; size_t handed = 0; ~Forest() { if (reader.joinable()) reader.join(); }
  bool load(const char *folder) {
    laps.lap("program"); if (!had.plan(folder)) return wrong = std::string("nothing to read in ") + folder, false;
    laps.lap("clearing"); if (!card.open()) return wrong = card.why, false; const std::string h = HEAD; card.pipeline(100, h + LOOK), card.pipeline(101, h + SEEK), card.pipeline(102, h + SPARK), card.pipeline(103, h + SMALL), card.pipeline(104, h + BLUR), card.pipeline(105, h + MARK), card.pipeline(106, h + SHOW); if (!card.ready()) return wrong = card.why, false; laps.lap("pipelines");
    give(), card.buffer(1, sizeof f), card.buffer(8, 65536 * 4), card.buffer(9, 70000 * 16), card.buffer(10, 16000 * sizeof(Mark)); const uint32_t a[4] = {}, b[4] = {1, 0, 0, 0}, c[4] = {0, 1, 0, 0}; card.buffer(20, 16), card.write(20, b, 16), card.buffer(21, 16), card.write(21, c, 16); for (uint64_t i = 23; i < 26; i++) card.buffer(i, 16), card.write(i, a, 16); works = true;
    reader = std::thread([this, from = std::string(folder)] { full = std::make_unique<History>(); arrived = full->read(from) ? 1 : -1; }); return true;
  }
  void letterForms(std::vector<uint32_t> &cells) { // after the trunks' cells
    const size_t at = had.glyphsAt = (uint32_t)cells.size(); cells.resize(at + 95 * 288, 0);
    auto &font = Canvas::font(); if (!font.bytes.empty()) { const float k = stbtt_ScaleForPixelHeight(&font.info, 46); int up; stbtt_GetFontVMetrics(&font.info, &up, nullptr, nullptr); for (int c = 33; c < 127; c++) { int w, h, l, t; unsigned char *s = stbtt_GetCodepointSDF(&font.info, k, c, 6, 128, 21, &w, &h, &l, &t); if (!s) continue; unsigned char *into = (unsigned char *)&cells[at + (size_t)(c - 32) * 288]; for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { const int gx = x + l + 1, gy = y + t + (int)((float)up * k) + 1; if (gx >= 0 && gy >= 0 && gx < 24 && gy < 48) into[gy * 24 + gx] = s[y * w + x]; } stbtt_FreeSDF(s, nullptr); } }
  }
  void give() { // all but the letters, which follow in parts
    const auto to = [&](uint64_t id, const auto &v) { card.buffer(id, v.size() * sizeof v[0]), card.write(id, v.data(), v.size() * sizeof v[0]); }; letterForms(had.cells); to(2, had.trunks), to(3, had.grid), to(4, had.lines), to(5, had.cells); std::vector<uint32_t>().swap(had.cells);
    card.buffer(6, had.text.size() + 4), card.buffer(7, had.lines.size() / 3 / 8 + 256); handed = 0, area = 0, shown = -1, gathered = 0;
  }
  bool ready() const { return arrived == 2 && handed == had.text.size(); }
  void arrive() {
    if (arrived == 1) { reader.join(), had = std::move(*full), full.reset(), laps.said += had.laps.said, give(), arrived = 2, laps.lap("lines to the card"), day = 0, daySet = (float)had.total(); }
    else if (arrived == -1) reader.join(), arrived = 3, works = false, wrong = "the history could not be read";
    if (arrived == 2 && handed < had.text.size()) { const size_t n = std::min<size_t>(had.text.size() - handed, 8 << 20); card.write(6, had.text.data() + handed, n, handed), handed += n; if (ready()) gathered = 0, laps.lap("letters to the card"), writeFile(STARTED, laps.said); }
  }
  static constexpr const char *SHOWN = "/tmp/forest-shown", *STARTED = "/tmp/forest-started", *FIND = "/tmp/forest-find"; bool pageFinds = false; // the page has a Find of its own at the upper right: only a page can open a phone's keyboard
  Laps laps; bool onScreen = false; int given = -1; // for the page that has a film until then (public/main.mjs)
  // The page's film is the first tenth of the days, seen from where the camera then stands, in FILM seconds: the trunks here grow with it until they are seen.
  static constexpr const char *FILMED = "/tmp/forest-filmed"; static constexpr float FILM = 8, TENTH = 0.1f; bool bare = false;
  float filmDay() const { struct stat s; if (stat(FILMED, &s) != 0) return 0; timespec n; clock_gettime(CLOCK_REALTIME, &n); const double since = (double)(n.tv_sec - s.st_mtim.tv_sec) + (double)(n.tv_nsec - s.st_mtim.tv_nsec) / 1e9; return TENTH * (float)had.total() * std::clamp((float)(atof(readFile(FILMED).c_str()) + since) / FILM, 0.0f, 1.0f); }
  Eye drawn{}; // what the pictures gathered so far were seen from
  void sized() override { begun = false, gathered = 0; }
  void start() { begun = true; if (growing && day == 0) low = 1; eye = {0, 0, whole(), home()}; for (auto &g : had.groves) if (g.name == "src") first = {g.x, g.y, g.r * 1.9f * focal() / (float)std::min(W(), H()), home()}; }

  // ---- Where things are ----
  V3 ahead, right, up, at; float pitch = 1; void look() {
    const float all = whole(), k = ease(logf(all * 0.75f), logf(all * 0.05f), logf(eye.far)); pitch = (0.60f + (1.34f - 0.60f) * k) * (1 - low) + 0.17f * low; pitch += (1.53f - pitch) * reads(); const float s = sinf(eye.turn), c = cosf(eye.turn); const V3 heading{s, c, 0}; right = {c, -s, 0}, ahead = heading * cosf(pitch) - V3{0, 0, sinf(pitch)}, up = cross(right, ahead); Eye e = eye; if (low > 0) { const float o = low; e.x += (first.x - e.x) * o, e.y += (first.y - e.y) * o, e.far = expf(logf(e.far) + (logf(first.far) - logf(e.far)) * o); } at = V3{e.x, e.y, lift} - ahead * e.far;
  }
  V2 middle() const { return {(float)W() / 2, (float)H() * (upright() ? 0.46f : 0.485f)}; }
  V3 way(V2 p) const { const V2 m = middle(); return unit(ahead * focal() + right * (p.x - m.x) + up * (m.y - p.y)); }
  bool seen(V3 p, V2 &q, float &z) const { const V3 w = p - at; z = dot(w, ahead); if (z < 0.05f) return false; const V2 m = middle(); q = {m.x + dot(w, right) * focal() / z, m.y - dot(w, up) * focal() / z}; return true; }
  V2 on(V2 p, float z) const { const V3 d = way(p); const float t = (z - at.z) / std::min(d.z, -1e-4f); return {at.x + d.x * t, at.y + d.y * t}; }
  int trunkAt(V2 p) const { const V3 d = way(p); int best = -1; float near = 1e9f; for (int i = 0; i < (int)had.files.size(); i++) { const Trunk &t = had.trunks[i]; if (t.now <= 0) continue; const float h = t.h, s = (h - at.z) / std::min(d.z, -1e-4f), x = at.x + d.x * s - t.x, y = at.y + d.y * s - t.y; if (x * x + y * y < t.r * t.r * t.now * t.now * 1.08f && s < near) near = s, best = i; }
    if (best < 0) { near = css(26); for (int i = 0; i < (int)had.files.size(); i++) { const Trunk &t = had.trunks[i]; V2 q; float z; if (t.now <= 0 || !seen({t.x, t.y, t.h}, q, z)) continue; const float d = length(q - p) - t.r * t.now * focal() / z; if (d < near) near = d, best = i; } } // beside one: a fingertip is wide
    return best; }
  int rowAt(int trunk, V2 g) const { const Trunk &t = had.trunks[trunk]; float a = atan2f(g.x - t.x, g.y - t.y) / (2 * PI); a -= floorf(a); return (int)t.first + std::min((int)(a * (float)t.count), (int)t.count - 1); }
  static float inner(const Trunk &t) { return t.r * t.now * 0.945f - std::min(0.032f * t.r * t.now, 0.45f) - 0.07f * t.now; } // within its bark
  float height(const Trunk &t) const { const float k = 2 * PI / (float)t.count * 0.80f, w = inner(t); return std::min(k * w / (1 + 51 * k), 0.0185f * w); }
  std::pair<float, float> written(const Trunk &t) const { const float h = height(t); return {inner(t) - 50.5f * h, h}; } // where all its letters begin on their rays, and how high they are
  Eye reading(int row) const { const Trunk &t = had.trunks[trunkOf(row)]; const float a = ((float)(row - (int)t.first) + 0.5f) / (float)t.count * 2 * PI; const auto [begin, h] = written(t); const float far = h * focal() / css(upright() ? 13 : 19), px = far / focal(), all = 50 * h / px, r = all < (float)W() * 0.9f ? begin + (0.27f * (float)W() < all ? all - 0.27f * (float)W() : all * 0.5f) * px : begin + 0.46f * (float)W() * px; return {t.x + sinf(a) * r, t.y + cosf(a) * r, far, a - PI / 2}; }
  int trunkOf(int row) const { int a = 0, b = (int)had.files.size(); while (b - a > 1) { const int m = (a + b) / 2; (had.files[m].from <= row ? a : b) = m; } return a; }
  void fly(Eye e, float seconds = 1.6f) { from = eye, to = e, to.turn = from.turn + nearest(to.turn - from.turn), flying = 0, flight = seconds, low = 0; }

  // ---- The hands ----
  struct Finger { V2 at, down; char what; }; std::map<int, Finger> fingers; float moved = 0; float bandTop() const { return (float)H() - css(upright() ? 74 : 66); }
  struct Button { float x, y, w, h; std::string name; }; std::vector<Button> buttons;
  void touch(int id, char phase, V2 p) override {
    still = 0; if (arrived != 2) return; if (id == 0) pointer = p; if (phase == 'd') { flight = flying = 1; for (auto &b : buttons) if (p.x >= b.x && p.y >= b.y && p.x < b.x + b.w && p.y < b.y + b.h) { fingers[id] = {p, p, 'b'}; press(b.name); return; } if (p.y > bandTop()) { fingers[id] = {p, p, 't'}, growing = false, daySet = dayAt(p.x); return; } fingers[id] = {p, p, 'g'}, moved = 0; if (growing && day < (float)had.total() * 0.9f && low > 0.02f) return; low = 0; return; }
    auto it = fingers.find(id); if (it == fingers.end()) return; Finger &g = it->second; if (phase == 'm') {
      if (g.what == 't') { daySet = dayAt(p.x), g.at = p; return; } if (g.what != 'g') return; look(); Finger *other = nullptr; for (auto &[n, o] : fingers) if (n != id && o.what == 'g') other = &o;
      if (other) { const V2 a = g.at - other->at, b = p - other->at; const float k = std::clamp(length(a) / std::max(length(b), 1.0f), 0.5f, 2.0f); const V2 mid = (p + other->at) * 0.5f; zoom(mid, k); if (reads() <= 0) eye.turn += nearest(atan2f(b.y, b.x) - atan2f(a.y, a.x)); }
      const V2 was = on(g.at, lift), is = on(p, lift), by = (was - is) * (other ? 0.5f : 1.0f); const float most = eye.far; if (length(by) < most) eye.x += by.x, eye.y += by.y; hold(); moved += length(p - g.at), g.at = p; }
    if (phase == 'u') { const bool tap = g.what == 'g' && moved < css(7) && fingers.size() == 1; fingers.erase(it); if (tap) tapped(p); }
  }
  void hold() { eye.x = std::clamp(eye.x, -had.halfX, had.halfX), eye.y = std::clamp(eye.y, -had.halfY, had.halfY); }
  // How near the ground one may look from here: over bare earth the next trunk's edge still stands halfway into the picture.
  float least(V2 at) const { float edge = 1e9f; for (int i = 0; i < (int)had.files.size(); i++) { const Trunk &t = had.trunks[i]; if (t.now > 0) edge = std::min(edge, hypotf(t.x - at.x, t.y - at.y) - t.r * t.now); } return std::clamp(edge * 6, 0.35f, whole()); }
  void zoom(V2 p, float k) { look(); const V2 g = on(p, lift); const float far = std::clamp(eye.far * k, std::min(least(g), eye.far), whole() * 1.15f);
    k = far / eye.far; eye.x = g.x + (eye.x - g.x) * k, eye.y = g.y + (eye.y - g.y) * k, eye.far = far; hold(); }
  void wheel(V2 p, float by) override { if (arrived != 2) return; still = 0, flying = flight = 1, low = 0; wheeling += by * 0.13f, wheelAt = p; } float wheeling = 0; V2 wheelAt;
  void tapped(V2 p) { look(); const int i = trunkAt(p); writing = false; if (i < 0) return; const Trunk &t = had.trunks[i]; const float big = t.r * focal() / eye.far; if (big < 0.30f * (float)std::min(W(), H())) return fly({t.x, t.y, t.r * 1.25f * focal() / (0.5f * (float)std::min(W(), H())), eye.turn}); fly(reading(rowAt(i, on(p, lift))), 1.3f); }
  void press(const std::string &n) {
    if (n == "Grow again") growing = true, day = 0, daySet = (float)had.total(), low = 1, fly({0, 0, whole(), home()}, 0.01f), low = 1; else if (n == "The whole forest") fly({0, 0, whole(), home()}); else if (n == "Find") writing = true; else if (n == "Clear") word.clear(), seek(), writing = false; else if (n == "Next" || n == "Before") next(n == "Next" ? 1 : -1);
  }
  void key(const std::string &k) override {
    still = 0; if (arrived != 2) return; if (k == "/" && word.empty()) { writing = true; return; } if (k == "Escape") { if (!word.empty()) press("Clear"); else press("The whole forest"); return; } if (k == "Return" || k == "Enter") return next(1); if (k == "BackSpace" || k == "Backspace") { if (!word.empty()) word.pop_back(), seek(); return; }
    if (k == "Up" || k == "Down" || k == "ArrowUp" || k == "ArrowDown") return step(k.find("Down") != std::string::npos ? 1 : -1); std::string c = k == "space" || k == "Space" ? " " : k; if (c.size() == 1 && (unsigned char)c[0] >= 32 && word.size() < 60 && !(word.empty() && c == " ")) word += c, writing = true, seek();
  }
  void step(int by) { if (nearTrunk < 0) return; const Trunk &t = had.trunks[nearTrunk]; int row = rowAt(nearTrunk, {eye.x, eye.y}); for (int n = 0; n < (int)t.count; n++) { row += by; if (row < (int)t.first) row = (int)(t.first + t.count) - 1; if (row >= (int)(t.first + t.count)) row = (int)t.first; if (there(row)) break; } fly(reading(row), 0.25f); }
  bool there(int row) const { return (float)had.born(row) < day && (had.gone(row) == NEVER || (float)had.gone(row) >= day); }
  float reads() const { if (nearTrunk < 0) return 0; return ease(5, 11, height(had.trunks[nearTrunk]) * focal() / eye.far / canvas.scale); }

  // ---- Looking for a word ----
  bool asked = false; void seek() { asked = true, hit = -1, gathered = 0; }
  void ask() { // all sixty million letters, on the card; which lines have it comes back
    asked = false; hits.clear(), standing = 0; std::string w = word; for (char &c : w) c = (char)tolower(c); memset(f.word, 0, sizeof f.word), memcpy(f.word, w.data(), std::min(w.size(), sizeof f.word)); f.at[0] = (uint32_t)w.size(); f.page[3] = (uint32_t)(had.lines.size() / 3); const double began = now(); static std::vector<uint32_t> back(65536); const uint32_t none = 0; card.write(8, &none, 4), card.write(1, &f, sizeof f), card.group(301, 101, {1, 4, 6, 7, 8}); const int groups = (int)((f.page[3] + 63) / 64); card.run(101, 301, std::min(groups, 4096), (groups + 4095) / 4096);
    if (w.empty()) { sought = 0; return; } if (!card.read(8, back.data(), 65536 * 4)) { works = false, wrong = card.why; return; }
#ifndef __wasm__
    back.assign(65536, 0); for (int i = 0; i < (int)f.page[3]; i++) { if (rowsHead(i)) continue; std::string l = had.line(i); for (char &c : l) c = (char)tolower(c); if (l.find(w) != std::string::npos) { if (back[0] < 65535) back[back[0] + 1] = (uint32_t)i; back[0]++; } }
#endif
    sought = (now() - began) * 1000;
#ifndef __wasm__
    sought = 0; // here the processor looked, not the card
#endif
    all = (int)back[0]; const int n = (int)std::min(back[0], 65535u); hits.assign(back.begin() + 1, back.begin() + 1 + n); std::sort(hits.begin(), hits.end()); hits.erase(std::remove_if(hits.begin(), hits.end(), [&](int r) { return rowsHead(r); }), hits.end()); for (int r : hits) standing += had.gone(r) == NEVER;
  }
  int all = 0, told = 0; bool rowsHead(int r) const { const File &g = had.files[trunkOf(r)]; return r < g.from || r >= g.from + g.count; }
  void next(int by) { if (asked && ready()) ask(); writing = false; if (hits.empty()) return; const int n = (int)hits.size(); if (hit < 0) { hit = 0; float best = 1e9f; for (int i = 0; i < n; i++) if (there(hits[i])) { const Trunk &t = had.trunks[trunkOf(hits[i])]; const float d = hypotf(t.x - eye.x, t.y - eye.y) - t.r; if (d < best) best = d, hit = i; } } else for (int k = 0; k < n; k++) { hit = (hit + by + n) % n; if (there(hits[hit])) break; } fly(reading(hits[hit]), 1.8f); }

  // ---- Time ----
  float bandX() const { return css(16); } float bandW() const { return (float)W() - css(32); }
  float dayAt(float x) const { return std::clamp((x - bandX()) / bandW(), 0.0f, 1.0f) * (float)had.total(); }
  bool tick(double seconds) override {
    if (!works) return false; const float t = (float)std::min(seconds, 0.05); clock += t, still += t; if (!begun) start(); if (!pageFinds && frames % 32 == 0) pageFinds = access(FIND, F_OK) == 0; if (arrived == 2 && given >= 0 && canvas.seen >= given + 2 && !onScreen) onScreen = true, laps.lap("on the screen"), writeFile(SHOWN, "shown\n"); takes(); arrive(); if (!works) return stale = true; const float before = day, lowWas = low;
    if (growing && arrived == 2 && !onScreen) { if (given < 0) given = canvas.seen; day = filmDay(), daySet = (float)had.total(); }
    else if (growing && arrived == 2) { const double grown = 10.5; day = std::min(day + (float)had.total() * t / (float)grown * (0.75f + 0.5f * ease(0, (float)had.total() * 0.25f, day)), (float)had.total()); if (day >= (float)had.total()) growing = false; daySet = (float)had.total(); } else { day += (daySet - day) * (1 - expf(-14 * t)); if (fabsf(day - daySet) < 0.5f) day = daySet; }
    if (low > 0) { const float k = day / (float)had.total(); if (growing || low > 0.0f) low = growing ? 1 - ease(0.10f, 0.92f, k) : std::max(0.0f, low - t); }
    if (flying < flight) { flying = std::min(flying + t, flight); const float k = ease(0, flight, flying), s = k; const float hop = hypotf(to.x - from.x, to.y - from.y); const float a = logf(from.far), b = logf(to.far), top = std::max({a, b, logf(std::min(hop * 1.1f, whole()) + 1e-3f)}); const float e = a + (b - a) * k + (top - std::max(a, b)) * 4 * k * (1 - k) * 0.9f; // up over the forest and down again; near its end it moves little
      eye.far = expf(e); const float fa = from.far, fb = to.far; float m = s; if (fabsf(fa - fb) > 0.01f * fa) { const float lin = (expf(a + (b - a) * k) - fa) / (fb - fa); m = s + (lin - s) * 0.75f; } eye.x = from.x + (to.x - from.x) * m, eye.y = from.y + (to.y - from.y) * m, eye.turn = from.turn + (to.turn - from.turn) * ease(0.1f, 1, k); }
    if (fabsf(wheeling) > 0.001f) { const float by = wheeling * (1 - expf(-16 * t)); wheeling -= by, zoom(wheelAt, expf(by)); }
    // Dragged off a trunk, or back to a day before it stood: up again, once the finger is.
    if (flying >= flight && !growing && std::none_of(fingers.begin(), fingers.end(), [](auto &f) { return f.second.what == 'g'; })) { const float need = least({eye.x, eye.y}); if (eye.far < need * 0.99f) eye.far *= expf(logf(need / eye.far) * (1 - expf(-5 * t))); }
    // Near a trunk its top is what one holds, and the page turns with it so that its lines lie level.
    look(); nearTrunk = -1; float best = 1e9f; for (int i = 0; i < (int)had.files.size(); i++) { const Trunk &k = had.trunks[i]; const float d = hypotf(k.x - eye.x, k.y - eye.y) - k.r * k.now; if (k.now > 0 && d < best) best = d, nearTrunk = i; } if (best > 0.35f * eye.far) nearTrunk = -1;
    const float high = nearTrunk >= 0 ? had.trunks[nearTrunk].h * ease(0, 0.35f, had.trunks[nearTrunk].now) * (1 - 0.35f * had.trunks[nearTrunk].dead) * ease(700, 150, eye.far) : 0; const float up2 = lift + (high - lift) * (flying < flight ? ease(0, flight, flying) : 1 - expf(-12 * t)); if (fabsf(up2 - lift) > 1e-4f) lift = up2, gathered = 0;
    if (const float r = reads(); r > 0 && flying >= flight) { const Trunk &k = had.trunks[nearTrunk]; const float d = nearest(atan2f(eye.x - k.x, eye.y - k.y) - PI / 2 - eye.turn); if (fabsf(d) > 1e-4f) eye.turn += d * (fingers.empty() ? 1 - expf(-7 * r * t) : r), gathered = 0; } else if (flying >= flight && fingers.empty() && eye.far > whole() * 0.6f) { const float d = nearest(home() - eye.turn); if (fabsf(d) > 1e-3f) eye.turn += d * (1 - expf(-3 * t)); }
    const float g = word.empty() ? 0 : 1; if (g != glow) glow = fabsf(g - glow) < 0.02f ? g : glow + (g - glow) * (1 - expf(-9 * t)), gathered = 0; if (memcmp(&drawn, &eye, sizeof eye) || before != day || lowWas != low) gathered = 0; drawn = eye; return stale = true;
  }
#ifdef __wasm__
  uint64_t hands = 0; void takeFingers() { if (dolly_touch_acquire(&hands) != 0) hands = 0; }
  void takes() { dolly_touch_record r[32]; for (int n; hands && (n = dolly_touch_read(hands, r, 32, 0)) > 0;) for (int i = 0; i < n; i++) if (r[i].phase != DOLLY_TOUCH_PRESS) touch((int)(r[i].id % 1000000) + 10, r[i].phase == DOLLY_TOUCH_DOWN ? 'd' : r[i].phase == DOLLY_TOUCH_MOVE ? 'm' : 'u', {(float)r[i].x, (float)r[i].y}); }
#else
  void takes() {}
#endif

  // ---- The page's own words ----
  void box(float x, float y, float w, float h, uint32_t c, float k = 1) { boxes.push_back({x, y, w, h, (c & 0xffffff) | (uint32_t)(k * 255) << 24, 0, 0, 0}); }
  void panel(float x, float y, float w, float h, uint32_t c, float k) { panels.push_back({x, y, w, h, (c & 0xffffff) | (uint32_t)(k * 255) << 24, 0, 0, 0}); }
  float say(float x, float y, const std::string &s, float size, uint32_t c, float dark = 0.85f, float k = 1) { for (const char *at = s.c_str(); *at;) { int l = Canvas::codepoint(at); if (l > 126 || l < 32) l = '~'; if (l > 32 && letters.size() < 11000) letters.push_back({x, y, size / 2, size, (c & 0xffffff) | (uint32_t)(k * 255) << 24, (uint32_t)l, size, dark}); x += size / 2; } return x; }
  static float wide(const std::string &s, float size) { return (float)s.size() * size / 2; }
  static std::string fit(std::string s, float room, float size) { const size_t n = (size_t)std::max(3.0f, room / (size / 2)); return s.size() <= n ? s : s.substr(0, n - 2) + ".."; }
  static std::string tail(const std::string &s, float room, float size) { const size_t n = (size_t)std::max(3.0f, room / (size / 2)); return s.size() <= n ? s : ".." + s.substr(s.size() - n + 2); }
  static std::string date(long long when, bool year = false) { const time_t t = (time_t)when; tm b; gmtime_r(&t, &b); char s[64]; strftime(s, sizeof s, year ? "%e %B %Y" : "%e %b", &b); return s[0] == ' ' ? s + 1 : s; }
  static std::string number(long n) { std::string s = std::to_string(n); for (int i = (int)s.size() - 3; i > 0; i -= 3) s.insert((size_t)i, ","); return s; }
  static std::string called(const std::string &n) { size_t cut = n.rfind('/'); std::string s = n.substr(cut + 1); if (cut != std::string::npos && (s == "TASK.md" || s == "README.md" || s.rfind("index.", 0) == 0 || s.rfind("main.", 0) == 0 || s == "upstreams.json" || s == "prepare-sources.sh")) { const size_t b = n.rfind('/', cut - 1); std::string d = n.substr(b == std::string::npos ? 0 : b + 1, cut - (b == std::string::npos ? 0 : b + 1)); if (s == "TASK.md") { size_t k = 0; while (k < d.size() && (isdigit((unsigned char)d[k]) || d[k] == '-')) k++; if (k >= 8 && k < d.size()) d = d.substr(k); } return s == "TASK.md" ? d : d + "/" + s; } return s; } // a name that says something: the folder's where the file's is everybody's
  void words() {
    panels.clear(), boxes.clear(), letters.clear(), buttons.clear(); if (bare) return; const float m = css(16), room = (float)W() - 2 * m; const int c = std::clamp((int)day - 1, 0, had.total() - 1); const auto &now = had.alive[c]; const float big = css(upright() ? 20 : 26), small = css(upright() ? 13 : 15);
    // Groves and trunks by name, the largest first, none over another.
    struct Name { float x, y, size; std::string s; float k; }; std::vector<Name> names; std::vector<std::array<float, 4>> taken; const auto free = [&](float x, float y, float w, float h) { for (auto &o : taken) if (x < o[0] + o[2] && o[0] < x + w && y < o[1] + o[3] && o[1] < y + h) return false; taken.push_back({x, y, w, h}); return true; }; taken.push_back({0, 0, (float)W(), css(90)}), taken.push_back({0, bandTop() - css(told < 2 && !growing ? 126 : 64), (float)W(), css(200)});
    const float view = std::min(W(), H()); if (low < 0.5f) { const float k = 1 - 2 * low; V2 q; float z;
      for (auto &g : had.groves) { const bool large = &g - had.groves.data() < 10; if (!seen({g.x, g.y, 0}, q, z)) continue; const float r = g.r * focal() / z; if (r < css(34) || r > view * 0.62f) continue; const float size = large ? std::clamp(r * 0.22f, css(upright() ? 13 : 17), css(30)) : std::clamp(r * 0.17f, css(12), css(24)), w = wide(g.name, size), y = q.y - r * sinf(pitch) - size * 0.2f; if (free(q.x - w / 2, y, w, size)) names.push_back({q.x - w / 2, y, size, g.name, k * ease(view * 0.62f, view * 0.45f, r)}); }
      std::vector<std::pair<float, int>> order; for (int i = 0; i < (int)had.files.size(); i++) { const Trunk &t = had.trunks[i]; if (t.now <= 0 || !seen({t.x, t.y, t.h}, q, z)) continue; const float r = t.r * t.now * focal() / z; if (r > css(26) && q.x > -r && q.y > -r && q.x < (float)W() + r && q.y < (float)H() + r) order.push_back({-r, i}); } std::sort(order.begin(), order.end()); if (order.size() > 60) order.resize(60); const float r0 = reads();
      for (auto &[r, i] : order) { const Trunk &t = had.trunks[i]; const std::string &n = had.files[i].name; const std::string s = called(n); seen({t.x, t.y, t.h}, q, z); const float size = std::clamp(-r * 0.16f, css(11), css(20)), w = wide(s, size), y = q.y + (-r) * sinf(pitch) + size * 0.1f; if (-r > view * 0.8f || r0 > 0.5f) continue; if (free(q.x - w / 2, y, w, size)) names.push_back({q.x - w / 2, y, size, s, k * (1 - r0) * ease(css(26), css(34), -r)}); } }
    for (auto &n : names) say(n.x, n.y, n.s, n.size, rgb(0xfff2d8), 0.8f, n.k);
    // Above: what one looks at.
    std::string title, below; const int row = nearTrunk >= 0 && reads() > 0.3f ? (hover >= 0 ? hover : rowAt(nearTrunk, {eye.x, eye.y})) : -1; const float r0 = nearTrunk >= 0 ? had.trunks[nearTrunk].r * focal() / eye.far : 0;
    if (nearTrunk >= 0 && r0 > view * 0.22f && low <= 0 && arrived == 2) { const File &g = had.files[nearTrunk]; int lines = 0; for (int i = g.from; i < g.from + g.count; i++) lines += there(i); title = g.name; if (row >= 0) { const Commit &w = had.commits[had.born(row)]; below = "This line: " + date(w.when) + ", " + w.what; if (had.gone(row) != NEVER) below += "  /  gone " + date(had.commits[had.gone(row)].when); } else if (g.gone < had.total() && day >= (float)g.gone) below = "Gone since " + date(had.commits[g.gone].when) + ". It had " + number(g.count) + " lines in " + number((long)g.events.size()) + (g.events.size() == 1 ? " change on " : " changes since ") + date(had.commits[g.born].when); else below = number(lines) + " lines of the " + number(g.count) + " it ever had, " + number((long)g.events.size()) + (g.events.size() == 1 ? " change on " : " changes since ") + date(had.commits[g.born].when); }
    else if (arrived != 2) title = "Every line Dolly ever had", below = "Each trunk is a file of its source code";
    else title = date(had.commits[c].when) + ": " + number(now[0]) + " lines in " + number(now[1]) + " files", below = growing ? "Every line Dolly ever had. Each trunk is a file; moss grows on the deleted ones" : had.commits[c].what;
    if (!word.empty() || writing) { title = "Find: " + word + (writing && fmod(clock, 1.0) < 0.55 ? "_" : ""); if (word.empty()) below = "Type a word: all that was ever written here is searched"; else if (row < 0 || hit < 0) below = number(all) + " lines had it, " + (all > 65535 ? "" : number(standing) + " stand. ") + (sought > 0 ? "60 million letters in " + std::to_string((int)ceil(sought)) + " ms" : ""); }
    const float beside = room - (pageFinds ? css(64) : 0); std::string second; if (wide(below, small) > beside) { const size_t n = (size_t)(beside / (small / 2)), cut = below.rfind(' ', n); if (cut != std::string::npos && cut > 0) second = below.substr(cut + 1), below = below.substr(0, cut); }
    panel(0, 0, (float)W(), css(upright() ? 66 : 68) + (second.empty() ? 0 : small + css(3)), rgb(0x120c08), 0.52f); const float fits = std::clamp(beside / ((float)title.size() / 2), css(14), big); say(m, css(9) + (big - fits) / 2, tail(title, beside, fits), fits, rgb(0xffd873), 0.5f), say(m, css(12) + big, fit(below, beside, small), small, rgb(0xf0e4cf), 0.5f), say(m, css(15) + big + small, fit(second, beside, small), small, rgb(0xf0e4cf), 0.5f);
    // Below: the days, each in the colour of its wood and as high as what was written then.
    const float x0 = bandX(), wide0 = bandW(), base = (float)H() - css(24), tall = css(upright() ? 40 : 34); panel(0, bandTop(), (float)W(), (float)H() - bandTop(), rgb(0x120c08), 0.62f); static std::vector<float> much; const int bars = std::max(1, (int)(wide0 / std::max(1.0f, css(2)))); static bool counted = false; if ((int)much.size() != bars || counted != (arrived == 2)) { counted = arrived == 2, much.assign((size_t)bars, 0); for (int i = 0; counted && i < (int)had.lines.size() / 3; i++) if (!(had.rows[i] >> 31)) much[(size_t)std::min(bars - 1, (int)((float)had.born(i) / (float)had.total() * (float)bars))]++; float most = 1; for (float &v : much) v = cbrtf(v), most = std::max(most, v); for (float &v : much) v /= most; }
    for (int i = 0; i < bars; i++) { const float k = ((float)i + 0.5f) / (float)bars; const V3 h = hue(k); const auto part = [](float v) { return (uint32_t)(powf(std::clamp(v * 1.25f, 0.0f, 1.0f), 1 / 2.2f) * 255); }; const uint32_t col = part(h.x) | part(h.y) << 8 | part(h.z) << 16; const float t = css(4) + (tall - css(4)) * much[(size_t)i]; box(x0 + wide0 * (float)i / (float)bars, base - t, wide0 / (float)bars, t, col, k * (float)had.total() <= day ? 1.0f : 0.25f); }
    const float mx = x0 + wide0 * day / (float)had.total(); box(mx - css(1.5f), bandTop() + css(3), css(3), base - bandTop() - css(1), rgb(0xfff2d8)); const std::string today = date(had.commits[c].when); const float ds = css(12); float tx = std::clamp(mx - wide(today, ds) / 2, m, (float)W() - m - wide(today, ds)); say(tx, base + css(5), today, ds, rgb(0xffd873), 0);
    const int marks = std::max(2, (int)(wide0 / css(150))); for (int i = 0; i <= marks; i++) { const float k = (float)i / (float)marks; const std::string s = date(had.commits[std::min((int)(k * (float)had.total()), had.total() - 1)].when); const float x = std::clamp(x0 + wide0 * k - wide(s, ds) / 2, m, (float)W() - m - wide(s, ds)); if (x + wide(s, ds) + ds < tx || x > tx + wide(today, ds) + ds) say(x, base + css(5), s, ds, rgb(0xb9a88f), 0); }
    // Said until it has been done once: that a trunk is a file, and that its rays can be read.
    if (reads() > 0.6f) told = 2; else if (r0 > view * 0.22f && told < 1) told = 1; if (!growing && low <= 0 && word.empty() && !writing && told < 2 && reads() < 0.3f) { const std::string s = r0 > view * 0.22f ? "Each ray is a line. Tap one to read it" : "Each trunk is a file. Tap one"; const float size = css(upright() ? 15 : 18), w = wide(s, size) + css(28), x = ((float)W() - w) / 2, y = bandTop() - css(116); box(x, y, w, size + css(18), rgb(0x2a1c12), 0.88f), say(x + css(14), y + css(9), s, size, rgb(0xfff2d8), 0); }
    // The buttons, a fingertip high, in as many rows as they need, the first at the bottom.
    std::vector<std::string> show; if (!growing) { if (!hits.empty()) show.push_back("Before"), show.push_back("Next"); if (!word.empty()) show.push_back("Clear"); else if (!pageFinds) show.push_back("Find"); if (eye.far < whole() * 0.8f) show.push_back("The whole forest"); else if (word.empty()) show.push_back("Grow again"); }
    const float bh = css(44), bs = css(15); float bx = m, by = bandTop() - bh - css(10); const auto place = [&](const std::string &s, uint32_t c) { const float w = wide(s, bs) + css(24); if (bx > m && bx + w > (float)W() - m) bx = m, by -= bh + css(8); box(bx, by, w, bh, rgb(0x2a1c12), 0.88f), say(bx + css(12), by + (bh - bs) / 2, s, bs, c, 0); const float x = bx; bx += w + css(8); return Button{x, by, w, bh, s}; };
    for (auto &s : show) buttons.push_back(place(s, rgb(0xffd873))); if (hit >= 0 && !hits.empty()) place(number(hit + 1) + " of " + number((long)hits.size()), rgb(0xf0e4cf));
  }

  // ---- A picture ----
  size_t area = 0; int lw = 0, lh = 0; uint64_t top = 14; void draw() override {
    if (!works) { const std::string &w = wrong; canvas.size(W(), H()); canvas.text(css(16), css(16), w, css(16), INK); canvas.surface = 0; return; }
    if (!begun) start(); look(); frames++; if (canvas.shown > 0 && gathered < 2) { slow += (float)((canvas.shown > 0.015 ? 1 : canvas.shown < 0.009 ? -0.25 : 0)); if (slow > 6 && spp > 1) spp--, slow = 0; if (slow < -6 && spp < 5) spp++, slow = 0; } if (asked && ready()) ask(); const size_t pixels = (size_t)W() * (size_t)H(); if (pixels != area || lw != (W() + 7) / 8) { area = pixels; top = 14 + 17 - top; card.buffer(11, area * 16), card.buffer(12, area * 12), card.buffer(13, area * 4), card.buffer(top, area * 4); // the one before it stays a while: the screen may be reading it
      lw = (W() + 7) / 8, lh = (H() + 7) / 8; for (uint64_t b : {15, 16}) card.buffer(b, (size_t)(lw * lh) * 16); gathered = 0;
      card.group(300, 100, {1, 2, 3, 4, 5, 6, 7, 11}), card.group(302, 102, {1, 9, 11, 12}), card.group(303, 103, {1, 11, 12, 15}), card.group(304, 104, {1, 15, 16, 20}), card.group(314, 104, {1, 16, 15, 21}), card.group(305, 105, {1, 10, 5, 13, 23}), card.group(315, 105, {1, 10, 5, 13, 24}), card.group(325, 105, {1, 10, 5, 13, 25}), card.group(306, 106, {1, 11, 12, 15, 13, top}); }
    if (day != shown) { shown = day; for (size_t i = 0; i < had.files.size(); i++) { had.trunks[i].now = had.now(had.files[i], day), had.trunks[i].dead = had.files[i].gone < had.total() ? std::clamp((day - (float)had.files[i].gone) / 40, 0.0f, 1.0f) : 0; } card.write(2, had.trunks.data(), had.files.size() * sizeof(Trunk)); }
    hover = -1; if (pointer.x >= 0 && fingers.empty() && pointer.y < bandTop() && nearTrunk >= 0 && reads() > 0.3f) { const V2 g = on(pointer, lift); const Trunk &t = had.trunks[nearTrunk]; if (hypotf(g.x - t.x, g.y - t.y) < t.r * t.now) hover = rowAt(nearTrunk, g); }
    words(); sparks.clear(); if (!hits.empty()) for (int r : hits) if (there(r)) { const int i = trunkOf(r); const Trunk &t = had.trunks[i]; const float a = ((float)(r - (int)t.first) + 0.5f) / (float)t.count * 2 * PI, far = t.r * t.now * (0.72f + 0.22f * (float)(r * 7919 % 97) / 97); sparks.push_back({t.x + sinf(a) * far, t.y + cosf(a) * far, t.h * ease(0, 0.35f, t.now) * (1 - 0.35f * t.dead) + 0.2f, (1 - reads()) * glow * (r == (hit >= 0 ? hits[hit] : -1) ? 1.0f : 0.8f)}); }
    if (sparks.size() > 65000) sparks.resize(65000); if (!sparks.empty()) card.write(9, sparks.data(), sparks.size() * 16);
    const size_t np = panels.size(), nb = std::min<size_t>(boxes.size(), 3900), nl = std::min<size_t>(letters.size(), 12000); std::vector<Mark> marks(panels); marks.insert(marks.end(), boxes.begin(), boxes.begin() + (long)nb); marks.insert(marks.end(), letters.begin(), letters.begin() + (long)nl); const uint32_t parts[3][4] = {{0, (uint32_t)np}, {(uint32_t)np, (uint32_t)nb}, {(uint32_t)(np + nb), (uint32_t)nl}}; for (int i = 0; i < 3; i++) card.write((uint64_t)(23 + i), parts[i], 16); card.write(10, marks.data(), marks.size() * sizeof(Mark));
    const V2 m = middle(); f.page[0] = (uint32_t)W(), f.page[1] = (uint32_t)H(), f.page[2] = frames, f.page[3] = (uint32_t)(had.lines.size() / 3); put(f.cam, at, focal()), put(f.right, right, m.x), put(f.up, up, m.y), put(f.ahead, ahead, eye.far * 0.92f * (1 - low)); const float hs = sinf(home()), hc = cosf(home()); const V3 sun = unit({-0.70f * hc + 0.52f * hs, 0.70f * hs + 0.52f * hc, 0.31f}); put(f.sun, sun, 0); f.grid[0] = had.x0, f.grid[1] = had.y0, f.grid[2] = History::CELL, f.grid[3] = (float)had.nx; f.size[0] = had.halfX, f.size[1] = had.halfY; static float most = 0; if (most == 0) for (auto &t : had.trunks) most = std::max(most, t.h); f.size[2] = most + 0.1f, f.size[3] = (float)had.ny;
    f.tune[0] = 1.0f / (float)(gathered + 1), f.tune[1] = (float)spp, f.tune[2] = (float)had.ringsAt, f.tune[3] = (float)had.glyphsAt; f.mood[0] = canvas.scale, f.mood[1] = glow, f.mood[2] = nearTrunk >= 0 ? height(had.trunks[nearTrunk]) * focal() / eye.far / canvas.scale : 0, f.mood[3] = 0.85f; f.at[1] = (uint32_t)sparks.size(), f.at[2] = (uint32_t)nb, f.at[3] = (uint32_t)nl; card.write(1, &f, sizeof f);
    if (gathered < 40) gathered++, card.run(100, 300, (W() + 7) / 8, (H() + 7) / 8); if (!sparks.empty()) card.run(102, 302, (int)(sparks.size() + 63) / 64, 1); card.run(103, 303, (lw + 7) / 8, (lh + 7) / 8), card.run(104, 304, (lw + 7) / 8, (lh + 7) / 8), card.run(104, 314, (lw + 7) / 8, (lh + 7) / 8), card.run(105, 305, (int)np, 1), card.run(105, 315, (int)nb, 1), card.run(105, 325, (int)nl, 1), card.run(106, 306, (W() + 7) / 8, (H() + 7) / 8);
    if (!card.done(top)) { works = false, wrong = card.why; return; } canvas.surface = card.handle(top);
  }
};
#ifndef __wasm__
int main(int argc, char **argv) {
  static Forest t; t.canvas.size(1600, 900); double began = now(); if (argc < 2 || !t.load(argv[1])) return fprintf(stderr, "%s\n", t.wrong.c_str()), 1; fprintf(stderr, "%d files, %zu lines, %d commits, %.0f x %.0f; read in %.0f ms\n", (int)t.had.files.size(), (size_t)t.had.files.back().from + t.had.files.back().count, t.had.total(), t.had.halfX * 2, t.had.halfY * 2, (now() - began) * 1000); char line[512], word[256]; float x, y, s; int id; const auto step = [&](bool shown = true) { t.tick(1 / 60.0); if (shown) t.draw(); };
  while (fgets(line, sizeof line, stdin)) {
    if (sscanf(line, "size %f %f %f", &x, &y, &s) == 3) t.canvas.scale = s, t.canvas.size((int)x, (int)y), t.sized();
    else if (strchr("dmu", line[0]) && sscanf(line + 1, " %d %f %f", &id, &x, &y) == 3) t.touch(id, line[0], {x, y}), step();
    else if (sscanf(line, "key %255s", word) == 1) t.key(word), step(); else if (sscanf(line, "press %255[^\n]", word) == 1) t.press(word); else if (sscanf(line, "wheel %f %f %f", &x, &y, &s) == 3) t.wheel({x, y}, s);
    else if (strncmp(line, "read", 4) == 0 && line[4] == '\n') { while (t.arrived == 0) usleep(1000); while (!t.ready()) step(false); }
    else if (strncmp(line, "grown", 5) == 0) t.day = t.daySet = (float)t.had.total(), t.growing = false, t.low = 0;
    else if (sscanf(line, "file %255s", word) == 1) { for (size_t i = 0; i < t.had.files.size(); i++) if (t.had.files[i].name == word) { const Trunk &k = t.had.trunks[i]; t.fly({k.x, k.y, k.r * 2.6f * 1.55f, 0}, 0.05f); } }
    else if (sscanf(line, "read %f", &x) == 1) { if (t.nearTrunk >= 0) t.fly(t.reading((int)(t.had.trunks[t.nearTrunk].first + x)), 0.05f); }
    else if (sscanf(line, "skip %f", &x) == 1) for (float n = 0; n < x; n += 1 / 60.0f) step(false);
    else if (sscanf(line, "wait %f", &x) == 1) for (float n = 0; n < x; n += 1 / 60.0f) step();
    else if (sscanf(line, "film %255s %d", word, &id) == 2) { t.bare = true; for (int i = 0; i < id; i++) { t.day = Forest::TENTH * (float)t.had.total() * (float)(i + 1) / (float)id, t.gathered = 0; for (int n = 0; n < 6; n++) t.draw(); char to[300]; snprintf(to, sizeof to, "%s-%03d", word, i); t.card.shot(to, t.canvas.width, t.canvas.height); } }
    else if (sscanf(line, "shot %255s", word) == 1) t.card.shot(word, t.canvas.width, t.canvas.height);
  }
}
#else
int main(int argc, char **argv) { if (argc > 1 && strcmp(argv[1], "shown") == 0) { if (argc > 3) writeFile(Forest::FIND, ""); if (argc > 2) writeFile(Forest::FILMED, argv[2]); for (const char *file : {Forest::SHOWN, Forest::STARTED}) { while (access(file, F_OK) != 0) usleep(30000); fputs(readFile(file).c_str(), stdout), fflush(stdout); } return 0; } static Forest t; if (argc < 2) return fputs("usage: forest FOLDER [fingers]\n", stderr), 2; if (!t.load(argv[1])) fprintf(stderr, "forest: %s\n", t.wrong.c_str()); if (argc > 2) t.takeFingers(); return bench::run(t, "Every line Dolly ever had", 1200, 800); }
#endif
