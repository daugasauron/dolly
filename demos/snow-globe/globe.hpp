// The snow globe on the graphics card (gpu@0). A ball of water in thin glass on a turned foot, in a dark room with a candle.
// bake    the village's distance field, 128 to the side, with the two nearest things of each place; done again when a thing is added
// shade   which lamp is seen from where, and how much of the sky, 64 to the side
// room    the far room as a panorama, for all that the glass mirrors and bends
// move    the flakes: carried by the water, sinking, lying down on what bears them, lifted again by a storm
// carry, gather, press, even   the water: carried, and its pressure found, so that it flows round what stands there
// drift   how deep the snow lies, counted from the flakes that lie there
// look    each pixel's way: into the glass, bent, to the village or out again at the back, bent once more
// splat   each flake where the glass shows it: its bent way to the eye is solved for
// glow    a small copy, blurred both ways
// show    all of it together, and what the program draws on top
#pragma once
#include "card.hpp"
namespace globe {
struct Thing { float at[4], size[4], tint[4]; }; // where and how it is turned; its measures and kind; its colour and a number of its own
struct Lamp { float at[4], power[4]; };
enum Kind { HOUSE = 1, CHURCH, FIR, POST, SNOWMAN, OWN, TREE, BEACON };
struct Globe {
  static constexpr float K = 1.42f; static constexpr int THINGS = 48, LAMPS = 6, OWN_W = 384, OWN_H = 192, DRIFT = 256;
  struct Frame {
    uint32_t page[4]; float cam[4], right[4], up[4], ahead[4], at[4], turn[4], candle[4], mood[4], down[4], slosh[4], swirl[4], own[4], pane[4], tune[4], knock[4], sleigh[4]; Lamp lamps[LAMPS]; Thing things[THINGS];
  } frame = {};
  Card card; std::vector<uint32_t> above; size_t pageRoom = 0; bool fresh = true, laid = false; uint32_t flakes = 0, frames = 0; int lw = 0, lh = 0, wide = 0, young = 0; // young: pictures since the page got this size
  bool begin(uint32_t many) {
    flakes = many; if (!card.open()) return false; const std::string h = HEAD, w = h + SHAPES, r = h + ROOM;
    card.pipeline(100, w + BAKE), card.pipeline(101, h + WALK + SHADE), card.pipeline(102, r + PANORAMA), card.pipeline(103, h + WALK + FLOW + STREAM + MOVE), card.pipeline(120, h + WALK + FLOW + MASK), card.pipeline(121, h + FLOW + STREAM + CARRY), card.pipeline(122, h + FLOW + GATHER), card.pipeline(123, h + FLOW + PRESS), card.pipeline(124, h + FLOW + EVEN), card.pipeline(104, h + LAY), card.pipeline(105, w + WALK + ROOM + LOOK), card.pipeline(106, h + SPLAT), card.pipeline(107, h + SMALL), card.pipeline(108, h + BLUR), card.pipeline(109, h + SHOW), card.pipeline(110, CLEAR); if (!card.ready()) return false;
    card.buffer(1, sizeof frame), card.buffer(2, 128 * 128 * 128 * 4), card.buffer(3, 64 * 64 * 64 * 8), card.buffer(4, (size_t)OWN_W * OWN_H * 4), card.buffer(5, 1024 * 512 * 4), card.buffer(6, (size_t)flakes * 32), card.buffer(7, DRIFT * DRIFT * 4), card.buffer(8, DRIFT * DRIFT * 4);
    for (int b : {20, 21}) card.buffer((uint64_t)b, 48 * 48 * 48 * 16); for (int b : {22, 23, 24}) card.buffer((uint64_t)b, 48 * 48 * 48 * 4); const uint32_t odd[4] = {1, 0, 0, 0}, even[4] = {}; card.buffer(25, 16), card.buffer(26, 16), card.write(25, even, 16), card.write(26, odd, 16);
    std::vector<float> none((size_t)OWN_W * OWN_H, 1.0f); card.write(4, none.data(), none.size() * 4);
    std::vector<float> start((size_t)flakes * 8); uint32_t s = 9; const auto dice = [&] { s ^= s << 13, s ^= s >> 17, s ^= s << 5; return (float)(s >> 8) / 16777216.0f; };
    for (size_t i = 0; i < flakes; i++) { float x, y, z; do x = dice() * 2 - 1, y = dice() * 1.4f - 0.42f, z = dice() * 2 - 1; while (x * x + y * y + z * z > 0.92f); start[i * 8] = x, start[i * 8 + 1] = y, start[i * 8 + 2] = z; }
    card.write(6, start.data(), start.size() * 4); return true;
  }
  void own(const std::vector<float> &field) { card.write(4, field.data(), field.size() * 4), fresh = true; }
  uint64_t shoot(const std::vector<uint32_t> &over, int pw, int ph) {
    const size_t area = (size_t)pw * (size_t)ph; frame.page[0] = (uint32_t)pw, frame.page[1] = (uint32_t)ph, frame.page[2] = frames++; frame.tune[0] = (float)flakes;
    if (wide != pw || area > pageRoom) wide = pw, young = 0; const float all = 1.0f / (float)++young; frame.mood[2] = std::max(frame.mood[2], all), frame.mood[3] = std::max(frame.mood[3], all); // the first ones have no earlier to be mixed with
    if (area > pageRoom) pageRoom = area, card.buffer(10, area * 16), card.buffer(11, area * 16), card.buffer(12, area * 4), card.buffer(13, area * 4), above.clear(), laid = false;
    if (lw != (pw + 7) / 8 || lh != (ph + 7) / 8) lw = (pw + 7) / 8, lh = (ph + 7) / 8, card.buffer(14, (size_t)(lw * lh) * 16), card.buffer(15, (size_t)(lw * lh) * 16), card.buffer(16, 16), card.buffer(17, 16), laid = false;
    if (!laid) { laid = true; const uint32_t across[4] = {1, 0, 0, 0}, down[4] = {0, 1, 0, 0}; card.write(16, across, 16), card.write(17, down, 16);
      card.group(200, 100, {1, 2, 4}), card.group(201, 101, {1, 2, 3}), card.group(202, 102, {1, 5}), card.group(203, 103, {1, 2, 3, 6, 7, 20}), card.group(220, 120, {1, 2, 24}), card.group(221, 121, {1, 20, 24, 21}), card.group(222, 122, {1, 21, 23}), card.group(223, 123, {1, 23, 24, 22, 25}), card.group(233, 123, {1, 23, 24, 22, 26}), card.group(224, 124, {1, 21, 22, 24, 20}), card.group(204, 104, {1, 7, 8}), card.group(210, 110, {7}), card.group(205, 105, {1, 2, 3, 4, 5, 8, 10}), card.group(206, 106, {1, 6, 10, 11}), card.group(207, 107, {1, 10, 11, 14}), card.group(208, 108, {1, 14, 15, 16}), card.group(218, 108, {1, 15, 14, 17}), card.group(209, 109, {1, 10, 11, 14, 12, 13}); }
    if (above.size() != over.size()) above = over, card.write(12, above.data(), above.size() * 4);
    else { const size_t row = (size_t)pw; size_t a = 0, b = (size_t)ph; const auto same = [&](size_t n) { return memcmp(&above[n * row], &over[n * row], row * 4) == 0; }; while (a < b && same(a)) a++; while (b > a && same(b - 1)) b--; if (b > a) memcpy(&above[a * row], &over[a * row], (b - a) * row * 4), card.write(12, &above[a * row], (b - a) * row * 4, a * row * 4); }
    card.write(1, &frame, sizeof frame);
    if (fresh) fresh = false, card.run(100, 200, 128 * 128 / 64, 128 / 4), card.run(101, 201, 64 * 64 / 64, 64 / 4), card.run(102, 202, 128, 64), card.run(120, 220, 1728, 1);
    card.run(121, 221, 1728, 1), card.run(122, 222, 1728, 1); for (int i = 0; i < 14; i++) card.run(123, 223, 1728, 1), card.run(123, 233, 1728, 1); card.run(124, 224, 1728, 1);
    card.run(110, 210, DRIFT * DRIFT / 64, 1), card.run(103, 203, (int)((flakes + 63) / 64), 1), card.run(104, 204, DRIFT / 8, DRIFT / 8), card.run(105, 205, (pw + 7) / 8, (ph + 7) / 8), card.run(106, 206, (int)((flakes + 63) / 64), 1), card.run(107, 207, (lw + 7) / 8, (lh + 7) / 8), card.run(108, 208, (lw + 7) / 8, (lh + 7) / 8), card.run(108, 218, (lw + 7) / 8, (lh + 7) / 8), card.run(109, 209, (pw + 7) / 8, (ph + 7) / 8);
    return card.done(13) ? card.handle(13) : 0;
  }
  // How high the ground lies, as HEAD has it.
  static float ground(float x, float z) { const float a = x + 0.16f, b = z + 0.50f, c = x - 0.45f, d = z - 0.02f; return -0.38f + 0.022f * sinf(3.1f * x + 0.5f) * cosf(2.7f * z) + 0.012f * sinf(7 * x + 1) * sinf(6 * z) + 0.17f * expf(-(a * a + b * b) / 0.085f) + 0.05f * expf(-(c * c + d * d) / 0.05f); }

