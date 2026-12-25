// A picture made of light, a sample a point more at a time: on the graphics card where it is the faster, else on the
// processors. While things move it starts over at each frame, with as many samples, or as coarse, as a frame's time allows.
#pragma once
#include <cstring>
#include "compute.hpp"

namespace bench {
struct Picture {
  Compute compute;
  std::vector<V3> sum; std::vector<uint32_t> lit;
  int by = 1, step = 3, passes = 0; // a point of lit is by by by pixels; samples each has
  float samples = 1; int over = 0; std::vector<uint32_t> above; // over: the binding of what is drawn over the picture; above: what it has
  static float chance(uint32_t &seed) { seed ^= seed << 13, seed ^= seed >> 17, seed ^= seed << 5; return (float)(seed >> 8) / 16777216.0f; }
  static uint32_t shown(V3 v) { auto one = [](float c) { c = c / (1 + 0.28f * c) * 1.28f; return (uint32_t)(sqrtf(std::clamp(c, 0.0f, 1.0f)) * 255 + 0.5f); }; return 0xff000000u | one(v.z) << 16 | one(v.y) << 8 | one(v.x); }
  using Shade = std::function<V3(float, float, uint32_t &)>;

  // `body` is WGSL with `fn shade(p: vec2f) -> vec3f`, p in pixels, and chance(); its buffers are bindings 3 on, `more` of them.
  // Taken only where it beats `here`, a sample of 320 by 240 points on the processors.
  bool open(const std::string &body, int more, const std::function<void()> &fill, const Shade &here) {
    if (!compute.open((HEAD + "@group(0) @binding(" + std::to_string(over = 3 + more) + ") var<storage, read_write> over: array<u32>;\n" + body + TAIL).c_str(), 4 + more)) return false;
    compute.room(over, 4);
    int across = 320, down = 240; double began = now(); passes = 0, processors(across, down, here); double took = now() - began;
    if (took < 0.03) across = 960, down = 720, began = now(), passes = 0, processors(across, down, here), took = now() - began; // a light one: the way to the card and back would be all that is measured
    double card = 1e9;
    const double first = now(); // the quickest: others use the card too, the page's own drawing among them
    for (int i = 0; i < 12 && ((card > took / 3 && now() - first < 1) || i < 3); i++) { began = now(), samples = 1, passes = 0, fill(); if (!graphics((uint32_t)across, (uint32_t)down)) break; card = std::min(card, now() - began); }
    fprintf(stderr, "a sample of %d by %d points takes the processors %.1f ms, the graphics card %.1f ms\n", across, down, took * 1000, card * 1000);
    if (card > took && !getenv("BENCH_CARD")) compute.close(); // BENCH_CARD: the card is the better one, though others keep it busy now
    return passes = 0, samples = 1, compute.well();
  }
  // `fill` brings the card's buffers up to date.
  void trace(int width, int height, bool moving, const std::function<void()> &fill, const Shade &shade) {
    const double began = now();
    if (moving) passes = 0;
    by = moving ? step : 1;
    const int across = (width + by - 1) / by, down = (height + by - 1) / by, had = passes;
    if (compute.well()) fill();
    if (!compute.well() || !graphics(across, down)) processors(across, down, shade);
    const double took = now() - began, budget = moving ? 0.013 : 0.03;
    samples = std::clamp((float)(passes - had) * (float)std::clamp(budget / took, 0.5, 1.5), 1.0f, 64.0f);
    if (moving) { if (took > 0.04 && step < 7) step++; else if (took < 0.016 && step > 1) step--; }
  }
  // In a window the card's own buffer is shown, every point of it, and nothing comes back: draw what lies over the picture
  // between direct(), where it answers true, and put(). A false put(): the card is gone, draw again.
  bool direct(Canvas &canvas) { if (!canvas.window || !compute.well()) return false; std::fill(canvas.pixels.begin(), canvas.pixels.end(), 0u); return true; }
  bool put(Canvas &canvas, bool moving, const std::function<void()> &fill) {
    const size_t wide = (size_t)canvas.width, high = (size_t)canvas.height; by = 1;
    if (above.size() != canvas.pixels.size()) above = canvas.pixels, compute.write(over, above.data(), above.size() * 4), passes = 0;
    else { size_t first = 0, last = high; const auto same = [&](size_t y) { return memcmp(&above[y * wide], &canvas.pixels[y * wide], wide * 4) == 0; }; while (first < last && same(first)) first++; while (last > first && same(last - 1)) last--;
      if (last > first) memcpy(&above[first * wide], &canvas.pixels[first * wide], (last - first) * wide * 4), compute.write(over, &above[first * wide], (last - first) * wide * 4, first * wide * 4); }
    if (moving) passes = 0, step = std::clamp(canvas.shown > 0.03 ? step - 1 : canvas.shown < 0.021 ? step + 1 : step, 1, 4), samples = (float)step; else samples = 4;
    fill(); static uint32_t seed = 1; const uint32_t frame[8] = {(uint32_t)wide, (uint32_t)high, seed += 7919, (uint32_t)samples, 1, passes ? 0u : 1u, 1, 0};
    compute.write(0, frame, sizeof frame), compute.room(1, wide * high * 16), compute.room(2, wide * high * 4);
    if (!compute.start((uint32_t)(wide + 7) / 8, (uint32_t)(high + 7) / 8)) return passes = 0, step = 3, false;
    return canvas.surface = compute.handle(2), passes += (int)samples, true;
  }
  int enough() const { return compute.well() ? 500 : 40; }
  void show(Canvas &canvas) const {
    const int w = canvas.width, h = canvas.height, across = (w + by - 1) / by, down = (h + by - 1) / by;
    if (lit.size() != (size_t)across * down) return;
    if (by == 1) { canvas.pixels = lit; return; }
    together(h, [&](int y) {
      const float fy = std::clamp(((float)y + 0.5f) / (float)by - 0.5f, 0.0f, (float)down - 1.001f), ky = fy - floorf(fy);
      for (int x = 0; x < w; x++) {
        const float fx = std::clamp(((float)x + 0.5f) / (float)by - 0.5f, 0.0f, (float)across - 1.001f), kx = fx - floorf(fx);
        const uint32_t *a = &lit[(size_t)fy * across + (size_t)fx], *b = a + across;
        canvas.pixels[(size_t)y * w + x] = mix(mix(a[0], a[1], kx), mix(b[0], b[1], kx), ky);
      }
    });
  }
private:
  void processors(int across, int down, const Shade &shade) {
    if (!passes) sum.assign((size_t)across * down, {});
    lit.resize((size_t)across * down);
    const int pass = passes++; const float share = 1.0f / (float)passes;
    together((down + 7) / 8, [&](int band) {
      for (int y = band * 8; y < std::min(down, band * 8 + 8); y++) for (int x = 0; x < across; x++) {
        const size_t k = (size_t)y * across + x; uint32_t seed = ((uint32_t)k * 747796405u + (uint32_t)pass * 7919u + 1) * 2654435761u; seed ^= seed >> 15, seed |= 1, chance(seed);
        const float a = chance(seed), b = chance(seed);
        sum[k] = sum[k] + shade(((float)x + a) * (float)by, ((float)y + b) * (float)by, seed), lit[k] = shown(sum[k] * share);
      }
    });
  }
  bool graphics(int across, int down) {
    static uint32_t seed = 1;
    const uint32_t frame[8] = {(uint32_t)across, (uint32_t)down, seed += 7919, (uint32_t)samples, (uint32_t)by, passes ? 0u : 1u, 0, 0};
    compute.write(0, frame, sizeof frame), compute.room(1, (size_t)across * down * 16), compute.room(2, (size_t)across * down * 4), lit.resize((size_t)across * down);
    if (!compute.run((uint32_t)(across + 7) / 8, (uint32_t)(down + 7) / 8, 2, lit.data(), lit.size() * 4)) return false;
    return passes += (int)samples, true;
  }
  static inline const std::string HEAD = R"(
struct Frame { across: u32, down: u32, seed: u32, samples: u32, by: u32, again: u32, a: u32, b: u32 }
@group(0) @binding(0) var<storage, read_write> frame: Frame;
@group(0) @binding(1) var<storage, read_write> sum: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> lit: array<u32>;
var<private> seed: u32;
fn chance() -> f32 { seed ^= seed << 13u; seed ^= seed >> 17u; seed ^= seed << 5u; return f32(seed >> 8u) / 16777216.0; }
)", TAIL = R"(
fn shown(c: vec3f) -> u32 {
  let e = vec3<u32>(sqrt(clamp(c / (1.0 + 0.28 * c) * 1.28, vec3f(0.0), vec3f(1.0))) * 255.0 + 0.5);
  return 0xff000000u | (e.z << 16u) | (e.y << 8u) | e.x;
}
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  if (id.x >= frame.across || id.y >= frame.down) { return; }
  let k = id.y * frame.across + id.x; var top = 0u;
  if (frame.a == 1u) { top = over[k]; if (top >= 0xff000000u) { if (frame.again == 1u) { sum[k] = vec4f(0.0); } lit[k] = top; return; } }
  seed = (k * 747796405u + frame.seed) * 2654435761u; seed = ((seed >> 16u) ^ seed) * 73244475u; seed = (seed ^ (seed >> 16u)) | 1u;
  var all = select(sum[k], vec4f(0.0), frame.again == 1u);
  for (var i = 0u; i < frame.samples; i++) { all += vec4f(shade((vec2f(id.xy) + vec2f(chance(), chance())) * f32(frame.by)), 1.0); }
  sum[k] = all; lit[k] = shown(all.rgb / all.w);
  if (top != 0u) { let o = unpack4x8unorm(top); lit[k] = pack4x8unorm(vec4f(mix(unpack4x8unorm(lit[k]).rgb, o.rgb, o.a), 1.0)); }
}
)";
};
} // namespace bench
