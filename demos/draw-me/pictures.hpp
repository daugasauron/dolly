// The scenes on the page, drawn by things.wgsl: on the graphics card, straight into the window's surface and as fine as
// it keeps sixty pictures a second with, or, where there is none, the same source on the processors and coarser.
#pragma once
#include <algorithm>
#include <utility>
#include "compute.hpp"
#include "processors.hpp"

// How fine the pictures are drawn, 0 to FINEST: as fine as keeps sixty a second. A late frame need not be the pictures'
// doing, for the card and the processors serve others too: coarser is tried, and taken back where it gains little.
struct Fineness {
  static constexpr int FINEST = 6, FRAMES = 9;
  int level = 3, many = 0, most = FINEST; double usual = 0, fastest = 1e9; // usual: the quickest of the last FRAMES, since what others do with the card only slows a frame
  int from = 3, turn = 0; double fine = 0, coarse = 0; // a trial of COARSER levels, in turns with the one it came from
  double coarserFrom = 0, coarserRest = 5, finerFrom = 0, finerRest = 5; // when each may be tried again, after a rest that grows
  void judge(double took, double now) {
    if (took <= 0) return;
    fastest = std::min(fastest, took); if (++many < (took > 0.2 ? 3 : FRAMES)) return;
    usual = std::exchange(fastest, 1e9), many = 0;
    const auto tooFine = [&](int tried) { most = tried - 1, finerRest = std::min(finerRest * 2, 160.0), finerFrom = now + finerRest; };
    if (turn) { // others come and go: coarser stays only if it was quicker each time
      if (level < from) coarse = std::max(coarse, usual); else fine = std::min(fine, usual);
      if (coarse > fine * 0.65) level = from, turn = 0, coarserRest = std::min(coarserRest * 2, 160.0), coarserFrom = now + coarserRest;
      else if (++turn > TURNS) level = std::max(0, from - 2), turn = 0, tooFine(from);
      else level = level < from ? from : std::max(0, from - 2);
    } else if (usual > 0.030 && level > 0 && now >= coarserFrom) from = level, fine = usual, coarse = 0, turn = 1, level = std::max(0, level - 2);
    else if (level < (now < finerFrom ? most : FINEST) && (usual < 0.021 || now < coarserFrom)) level++;
  }
  static constexpr int TURNS = 3;
};

class Pictures {
  struct Tile { const drawn::Scene *scene; int x, y, w, h; bool large; };
  // What the shader works off: a part of the window each. PLACE is where its first point stands in the row of all points.
  struct Part { uint32_t x, y, w, h, by, samples, scene, place; };
  struct Work { uint32_t parts, width, height, a; Part part[16]; };
  // From coarse to fine: pixels to a point and samples of it, of the large picture and of the small ones, which give way first.
  static constexpr struct { uint32_t by, samples, smallBy, smallSamples; } LEVELS[] = {{4, 1, 6, 1}, {3, 1, 4, 1}, {2, 1, 3, 1}, {1, 1, 2, 1}, {1, 2, 1, 1}, {1, 4, 1, 2}, {1, 4, 1, 4}};
  static constexpr int GROUPS = 1024;
  bench::Compute card; int wide = 0, high = 0; size_t asked = 0; // the page the picture's buffer was made for, and its bytes
  bool tried = false, held = false; Fineness fineness; // held: while a model has the card, a frame's time says nothing about the pictures
  std::vector<Tile> tiles; std::vector<uint32_t> above;
  struct Kept { std::vector<uint32_t> points; int wide = 0, high = 0; unsigned round = 0; }; std::map<const drawn::Scene *, Kept> kept; double cost = 1e-6; unsigned round = 0;