  static inline const char *HEAD = R"(
struct Thing { at: vec4f, size: vec4f, tint: vec4f }
struct Lamp { at: vec4f, power: vec4f }
struct Frame { page: vec4<u32>, cam: vec4f, right: vec4f, up: vec4f, ahead: vec4f, at: vec4f, turn: vec4f, candle: vec4f, mood: vec4f, down: vec4f, slosh: vec4f, swirl: vec4f, own: vec4f, pane: vec4f, tune: vec4f, knock: vec4f, sleigh: vec4f, lamps: array<Lamp, 6>, things: array<Thing, 48> }
@group(0) @binding(0) var<storage, read> f: Frame;
const PI = 3.14159265; const WATER = 1.33; const TABLE = -1.24; const K = 1.42; // how large the things are built
fn hash1(n: u32) -> f32 { var x = n * 747796405u + 2891336453u; x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u; x = (x >> 22u) ^ x; return f32(x >> 8u) / 16777216.0; }
fn hash(p: vec2f) -> f32 { let q = fract(p * vec2f(0.1031, 0.1030) + vec2f(0.11, 0.37)); let r = q + dot(q, q.yx + 33.33); return fract((r.x + r.y) * r.x * 1.7 + r.y * 3.1); }
fn noise(p: vec2f) -> f32 { let i = floor(p); let k = fract(p); let u = k * k * (3.0 - 2.0 * k); return mix(mix(hash(i), hash(i + vec2f(1.0, 0.0)), u.x), mix(hash(i + vec2f(0.0, 1.0)), hash(i + vec2f(1.0, 1.0)), u.x), u.y); }
fn turned(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
fn inward(v: vec3f) -> vec3f { return turned(vec4f(-f.turn.xyz, f.turn.w), v); }
fn outward(v: vec3f) -> vec3f { return turned(f.turn, v); }
fn ground(p: vec2f) -> f32 { let a = p - vec2f(-0.16, -0.50); let c = p - vec2f(0.45, 0.02); return -0.38 + 0.022 * sin(3.1 * p.x + 0.5) * cos(2.7 * p.y) + 0.012 * sin(7.0 * p.x + 1.0) * sin(6.0 * p.y) + 0.17 * exp(-dot(a, a) / 0.085) + 0.05 * exp(-dot(c, c) / 0.05); }
)";
  // Every thing's distance, from its own place. `own` is what the visitor put in: a flat shape's distances, given a thickness.
  static inline const char *SHAPES = R"(
fn box(p: vec3f, b: vec3f) -> f32 { let q = abs(p) - b; return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0); }
fn local(t: Thing, p: vec3f) -> vec3f { let q = p - t.at.xyz; let c = cos(t.at.w); let s = sin(t.at.w); return vec3f(c * q.x - s * q.z, q.y, s * q.x + c * q.z) / K; }
fn gable(q: vec3f, s: vec3f) -> f32 { return dot(vec2f(abs(q.x), q.y - s.y), vec2f(0.75, 0.661)) - s.x * 0.75; }
fn walls(q: vec3f, s: vec3f) -> f32 { return max(max(abs(q.x) - s.x, abs(q.z) - s.z), max(gable(q, s), -q.y - 0.06)); }
fn roof(q: vec3f, s: vec3f) -> f32 { return max(max(abs(gable(q, s) - 0.007) - 0.006, abs(q.z) - s.z - 0.018), abs(q.x) - s.x - 0.022); }
fn chimney(q: vec3f, s: vec3f) -> f32 { return box(q - vec3f(s.x * 0.45, s.y + s.x * 0.95, -s.z * 0.45), vec3f(0.012, s.x * 0.5, 0.012)) - 0.002; }
fn house(q: vec3f, s: vec3f) -> f32 { return min(min(walls(q, s), roof(q, s)), chimney(q, s)); }
fn tower(q: vec3f, s: vec3f) -> f32 { let t = q - vec3f(0.0, 0.0, s.z + 0.035); return box(t - vec3f(0.0, s.y * 1.0, 0.0), vec3f(0.045, s.y * 1.05, 0.045)); }
fn spire(q: vec3f, s: vec3f) -> f32 { let t = q - vec3f(0.0, s.y * 2.05, s.z + 0.035); let r = max(abs(t.x), abs(t.z)) * 0.7 + 0.3 * (abs(t.x) + abs(t.z)); return max(dot(vec2f(r, t.y), vec2f(0.965, 0.262)) - 0.056 * 0.965, -t.y); }
fn knob(q: vec3f, s: vec3f) -> f32 { let t = q - vec3f(0.0, s.y * 2.05 + 0.213, s.z + 0.035); return min(length(t) - 0.008, min(box(t - vec3f(0.0, 0.026, 0.0), vec3f(0.0018, 0.022, 0.0018)), box(t - vec3f(0.0, 0.030, 0.0), vec3f(0.011, 0.0018, 0.0018)))); }
fn fir(q: vec3f, s: vec3f, seed: f32) -> f32 {
  let h = s.y; let y = (q.y - 0.03) / h; let r = length(q.xz); let a = atan2(q.z, q.x); let tiers = 6.0; let k = clamp(y, 0.0, 0.999) * tiers; let i = floor(k); let saw = 1.0 - fract(k);
  let arms = 0.5 + 0.5 * sin(a * (9.0 - i) + i * 2.1 + seed); let wide = s.x * (1.0 - (i + 0.35 * (1.0 - saw)) / tiers) * (0.42 + 0.58 * saw) * (0.80 + 0.20 * arms); let d = (r - wide) * 0.55; let ends = max(-y, y - 1.0) * h; return min(max(d, ends), max(r - s.x * 0.10, abs(q.y - 0.02) - 0.05));
}
fn post(q: vec3f, s: vec3f) -> f32 { let r = length(q.xz); let iron = min(max(r - 0.0045, abs(q.y - s.y * 0.5) - s.y * 0.5), max(r - 0.010, abs(q.y - 0.01) - 0.012)); let hat = max(r - 0.021 + (q.y - s.y - 0.030) * 0.9, abs(q.y - s.y - 0.036) - 0.006); return min(min(iron, hat), box(q - vec3f(0.0, s.y + 0.014, 0.0), vec3f(0.0095, 0.014, 0.0095)) - 0.002); }
fn snowman(q: vec3f) -> f32 { let balls = min(min(length(q - vec3f(0.0, 0.026, 0.0)) - 0.034, length(q - vec3f(0.0, 0.072, 0.0)) - 0.025), length(q - vec3f(0.0, 0.106, 0.0)) - 0.018); let r = length(q.xz); let hat = min(max(r - 0.021, abs(q.y - 0.120) - 0.0018), max(r - 0.0125, abs(q.y - 0.133) - 0.012)); let n = q - vec3f(0.0, 0.106, 0.027); return min(min(balls, hat), length(vec3f(n.xy, n.z * 0.35)) - 0.0035); }
fn flat(p: vec2f) -> f32 { let s = vec2f(384.0, 192.0); let g = clamp(vec2f(p.x / f.own.x * 0.5 + 0.5, 1.0 - p.y / f.own.y) * s - 0.5, vec2f(0.0), s - 1.001); let i = vec2<u32>(g); let k = g - vec2f(i); let a = i.y * 384u + i.x; return mix(mix(own[a], own[a + 1u], k.x), mix(own[a + 384u], own[a + 385u], k.x), k.y); }
fn slab(a: vec2f) -> f32 { let w = a + 0.004; return min(max(w.x, w.y), 0.0) + length(max(w, vec2f(0.0))) - 0.004; }
fn mine(q: vec3f) -> f32 { let c = vec2f(clamp(q.x, -f.own.x, f.own.x), clamp(q.y, 0.0, f.own.y)); let d = flat(c) + length(q.xy - c); return min(slab(vec2f(d, abs(q.z) - f.own.z)), slab(vec2f(d - 0.0125, abs(q.z + f.own.z) - 0.007))); }
fn shape(i: u32, p: vec3f) -> f32 {
  let t = f.things[i]; let q = local(t, p); let s = t.size.xyz;
  switch u32(t.size.w) { case 1u: { return house(q, s); } case 2u: { return min(min(house(q, s), tower(q, s)), min(spire(q, s), knob(q, s))); } case 3u: { return fir(q, s, t.tint.w); } case 4u: { return post(q, s); } case 5u: { return snowman(q); } case 6u: { return mine(q); } case 7u: { return min(fir(q, s, t.tint.w), length(q - vec3f(0.0, s.y + 0.045, 0.0)) - 0.014); } case 8u: { return beacon(q); } default: { return 9.0; } }
}
fn beacon(q: vec3f) -> f32 { let r = length(q.xz); let wall = max((r - 0.058 + q.y * 0.055) * 0.98, max(q.y - 0.36, -q.y - 0.05)); let deck = min(max(r - 0.056, abs(q.y - 0.362) - 0.005), max(abs(r - 0.053) - 0.0012, abs(q.y - 0.384) - 0.0014)); let room = max(r - 0.026, abs(q.y - 0.388) - 0.024); let cap = max((r - 0.034 + (q.y - 0.412) * 0.75) * 0.8, 0.412 - q.y); return min(min(wall, deck), min(room, cap)); }
fn thing(i: u32, p: vec3f) -> f32 { return shape(i, p) * K; }
fn soil(p: vec3f) -> f32 { return (p.y - ground(p.xz)) * 0.8; }
)";
  // The baked field, read between its places.
  static inline const char *WALK = R"(
fn cell(p: vec3f) -> vec3f { return clamp((p * 0.5 + 0.5) * 128.0 - 0.5, vec3f(0.0), vec3f(126.999)); }
fn d16(i: u32) -> f32 { return f32(field[i] & 0xffffu) / 65535.0 - 0.25; }
fn far(p: vec3f) -> f32 {
  let g = cell(p); let i = vec3<u32>(g); let k = g - vec3f(i); let a = (i.z * 128u + i.y) * 128u + i.x; let b = a + 16384u;
  return mix(mix(mix(d16(a), d16(a + 1u), k.x), mix(d16(a + 128u), d16(a + 129u), k.x), k.y), mix(mix(d16(b), d16(b + 1u), k.x), mix(d16(b + 128u), d16(b + 129u), k.x), k.y), k.z);
}
)";
  static inline const char *BAKE = R"(
@group(0) @binding(1) var<storage, read_write> field: array<u32>;
@group(0) @binding(2) var<storage, read> own: array<f32>;
@compute @workgroup_size(64, 4) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.y * 16384u + id.x; let c = vec3<u32>(id.x % 128u, id.x / 128u, id.y); let p = (vec3f(c) + 0.5) / 64.0 - 1.0;
  var a = 9.0; var b = 9.0; var ia = 255u; var ib = 255u; for (var k = 0u; k < f.page.w; k++) { let d = thing(k, p); if (d < a) { b = a; ib = ia; a = d; ia = k; } else if (d < b) { b = d; ib = k; } }
  field[i] = u32(clamp(min(a, soil(p)) + 0.25, 0.0, 1.0) * 65535.0) | (ia << 16u) | (ib << 24u);
}
)";
  static inline const char *SHADE = R"(
