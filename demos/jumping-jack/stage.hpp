// The puppet before its wall as light meets it: paper on paper on a wall, each a little in front of the next, threads and
// wooden beads. Every part of paper is a table of distances to its edge, so edges and shadows are smooth without chance.
#pragma once
#include "picture.hpp"
#include "puppet.hpp"
namespace stage {
using namespace bench;
constexpr int MOST = 16, CORDS = 24;
struct Side { float at[2], middle[2], cs, sn, high, mirrored; float cut[2], out[2]; float pin[2], pinned, reach; }; // as the shader has it
struct Cord { float a[2], b[2]; float wide, bead, b0, b1; };
struct Stage {
  int across = 0, down = 0, skinW = 0, skinH = 0, parts = 0, cords = 0; float cell = 1, zoom = 1, left = 0, top = 0; bool flat = false;
  std::vector<float> table; std::vector<uint32_t> skin; Side side[MOST] = {}; Cord cord[CORDS] = {};

  void dress(const Photo &even) { // the drawing's colours, 1536 along its longer side
    const double by = std::max(1.0, std::max(even.width, even.height) / 1536.0); skinW = (int)(even.width / by), skinH = (int)(even.height / by), skin.resize((size_t)skinW * skinH);
    together(skinH, [&](int y) { for (int x = 0; x < skinW; x++) { const int x0 = (int)(x * by), x1 = std::max(x0 + 1, (int)((x + 1) * by)), y0 = (int)(y * by), y1 = std::max(y0 + 1, (int)((y + 1) * by)); uint32_t sum[3] = {}, n = 0; for (int v = y0; v < std::min(y1, even.height); v++) for (int u = x0; u < std::min(x1, even.width); u++, n++) for (int c = 0; c < 3; c++) sum[c] += even.rgba[((size_t)v * even.width + u) * 4 + c]; n = std::max(1u, n); skin[(size_t)y * skinW + x] = 0xff000000u | sum[2] / n << 16 | sum[1] / n << 8 | sum[0] / n; } });
  }
  void take(const Puppet &p) {
    parts = std::min<int>(MOST, (int)p.parts.size()), across = p.cut.width / 2, down = p.cut.height / 2, cell = (float)(2 / p.unit()), table.assign((size_t)parts * across * down, 0);
    const auto order = p.order();
    together(parts, [&](int k) { // exact distances: along rows, then the lowest of parabolas down each column
      const auto &paper = p.parts[(size_t)order[(size_t)k]].paper; std::vector<float> to[2]; const int w = across, h = down;
      for (int sign : {0, 1}) { auto &d = to[sign]; d.assign((size_t)w * h, 1e6f); auto set = [&](int x, int y) { return (paper[(size_t)(y * 2 * p.cut.width + x * 2)] != 0) == (sign == 0); };
        for (int y = 0; y < h; y++) { float run = 1e4f; for (int x = 0; x < w; x++) run = set(x, y) ? 0 : run + 1, d[(size_t)y * w + x] = run; run = 1e4f; for (int x = w - 1; x >= 0; x--) run = set(x, y) ? 0 : run + 1, d[(size_t)y * w + x] = std::min(d[(size_t)y * w + x], run); }
        std::vector<float> f((size_t)h), z((size_t)h + 1); std::vector<int> v((size_t)h);
        for (int x = 0; x < w; x++) { for (int y = 0; y < h; y++) f[(size_t)y] = d[(size_t)y * w + x] * d[(size_t)y * w + x]; int n = 0; v[0] = 0, z[0] = -1e9f, z[1] = 1e9f;
          for (int q = 1; q < h; q++) { float s; while ((s = ((f[(size_t)q] + (float)(q * q)) - (f[(size_t)v[(size_t)n]] + (float)(v[(size_t)n] * v[(size_t)n]))) / (float)(2 * q - 2 * v[(size_t)n])) <= z[(size_t)n]) n--; n++, v[(size_t)n] = q, z[(size_t)n] = s, z[(size_t)n + 1] = 1e9f; }
          n = 0; for (int q = 0; q < h; q++) { while (z[(size_t)n + 1] < (float)q) n++; const float a = (float)(q - v[(size_t)n]); d[(size_t)q * w + x] = sqrtf(a * a + f[(size_t)v[(size_t)n]]); } } }
      float *own = &table[(size_t)k * w * h]; std::vector<float> &d = to[0]; for (size_t i = 0; i < d.size(); i++) d[i] = (d[i] - to[1][i]) * cell;
      for (int again = 0; again < 7; again++) { for (size_t i = 0; i < d.size(); i++) { const size_t x = i % w, y = i / w; own[i] = (d[i] * 2 + d[x ? i - 1 : i] + d[x + 1 < (size_t)w ? i + 1 : i] + d[y ? i - w : i] + d[y + 1 < (size_t)h ? i + w : i]) / 6; } if (again < 6) std::copy(own, own + d.size(), d.begin()); } // no stairs along the edge
    });
  }
  void pose(const Puppet &p) {
    const auto order = p.order(); cords = 0;
    for (int k = 0; k < parts; k++) { const Part &q = p.parts[(size_t)order[(size_t)k]]; const bool under = q.parent >= 0 && !q.stiff;
      P2 out = {-q.across.y, q.across.x}; if (dot(q.pin - q.cut, out) < 0) out = out * -1.0;
      side[k] = {{(float)q.at.x, (float)q.at.y}, {(float)q.middle.x, (float)q.middle.y}, (float)cos(q.turn), (float)sin(q.turn), 0.020f - 0.004f * (float)std::clamp(p.depth(order[(size_t)k]), -2, 3), under ? 1.0f : 0.0f, {(float)q.cut.x, (float)q.cut.y}, {(float)out.x, (float)out.y}, {0, 0}, under ? 1.0f : 0.0f, (float)(size(q.pin - q.cut) + q.lever + q.round + 0.01)};
      const P2 pin = q.place(q.pin); side[k].pin[0] = (float)pin.x, side[k].pin[1] = (float)pin.y; }
    if (flat) return;
    auto add = [&](P2 a, P2 b, float bead) { if (cords < CORDS) cord[cords++] = {{(float)a.x, (float)a.y}, {(float)b.x, (float)b.y}, 0.0016f, bead, 0, 0}; };
    const P2 nail = p.parts[0].place(p.nail); add(nail + P2{0, -2}, nail, 0);
    for (auto &c : p.cords) { P2 low; for (int k : c.parts) low = low + p.parts[(size_t)k].place(p.parts[(size_t)k].knot) * (1.0 / (double)c.parts.size()); low.y += 0.03, low.x = low.x * 0.5 + c.bead.x * 0.5;
      for (int k : c.parts) add(p.parts[(size_t)k].place(p.parts[(size_t)k].knot), low, 0); add(low, c.bead, 0.017f); }
  }