  // The writing, of which only the rows go to the card that are not what it has.
  void write(const bench::Canvas &canvas) {
    const size_t wide = (size_t)canvas.width, high = (size_t)canvas.height;
    if (above.size() != canvas.pixels.size()) { above = canvas.pixels, card.write(3, above.data(), above.size() * 4); return; }
    const auto same = [&](size_t y) { return memcmp(&above[y * wide], &canvas.pixels[y * wide], wide * 4) == 0; };
    size_t first = 0, last = high; while (first < last && same(first)) first++; while (last > first && same(last - 1)) last--;
    if (last > first) memcpy(&above[first * wide], &canvas.pixels[first * wide], (last - first) * wide * 4), card.write(3, &above[first * wide], (last - first) * wide * 4, first * wide * 4);
  }
  void work(Kept &own, const Tile &t) {
    const float k = std::min(1.0f, sqrtf((float)(0.08 / cost) * (t.large ? 0.5f : 0.25f) / (float)(t.w * t.h))); const int wide = own.wide = std::max(32, (int)((float)t.w * k)), high = own.high = std::max(20, (int)((float)t.h * k));
    own.points.resize((size_t)wide * high); drawn::S = *t.scene; const double began = bench::now();
    bench::together(high, [&](int j) {
      for (int i = 0; i < wide; i++) {
        const drawn::vec3f c = drawn::shown(drawn::seen((((float)i + 0.5f) / (float)wide * 2 - 1) * 1.6f, 1 - ((float)j + 0.5f) / (float)high * 2)) * 255.0f;
        own.points[(size_t)j * wide + i] = 0xff000000u | (uint32_t)(c.z + 0.5f) << 16 | (uint32_t)(c.y + 0.5f) << 8 | (uint32_t)(c.x + 0.5f);
      }
    });
    cost += ((bench::now() - began) / (double)own.points.size() - cost) * 0.1;
  }
  // On the processors the large picture is drawn at each round and two of the small ones in turn, all in some 80 ms.
  void here(bench::Canvas &canvas, const Tile &t) {
    const auto [at, unseen] = kept.try_emplace(t.scene); Kept &own = at->second; own.round = round;
    if (unseen || t.large || (tiles.size() + round) % 3 == 0) work(own, t);
    const int wide = own.wide, high = own.high; const std::vector<uint32_t> &points = own.points;
    // Between the points it runs on evenly, counted in 1/256 of one.
    const auto place = [](int at, int size, int many, int &first, int &rest) { const int k = std::clamp(((2 * at + 1) * many * 128) / size - 128, 0, (many - 1) * 256); first = k >> 8, rest = k & 255; };
    const auto blend = [](uint32_t a, uint32_t b, uint32_t k) { return ((((a & 0xff00ff) * (256 - k) + (b & 0xff00ff) * k) >> 8) & 0xff00ff) | ((((a >> 8) & 0xff) * (256 - k) + ((b >> 8) & 0xff) * k) & 0xff00) | 0xff000000; };
    std::vector<int> from((size_t)t.w), part((size_t)t.w); for (int x = 0; x < t.w; x++) place(x, t.w, wide, from[(size_t)x], part[(size_t)x]);
    for (int y = std::max(0, -t.y); y < t.h && t.y + y < canvas.height; y++) {
      int row, rest; place(y, t.h, high, row, rest); const uint32_t *one = &points[(size_t)row * wide], *two = row + 1 < high ? one + wide : one; uint32_t *to = &canvas.pixels[(size_t)(t.y + y) * (size_t)canvas.width + (size_t)t.x];
      for (int x = 0; x < t.w && t.x + x < canvas.width; x++) { const int a = from[(size_t)x], b = a + 1 < wide ? a + 1 : a; const uint32_t k = (uint32_t)part[(size_t)x]; to[x] = blend(blend(one[a], one[b], k), blend(two[a], two[b], k), (uint32_t)rest); }
    }
  }
public:
  std::string shader; // things.wgsl