@group(0) @binding(1) var<storage, read> field: array<u32>;
@group(0) @binding(2) var<storage, read_write> seen: array<vec2<u32>>;
fn free(p: vec3f, to: vec3f, soft: f32) -> f32 { let all = length(to); let d = to / all; var t = 0.022; var s = 1.0; for (var i = 0; i < 28; i++) { if (t > all - 0.03) { break; } let h = far(p + d * t); s = min(s, 0.5 + 0.5 * h / (soft * t + 0.003)); if (s <= 0.0) { return 0.0; } t += clamp(abs(h), 0.012, 0.12); } return s * s * (3.0 - 2.0 * s); }
@compute @workgroup_size(64, 4) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let c = vec3<u32>(id.x % 64u, id.x / 64u, id.y); var p = (vec3f(c) + 0.5) / 32.0 - 1.0; let h = far(p); if (h < 0.02) { let e = 0.02; let n = vec3f(far(p + vec3f(e, 0.0, 0.0)) - far(p - vec3f(e, 0.0, 0.0)), far(p + vec3f(0.0, e, 0.0)) - far(p - vec3f(0.0, e, 0.0)), far(p + vec3f(0.0, 0.0, e)) - far(p - vec3f(0.0, 0.0, e))); p += n / max(length(n), 1e-4) * min(0.02 - h, 0.05); } // inside a wall: as just before it
  var v: array<f32, 8>; for (var k = 0u; k < 6u; k++) { v[k] = free(p, f.lamps[k].at.xyz - p, 0.10); }
  var sky = 0.0; for (var k = 0u; k < 12u; k++) { let y = 0.15 + 0.85 * (f32(k) + 0.5) / 12.0; let a = f32(k) * 2.39996; let r = sqrt(1.0 - y * y); sky += free(p, vec3f(cos(a) * r, y, sin(a) * r) * 0.55, 0.3); } v[6] = sky / 12.0; v[7] = 1.0;
  seen[id.y * 4096u + id.x] = vec2<u32>(pack4x8unorm(vec4f(v[0], v[1], v[2], v[3])), pack4x8unorm(vec4f(v[4], v[5], v[6], v[7])));
}
)";
  // The room. World places: the globe stands on a table, the eye looks along -z. A window behind the eye's shoulder, one across the room.
  static inline const char *ROOM = R"(
fn sheet(p: vec2f, half: vec2f, soft: f32) -> f32 { let d = half - abs(p); return smoothstep(-soft, soft, d.x) * smoothstep(-soft, soft, d.y); }
fn panes(p: vec2f, half: vec2f, soft: f32, bars: f32) -> f32 { let c = abs(p) - half * vec2f(0.0, 0.18); return sheet(p, half, soft) * (1.0 - (1.0 - smoothstep(bars - soft, bars + soft, abs(p.x))) * 0.92) * (1.0 - (1.0 - smoothstep(bars - soft, bars + soft, abs(p.y - half.y * 0.2))) * 0.92); }
fn wall(d: vec3f) -> vec3f {
  var x = vec3f(0.0085, 0.0050, 0.0046) + vec3f(0.012, 0.0048, 0.002) * smoothstep(0.5, -0.4, d.y);
  if (d.z < -0.05) {
    let p = d.xy / -d.z; let w = p - f.pane.xy; let hill = smoothstep(0.012, -0.012, w.y + 0.07 - 0.03 * sin(p.x * 21.0)); let night = mix(mix(vec3f(0.10, 0.15, 0.30), vec3f(0.018, 0.038, 0.115), smoothstep(-0.12, 0.16, w.y)), vec3f(0.050, 0.075, 0.15), hill); var fall = 0.0; for (var i = 0u; i < 22u; i++) { let a = hash1(i * 3u + 901u); let b = fract(hash1(i * 3u + 902u) - f.mood.x * (0.02 + 0.02 * a)); let q = w - vec2f((hash1(i * 3u + 903u) - 0.5) * 2.2 + 0.03 * sin(f.mood.x * 0.6 + a * 30.0), (b - 0.5) * 2.2) * f.pane.zw; fall += smoothstep(0.0055 + 0.004 * a, 0.003, length(q)) * 0.055; } x += (night + vec3f(0.7, 0.85, 1.2) * fall) * panes(w, f.pane.zw, 0.005, 0.004) * 1.15; x += vec3f(0.01, 0.017, 0.035) * exp(-length(max(abs(w) - f.pane.zw, vec2f(0.0))) * 14.0);
    x += vec3f(0.030, 0.012, 0.004) * exp(-dot(p - vec2f(f.candle.x * 0.14, 0.0), p - vec2f(f.candle.x * 0.14, 0.0)) * 14.0) * f.candle.w;
    // A tree's lights and a string of them, out of focus: each a disc.
    for (var i = 0u; i < 46u; i++) { let a = hash1(i * 5u + 1u); let b = hash1(i * 5u + 2u); let c = hash1(i * 5u + 3u); var at: vec2f; if (i < 30u) { let y = b * b; at = vec2f(f.tune.y + (a - 0.5) * 0.24 * (1.05 - y), -0.10 + 0.36 * y); } else { let s = (f32(i) - 29.5) / 16.0; at = vec2f(mix(-0.52, 0.55, s), f.tune.z - 0.055 * sin(s * 2.0 * PI * 1.5) * sin(s * 2.0 * PI * 1.5) + 0.01 * a); }
      let r = 0.0085 + 0.006 * c; let q = length(p - at); let hue = select(select(select(vec3f(1.0, 0.62, 0.24), vec3f(1.0, 0.20, 0.10), c > 0.55), vec3f(0.25, 0.8, 0.35), c > 0.72), vec3f(0.25, 0.5, 1.0), c > 0.87); let blink = 0.75 + 0.25 * sin(f.mood.x * (0.5 + a) + b * 40.0); x += hue * blink * (smoothstep(r, r * 0.86, q) * (0.20 + 0.16 * smoothstep(r * 0.55, r, q)) + 0.012 * exp(-q * 45.0)); }
  } else { let q = normalize(vec3f(-0.62, 0.42, 0.66)); let r = normalize(cross(vec3f(0.0, 1.0, 0.0), q)); let u = cross(q, r); let k = dot(d, q); if (k > 0.1) { let p = vec2f(dot(d, r), dot(d, u)) / k; let sky = mix(vec3f(0.35, 0.52, 0.95), vec3f(0.55, 0.75, 1.25), p.y + 0.5); x += sky * panes(p, vec2f(0.36, 0.52), 0.050, 0.030) * 1.35; } }
  return x;
}
)";
  static inline const char *PANORAMA = R"(
@group(0) @binding(1) var<storage, read_write> far0: array<u32>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let e = vec3f(1.0); let a = (f32(id.x) + 0.5) / 1024.0 * 2.0 * PI; let b = (0.5 - (f32(id.y) + 0.5) / 512.0) * PI; let x = wall(vec3f(sin(a) * cos(b), sin(b), -cos(a) * cos(b))); far0[id.y * 1024u + id.x] = pack4x8unorm(vec4f(sqrt(clamp(x / 3.0, vec3f(0.0), e)), 1.0));
}
)";
  // The water: velocities on the faces of 48 cells to the side. Carried along and stirred, then made to neither gather nor
  // thin out anywhere (its pressure solved for), with nothing going through glass, ground or walls.
  static inline const char *FLOW = R"(
const G = 48;
fn place(c: vec3<i32>) -> u32 { let q = clamp(c, vec3<i32>(0), vec3<i32>(G - 1)); return u32((q.z * G + q.y) * G + q.x); }
fn way(k: i32) -> vec3<i32> { return vec3<i32>(select(0, 1, k == 0), select(0, 1, k == 1), select(0, 1, k == 2)); }
fn which(i: u32) -> vec3<i32> { let n = i32(i); return vec3<i32>(n % G, (n / G) % G, n / (G * G)); }
)";
  static inline const char *STREAM = R"(
fn part(p: vec3f, k: i32) -> f32 { let g = clamp((p * 0.5 + 0.5) * 48.0 - 0.5 + 0.5 * vec3f(way(k)), vec3f(0.0), vec3f(46.999)); let i = vec3<i32>(g); let t = g - vec3f(i); let a = place(i); let b = a + 2304u;
  return mix(mix(mix(flow[a][k], flow[a + 1u][k], t.x), mix(flow[a + 48u][k], flow[a + 49u][k], t.x), t.y), mix(mix(flow[b][k], flow[b + 1u][k], t.x), mix(flow[b + 48u][k], flow[b + 49u][k], t.x), t.y), t.z); }
fn stream(p: vec3f) -> vec3f { return vec3f(part(p, 0), part(p, 1), part(p, 2)); }
fn eddy(p: vec3f, k: f32, t: f32) -> vec3f { let q = p * k; return vec3f(sin(q.z + t) + cos(q.y * 1.1 - t * 0.7), sin(q.x * 1.05 + t * 0.9) + cos(q.z - t * 1.1), sin(q.y + t * 1.2) + cos(q.x * 0.95 + t * 0.6)); }
)";
  static inline const char *MASK = R"(
@group(0) @binding(1) var<storage, read> field: array<u32>;
@group(0) @binding(2) var<storage, read_write> wet: array<f32>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) { let p = (vec3f(which(id.x)) + 0.5) / 24.0 - 1.0; wet[id.x] = select(0.0, 1.0, length(p) < 0.985 && far(p) > 0.0 && f.page.w > 0u); }
)";
  static inline const char *CARRY = R"(
@group(0) @binding(1) var<storage, read> flow: array<vec4f>;
@group(0) @binding(2) var<storage, read> wet: array<f32>;
@group(0) @binding(3) var<storage, read_write> next: array<vec4f>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let c = which(id.x); let dt = f.down.w; var v = vec4f(0.0);
  for (var k = 0; k < 3; k++) { let e = way(k); if (wet[id.x] * wet[place(c - e)] * f32(c[k]) == 0.0) { continue; }
    let p = (vec3f(c) + 0.5 - 0.5 * vec3f(e)) / 24.0 - 1.0; let was = p - stream(p) * dt; let t = f.mood.x; let r2 = dot(p, p);
    // the hand's push, as a ball full of water takes it: forward in the middle, back along the glass; its turning; and the storm's stirring
    let push = f.slosh.xyz * (1.0 - 2.0 * r2) + p * dot(p, f.slosh.xyz) + cross(f.swirl.xyz, p); let stir = (eddy(p, 3.3, t * 1.1) + eddy(p.yzx + 3.0, 7.1, t * 1.9) * 0.9 + eddy(p.zxy + 7.0, 12.0, t * 2.7) * 0.7) * min(f.mood.y, 1.3) * dt * 0.75;
    v[k] = clamp((part(was, k) * exp(-dt * 0.55) + push[k] + stir[k]), -2.5, 2.5); }
  next[id.x] = v;
}
)";
  static inline const char *GATHER = R"(