  float edge(int k, float x, float y) const { // of part k's paper at a place of its drawing; below 0 inside
    x = x / cell, y = y / cell; const float u = std::clamp(x, 0.0f, (float)across - 1.001f), v = std::clamp(y, 0.0f, (float)down - 1.001f); const int i = (int)u, j = (int)v; const float a = u - (float)i, b = v - (float)j; const float *t = &table[((size_t)k * down + j) * across + i];
    return (t[0] * (1 - a) + t[1] * a) * (1 - b) + (t[across] * (1 - a) + t[across + 1] * a) * b + (fabsf(x - u) + fabsf(y - v)) * cell;
  }
  V2 drawn(int k, float x, float y) const { const Side &s = side[k]; x -= s.at[0], y -= s.at[1]; return {x * s.cs + y * s.sn + s.middle[0], y * s.cs - x * s.sn + s.middle[1]}; }
  V3 colour(float x, float y) const {
    x = x * (float)std::max(skinW, skinH) - 0.5f, y = y * (float)std::max(skinW, skinH) - 0.5f; if (x < -1 || y < -1 || x > (float)skinW || y > (float)skinH) return {-1, 0, 0};
    x = std::clamp(x, 0.0f, (float)skinW - 1.001f), y = std::clamp(y, 0.0f, (float)skinH - 1.001f); const int i = (int)x, j = (int)y; const float a = x - (float)i, b = y - (float)j; const uint32_t *t = &skin[(size_t)j * skinW + i]; float c[3];
    for (int n = 0; n < 3; n++) { auto one = [&](uint32_t p) { return (float)(p >> (n * 8) & 255) / 255; }; const float v = (one(t[0]) * (1 - a) + one(t[1]) * a) * (1 - b) + (one(t[skinW]) * (1 - a) + one(t[skinW + 1]) * a) * b; c[n] = v * v; }
    return {c[0], c[1], c[2]};
  }
  float shade(float x, float y, float high) const { // how much light comes past what is nearer to it
    float light = 1; for (int k = 0; k < parts; k++) if (const float over = side[k].high - high; over > 0.0005f) { const V2 q = drawn(k, x - over * 0.9f, y - over * 1.3f); const float soft = over * 0.75f + 0.0012f, e = std::clamp(0.5f - edge(k, q.x, q.y) / soft / 2, 0.0f, 1.0f); light *= 1 - 0.62f * e * e * (3 - 2 * e); }
    return light;
  }
  V3 at(float px, float py) const {
    const float x = (px - left) / zoom, y = (py - top) / zoom, lamp = 1.12f - 0.42f * ((x - 0.25f) * (x - 0.25f) + (y - 0.2f) * (y - 0.2f)); const float fine = 0.75f / zoom;
    V3 out; float seen = 1; // what is still to be covered at this point
    auto lay = [&](V3 c, float cover) { out = out + c * (seen * cover), seen *= 1 - cover; };
    for (int k = 0; k < parts && !flat; k++) if (side[k].pinned > 0) { const float dx = (x - side[k].pin[0]) / 0.0085f, dy = (y - side[k].pin[1]) / 0.0085f, r = sqrtf(dx * dx + dy * dy); if (r < 1.2f) { const float up = sqrtf(std::max(0.0f, 1 - r * r)), glint = powf(std::max(0.0f, up * 0.75f - dx * 0.4f - dy * 0.52f), 24); lay(V3{0.72f, 0.47f, 0.13f} * (0.35f + 0.65f * std::max(0.0f, up * 0.75f - dx * 0.4f - dy * 0.52f)) + V3{1, 0.9f, 0.7f} * glint, std::clamp((1 - r) * 0.0085f / fine + 0.5f, 0.0f, 1.0f)); } }
    for (int k = 0; k < parts && seen > 0.004f; k++) {
      V2 q = drawn(k, x, y); const float e = edge(k, q.x, q.y); if (e > fine) continue;
      const V2 l = drawn(k, x - 0.0022f, y - 0.003f), whole = q; const float lit = std::clamp((edge(k, l.x, l.y) - e) * 260, -1.0f, 1.0f) * std::clamp(1 + e / 0.004f, 0.0f, 1.0f);
      V3 c{0.90f, 0.88f, 0.83f};
      if (side[k].mirrored > 0) { const float dx = q.x - side[k].cut[0], dy = q.y - side[k].cut[1], t = dx * side[k].out[0] + dy * side[k].out[1]; if (t > 0 && dx * dx + dy * dy < side[k].reach * side[k].reach) { q = {q.x - 2 * t * side[k].out[0], q.y - 2 * t * side[k].out[1]}; if (edge(k, q.x, q.y) > 0) q.x = -9; } }
      if (q.x > -5) if (const V3 own = colour(q.x, q.y); own.x >= 0) c = own;
      (void)whole; lay(c * (lamp * shade(x, y, side[k].high) * (1 + 0.16f * lit) * 0.93f), std::clamp(0.5f - e / fine / 2, 0.0f, 1.0f));
    }
    if (seen > 0.004f) for (int k = cords; k-- > 0 && seen > 0.004f;) { const Cord &c = cord[k];
      if (c.bead > 0) { const float dx = (x - c.b[0]) / c.bead, dy = (y - c.b[1]) / c.bead, r = sqrtf(dx * dx + dy * dy); if (r < 1.1f) { const float up = sqrtf(std::max(0.0f, 1 - r * r)), to = std::max(0.0f, up * 0.62f - dx * 0.44f - dy * 0.6f); lay(V3{0.72f, 0.13f, 0.08f} * (0.22f + 0.85f * to) + V3{1, 0.95f, 0.9f} * (0.7f * powf(to, 40)), std::clamp((1 - r) * c.bead / fine + 0.5f, 0.0f, 1.0f)); } }
      const float ax = x - c.a[0], ay = y - c.a[1], bx = c.b[0] - c.a[0], by = c.b[1] - c.a[1], t = std::clamp((ax * bx + ay * by) / std::max(1e-9f, bx * bx + by * by), 0.0f, 1.0f), d = hypotf(ax - bx * t, ay - by * t); if (d < c.wide + fine) lay(V3{0.80f, 0.74f, 0.60f} * (lamp * shade(x, y, 0.008f)), std::clamp((c.wide - d) / fine + 0.5f, 0.0f, 1.0f)); }
    if (seen > 0.004f) {
      if (flat) { const V3 c = colour(x, y); lay(c.x < 0 ? V3{0.02f, 0.02f, 0.02f} : c * 0.16f, 1); }
      else { float dark = shade(x, y, 0); for (int k = 0; k < cords; k++) if (cord[k].bead > 0) { const float d = hypotf(x - cord[k].b[0] - 0.016f, y - cord[k].b[1] - 0.023f) - cord[k].bead; dark *= 1 - 0.5f * std::clamp(0.5f - d / 0.02f, 0.0f, 1.0f); } lay(V3{0.105f, 0.205f, 0.225f} * (lamp * dark), 1); }
    }
    return out;
  }
  static inline const std::string SHADER = R"(
struct Side { at: vec2f, middle: vec2f, cs: f32, sn: f32, high: f32, mirrored: f32, cut: vec2f, out: vec2f, pin: vec2f, pinned: f32, reach: f32 }
struct Cord { a: vec2f, b: vec2f, wide: f32, bead: f32, c: f32, d: f32 }
struct Look { across: i32, down: i32, skin_w: i32, skin_h: i32, parts: i32, cords: i32, flat_: i32, pad: i32, cell: f32, zoom: f32, left: f32, top: f32, side: array<Side, 16>, cord: array<Cord, 24> }
@group(0) @binding(3) var<storage, read_write> l: Look;
@group(0) @binding(4) var<storage, read_write> table: array<f32>;
@group(0) @binding(5) var<storage, read_write> skin: array<u32>;
var<private> have: vec3f; var<private> seen: f32;
fn lay(c: vec3f, cover: f32) { have += c * (seen * cover); seen *= 1.0 - cover; }
fn edge(k: i32, at: vec2f) -> f32 {
  let p = at / l.cell; let q = clamp(p, vec2f(0.0), vec2f(f32(l.across), f32(l.down)) - 1.001); let i = i32(q.x); let j = i32(q.y); let f = fract(q); let n = (k * l.down + j) * l.across + i;
  return mix(mix(table[n], table[n + 1], f.x), mix(table[n + l.across], table[n + l.across + 1], f.x), f.y) + (abs(p.x - q.x) + abs(p.y - q.y)) * l.cell;
}
fn drawn(k: i32, at: vec2f) -> vec2f { let p = at - l.side[k].at; let c = l.side[k].cs; let s = l.side[k].sn; return vec2f(p.x * c + p.y * s, p.y * c - p.x * s) + l.side[k].middle; }
fn colour(at: vec2f) -> vec4f {
  let size = vec2f(f32(l.skin_w), f32(l.skin_h)); var p = at * max(size.x, size.y) - 0.5; if (p.x < -1.0 || p.y < -1.0 || p.x > size.x || p.y > size.y) { return vec4f(0.0); }
  p = clamp(p, vec2f(0.0), size - 1.001); let i = i32(p.x); let j = i32(p.y); let f = fract(p); let n = j * l.skin_w + i;
  let c = mix(mix(unpack4x8unorm(skin[n]), unpack4x8unorm(skin[n + 1]), f.x), mix(unpack4x8unorm(skin[n + l.skin_w]), unpack4x8unorm(skin[n + l.skin_w + 1]), f.x), f.y).rgb; return vec4f(c * c, 1.0);
}
fn light_on(at: vec2f, high: f32) -> f32 {
  var light = 1.0;
  for (var k = 0; k < l.parts; k++) { let over = l.side[k].high - high; if (over > 0.0005) { let e = clamp(0.5 - edge(k, drawn(k, at - over * vec2f(0.9, 1.3))) / (over * 0.75 + 0.0012) / 2.0, 0.0, 1.0); light *= 1.0 - 0.62 * e * e * (3.0 - 2.0 * e); } }
  return light;
}
fn shade(p: vec2f) -> vec3f {
  let at = (p - vec2f(l.left, l.top)) / l.zoom; let away = at - vec2f(0.25, 0.2); let lamp = 1.12 - 0.42 * dot(away, away); let fine = 0.75 / l.zoom; have = vec3f(0.0); seen = 1.0;
  if (l.flat_ == 0) { for (var k = 0; k < l.parts; k++) { if (l.side[k].pinned < 0.5) { continue; } let d = (at - l.side[k].pin) / 0.0085; let r = length(d); if (r < 1.2) { let to = max(0.0, sqrt(max(0.0, 1.0 - r * r)) * 0.75 - d.x * 0.4 - d.y * 0.52); lay(vec3f(0.72, 0.47, 0.13) * (0.35 + 0.65 * to) + vec3f(1.0, 0.9, 0.7) * pow(to, 24.0), clamp((1.0 - r) * 0.0085 / fine + 0.5, 0.0, 1.0)); } } }
  for (var k = 0; k < l.parts; k++) {
    if (seen <= 0.004) { break; }
    var q = drawn(k, at); let e = edge(k, q); if (e > fine) { continue; }
    let rim = clamp((edge(k, drawn(k, at - vec2f(0.0022, 0.003))) - e) * 260.0, -1.0, 1.0) * clamp(1.0 + e / 0.004, 0.0, 1.0);
    var c = vec3f(0.90, 0.88, 0.83); var bare = false;
    if (l.side[k].mirrored > 0.0) { let d = q - l.side[k].cut; let t = dot(d, l.side[k].out); if (t > 0.0 && dot(d, d) < l.side[k].reach * l.side[k].reach) { q -= 2.0 * t * l.side[k].out; bare = edge(k, q) > 0.0; } }
    if (!bare) { let own = colour(q); if (own.a > 0.0) { c = own.rgb; } }
    lay(c * (lamp * light_on(at, l.side[k].high) * (1.0 + 0.16 * rim) * 0.93), clamp(0.5 - e / fine / 2.0, 0.0, 1.0));
  }
  for (var k = l.cords - 1; k >= 0; k--) {
    if (seen <= 0.004) { break; }
    let c = l.cord[k];
    if (c.bead > 0.0) { let d = (at - c.b) / c.bead; let r = length(d); if (r < 1.1) { let to = max(0.0, sqrt(max(0.0, 1.0 - r * r)) * 0.62 - d.x * 0.44 - d.y * 0.6); lay(vec3f(0.72, 0.13, 0.08) * (0.22 + 0.85 * to) + vec3f(1.0, 0.95, 0.9) * (0.7 * pow(to, 40.0)), clamp((1.0 - r) * c.bead / fine + 0.5, 0.0, 1.0)); } }
    let a = at - c.a; let b = c.b - c.a; let d = length(a - b * clamp(dot(a, b) / max(1e-9, dot(b, b)), 0.0, 1.0)); if (d < c.wide + fine) { lay(vec3f(0.80, 0.74, 0.60) * (lamp * light_on(at, 0.008)), clamp((c.wide - d) / fine + 0.5, 0.0, 1.0)); }
  }
  if (seen > 0.004) {
    if (l.flat_ != 0) { let c = colour(at); lay(select(vec3f(0.02), c.rgb * 0.16, c.a > 0.0), 1.0); }
    else { var dark = light_on(at, 0.0); for (var k = 0; k < l.cords; k++) { if (l.cord[k].bead > 0.0) { dark *= 1.0 - 0.5 * clamp(0.5 - (length(at - l.cord[k].b - vec2f(0.016, 0.023)) - l.cord[k].bead) / 0.02, 0.0, 1.0); } } lay(vec3f(0.105, 0.205, 0.225) * (lamp * dark), 1.0); }
  }
  return have;
}
)";
  bool fresh = true;
  void fill(Compute &c) {
    struct { int32_t n[8]; float f[4]; } head = {{across, down, skinW, skinH, parts, cords, flat, 0}, {cell, zoom, left, top}}; std::string all((const char *)&head, sizeof head); all.append((const char *)side, sizeof side), all.append((const char *)cord, sizeof cord);
    c.write(3, all.data(), all.size()); if (fresh) c.write(4, table.data(), table.size() * 4), c.write(5, skin.data(), skin.size() * 4), fresh = false;
  }
};
} // namespace stage