  bool onCard(const bench::Canvas &canvas) {
    if (!tried && canvas.window) tried = true, card.open((HEAD + shader + MAIN).c_str(), 4);
    return canvas.window && card.well();
  }
  void clear() { tiles.clear(), std::erase_if(kept, [&](auto &k) { return k.second.round != round; }), round++; }
  // A scene's place on the page. On the card it shows through the writing there; what is written on it afterwards covers it.
  void add(bench::Canvas &canvas, const drawn::Scene &scene, int x, int y, int w, int h, bool large) {
    x = std::max(0, x), w = std::min(w, canvas.width - x), h = std::min(h, canvas.height - y); if (w <= 0 || h <= 0 || y < 0 || tiles.size() == 15) return;
    tiles.push_back({&scene, x, y, w, h, large}); if (!onCard(canvas)) return here(canvas, tiles.back());
    for (int row = y; row < y + h; row++) std::fill_n(&canvas.pixels[(size_t)row * canvas.width + x], w, 0u);
  }
  // Shows the page on the card, WRITTEN: with new writing. BUSY: the model has the card, and how long a frame takes says nothing.
  // False where there is no card.
  int level() const { return fineness.level; }
  double usual() const { return fineness.usual; }
  bool show(bench::Canvas &canvas, double time, bool written, bool busy) {
    if (!onCard(canvas)) return false;
    if (busy) held = true; else if (std::exchange(held, false)) { const int level = std::max(fineness.level, Fineness{}.level); fineness = {}, fineness.level = fineness.from = level; }
    else fineness.judge(canvas.shown, bench::now());
    if (fineness.level == 0 && fineness.usual > 0.2) return card.close(), false; // one that only pretends to be a card: the processors are quicker
    const auto &fine = LEVELS[fineness.level]; if (written) write(canvas);
    Work work = {0, (uint32_t)canvas.width, (uint32_t)canvas.height, 0, {}}; std::vector<drawn::Scene> scenes; uint32_t all = 0;
    const auto part = [&](int x, int y, int w, int h, uint32_t by, uint32_t samples, uint32_t scene) { work.part[work.parts++] = {(uint32_t)x, (uint32_t)y, (uint32_t)w, (uint32_t)h, by, samples, scene, all}, all += ((uint32_t)w + by - 1) / by * (((uint32_t)h + by - 1) / by); };
    for (const Tile &t : tiles) part(t.x, t.y, t.w, t.h, t.large ? fine.by : fine.smallBy, t.large ? fine.samples : fine.smallSamples, (uint32_t)scenes.size()), scenes.push_back(*t.scene), scenes.back().time = (float)time;
    if (written || tiles.empty()) part(0, 0, canvas.width, canvas.height, 1, 0, 0);
    if (scenes.empty()) scenes.emplace_back();
    // solo takes a surface's size once, when it is named: a page of another size asks for more room, which is another buffer.
    if (canvas.width != wide || canvas.height != high) wide = canvas.width, high = canvas.height, asked = std::max(asked, canvas.pixels.size() * 4) + 256;
    card.write(0, &work, sizeof work), card.write(1, scenes.data(), scenes.size() * sizeof scenes[0]), card.room(2, asked);
    const uint32_t groups = (all + 63) / 64; if (!card.start(std::min<uint32_t>(groups, GROUPS), (groups + GROUPS - 1) / GROUPS)) return false;
    return canvas.surface = card.handle(2), true;
  }
private:
  static inline const std::string HEAD = R"(
struct Part { x: u32, y: u32, w: u32, h: u32, by: u32, samples: u32, scene: u32, place: u32 }
struct Work { parts: u32, width: u32, height: u32, a: u32, part: array<Part, 16> }
var<private> S: Scene;
var<private> DAY: vec3f;
var<private> WARM: vec3f;
var<private> ABOUT: f32;
fn rgb(v: vec4f) -> vec3f { return v.xyz; }
)", MAIN = R"(
@group(0) @binding(0) var<storage, read_write> work: Work;
@group(0) @binding(1) var<storage, read_write> scenes: array<Scene>;
@group(0) @binding(2) var<storage, read_write> lit: array<u32>;
@group(0) @binding(3) var<storage, read_write> over: array<u32>;
fn spot(i: u32, all: u32) -> vec2f {
  if (all == 1u) { return vec2f(0.5); }
  if (all == 2u) { return select(vec2f(0.25), vec2f(0.75), i == 1u); }
  return vec2f(f32((i * 2u) % 4u + i / 2u) + 0.5, f32(i) + 0.5) / 4.0; // four, no two in a row or a column
}
@compute @workgroup_size(64) fn main(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) local: u32) {
  let at = (group.y * 1024u + group.x) * 64u + local; var k = work.parts - 1u;
  while (k > 0u && work.part[k].place > at) { k--; }
  let p = work.part[k]; let wide = (p.w + p.by - 1u) / p.by; let i = at - p.place; let x = (i % wide) * p.by; let y = (i / wide) * p.by;
  if (y >= p.h) { return; }
  if (p.samples == 0u) { let to = y * work.width + x; if (over[to] >= 0xff000000u) { lit[to] = over[to]; } return; }
  S = scenes[p.scene]; var c = vec3f(0.0);
  for (var n = 0u; n < p.samples; n++) { let q = (vec2f(f32(x), f32(y)) + spot(n, p.samples) * f32(p.by)) / vec2f(f32(p.w), f32(p.h)); c += shown(seen((q.x * 2.0 - 1.0) * 1.6, 1.0 - q.y * 2.0)); }
  c = c / f32(p.samples);
  for (var v = y; v < min(y + p.by, p.h); v++) { for (var u = x; u < min(x + p.by, p.w); u++) {
    let to = (p.y + v) * work.width + p.x + u; let top = over[to]; if (top >= 0xff000000u) { continue; }
    let o = unpack4x8unorm(top); lit[to] = pack4x8unorm(vec4f(mix(c, o.rgb, o.a), 1.0));
  } }
}
)";
};