@group(0) @binding(1) var<storage, read> next: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> gathers: array<f32>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) { let c = which(id.x); let g = f.page.x; var d = 0.0; for (var k = 0; k < 3; k++) { var on = 0.0; if (c[k] < G - 1) { on = next[place(c + way(k))][k]; } d += on - next[id.x][k]; } gathers[id.x] = select(0.0, d, g > 0u); }
)";
  static inline const char *PRESS = R"(
@group(0) @binding(1) var<storage, read> gathers: array<f32>;
@group(0) @binding(2) var<storage, read> wet: array<f32>;
@group(0) @binding(3) var<storage, read_write> press: array<f32>;
@group(0) @binding(4) var<storage, read> turn: vec4<u32>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let c = which(id.x); if (u32(c.x + c.y + c.z) % 2u != turn.x || wet[id.x] == 0.0 || f.page.x == 0u) { return; } var sum = 0.0; var many = 0.0;
  for (var k = 0; k < 3; k++) { let e = way(k); if (c[k] > 0) { let i = place(c - e); sum += press[i] * wet[i]; many += wet[i]; } if (c[k] < G - 1) { let i = place(c + e); sum += press[i] * wet[i]; many += wet[i]; } }
  if (many > 0.0) { press[id.x] += 1.72 * ((sum - gathers[id.x]) / many - press[id.x]); }
}
)";
  static inline const char *EVEN = R"(
@group(0) @binding(1) var<storage, read> next: array<vec4f>;
@group(0) @binding(2) var<storage, read> press: array<f32>;
@group(0) @binding(3) var<storage, read> wet: array<f32>;
@group(0) @binding(4) var<storage, read_write> flow: array<vec4f>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let c = which(id.x); var v = vec4f(0.0); for (var k = 0; k < 3; k++) { let i = place(c - way(k)); if (c[k] > 0 && wet[id.x] * wet[i] > 0.0 && f.page.x > 0u) { v[k] = next[id.x][k] - (press[id.x] - press[i]); } } flow[id.x] = v;
}
)";
  static inline const char *MOVE = R"(
struct Flake { at: vec4f, go: vec4f }
@group(0) @binding(1) var<storage, read> field: array<u32>;
@group(0) @binding(2) var<storage, read> seen: array<vec2<u32>>;
@group(0) @binding(3) var<storage, read_write> flakes: array<Flake>;
@group(0) @binding(4) var<storage, read_write> lying: array<atomic<u32>>;
@group(0) @binding(5) var<storage, read> flow: array<vec4f>;
fn slope(p: vec3f) -> vec3f { let e = 0.014; let n = vec3f(far(p + vec3f(e, 0.0, 0.0)) - far(p - vec3f(e, 0.0, 0.0)), far(p + vec3f(0.0, e, 0.0)) - far(p - vec3f(0.0, e, 0.0)), far(p + vec3f(0.0, 0.0, e)) - far(p - vec3f(0.0, 0.0, e))); return n / max(length(n), 1e-5); }
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x; if (i >= u32(f.tune.x)) { return; } var a = flakes[i]; var p = a.at.xyz; var v = a.go.xyz; let own = hash1(i); let luck = hash1(i * 7u + f.page.z * 977u); let dt = f.down.w; var u = stream(p) + eddy(p, 4.0, f.mood.x * 0.25) * 0.008; if (f.knock.w > 0.0) { let k = p - f.knock.xyz; u += (k / max(length(k), 0.03) - f.down.xyz * 0.6) * f.knock.w * exp(-dot(k, k) * 9.0); }
  if (a.at.w > 0.5) { let s = length(u); if (luck < dt * max(s - 0.055, 0.0) * 30.0) { a.at.w = 0.0; v = u - f.down.xyz * 0.25; p -= f.down.xyz * 0.018; } else if (luck > 1.0 - dt * 0.0035) { let b = hash1(i * 13u + f.page.z) * 6.283; let r = sqrt(hash1(i * 17u + f.page.z)) * 0.62; a.at.w = 0.0; v = vec3f(0.0); p = vec3f(cos(b) * r, 0.70, sin(b) * r); } }
  if (a.at.w < 0.5) {
    let sink = 0.10 + 0.20 * own * own;
    v += (u + f.down.xyz * sink - v) * (1.0 - exp(-dt * 7.0)); p += v * dt; let r = length(p); if (r > 0.965) { let n = p / r; p = n * 0.965; v -= n * max(dot(v, n), 0.0); }
    let d = far(p); if (d < 0.004) { let n = slope(p); p += n * (0.004 - d); let rests = -dot(n, f.down.xyz); v -= n * min(dot(v, n), 0.0); if (rests > 0.42 && length(u) < 0.09) { a.at.w = 1.0; v = vec3f(0.0); } }
  }
  if (a.at.w > 0.5) { let c = vec2<u32>(clamp((p.xz * 0.5 + 0.5) * 256.0, vec2f(0.0), vec2f(255.0))); atomicAdd(&lying[c.y * 256u + c.x], 1u); }
  // The light on it, for the splat.
  let g = vec3<u32>(clamp((p * 0.5 + 0.5) * 64.0, vec3f(0.0), vec3f(63.0))); let s = seen[(g.z * 64u + g.y) * 64u + g.x]; let v0 = unpack4x8unorm(s.x); let v1 = unpack4x8unorm(s.y); var x = vec3f(0.030, 0.042, 0.075) * (0.4 + 0.6 * v1.z) + vec3f(0.05, 0.022, 0.008) * f.candle.w;
  for (var k = 0u; k < 6u; k++) { let l = f.lamps[k].at.xyz - p; let much = select(v0[k % 4u], v1[k % 4u], k > 3u); x += f.lamps[k].power.rgb * much * 0.24 / (dot(l, l) + 0.006); }
  a.at = vec4f(p, a.at.w); a.go = vec4f(v, bitcast<f32>(pack4x8unorm(vec4f(sqrt(clamp(x / 4.0, vec3f(0.0), vec3f(1.0))), 0.4)))); flakes[i] = a;
}
)";
  static inline const char *LAY = R"(
@group(0) @binding(1) var<storage, read_write> lying: array<atomic<u32>>;
@group(0) @binding(2) var<storage, read_write> deep: array<f32>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let q = vec2<i32>(id.xy); var sum = 0.0; var all = 0.0; for (var y = -4; y <= 4; y++) { for (var x = -4; x <= 4; x++) { let c = clamp(q + vec2<i32>(x, y), vec2<i32>(0), vec2<i32>(255)); let m = (vec2f(c) + 0.5) / 128.0 - 1.0; let w = exp(-f32(x * x + y * y) * 0.13) * smoothstep(0.90, 0.87, length(m)); sum += w * f32(atomicLoad(&lying[u32(c.y * 256 + c.x)])); all += w; } }
  let k = id.y * 256u + id.x; let want = min(sum / max(all, 0.001) * f.tune.w, 0.034); deep[k] += (want - deep[k]) * 0.2;
}
)";
  static inline const char *CLEAR = R"(
@group(0) @binding(0) var<storage, read_write> lying: array<atomic<u32>>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) { atomicStore(&lying[id.x], 0u); }
)";
  static inline const char *LOOK = R"(
@group(0) @binding(1) var<storage, read> field: array<u32>;
@group(0) @binding(2) var<storage, read> seen: array<vec2<u32>>;
@group(0) @binding(3) var<storage, read> own: array<f32>;
@group(0) @binding(4) var<storage, read> far0: array<u32>;
@group(0) @binding(5) var<storage, read> deep: array<f32>;
@group(0) @binding(6) var<storage, read_write> page: array<vec4f>;
var<private> luck: u32;
fn dice() -> f32 { luck = luck * 1664525u + 1013904223u; return hash1(luck); }
fn afar(d: vec3f) -> vec3f { let g = vec2f(fract(atan2(d.x, -d.z) / (2.0 * PI) + 1.0) * 1024.0 - 0.5, clamp((0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI) * 512.0 - 0.5, 0.0, 510.999)); let i = vec2<i32>(floor(g)); let k = g - floor(g); let a = u32(i.y) * 1024u; let l = u32(i.x + 1024) % 1024u; let r = u32(i.x + 1025) % 1024u; let x = mix(mix(unpack4x8unorm(far0[a + l]), unpack4x8unorm(far0[a + r]), k.x), mix(unpack4x8unorm(far0[a + 1024u + l]), unpack4x8unorm(far0[a + 1024u + r]), k.x), k.y).rgb; return x * x * 3.0; }

// ---- The foot: turned walnut with a ring of brass ----
fn foot(p: vec3f) -> f32 {
  let r = length(p.xz); let q = vec2f(r, p.y); let collar = length(max(abs(q - vec2f(0.735, -0.668)) - vec2f(0.036, 0.016), vec2f(0.0))) - 0.012;
  let wide = 0.785 + 0.135 * smoothstep(-0.76, -1.06, p.y) + 0.012 * smoothstep(0.012, 0.0, abs(p.y + 0.80)); let body = max((r - wide) * 0.8, max(p.y + 0.695, -p.y - 1.10)); let sole = length(max(abs(q - vec2f(0.45, -1.165)) - vec2f(0.50, 0.035), vec2f(0.0))) - 0.036; return min(collar, min(body, sole));
}
fn footHit(o: vec3f, d: vec3f) -> f32 { let b = o + d * max(-dot(o, d) - 1.5, 0.0); var t = max(-dot(o, d) - 1.5, 0.0); for (var i = 0; i < 70; i++) { let p = o + d * t; let h = foot(p); if (h < 0.0008) { return t; } t += h; if ((p.y > 1.5 && d.y > 0.0) || (p.y < -1.6 && d.y < 0.0) || t > 14.0) { break; } } return -1.0; }

// ---- The table and the candle, in the world ----
fn flameLight(q: vec3f, n: vec3f) -> vec3f { let l = f.candle.xyz - q; let d2 = dot(l, l); return vec3f(1.0, 0.52, 0.19) * f.candle.w * 1.15 * max(dot(n, l), 0.0) / sqrt(d2) / (d2 + 0.05); }
fn plank(q: vec3f, d: vec3f) -> vec3f {
  let n0 = vec3f(0.0, 1.0, 0.0); let b = floor(q.z / 0.62); let seam = smoothstep(0.0, 0.012, 0.31 - abs(q.z / 0.62 - b - 0.5) * 0.62); let shift = hash(vec2f(b, 4.0)) * 30.0; let long = noise(vec2f(q.x * 1.1 + shift, q.z * 9.0 + 2.0 * noise(vec2f(q.x * 0.7 + shift, q.z * 3.0)))); let fine = noise(vec2f(q.x * 7.0 + shift, q.z * 90.0));
  let tone = mix(vec3f(0.060, 0.023, 0.010), vec3f(0.22, 0.095, 0.038), long * 0.75 + 0.25 * fine) * (0.75 + 0.5 * hash(vec2f(b, 9.0))) * mix(0.25, 1.0, seam);
  // What the globe keeps from it: its foot is dark, its water gathers the candle's light behind it.
  let g = f.at.xyz; let to = f.candle.xyz - q; let k = clamp(dot(g - q, to) / dot(to, to), 0.0, 1.0); let miss = length(q + to * k - g); var lit = 1.0; if (dot(g - q, to) > 0.0) { lit = mix(0.25 + 3.2 * exp(-miss * miss * 16.0), 1.0, smoothstep(0.93, 1.03, miss)); let low = g + vec3f(0.0, -0.95, 0.0); let ray = q + to * clamp(dot(low - q, to) / dot(to, to), 0.0, 1.0) - low; lit *= smoothstep(0.75, 1.15, length(ray * vec3f(1.0, 3.2, 1.0))); }
  let away = q - vec3f(g.x, TABLE, g.z); let up = max(g.y, 0.0); let near = length(away.xz); let press = mix(0.12, 1.0, smoothstep(0.90 - up, 1.32 + up, near));
  lit *= 0.10 + 0.90 * smoothstep(0.17, 0.75, length(q.xz - f.candle.xz)); let bump = vec3f((fine - 0.5) * 0.035, 1.0, (long - 0.5) * 0.05); let n = normalize(bump); let mirror = reflect(d, normalize(n + (vec3f(dice(), dice(), dice()) - 0.5) * vec3f(0.10, 0.0, 0.10))); let shine = 0.04 + 0.5 * pow(1.0 - max(-dot(d, n0), 0.0), 4.0);
  var x = tone * (flameLight(q, n) * lit * 2.2 + vec3f(0.020, 0.028, 0.050) * press + f.lamps[0].power.rgb * 0.05 / (near * near + 0.6));
  // the candle's own reflection, long on the varnish
  let m = vec3f(f.candle.x, 2.0 * TABLE - f.candle.y, f.candle.z) - q; let toward = normalize(m); x += vec3f(1.0, 0.55, 0.2) * f.candle.w * shine * 1.3 * exp(-pow(dot(d - toward, f.right.xyz) * 32.0, 2.0) - pow((d - toward).y * 7.0, 2.0)) * (0.6 + 0.8 * fine);
  return x + afar(vec3f(mirror.x, abs(mirror.y), mirror.z)) * shine * press * (0.6 + 0.6 * fine) * seam;
}
fn candle(o: vec3f, d: vec3f, under: vec3f, reach: f32) -> vec3f {
  let c = f.candle.xyz; var x = under; let R = 0.17; let top = c.y - 0.17; let q = o.xz - c.xz; let a = dot(d.xz, d.xz); let b = dot(q, d.xz); let h = b * b - a * (dot(q, q) - R * R); var t = -1.0; var lid = false;
  if (h > 0.0) { let t0 = (-b - sqrt(h)) / a; let y = o.y + d.y * t0; if (t0 > 0.0 && y < top && y > TABLE) { t = t0; } if (d.y < 0.0) { let t1 = (top - o.y) / d.y; let p = o.xz + d.xz * t1 - c.xz; if (t1 > 0.0 && dot(p, p) < R * R) { t = t1; lid = true; } } }
  if (t > 0.0 && t < reach) { let p = o + d * t; let deepDown = top - p.y; let edge = sqrt(max(h, 0.0)) / R / max(sqrt(a), 0.01); let glow = exp(-deepDown * 5.5); x = vec3f(0.95, 0.42, 0.13) * f.candle.w * (0.05 + 0.75 * glow) * (0.55 + 0.45 * edge) + vec3f(0.012, 0.014, 0.022); if (lid) { let r = length(p.xz - c.xz) / R; x = vec3f(1.0, 0.55, 0.2) * f.candle.w * (0.9 + 0.7 * smoothstep(0.75, 0.0, r)); } }
  let side = normalize(vec3f(-d.z, 0.0, d.x)); let s = dot(c - o, d); if (s > 0.0 && s < reach) { let p = o + d * s - c; let y = p.y / 0.15; let sway = 0.011 * sin(f.mood.x * 2.3) * (y + 0.6) * (y + 0.6) + 0.006 * sin(f.mood.x * 7.1) * max(y, 0.0); let u = (dot(p, side) - sway) / 0.15;
    let k = clamp((y + 0.72) / 1.9, 0.0, 1.0); let wide = 0.40 * sqrt(k) * pow(1.0 - k, 0.85) * 1.55; let e = smoothstep(wide, wide * 0.4 - 0.004, abs(u)) * step(-0.72, y) * smoothstep(1.0, 0.90, k); x = mix(x, mix(vec3f(0.35, 0.45, 1.6), vec3f(9.0, 4.6, 1.35), smoothstep(0.02, 0.35, k)) * f.candle.w * (0.55 + 0.6 * smoothstep(1.0, 0.25, abs(u) / max(wide, 0.01))), e * 0.92);
    let wick = step(abs(u + 0.02 * y), 0.030) * step(-1.15, y) * step(y, -0.38); x = mix(x, vec3f(0.02, 0.01, 0.008) + vec3f(1.2, 0.3, 0.05) * smoothstep(-0.6, -0.4, y), wick); }
  return x;
}
fn room(o: vec3f, d: vec3f, clear: bool) -> vec3f { var x: vec3f; var reach = 40.0; let t = (TABLE - o.y) / d.y; if (d.y < 0.0 && t > 0.0 && o.z + d.z * t > -4.2 && o.z + d.z * t < 7.0) { x = plank(o + d * t, d); reach = t; } else if (clear) { x = wall(d); } else { x = afar(d); } return candle(o, d, x, reach); }

// ---- The village ----
fn lies(p: vec2f) -> f32 { let g = clamp((p * 0.5 + 0.5) * 256.0 - 0.5, vec2f(0.0), vec2f(254.999)); let i = vec2<u32>(g); let k = g - vec2f(i); let a = i.y * 256u + i.x; return mix(mix(deep[a], deep[a + 1u], k.x), mix(deep[a + 256u], deep[a + 257u], k.x), k.y); }
fn ids(p: vec3f) -> vec2<u32> { let g = vec3<u32>(clamp((p * 0.5 + 0.5) * 128.0, vec3f(0.0), vec3f(127.0))); let v = field[(g.z * 128u + g.y) * 128u + g.x]; return vec2<u32>((v >> 16u) & 255u, v >> 24u); }
// How far, what of it (255 the ground), and whether snow: every thing once more, higher by the snow that lies on it.
fn near(p: vec3f, w: vec2<u32>) -> vec3f {
  let h = lies(p.xz); let q = p - vec3f(0.0, h, 0.0); let s = soil(q); var x = vec3f(s, 255.0, 1.0); let y = sleigh(p); if (y < x.x) { x = vec3f(y, 61.0, 0.0); }
  if (w.x < 48u) { let d = thing(w.x, p); if (d < x.x) { x = vec3f(d, f32(w.x), 0.0); } let e = thing(w.x, q) + 0.0035; if (e < x.x) { x = vec3f(e, f32(w.x), 1.0); } }
  if (w.y < 48u) { let d = thing(w.y, p); if (d < x.x) { x = vec3f(d, f32(w.y), 0.0); } let e = thing(w.y, q) + 0.0035; if (e < x.x) { x = vec3f(e, f32(w.y), 1.0); } }
  return x;
}
// ---- The sleigh: along its circle (x), up, and outward of it; three pairs of reindeer before it ----
fn rod(p: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 { let d = b - a; return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)) - r; }
fn track(p: vec3f) -> vec3f { let r = length(p.xz); var a = atan2(p.z, p.x) - f.sleigh.x; a -= 2.0 * PI * round(a / (2.0 * PI)); return vec3f(-a * 0.50, p.y - f.sleigh.y, r - 0.50) / f.sleigh.z; }
fn deer(q: vec3f, i: f32) -> f32 {
  let p = vec3f(q.x, q.y - 0.004 * sin(f.sleigh.w + i * 1.3), abs(q.z) - 0.0135); let s = sin(f.sleigh.w + i * 1.3); let side = vec3f(p.xy, abs(p.z) - 0.0034);
  let body = min(rod(p, vec3f(-0.013, 0.0, 0.0), vec3f(0.012, 0.002, 0.0), 0.0066), min(rod(p, vec3f(0.012, 0.003, 0.0), vec3f(0.019, 0.014, 0.0), 0.0036), rod(p, vec3f(0.019, 0.015, 0.0), vec3f(0.027, 0.012, 0.0), 0.0032)));
  let legs = min(rod(side, vec3f(0.010, -0.003, 0.0), vec3f(0.013 + 0.012 * s, -0.021, 0.0), 0.0016), rod(side, vec3f(-0.012, -0.002, 0.0), vec3f(-0.015 - 0.012 * s, -0.021, 0.0), 0.0017)); let horns = min(rod(side, vec3f(0.018, 0.017, -0.002), vec3f(0.012, 0.030, 0.003), 0.0012), rod(side, vec3f(0.014, 0.025, 0.001), vec3f(0.021, 0.032, 0.003), 0.0010)); return min(body, min(legs, horns));
}
fn cell3(x: f32) -> f32 { return clamp(round((x - 0.025) / 0.062), 0.0, 2.0); }
fn seat(q: vec3f) -> f32 { let b = q - vec3f(-0.062, 0.0, 0.0); let hull = length(max(abs(b - vec3f(0.0, 0.006 * smoothstep(0.0, -0.03, b.x) + 0.010 * smoothstep(0.012, 0.030, b.x), 0.0)) - vec3f(0.026, 0.008, 0.012), vec3f(0.0))) - 0.003; let side = vec3f(q.xy, abs(q.z) - 0.012); return min(hull, min(rod(side, vec3f(-0.096, -0.018, 0.0), vec3f(-0.032, -0.018, 0.0), 0.0015), rod(side, vec3f(-0.032, -0.018, 0.0), vec3f(-0.020, -0.004, 0.0), 0.0015))); }
fn santa(q: vec3f) -> f32 { return min(length((q - vec3f(-0.060, 0.021, 0.0)) * vec3f(1.0, 0.85, 1.0)) - 0.0110, min(length(q - vec3f(-0.058, 0.037, 0.0)) - 0.0068, rod(q, vec3f(-0.060, 0.043, 0.0), vec3f(-0.070, 0.050, 0.0), 0.0036))); }
fn sack(q: vec3f) -> f32 { return length((q - vec3f(-0.082, 0.021, 0.0)) * vec3f(1.0, 0.8, 0.9)) - 0.0125; }
fn sleigh(p: vec3f) -> f32 {
  if (f.sleigh.z < 0.02) { return 9.0; } let q = track(p); let near0 = length(max(abs(q - vec3f(0.036, 0.012, 0.0)) - vec3f(0.150, 0.042, 0.024), vec3f(0.0))); if (near0 > 0.02) { return near0 * f.sleigh.z * 0.75; }
  let i = cell3(q.x); let rein = rod(vec3f(q.xy, abs(q.z) - 0.0135), vec3f(-0.036, 0.016, -0.004), vec3f(0.160, 0.008, 0.0), 0.0007); return min(min(deer(q - vec3f(0.025 + i * 0.062, 0.0, 0.0), i), rein), min(seat(q), min(santa(q), sack(q)))) * f.sleigh.z * 0.75;
}
fn coats(p: vec3f) -> Paint {
  let q = track(p); let i = cell3(q.x); let d = q - vec3f(0.025 + i * 0.062, 0.0, 0.0); let e = 0.0012;
  if (i > 1.5 && length(vec3f(d.x - 0.0305, d.y - 0.012 - 0.004 * sin(f.sleigh.w + i * 1.3), abs(d.z) - 0.0135)) < 0.0035) { return Paint(vec3f(0.5, 0.0, 0.0), vec3f(6.0, 0.35, 0.12), 0.0); }
  if (deer(d, i) < e) { return Paint(select(vec3f(0.30, 0.145, 0.062), vec3f(0.62, 0.47, 0.30), d.y > 0.0175), vec3f(0.030, 0.015, 0.007), 0.0); } if (santa(q) < e) { let face = q.y > 0.0315 && q.y < 0.0425; return Paint(select(vec3f(0.62, 0.025, 0.02), vec3f(0.85, 0.80, 0.75), face || abs(q.y - 0.013) < 0.002), select(vec3f(0.07, 0.003, 0.002), vec3f(0.05), face), 0.0); } if (sack(q) < e) { return Paint(vec3f(0.36, 0.20, 0.08), vec3f(0.018, 0.010, 0.004), 0.0); }
  if (seat(q) < e) { return Paint(select(vec3f(0.42, 0.02, 0.02), vec3f(1.0, 0.68, 0.22), q.y < -0.0125 || q.y > 0.0165), vec3f(0.05, 0.012, 0.005), select(0.3, 1.0, q.y < -0.0125)); } return Paint(vec3f(1.0, 0.7, 0.25), vec3f(0.15, 0.09, 0.03), 0.0);
}
fn inside(o: vec3f, d: vec3f, reach: f32) -> vec4f {
  var t = 0.0; for (var i = 0; i < 110; i++) { let p = o + d * t; let h = min(far(p) - lies(p.xz), sleigh(p)); if (h > 0.022) { t += h * 0.92; } else { let x = near(p, ids(p)); if (x.x < 0.0005 + 0.0004 * t) { return vec4f(t, x.yz, x.x); } t += max(x.x * 0.85, 0.0007); } if (t > reach) { break; } } return vec4f(-1.0);
}
const WARM = vec3f(1.0, 0.56, 0.20);
fn window(p: vec2f, half: vec2f) -> vec2f { let q = abs(p); let e = max(q.x - half.x, q.y - half.y); let bar = min(q.x, abs(p.y - half.y * 0.15)); return vec2f(select(0.0, 1.0, e < 0.0 && bar > 0.0014), select(0.0, 1.0, e < 0.0045)); } // the pane, and it with its frame
struct Paint { tint: vec3f, own: vec3f, gloss: f32 }
fn plaster(q: vec3f, n: vec3f, t: Thing) -> Paint {
  let s = t.size.xyz; let seed = t.tint.w; var c = t.tint.rgb * (0.85 + 0.25 * noise(q.xy * 90.0 + q.z * 70.0)); var own = vec3f(0.0);
  if (gable(q, s) > 0.0004 && walls(q, s) > 0.0004) { if (chimney(q, s) < 0.002) { let r = fract(q.y * 90.0); return Paint(vec3f(0.30, 0.10, 0.06) * (0.6 + 0.5 * step(0.2, r)), own, 0.0); } let row = q.y * 95.0; let tile = abs(fract(q.z * 70.0 + 0.5 * floor(row)) - 0.5); return Paint(mix(vec3f(0.26, 0.065, 0.040), vec3f(0.15, 0.05, 0.04), hash(vec2f(floor(row), floor(q.z * 70.0 + 0.5 * floor(row))) + seed)) * (0.55 + 0.6 * fract(row)) * smoothstep(0.5, 0.42, tile), own, 0.0); }
  let front = abs(n.z) > 0.7; let u = select(q.z, q.x, front); let half = select(s.z, s.x, front); let floors = max(floor(s.y / 0.062), 1.0); let high = s.y / floors; let many = max(floor(half * 2.0 / 0.058), 1.0); let wide = half * 2.0 / many; let i = floor((u + half) / wide); let j = floor(q.y / high); var pane = vec2f((fract((u + half) / wide) - 0.5) * wide, q.y - (j + 0.55) * high); let lamp = hash(vec2f(i + seed * 7.0, j + select(0.0, 3.0, front) + select(0.0, 5.0, n.x + n.z > 0.0))); var on = step(0.28, lamp);
  if (front && j >= floors) { pane = vec2f(u, q.y - s.y - s.x * 0.28); on = 1.0; } var size = vec2f(0.0125, 0.0165);
  let beam = max(max(step(half - 0.006, abs(u)), step(abs(q.y - high * floor(q.y / high + 0.5)), 0.0032)), select(0.0, step(abs(gable(q, s) + 0.006), 0.004), front)); c = mix(c, vec3f(0.075, 0.035, 0.018), beam * t.at.w * 0.0 + beam * step(seed, 0.66));
  let gate = vec2f(u - select(0.0, wide * 0.5, u32(many) % 2u == 0u && !front), q.y - 0.020); if (front && n.z > 0.0 && abs(u) < wide * 0.6 && j < 1.0) { let r = length(max(abs(vec2f(u, q.y - 0.018)) - vec2f(0.006, 0.018), vec2f(0.0))); if (r < 0.007) { return Paint(vec3f(0.12, 0.035, 0.02) * (0.6 + 0.4 * step(0.25, fract(u * 160.0))), own, 0.1); } if (r < 0.010) { return Paint(vec3f(0.5, 0.42, 0.33), own, 0.0); } size = vec2f(0.0); }
  let w = window(pane, size); if (size.x > 0.0 && w.y > 0.0) { c = vec3f(0.42, 0.33, 0.24); if (w.x > 0.0) { c = vec3f(0.02); own = mix(vec3f(0.02, 0.03, 0.06), WARM * (2.6 + 1.6 * lamp) * (0.65 + 0.5 * smoothstep(-size.y, size.y, -pane.y)), on); } } return Paint(c, own, 0.0);
}
fn paint(i: u32, p: vec3f, n0: vec3f) -> Paint {
  let t = f.things[i]; let q = local(t, p); let n = local(Thing(vec4f(0.0, 0.0, 0.0, t.at.w), t.size, t.tint), n0) * K; let s = t.size.xyz; let kind = u32(t.size.w);
  if (kind == 1u) { return plaster(q, n, t); }
  if (kind == 2u) { if (knob(q, s) < 0.002) { return Paint(vec3f(1.0, 0.68, 0.22), vec3f(0.06, 0.035, 0.008), 1.0); } if (spire(q, s) < 0.002) { let row = q.y * 80.0; return Paint(vec3f(0.07, 0.12, 0.13) * (0.7 + 0.5 * fract(row)), vec3f(0.0), 0.2); } if (tower(q, s) < 0.002) { let g = q - vec3f(0.0, s.y * 1.75, s.z + 0.035); let u = select(g.z, g.x, abs(n.z) > 0.5); let r = length(vec2f(u, g.y)); if (r < 0.021) { let a = atan2(u, g.y); let hand = min(abs(u) + step(g.y, 0.0), abs(dot(vec2f(u, g.y), vec2f(0.5, 0.866))) + step(0.0, u)); return Paint(vec3f(0.05), select(WARM * 2.6, vec3f(0.0), r > 0.019 || hand < 0.0016 || (r > 0.0145 && abs(fract(a * 12.0 / (2.0 * PI)) - 0.5) > 0.40)), 0.0); } let slit = vec2f(u, g.y + s.y * 0.85); let arch = length(max(abs(slit) - vec2f(0.0, 0.020), vec2f(0.0))); if (arch < 0.0085) { return Paint(vec3f(0.02), WARM * 2.8 * step(0.0012, abs(u)), 0.0); } let row = floor(q.y * 70.0); let c = 0.7 + 0.35 * hash(vec2f(floor((q.x + q.z) * 40.0 + 0.5 * row), row)); return Paint(t.tint.rgb * c, vec3f(0.0), 0.0); }
    if (gable(q, s) < 0.0004 && abs(n.x) > 0.7) { let u = (fract((q.z + s.z) / 0.055) - 0.5) * 0.055; let g = vec2f(u, q.y - s.y * 0.52); let r = length(max(abs(g) - vec2f(0.0, 0.020), vec2f(0.0))); if (r < 0.010) { let h = hash(floor(g * 260.0) + floor(q.z * 18.0)); return Paint(vec3f(0.02), select(vec3f(0.0), mix(WARM, select(vec3f(0.9, 0.12, 0.06), vec3f(0.15, 0.35, 1.0), h > 0.5), 0.45 * step(0.35, h)) * 2.8, r < 0.0085 && abs(u) > 0.0009), 0.0); } return Paint(t.tint.rgb * (0.8 + 0.3 * noise(q.zy * 80.0)), vec3f(0.0), 0.0); } return plaster(q, n, t); }
  if (kind == 3u || kind == 7u) { let a = atan2(q.z, q.x); let y = q.y / s.y; let needle = noise(vec2f(a * 26.0, q.y * 170.0)); var x = Paint(mix(vec3f(0.010, 0.035, 0.020), vec3f(0.045, 0.105, 0.050), needle), vec3f(0.0), 0.0); if (kind == 7u) { if (y > 1.0 && length(q - vec3f(0.0, s.y + 0.045, 0.0)) < 0.017) { return Paint(vec3f(0.1), vec3f(1.0, 0.72, 0.26) * 5.0, 0.0); } let row = floor(y * 13.0); let many = floor(4.0 + 9.0 * (1.0 - y)); let u = a / (2.0 * PI) * many + 0.5 * row; let g = vec2f((fract(u) - 0.5) * 2.0 * PI / many * length(q.xz), (fract(y * 13.0) - 0.5) * s.y / 13.0); let h = hash(vec2f(floor(u), row)); let r = length(g); let hue = select(select(vec3f(1.0, 0.70, 0.28), vec3f(1.0, 0.14, 0.06), h > 0.55), vec3f(0.20, 0.45, 1.0), h > 0.82); if (r < 0.0068) { x.own = hue * 5.0 * (0.8 + 0.2 * sin(f.mood.x * 1.7 + h * 60.0)); } else { x.own = hue * 0.10 * exp(-r * 90.0); } } return x; }
  if (kind == 4u) { let g = q - vec3f(0.0, s.y + 0.014, 0.0); if (abs(g.y) < 0.0135 && max(abs(g.x), abs(g.z)) > 0.008 && min(abs(g.x), abs(g.z)) < 0.0085) { return Paint(vec3f(0.1), vec3f(1.0, 0.62, 0.24) * 6.0, 0.0); } return Paint(vec3f(0.018, 0.022, 0.024), vec3f(0.0), 0.5); }
  if (kind == 5u) { if (q.y > 0.1172) { return Paint(select(vec3f(0.02), vec3f(0.5, 0.03, 0.02), q.y < 0.126), vec3f(0.0), 0.2); } if (length(q.xz) > 0.0185 && q.y > 0.098 && q.z > 0.0) { return Paint(vec3f(0.95, 0.28, 0.03), vec3f(0.0), 0.0); } let eyes = min(length(q.xy - vec2f(0.0065, 0.111)), length(q.xy - vec2f(-0.0065, 0.111))); let studs = min(length(q.xy - vec2f(0.0, 0.082)), length(q.xy - vec2f(0.0, 0.068))); if (q.z > 0.0 && min(eyes - 0.0021, studs - 0.0022) < 0.0) { return Paint(vec3f(0.01), vec3f(0.0), 0.5); } if (abs(q.y - 0.091) < 0.0045) { return Paint(vec3f(0.5, 0.03, 0.02), vec3f(0.0), 0.0); } return Paint(vec3f(0.88, 0.91, 0.95), vec3f(0.0), 0.0); }
  if (kind == 8u) { let r = length(q.xz); if (q.y > 0.366 && q.y < 0.411 && r < 0.030) { let a = atan2(q.z, q.x); return Paint(vec3f(0.05), vec3f(1.0, 0.74, 0.34) * 7.0 * step(0.12, abs(fract(a * 4.0 / PI) - 0.5)), 0.0); } if (q.y > 0.355) { return Paint(vec3f(0.16, 0.02, 0.015), vec3f(0.0), 0.3); } let w = window(vec2f(atan2(q.x, q.z) * 0.05, (fract(q.y / 0.115) - 0.6) * 0.115), vec2f(0.007, 0.011)); if (w.x > 0.0) { return Paint(vec3f(0.02), WARM * 3.0, 0.0); } return Paint(select(vec3f(0.62, 0.60, 0.55), vec3f(0.42, 0.035, 0.025), fract(q.y / 0.145 + 0.1) > 0.5) * (0.85 + 0.2 * noise(vec2f(q.y * 90.0, q.x * 60.0))), vec3f(0.0), 0.0); }
  if (q.z < -f.own.z + 0.009 && flat(q.xy) > 0.002) { return Paint(vec3f(0.022, 0.012, 0.010), vec3f(0.0), 0.25); }
  return Paint(vec3f(1.0, 0.66, 0.22), vec3f(0.17, 0.100, 0.024), 1.0); // gold, before a dark board a little larger
}
fn village(o: vec3f, d: vec3f, hit: vec4f) -> vec3f {
  let p = o + d * hit.x; let w = ids(p); let e = 0.0011; let a = vec3f(1.0, -1.0, -1.0); let b = vec3f(-1.0, -1.0, 1.0); let c = vec3f(-1.0, 1.0, -1.0); let g = vec3f(1.0); let n = normalize(a * near(p + a * e, w).x + b * near(p + b * e, w).x + c * near(p + c * e, w).x + g * near(p + g * e, w).x);
  let snow = hit.z > 0.5; var m = Paint(vec3f(0.86, 0.90, 0.96), vec3f(0.0), 0.0); if (!snow) { if (hit.y > 60.0) { m = coats(p); } else { m = paint(u32(hit.y), p, n); } }
  let v = p + n * 0.024 + (vec3f(dice(), dice(), dice()) - 0.5) * 0.031; let k = vec3<u32>(clamp((v * 0.5 + 0.5) * 64.0, vec3f(0.0), vec3f(63.0))); let s = seen[(k.z * 64u + k.y) * 64u + k.x]; let v0 = unpack4x8unorm(s.x); let v1 = unpack4x8unorm(s.y); let hollow = clamp(0.35 + far(p + n * 0.035) / 0.035 * 0.65, 0.0, 1.0) * clamp(0.5 + far(p + n * 0.10) / 0.10 * 0.5, 0.0, 1.0);
  let pane = inward(normalize(vec3f(-0.62, 0.42, 0.66))); let flame = normalize(inward(f.candle.xyz - f.at.xyz)); let soft = select(0.0, 0.25, snow);
  var x = vec3f(0.060, 0.085, 0.16) * v1.z * hollow * (0.55 + 0.45 * n.y) + vec3f(0.16, 0.23, 0.42) * max((dot(n, pane) + soft) / (1.0 + soft), 0.0) * v1.z * 0.8 + vec3f(1.0, 0.45, 0.14) * f.candle.w * 0.20 * max((dot(n, flame) + soft) / (1.0 + soft), 0.0) * v1.z; var gleam = vec3f(0.0); let back = reflect(d, n);
  for (var i = 0u; i < 6u; i++) { let l = f.lamps[i].at.xyz - p; let d2 = dot(l, l); let u = l / sqrt(d2); let much = f.lamps[i].power.rgb * select(v0[i % 4u], v1[i % 4u], i > 3u) / (d2 + 0.003); x += much * max((dot(n, u) + soft) / (1.0 + soft), 0.0) * mix(hollow, 1.0, 0.5); gleam += much * pow(max(dot(back, u), 0.0), 40.0) * 2.0; }
  var out = m.tint * x + m.own; if (m.gloss > 0.0) { out = mix(out, m.tint * (gleam * 2.0 + afar(outward(back)) * 1.2 * v1.z + x * 0.55) + m.own, m.gloss * 0.85); }
  if (snow) { let grain = floor(p * 420.0); let r = hash(grain.xy + grain.z * 1.7); let tilt = normalize(vec3f(hash(grain.yz + 1.0), hash(grain.zx + 2.0), hash(grain.xy + 3.0)) - 0.5); out += x * step(0.93, r) * pow(max(dot(reflect(d, tilt), normalize(vec3f(0.2, 0.8, 0.5))), 0.0), 8.0) * 5.0; }
  return out;
}
// Light on its way through the water: each lamp's halo along the ray.
fn halo(o: vec3f, d: vec3f, reach: f32) -> vec3f { var x = vec3f(0.0); for (var i = 0u; i < 6u; i++) { let q = o - f.lamps[i].at.xyz; let b = dot(q, d); let h = sqrt(max(dot(q, q) - b * b, 0.0) + 0.0006); x += f.lamps[i].power.rgb * (atan((reach + b) / h) - atan(b / h)) / h; } return x * (0.010 + 0.016 * min(f.mood.y, 1.0)); }
fn glass(world: vec3f, dir: vec3f, o: vec3f, d: vec3f, t: f32) -> vec4f {
  let n = o + d * t; let c = -dot(d, n); let F = 0.03 + 0.97 * pow(1.0 - c, 5.0); let mirror = room(f.at.xyz + outward(n) * 1.001, outward(reflect(d, n)), false); let e = refract(d, n, 1.0 / WATER); let reach = -2.0 * dot(n, e); let hit = inside(n, e, reach); var x: vec3f; var depth = reach;
  if (hit.x > 0.0) { depth = hit.x; x = village(n, e, hit); }
  else { let q = n + e * reach; let g = refract(e, -q, WATER); x = room(f.at.xyz + outward(q), outward(g), false) * 0.9; let r = reflect(e, -q); let far1 = q + r * (-2.0 * dot(q, r)); let k = refract(r, -far1, WATER); if (dot(k, k) > 0.0) { x += afar(outward(k)) * 0.05; } }
  x = x * exp(-depth * vec3f(0.10, 0.05, 0.03)) + vec3f(0.0028, 0.0045, 0.0085) * depth + halo(n, e, depth);
  return vec4f(mix(x, mirror, F) * mix(vec3f(1.0), vec3f(0.80, 0.93, 0.95), smoothstep(0.30, 0.05, c)), depth);
}
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  if (id.x >= f.page.x || id.y >= f.page.y) { return; } let i = id.y * f.page.x + id.x; luck = i * 9781u + f.page.z * 6271u; let px = vec2f(id.xy) + vec2f(fract(0.5 + f32(f.page.z % 512u) * 0.7548777), fract(0.5 + f32(f.page.z % 512u) * 0.5698403));
  let world = f.cam.xyz; let dir = normalize(f.ahead.xyz * f.cam.w + f.right.xyz * (px.x - f.right.w) + f.up.xyz * (f.up.w - px.y)); let o = inward(world - f.at.xyz); let d = inward(dir); let b = dot(o, d); let near2 = dot(o, o) - b * b; var x: vec3f; var depth = -1.0;
  var tf = -1.0; if (near2 < 2.6) { tf = footHit(o, d); } var tg = -1.0; if (near2 < 1.0) { tg = -b - sqrt(1.0 - near2); }
  if (tg > 0.0 && (tf < 0.0 || tg < tf)) { let g = glass(world, dir, o, d, tg); x = g.rgb; depth = g.w; }
  else if (tf > 0.0) { depth = -2.0; let p = o + d * tf; let e = 0.001; let h = foot(p); let n = normalize(vec3f(foot(p + vec3f(e, 0.0, 0.0)) - h, foot(p + vec3f(0.0, e, 0.0)) - h, foot(p + vec3f(0.0, 0.0, e)) - h)); let q = f.at.xyz + outward(p); let nw = outward(n); let r = length(p.xz); let a = atan2(p.z, p.x); let brass = p.y > -0.697 || abs(p.y + 1.114) < 0.012;
    let grain = noise(vec2f(a * 7.0 + 2.0 * noise(vec2f(a * 3.0, p.y * 4.0)), p.y * 46.0)); let tint = select(mix(vec3f(0.045, 0.014, 0.006), vec3f(0.20, 0.075, 0.028), grain), vec3f(1.0, 0.66, 0.26), brass); let dusk = smoothstep(-1.24, -0.95, p.y) * 0.75 + 0.25; let rough = select(0.05, 0.10, brass); let mirror = afar(normalize(reflect(dir, nw) + (vec3f(dice(), dice(), dice()) - 0.5) * rough));
    let c = max(-dot(dir, nw), 0.0); let F = 0.04 + 0.6 * pow(1.0 - c, 5.0); let half = normalize(normalize(f.candle.xyz - q) - dir); let spot = pow(max(dot(nw, half), 0.0), select(160.0, 60.0, brass)) * f.candle.w * vec3f(1.0, 0.55, 0.22) * select(0.7, 1.6, brass); let window = max(dot(nw, normalize(vec3f(-0.62, 0.42, 0.66))), 0.0) * vec3f(0.10, 0.15, 0.28); let spill = f.lamps[0].power.rgb * 0.6 * smoothstep(-0.95, -0.66, p.y) * max(n.y + 0.4, 0.0);
    if (brass) { x = tint * (mirror * 1.6 + flameLight(q, nw) * 0.35 + window * 0.4 + spot + spill + 0.012) * dusk; } else { x = (tint * (flameLight(q, nw) * 2.0 + window * 1.3 + spill + 0.02) + mirror * F * 1.6 + spot * 0.5) * dusk; } }
  else { x = room(world, dir, true); }
  let was = page[i]; var a = f.mood.z; if (was.w == -1.0 && depth == -1.0) { a = min(a, f.mood.w); let c = f.candle.xyz - world; if (length(c - dir * dot(c, dir)) < 0.24) { a = max(a, 0.7); } } else if (((was.w > 0.0) != (depth > 0.0)) || ((was.w == -1.0) != (depth == -1.0))) { a = max(a, select(a, 1.0, f.mood.z > 0.5)); } if (any(was.rgb != was.rgb)) { a = 1.0; } x = min(max(x, vec3f(0.0)), vec3f(24.0)); page[i] = vec4f(mix(was.rgb, x, a), depth);
}
)";
  static inline const char *SPLAT = R"(
struct Flake { at: vec4f, go: vec4f }
@group(0) @binding(1) var<storage, read> flakes: array<Flake>;
@group(0) @binding(2) var<storage, read> page: array<vec4f>;
@group(0) @binding(3) var<storage, read_write> dots: array<atomic<u32>>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x; if (i >= u32(f.tune.x)) { return; } let a = flakes[i]; if (a.at.w > 0.5) { return; } let p = a.at.xyz; let eye = inward(f.cam.xyz - f.at.xyz); let D = length(eye); let e1 = eye / D; let r = length(p); if (r < 0.001) { return; } let along = dot(p, e1); let across = p - e1 * along; let h = length(across); let e2 = across / max(h, 1e-6); let whole = atan2(h, along);
  // Where on the glass the bent way from the eye to it goes through: sines before and after, halved in on.
  var lo = 0.0; var hi = min(whole, acos(1.0 / D)); for (var k = 0; k < 13; k++) { let m = (lo + hi) * 0.5; let s = vec2f(cos(m), sin(m)); let c = D * s.y / length(vec2f(D, 0.0) - s); let t = WATER * r * sin(whole - m) / length(vec2f(along, h) - s); if (c < t) { lo = m; } else { hi = m; } }
  let m = (lo + hi) * 0.5; if (m > acos(1.0 / D) - 0.02) { return; } let s = e1 * cos(m) + e2 * sin(m); let path = length(p - s); let w = outward(s) + f.at.xyz - f.cam.xyz; let z = dot(w, f.ahead.xyz); if (z < 0.05) { return; } let q = vec2f(f.right.w + dot(w, f.right.xyz) * f.cam.w / z, f.up.w - dot(w, f.up.xyz) * f.cam.w / z);
  let size = f32(f.page.x); if (q.x < 1.0 || q.y < 1.0 || q.x > size - 1.0 || q.y > f32(f.page.y) - 1.0) { return; } let mid = u32(q.y) * f.page.x + u32(q.x); if (page[mid].w < path - 0.004) { return; }
  let big = (0.0021 + 0.0030 * hash1(i * 3u + 1u) * hash1(i * 3u + 2u)) * f.cam.w / (D - 1.0 + path * 0.75) * 1.25; let R = min(big, 9.0); let packed = unpack4x8unorm(bitcast<u32>(a.go.w)); let spin = 0.55 + 0.9 * pow(abs(sin(f.mood.x * (0.8 + 2.0 * hash1(i * 11u)) + f32(i))), 6.0); let light = packed.rgb * packed.rgb * 4.0 * 1.15 * spin; let reach = i32(ceil(R + 0.5)); let c = vec2<i32>(floor(q)); let thin = min(1.0, R * R * 2.2) * 0.85;
  for (var y = -reach; y <= reach; y++) { for (var x = -reach; x <= reach; x++) { let g = c + vec2<i32>(x, y); if (g.x < 0 || g.y < 0 || g.x >= i32(f.page.x) || g.y >= i32(f.page.y)) { continue; } let k = clamp(R + 0.5 - length(vec2f(g) + 0.5 - q), 0.0, 1.0) * thin; if (k <= 0.004) { continue; } let j = u32(g.y * i32(f.page.x) + g.x) * 4u; let v = vec4<u32>(vec4f(light, 1.0) * k * 4096.0); atomicAdd(&dots[j], v.x); atomicAdd(&dots[j + 1u], v.y); atomicAdd(&dots[j + 2u], v.z); atomicAdd(&dots[j + 3u], v.w); } }
}
)";
  static inline const char *SMALL = R"(
@group(0) @binding(1) var<storage, read> page: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> dots: array<atomic<u32>>;
@group(0) @binding(3) var<storage, read_write> low: array<vec4f>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let w = (f.page.x + 7u) / 8u; if (id.x >= w || id.y >= (f.page.y + 7u) / 8u) { return; } var x = vec3f(0.0); for (var i = 0u; i < 16u; i++) { let q = min(id.xy * 8u + vec2<u32>(i % 4u, i / 4u) * 2u + (i / 4u) % 2u, f.page.xy - 1u); let k = q.y * f.page.x + q.x; x += min(page[k].rgb + vec3f(f32(atomicLoad(&dots[k * 4u])), f32(atomicLoad(&dots[k * 4u + 1u])), f32(atomicLoad(&dots[k * 4u + 2u]))) / 4096.0, vec3f(12.0)); } low[id.y * w + id.x] = vec4f(x / 16.0, 1.0);
}
)";
  static inline const char *BLUR = R"(
@group(0) @binding(1) var<storage, read> from0: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> into: array<vec4f>;
@group(0) @binding(3) var<storage, read> way: vec4<u32>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let size = vec2<i32>((f.page.xy + 7u) / 8u); let q = vec2<i32>(id.xy); if (q.x >= size.x || q.y >= size.y) { return; } var x = vec3f(0.0); var all = 0.0; for (var i = -14; i <= 14; i++) { let w = exp(-f32(i * i) * 0.35) + 0.12 * exp(-f32(i * i) * 0.018); let p = clamp(q + vec2<i32>(way.xy) * i, vec2<i32>(0), size - 1); x += from0[p.y * size.x + p.x].rgb * w; all += w; } into[q.y * size.x + q.x] = vec4f(x / all, 1.0);
}
)";
  static inline const char *SHOW = R"(
@group(0) @binding(1) var<storage, read> page: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> dots: array<atomic<u32>>;
@group(0) @binding(3) var<storage, read> low: array<vec4f>;
@group(0) @binding(4) var<storage, read> over: array<u32>;
@group(0) @binding(5) var<storage, read_write> lit: array<u32>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let w = f.page.x; if (id.x >= w || id.y >= f.page.y) { return; } let i = id.y * w + id.x; let j = i * 4u; let dot4 = vec4f(f32(atomicExchange(&dots[j], 0u)), f32(atomicExchange(&dots[j + 1u], 0u)), f32(atomicExchange(&dots[j + 2u], 0u)), f32(atomicExchange(&dots[j + 3u], 0u))) / 4096.0; let much = 1.0 - exp(-dot4.w); var x = page[i].rgb * (1.0 - much) + dot4.rgb / max(dot4.w, 1e-4) * much;
  let lw = (w + 7u) / 8u; let lh = (f.page.y + 7u) / 8u; let g = clamp((vec2f(id.xy) + 0.5) / 8.0 - 0.5, vec2f(0.0), vec2f(f32(lw), f32(lh)) - 1.001); let c = vec2<u32>(g); let k = g - vec2f(c); let a = c.y * lw + c.x; let soft = mix(mix(low[a], low[a + 1u], k.x), mix(low[a + lw], low[a + lw + 1u], k.x), k.y).rgb; x = mix(x, soft, 0.13);
  let at = (vec2f(id.xy) / vec2f(f.page.xy) - 0.5) * 2.0; x *= 1.0 - 0.17 * dot(at, at); x *= 1.25; x = x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14); x = pow(clamp(x, vec3f(0.0), vec3f(1.0)), vec3f(1.0 / 2.2)); x += (hash(vec2f(id.xy) + f32(f.page.z % 64u) * 7.0) - 0.5) * 0.012;
  let o = unpack4x8unorm(over[i]); x = mix(x, o.rgb, o.a); lit[i] = pack4x8unorm(vec4f(clamp(x, vec3f(0.0), vec3f(1.0)), 1.0));
}
)";
};
} // namespace globe
