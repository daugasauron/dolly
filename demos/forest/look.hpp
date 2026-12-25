// The forest on the graphics card (gpu@0).
// look    each pixel's way to a trunk's top, its bark or the ground; the top's wood is read from the lines themselves near by, from
//         some of them together afar; a low sun, whose shade is looked for along the same way
// seek    a word in all that was ever written, sixty million letters; hits: which lines have it, some of them as sparks
// spark   each hit as a point of light where it is seen; small, blur: their glow
// mark    the page's own boxes and letters
// show    all of it together
#pragma once
#include "grove.hpp"
namespace wood {
static const char *const HEAD = R"(
struct Frame { page: vec4<u32>, cam: vec4f, right: vec4f, up: vec4f, ahead: vec4f, sun: vec4f, grid: vec4f, size: vec4f, tune: vec4f, mood: vec4f, at: vec4<u32>, word: array<vec4<u32>, 16> }
struct Trunk { at: vec4f, has: vec4<u32>, state: vec4f }
@group(0) @binding(0) var<storage, read> f: Frame;
const PI = 3.14159265; const NONE = 0xffffffffu;
fn hash1(n: u32) -> f32 { var x = n * 747796405u + 2891336453u; x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u; x = (x >> 22u) ^ x; return f32(x >> 8u) / 16777216.0; }
fn hash(p: vec2f) -> f32 { let q = bitcast<vec2<u32>>(vec2<i32>(floor(p))); return hash1(q.x * 1973u + q.y * 9277u + 7u); }
fn noise(p: vec2f) -> f32 { let i = floor(p); let k = fract(p); let u = k * k * (3.0 - 2.0 * k); return mix(mix(hash(i), hash(i + vec2f(1.0, 0.0)), u.x), mix(hash(i + vec2f(0.0, 1.0)), hash(i + vec2f(1.0, 1.0)), u.x), u.y); }
fn cloud(p: vec2f) -> f32 { return noise(p) * 0.5 + noise(p * 2.13 + 7.1) * 0.27 + noise(p * 4.31 + 3.7) * 0.15 + noise(p * 8.7) * 0.08; }
// A page's place as a way out of the eye, and back.
fn way(px: vec2f) -> vec3f { return normalize(f.ahead.xyz * f.cam.w + f.right.xyz * (px.x - f.right.w) + f.up.xyz * (f.up.w - px.y)); }
)";
static const char *const LOOK = R"(
@group(0) @binding(1) var<storage, read> trunks: array<Trunk>;
@group(0) @binding(2) var<storage, read> grid: array<u32>;
@group(0) @binding(3) var<storage, read> lines: array<u32>;
@group(0) @binding(4) var<storage, read> cells: array<u32>;
@group(0) @binding(5) var<storage, read> text: array<u32>;
@group(0) @binding(6) var<storage, read> found: array<u32>;
@group(0) @binding(7) var<storage, read_write> page: array<vec4f>;
var<private> luck: u32;
fn dice() -> f32 { luck += 1u; return hash1(luck); }
const BINS = 48u; const EACH = 8u;
// The bark's outline at a height: not quite round, and wider where the roots are.
fn edge(t: Trunk, a: f32, z: f32) -> f32 { let s = t.state.z * 6.283; let n = 3.0 + floor(t.state.z * 3.99); let w = 0.022 * sin(2.0 * a + s) + 0.014 * sin(5.0 * a + 2.0 * s) + 0.010 * sin(9.0 * a + 3.0 * s); let root = exp(-z / (t.at.w * 0.30 + 0.01)) * (0.04 + 0.10 * pow(0.5 + 0.5 * sin(n * a + s), 2.0)); return t.at.z * t.state.x * (1.0 + w + root) + 0.12 * t.state.x; }
fn high(t: Trunk) -> f32 { return t.at.w * smoothstep(0.0, 0.35, t.state.x) * (1.0 - 0.35 * t.state.y); }
struct Hit { t: f32, trunk: u32, top: bool }
// The first trunk on the way, by the ground's cells. SHADE: any will do.
fn meet(o: vec3f, d: vec3f, far: f32, shade: bool) -> Hit {
  var out = Hit(far, NONE, false); let cell = f.grid.z; let n = vec2<i32>(i32(f.grid.w), i32(f.size.w)); let inv = 1.0 / select(d, vec3f(1e-6), abs(d) < vec3f(1e-6));
  let lo = vec3f(f.grid.xy, 0.0); let hi = vec3f(f.grid.xy + vec2f(n) * cell, f.size.z); let a = (lo - o) * inv; let b = (hi - o) * inv; let near = max(max(min(a.x, b.x), min(a.y, b.y)), max(min(a.z, b.z), 0.0)); let end = min(min(max(a.x, b.x), max(a.y, b.y)), min(max(a.z, b.z), far)); if (near >= end) { return out; }
  let p = o + d * (near + 1e-3); var c = clamp(vec2<i32>(floor((p.xy - f.grid.xy) / cell)), vec2<i32>(0), n - 1); let s = vec2<i32>(select(-1, 1, d.x > 0.0), select(-1, 1, d.y > 0.0)); let step = abs(inv.xy) * cell; var next = (f.grid.xy + (vec2f(c) + max(vec2f(s), vec2f(0.0))) * cell - o.xy) * inv.xy; var at = near;
  for (var i = 0; i < 420; i++) {
    let head = grid[u32(c.y * n.x + c.x) * 2u]; let first = head & 0xffffffu; let many = head >> 24u; let leave = min(next.x, next.y);
    for (var k = 0u; k < many; k++) {
      let id = grid[first + k]; let t = trunks[id]; if (t.state.x <= 0.0) { continue; } let q = o.xy - t.at.xy; let r = t.at.z * t.state.x * 1.17 + 0.12; let A = dot(d.xy, d.xy); let B = dot(q, d.xy); let C = dot(q, q) - r * r; let D = B * B - A * C; if (D <= 0.0) { continue; }
      let root = sqrt(D); let enter = max((-B - root) / A, 0.0); let exit = (-B + root) / A; if (exit <= 0.0 || enter >= out.t) { continue; } let h = high(t); var u = enter; if (d.z < 0.0) { u = max(u, (h - o.z) * inv.z); } if (u >= min(exit, out.t)) { continue; } if (d.z > 0.0 && o.z + d.z * u > h) { continue; }
      if (shade) { let g = o + d * u; if (d.z > 0.0) { let mid = clamp(-B / A, u, max(u, (h - o.z) * inv.z)); let e = q + d.xy * mid; if (dot(e, e) < pow(t.at.z * t.state.x * 1.01 + 0.1, 2.0)) { out.t = u; out.trunk = id; return out; } } continue; }
      // Inwards until the bark is met, or the ground.
      let floor0 = select(exit, min(exit, -o.z * inv.z), d.z < 0.0); var v = u; for (var m = 0; m < 14; m++) { let g = o + d * v; let e = g.xy - t.at.xy; let gap = length(e) - edge(t, atan2(e.x, e.y), max(g.z, 0.0)); if (gap < 0.004 * v * 0.05 + 0.004) { if (v < out.t) { out = Hit(v, id, v <= u + 1e-4 && d.z < 0.0 && g.z > h - 0.002 * h - 0.003); } break; } v += max(gap * 0.75, 0.004); if (v > floor0) { break; } }
    }
    if (out.t <= leave) { break; } if (next.x < next.y) { c.x += s.x; at = next.x; next.x += step.x; } else { c.y += s.y; at = next.y; next.y += step.y; } if (at > end || c.x < 0 || c.y < 0 || c.x >= n.x || c.y >= n.y) { break; }
  }
  return out;
}
fn tone(c: u32) -> vec3f { let v = vec3f(f32(c & 31u) / 31.0, f32((c >> 5u) & 63u) / 63.0, f32((c >> 11u) & 31u) / 31.0); return v * v; }
fn skinOf(t: Trunk) -> f32 { return min(0.032 * t.at.z * t.state.x, 0.45) + 0.07 * t.state.x; } // how thick the bark is
struct Ray { row: u32, there: bool, frac: f32 }
fn turn(a: f32) -> f32 { return fract(a / (2.0 * PI)); }
fn ray(t: Trunk, a: f32, u: f32) -> Ray { let x = turn(a) * f32(t.has.y); let i = min(u32(x), t.has.y - 1u); let w = lines[(t.has.x + i) * 3u]; let v = u * 65535.0; return Ray(t.has.x + i, v >= f32(w & 65535u) && v < f32(w >> 16u) + 0.5, fract(x)); }
// Some lines together: their colour, and how many of them are there.
fn some(t: Trunk, a: f32, u: f32, each: f32) -> vec4f {
  let level = clamp(log2(each / f32(EACH)), 0.0, 14.0); var at = t.has.z; var n = (t.has.y + EACH - 1u) / EACH; for (var l = 0u; l < u32(level) && n > 4u; l++) { at += n * BINS; n = (n + 1u) / 2u; }
  let x = turn(a) * f32(t.has.y) / (f32(EACH) * exp2(round(log2(ceil(f32(t.has.y) / f32(EACH)) / f32(n))))) - 0.5; let i = floor(x); let y = clamp(u * f32(BINS) - 0.5, 0.0, f32(BINS) - 1.001); let j = u32(y); let k = vec2f(x - i, y - f32(j)); let p = (u32(i32(i) + i32(n)) % n) * BINS + at; let q = ((u32(i32(i) + i32(n)) + 1u) % n) * BINS + at;
  let c00 = unpack4x8unorm(cells[p + j]); let c10 = unpack4x8unorm(cells[q + j]); let c01 = unpack4x8unorm(cells[p + j + 1u]); let c11 = unpack4x8unorm(cells[q + j + 1u]); let w = vec4f((1.0 - k.x) * (1.0 - k.y), k.x * (1.0 - k.y), (1.0 - k.x) * k.y, k.x * k.y); let much = vec4f(c00.a, c10.a, c01.a, c11.a) * w; let all = dot(much, vec4f(1.0));
  return vec4f((c00.rgb * c00.rgb * much.x + c10.rgb * c10.rgb * much.y + c01.rgb * c01.rgb * much.z + c11.rgb * c11.rgb * much.w) / max(all, 1e-4), all);
}
fn ringAt(t: Trunk, u: f32) -> f32 { let x = clamp(u * 256.0 - 0.5, 0.0, 254.99); let i = u32(x); let base = u32(f.tune.z) + t.has.w; let a = extractBits(cells[base + i / 4u], (i % 4u) * 8u, 8u); let j = i + 1u; let b = extractBits(cells[base + j / 4u], (j % 4u) * 8u, 8u); return mix(f32(a), f32(b), fract(x)) / 255.0; }
// A letter's distance to its edge, in its height.
fn glyph(c: u32, p: vec2f) -> f32 { let q = clamp(p, vec2f(0.0), vec2f(0.999)) * vec2f(23.0, 47.0); let i = vec2<u32>(q); let k = fract(q); let base = u32(f.tune.w) + (c - 32u) * 288u; var v: array<f32, 4>; for (var n = 0u; n < 4u; n++) { let e = (i.y + n / 2u) * 24u + i.x + n % 2u; v[n] = f32(extractBits(cells[base + e / 4u], (e % 4u) * 8u, 8u)); } return (mix(mix(v[0], v[1], k.x), mix(v[2], v[3], k.x), k.y) - 128.0) / 255.0; }
// The letters of a line along its ray, all of a trunk's from one margin, by the bark: how much ink there is, and whether it is no comment.
fn letters(t: Trunk, r: Ray, rad: f32, wide: f32, pixel: f32) -> vec2f {
  let w = lines[r.row * 3u + 1u]; let n = f32(w >> 24u); let whole = t.at.z * t.state.x * 0.945 - skinOf(t); let k = 2.0 * PI / f32(t.has.y) * 0.80; let h = min(k * whole / (1.0 + 51.0 * k), 0.0185 * whole); let x = (rad - whole + 50.5 * h) / (0.5 * h); if (x < 0.0 || x >= n) { return vec2f(0.0); }
  let y = (r.frac - 0.5) * wide / h + 0.5; if (y < 0.0 || y > 1.0) { return vec2f(0.0); } let i = u32(x); let word = text[(w & 0xffffffu) + i / 4u]; let c = extractBits(word, (i % 4u) * 8u, 8u); let l = c & 127u; if (l <= 32u || l > 126u) { return vec2f(0.0); }
  let px = h / pixel; let sharp = glyph(l, vec2f(fract(x), y)); let ink = clamp(sharp * 2.2 * px * 0.5 + 0.5, 0.0, 1.0); let soft = 0.30 * smoothstep(0.08, 0.3, y) * smoothstep(0.95, 0.75, y); return vec2f(mix(soft, ink, smoothstep(4.0, 9.0, px)), select(1.0, 0.0, c > 127u));
}
fn sunlight(p: vec3f, soft: f32) -> f32 { let d = normalize(f.sun.xyz + (vec3f(dice(), dice(), dice()) - 0.5) * soft); let s = meet(p, d, 220.0, true); return select(1.0, 0.0, s.trunk != NONE); }
const SKY = vec3f(0.19, 0.25, 0.40); const SUN = vec3f(5.6, 3.35, 1.45);
fn dusk() -> f32 { return 1.0 - 0.62 * f.mood.y * (1.0 - smoothstep(4.0, 9.0, f.mood.z)); } // while a word is looked for the evening comes, so that its places glow
fn sunlit() -> vec3f { let k = dusk(); return SUN * vec3f(k * k, k * k * k * 0.9 + 0.1 * k, k * k * k); }
struct Paint { tint: vec3f, n: vec3f, gloss: f32, own: vec3f, open: f32 }
fn topside(id: u32, t: Trunk, p: vec2f, pixel: f32, d: vec3f) -> Paint {
  let rad = length(p); let a = atan2(p.x, p.y); let R = t.at.z; let u = rad / R; let now = t.state.x; let rim = edge(t, a, t.at.w); let wide = 2.0 * PI * rad / f32(t.has.y); let each = pixel / max(wide, 1e-6); let s = t.state.z * 91.0;
  let bark = rim - rad; let skin = skinOf(t);
  if (bark < skin) { // the rim: a bright line of new wood, then the bark's edge
    let k = bark / skin; let live = mix(vec3f(0.62, 0.47, 0.22), vec3f(0.085, 0.052, 0.034), smoothstep(0.75, 0.55, k)) * (0.55 + 0.5 * noise(vec2f(a * R * 1.9, rad * 3.0)) + 0.4 * noise(vec2f(a * R * 11.0, rad * 19.0)) + 0.5 * (noise(vec2f(a * R * 57.0, rad * 83.0)) - 0.5) * (1.0 - smoothstep(0.004, 0.03, pixel))); let ash = vec3f(0.030, 0.029, 0.030); let calm = mix(live, vec3f(0.23, 0.155, 0.085), smoothstep(0.25, 1.4, pixel / skin)); return Paint(mix(calm, ash, t.state.y), normalize(vec3f(p / rad * smoothstep(0.6, 0.0, k) * 0.9, 1.0)), 0.0, vec3f(0.0), 1.0);
  }
  let uu = min(u, now - 0.0005); let ring = ringAt(t, uu); let fibre = noise(vec2f(a * max(R, 9.0) * 6.0, rad * 0.55 + s)) * 0.55 + noise(vec2f(a * max(R, 9.0) * 21.0, rad * 1.3 + s)) * 0.45; let grain = mix(fibre, 0.5, smoothstep(0.12, 0.9, pixel)); let years = noise(vec2f(rad * 5.5 + 1.2 * sin(a * 2.0 + s), s)); let fine = mix(years, 0.5, smoothstep(0.06, 0.3, pixel));
  var tint: vec3f; var plain: vec3f; var there: f32; var n = vec3f(0.0, 0.0, 1.0); var ink = vec2f(0.0); var hit = 0.0; var fall = 1.0; let sun2 = normalize(f.sun.xy); let deep = 0.10 + 0.035 * R;
  if (each < 9.0) {
    let r = ray(t, a, uu); there = select(0.0, 1.0, r.there); let c = lines[r.row * 3u + 2u]; plain = tone(c); tint = plain * (0.86 + 0.28 * f32(c >> 24u) / 255.0);
    let crisp = 1.0 - smoothstep(0.4, 2.0, each);
    let e = max(pixel * 0.9, 0.012 * R); let to = p + sun2 * e; let lit = ray(t, atan2(to.x, to.y), min(length(to) / R, now)); let off = p - sun2 * e; let dim = ray(t, atan2(off.x, off.y), min(length(off) / R, now)); if (r.there) { n = normalize(vec3f(sun2 * (select(0.0, 1.0, !lit.there) - select(0.0, 1.0, !dim.there)) * 0.8 * crisp, 1.0)); }
    else { let slope = f.sun.z / length(f.sun.xy); for (var k = 1; k <= 6; k++) { let far = deep / slope * (f32(k) - 0.5 * dice()) / 6.0; let q = p + sun2 * far; let l = length(q); if (l > rim) { fall = 0.0; break; } if (ray(t, atan2(q.x, q.y), min(l / R, now)).there && slope * far < deep) { fall = 0.0; break; } } }
    // Each line a stave of its own, once it is wide enough to be one.
    let px = wide / pixel; let seam = min(r.frac, 1.0 - r.frac) * px; tint *= mix(1.0, 0.72 + 0.28 * smoothstep(0.3, 1.6, seam), smoothstep(3.0, 9.0, px) * there); ink = letters(t, r, rad, wide, pixel); if (((found[r.row / 32u] >> (r.row % 32u)) & 1u) == 1u) { hit = there + 0.25; }
  } else { let c = some(t, a, uu, each); tint = c.rgb; plain = tint; there = c.a; fall = 0.35 + 0.65 * there; }
  let near = smoothstep(5.0, 11.0, f.mood.z); let kept = 1.0 - 0.55 * near;
  tint *= 1.0 - (0.42 * ring + 0.20 * (fine - 0.5) + 0.34 * (0.5 - grain)) * kept; tint = mix(tint, tint * vec3f(0.45, 0.33, 0.26), smoothstep(0.045, 0.0, u / max(now, 0.05)) * 0.7 * kept); // the pith
  let light = dot(plain, vec3f(0.3, 0.55, 0.15)); let dark = light < 0.13; let burnt = mix(tint * 0.10, vec3f(0.018, 0.009, 0.006), 0.6); tint = mix(tint, select(mix(burnt, tint * 0.45, ink.y * 0.0 + select(0.35, 0.0, ink.y > 0.5)), select(vec3f(0.52, 0.40, 0.28), vec3f(0.88, 0.76, 0.56), ink.y > 0.5), dark), ink.x);
  var rot = mix(vec3f(0.046, 0.030, 0.021), vec3f(0.078, 0.053, 0.032), noise(p * 1.7 + s)) * (0.6 + 0.8 * grain) * (1.0 - 0.3 * ring); rot = mix(rot, mix(rot, tint, 0.08) * 0.85 + 0.004, near); fall = mix(fall, 1.0, near * 0.8); var own = vec3f(1.0, 0.52, 0.10) * hit * 0.42 * (1.0 - ink.x) * f.mood.y; if (hit > 0.0) { tint = mix(tint, vec3f(0.012, 0.006, 0.004), ink.x * f.mood.y); }
  if (hit > 0.0) { tint = mix(tint, vec3f(0.95, 0.66, 0.20), 0.6 * (1.0 - ink.x) * f.mood.y); }
  // A file that is gone: grey, dark towards its rim, moss coming in from there.
  let dying = t.state.y * smoothstep(0.30, 1.0, u / max(now, 0.01) + 0.25 * (noise(vec2f(a * 5.0, s)) - 0.5)); let grey = dot(tint, vec3f(0.33)); tint = mix(tint, vec3f(grey) * vec3f(0.80, 0.84, 0.88) * 0.75, 0.62 * t.state.y * (1.0 - 0.6 * near)); tint = mix(tint, vec3f(0.020, 0.019, 0.020), dying * 0.85 * (1.0 - near)); let moss = t.state.y * smoothstep(0.52, 0.72, cloud(p * 0.42 + s) + 0.62 * (u / max(now, 0.01)) - 0.42) * (1.0 - 0.88 * near) * (1.0 - 0.7 * ink.x); 
  tint = mix(mix(rot, mix(vec3f(0.30, 0.235, 0.17), vec3f(0.46, 0.38, 0.28), near), ink.x * mix(0.22, 0.95, near)), tint, there); tint = mix(tint, mix(vec3f(0.045, 0.075, 0.018), vec3f(0.13, 0.17, 0.035), 0.55 * noise(p * 5.0 + s) + 0.45 * noise(vec2f(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) * 13.0)), moss * 0.9); let bump = (grain - 0.5) * 0.22 * kept; return Paint(tint, normalize(n + vec3f(bump * cos(a), -bump * sin(a), 0.0)), there * (1.0 - moss) * (1.0 - t.state.y) * (1.0 - ink.x), own, mix(0.55, 1.0, there) * mix(fall, 1.0, there));
}
fn earth(p: vec2f, pixel: f32) -> Paint {
  let c = clamp(vec2<i32>(floor((p - f.grid.xy) / f.grid.z)), vec2<i32>(0), vec2<i32>(i32(f.grid.w), i32(f.size.w)) - 1); let at = u32(c.y * i32(f.grid.w) + c.x) * 2u; let g = trunks[grid[at + 1u]]; let far = length(p - g.at.xy) - g.at.z + 7.0 * (cloud(p * 0.09) - 0.5); let fine = 1.0 - smoothstep(0.25, 1.6, pixel);
  let big = cloud(p * 0.021); let mid = cloud(p * 0.17 + 5.0); let close = 1.0 - smoothstep(0.008, 0.05, pixel); let crumbs = mix(0.5, noise(p * 31.0) * 0.5 + noise(p * 83.0 + 5.0) * 0.5, close); let blades = mix(0.5, noise(p * vec2f(2.6, 2.6)) * 0.5 + noise(p * 7.0) * 0.5, fine) + 0.7 * (crumbs - 0.5); let grass = mix(vec3f(0.028, 0.062, 0.022), vec3f(0.105, 0.145, 0.040), mid * 0.7 + big * 0.6 - 0.2) * (0.62 + 0.76 * blades); let litter = mix(vec3f(0.085, 0.045, 0.022), vec3f(0.23, 0.135, 0.062), mid) * (0.55 + 0.9 * blades); var tint = mix(litter, grass, smoothstep(-5.0, 5.0, far));
  let leaf = noise(p * 1.45 + 40.0); tint = mix(tint, mix(vec3f(0.36, 0.13, 0.025), vec3f(0.42, 0.25, 0.05), hash(floor(p * 1.45))), smoothstep(0.77, 0.83, leaf) * 0.7 * fine);
  var open = 1.0; let head = grid[at]; for (var k = 0u; k < (head >> 24u); k++) { let t = trunks[grid[(head & 0xffffffu) + k]]; if (t.state.x <= 0.0) { continue; } let q = p - t.at.xy; let gap = max(length(q) - t.at.z * t.state.x * 1.03, 0.0); let h = high(t); open *= 1.0 - 0.62 * exp(-gap / (h * 0.55)); let dust = exp(-gap / (0.10 * t.at.z + 0.7)) * (1.0 - t.state.y); let chips = smoothstep(0.50, 0.62, mix(0.56, noise(p * 3.7 + 9.0) + 0.22 * (noise(p * 17.0) - 0.5) * (1.0 - smoothstep(0.03, 0.12, pixel)) + 0.4 * (noise(p * 13.0) - 0.5) * close + 0.35 * (crumbs - 0.5), fine) + 0.32 * (dust - 0.5)); tint = mix(tint, mix(vec3f(0.42, 0.27, 0.12), vec3f(0.62, 0.46, 0.24), noise(p * 9.0)), chips * dust * 0.85); let m = exp(-gap / 1.1) * t.state.y; tint = mix(tint, vec3f(0.07, 0.10, 0.025), m * 0.7); }
  let e = 0.35; let slope = vec2f(cloud((p + vec2f(e, 0.0)) * 0.6) - cloud((p - vec2f(e, 0.0)) * 0.6), cloud((p + vec2f(0.0, e)) * 0.6) - cloud((p - vec2f(0.0, e)) * 0.6)); return Paint(tint, normalize(vec3f(-slope * 1.5 * mix(0.3, 1.0, fine), 1.0)), 0.0, vec3f(0.0), open);
}
fn sky(d: vec3f) -> vec3f { let s = max(dot(d, f.sun.xyz), 0.0); let up = max(d.z, 0.0); return mix(vec3f(0.92, 0.56, 0.30), vec3f(0.20, 0.30, 0.48), pow(up, 0.45)) * 0.75 + vec3f(1.0, 0.62, 0.28) * (0.45 * pow(s, 6.0) + 1.1 * pow(s, 60.0) + 14.0 * smoothstep(0.9993, 0.9997, s)); }
fn mist(x: vec3f, d: vec3f, t: f32, o: vec3f) -> vec3f { let thin = f.size.x * mix(0.62, 0.9, step(f.ahead.w, 1.0)); let low = exp(-max(o.z + d.z * t, 0.0) / 130.0); let k = (1.0 - exp(-pow(max(t - f.ahead.w, 0.0) / thin, 1.9) * 0.34)) * (0.35 + 0.65 * low) * f.mood.w; let s = max(dot(normalize(vec3f(d.xy, 0.0)), normalize(vec3f(f.sun.xy, 0.0))), 0.0); return mix(x, (vec3f(0.17, 0.18, 0.23) + vec3f(1.25, 0.66, 0.24) * pow(s, 4.0)) * dusk(), clamp(k, 0.0, 0.94)); }
// The standing wood round the clearing: a fir in each square of the ground out there, a cone with its boughs.
const PLOT = 74.0; const TALL = 250.0;
fn outside(p: vec2f) -> f32 { let q = p / (f.size.xy * 1.03 + 70.0); return dot(q, q) * (1.0 + 0.10 * (noise(p * 0.004) - 0.5)); }
struct Fir { t: f32, at: vec2f, h: f32, r: f32 }
fn fir(o: vec3f, d: vec3f, from0: f32, far: f32, steps: i32, shade: bool) -> Fir {
  var out = Fir(far, vec2f(0.0), 0.0, 0.0); let inv = 1.0 / select(d, vec3f(1e-6), abs(d) < vec3f(1e-6)); let a = (TALL - o.z) * inv.z; let b = -o.z * inv.z; var t = max(from0, 0.0); if (o.z > TALL) { if (d.z >= 0.0) { return out; } t = max(t, a); } let end = min(far, select(a, b, d.z < 0.0));
  // First to where the wood begins, seen from within the clearing.
  let e = f.size.xy * 0.98 + 60.0; let q0 = (o.xy + d.xy * t) / e; if (dot(q0, q0) < 1.0) { let v = d.xy / e; let A = dot(v, v); let B = dot(q0, v); let C = dot(q0, q0) - 1.0; t += (-B + sqrt(max(B * B - A * C, 0.0))) / A - PLOT * 1.5 / max(length(d.xy), 1e-3); t = max(t, 0.0); }
  let p = o + d * t; var c = floor(p.xy / PLOT); let s = select(vec2f(-1.0), vec2f(1.0), d.xy > vec2f(0.0)); let step = abs(inv.xy) * PLOT; var next = t + ((c + max(s, vec2f(0.0))) * PLOT - p.xy) * inv.xy;
  for (var i = 0; i < steps && t < end; i++) {
    let k = hash(c + 1000.0); let m = (c + 0.5 + 0.34 * (vec2f(hash(c + 300.0), hash(c + 700.0)) - 0.5)) * PLOT; if (outside(m) > 1.0) {
      let h = 130.0 + 118.0 * k; let r = 23.0 + 12.0 * hash(c + 90.0); let w = r / h; let q = o - vec3f(m, h); let A = dot(d.xy, d.xy) - w * w * d.z * d.z; let B = dot(q.xy, d.xy) - w * w * q.z * d.z; let C = dot(q.xy, q.xy) - w * w * q.z * q.z; let D = B * B - A * C;
      if (D > 0.0) { let root = sqrt(D); var x = (-B - root) / A; if (x < 0.0 || o.z + d.z * x > h) { x = (-B + root) / A; } let z = o.z + d.z * x; if (x > from0 && x < out.t && z < h && z > 0.0) { out = Fir(x, m, h, r); if (shade) { return out; } } } }
    if (out.t < min(next.x, next.y)) { break; } if (next.x < next.y) { c.x += s.x; t = next.x; next.x += step.x; } else { c.y += s.y; t = next.y; next.y += step.y; }
  }
  return out;
}
fn see(px: vec2f) -> vec4f {
  let o = f.cam.xyz; let d = way(px); var ground = 1e6; if (d.z < 0.0) { ground = -o.z / d.z; } let hit = meet(o, d, ground, false); var t = min(hit.t, ground); var x: vec3f;
  if (hit.trunk == NONE && outside(o.xy + d.xy * min(t, 9e5)) > 0.93) { let w = fir(o, d, 0.0, min(t, 9000.0), 110, false);
    if (w.h > 0.0) { let p = o + d * w.t; let e = p.xy - w.at; let a = atan2(e.x, e.y); let up = p.z / w.h; let far = smoothstep(0.6, 5.0, w.t / f.cam.w); let layer = fract(up * 13.0 + 0.10 * sin(a * 7.0 + w.h) + 0.25 * noise(vec2f(a * 9.0, up * 30.0))); let bough = mix(layer, 0.5, far); let needles = mix(noise(p.xy * 0.9 + p.z * 0.7) * 0.6 + noise(vec2f(a * 40.0, p.z * 1.4)) * 0.4, 0.5, far);
      let n = normalize(vec3f(e / max(length(e), 0.01) + (needles - 0.5) * 0.9, 0.30 + 0.8 * (0.5 - bough))); let lit = max(dot(n, f.sun.xyz), 0.0) * select(1.0, 0.0, fir(p + n * 3.0, f.sun.xyz, 3.0, 500.0, 9, true).h > 0.0); let tint = mix(vec3f(0.016, 0.030, 0.016), vec3f(0.050, 0.075, 0.026), needles) * (0.45 + 0.75 * (1.0 - bough)) * (0.6 + 0.9 * hash(w.at)); let through = pow(max(dot(d, f.sun.xyz), 0.0), 5.0) * smoothstep(0.55, 1.0, length(e) / w.r + up);
      return vec4f(mist(tint * (sunlit() * lit * 1.2 + SKY * dusk() * (0.4 + 0.9 * up)) + sunlit() * through * vec3f(0.03, 0.022, 0.004), d, w.t, o), w.t); }
    if (ground > 9e5) { return vec4f(sky(d) * dusk(), 1e5); } }
  let p = o + d * t; let pixel = t / f.cam.w / 1.0; var m: Paint; var lift = 0.0; var grazing = max(-d.z, 0.15);
  if (hit.trunk != NONE) { let k = trunks[hit.trunk]; let e = p.xy - k.at.xy; if (hit.top) { m = topside(hit.trunk, k, e, pixel / sqrt(grazing), d); lift = 0.02; }
    else { let a = atan2(e.x, e.y); let R = k.at.z * k.state.x; let h = high(k); let kind = k.state.w; let s = k.state.z * 57.0; let far = smoothstep(0.1, 0.8, pixel); let ridge = mix(abs(noise(vec2f(a * R * 1.3, p.z * 0.35 + s)) * 2.0 - 1.0), 0.45, far); let small = mix(noise(vec2f(a * R * 5.0, p.z * 1.6)), 0.5, far); var c = mix(vec3f(0.035, 0.021, 0.014), vec3f(0.16, 0.105, 0.068), ridge * 0.7 + small * 0.3);
      if (kind == 1.0) { c = mix(vec3f(0.60, 0.56, 0.50), vec3f(0.050, 0.043, 0.038), smoothstep(0.62, 0.70, mix(noise(vec2f(a * R * 0.45, p.z * 2.6 + s)), 0.45, far)) + 0.6 * smoothstep(0.35 * h, 0.0, p.z)); } if (kind == 2.0) { c = mix(vec3f(0.075, 0.030, 0.016), vec3f(0.33, 0.135, 0.055), ridge * 0.6 + small * 0.4); } if (kind == 3.0) { c = mix(vec3f(0.14, 0.135, 0.12), vec3f(0.25, 0.235, 0.21), small); }
      c = mix(c, vec3f(0.024, 0.023, 0.024), 0.75 * k.state.y); let moss = smoothstep(0.50, 0.75, noise(vec2f(a * R * 0.35 + s, p.z * 0.5)) + 0.35 * smoothstep(h * 0.5, 0.0, p.z) + 0.25 * k.state.y - 0.15 * dot(normalize(e), normalize(f.sun.xy))); c = mix(c, vec3f(0.060, 0.090, 0.022) * (0.6 + 0.8 * small), moss * 0.8);
      let bend = 0.02; let slope = (edge(k, a + bend, p.z) - edge(k, a - bend, p.z)) / (2.0 * bend * max(R, 0.1)); let nx = normalize(e / length(e) - vec2f(e.y, -e.x) / length(e) * (slope + (ridge - 0.5) * 0.9 * (1.0 - far))); m = Paint(c, normalize(vec3f(nx, 0.25 * exp(-p.z / (0.3 * h)))), 0.0, vec3f(0.0), 0.35 + 0.65 * smoothstep(0.0, h * 0.8, p.z)); } }
  else { m = earth(p.xy, pixel / sqrt(grazing)); lift = 0.02; }
  let from0 = p + m.n * 0.02 + vec3f(0.0, 0.0, lift); var sun = sunlight(from0, 0.055); if (sun > 0.0 && outside(p.xy + f.sun.xy * 620.0) > 0.9) { let s = normalize(f.sun.xyz + (vec3f(dice(), dice(), dice()) - 0.5) * 0.05); sun = select(sun, 0.0, fir(from0, s, 0.0, 700.0, 12, true).h > 0.0); } var beam = max(dot(m.n, f.sun.xyz), 0.0) * sun; if (hit.top && hit.trunk != NONE) { beam *= m.open; }
  // The sun through leaves that still hang at the clearing's edge.
  let dapple = 0.80 + 0.34 * smoothstep(0.36, 0.62, cloud(p.xy * 0.010 + vec2f(3.0, 1.0)));
  let sheen = pow(max(dot(normalize(f.sun.xyz - d), m.n), 0.0), 26.0) * m.gloss; let fresh = pow(1.0 - max(-dot(d, m.n), 0.0), 4.0) * m.gloss;
  x = m.tint * (sunlit() * beam * dapple + SKY * dusk() * (0.62 + 0.38 * m.n.z) * m.open * 1.25 + vec3f(0.16, 0.10, 0.05) * m.open) + sunlit() * sheen * beam * 0.060 + SKY * fresh * 0.25 + m.own * 1.6; x = mist(x, d, t, o); // far behind the wood the ground is the sky's colour, so no edge shows where it ends
  return vec4f(select(x, mix(x, sky(d) * dusk(), smoothstep(2.0, 9.0, t / f.size.x)), hit.trunk == NONE), t);
}
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  if (id.x >= f.page.x || id.y >= f.page.y) { return; } let i = id.y * f.page.x + id.x; let n = u32(f.tune.y); var x = vec3f(0.0); var depth = 0.0; let k = f.page.z;
  for (var s = 0u; s < n; s++) { let e = k * n + s; luck = i * 9781u + e * 6271u; let at = vec2f(id.xy) + vec2f(fract(0.5 + f32(e % 512u) * 0.7548777), fract(0.5 + f32(e % 512u) * 0.5698403)); let v = see(at); x += min(max(v.rgb, vec3f(0.0)), vec3f(12.0)); depth = v.w; }
  x /= f32(n); if (f.tune.x < 1.0) { let was = page[i]; x = mix(was.rgb, x, f.tune.x); depth = was.w; } page[i] = vec4f(x, depth);
}
)";
static const char *const SEEK = R"(
@group(0) @binding(1) var<storage, read> lines: array<u32>;
@group(0) @binding(2) var<storage, read> text: array<u32>;
@group(0) @binding(3) var<storage, read_write> found: array<atomic<u32>>;
@group(0) @binding(4) var<storage, read_write> list: array<atomic<u32>>;
fn small(c: u32) -> u32 { return select(c, c + 32u, c >= 65u && c <= 90u); }
@compute @workgroup_size(64) fn main(@builtin(workgroup_id) g: vec3<u32>, @builtin(local_invocation_id) l: vec3<u32>) {
  let row = (g.y * 4096u + g.x) * 64u + l.x; if (row >= f.page.w) { return; } let word = lines[row * 3u + 1u]; let n = word >> 24u; let at = word & 0xffffffu; let size = f.at.x; let bit = 1u << (row % 32u); var yes = false;
  if (size > 0u && n >= size) { for (var i = 0u; i + size <= n && !yes; i++) { var k = 0u; for (; k < size; k++) { let j = i + k; let c = small((text[at + j / 4u] >> ((j % 4u) * 8u)) & 127u); if (c != ((f.word[k / 16u][(k / 4u) % 4u] >> ((k % 4u) * 8u)) & 127u)) { break; } } yes = k == size; } }
  if (yes) { atomicOr(&found[row / 32u], bit); let slot = atomicAdd(&list[0], 1u); if (slot < 65535u) { atomicStore(&list[slot + 1u], row); } } else { atomicAnd(&found[row / 32u], ~bit); }
}
)";
static const char *const SPARK = R"(
struct Spark { at: vec4f }
@group(0) @binding(1) var<storage, read> sparks: array<vec4f>;
@group(0) @binding(2) var<storage, read> page: array<vec4f>;
@group(0) @binding(3) var<storage, read_write> dots: array<atomic<u32>>;
@compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x; if (i >= f.at.y) { return; } let s = sparks[i]; let w = s.xyz - f.cam.xyz; let z = dot(w, f.ahead.xyz); if (z < 0.05) { return; } let q = vec2f(f.right.w + dot(w, f.right.xyz) * f.cam.w / z, f.up.w - dot(w, f.up.xyz) * f.cam.w / z); if (q.x < 2.0 || q.y < 2.0 || q.x > f32(f.page.x) - 3.0 || q.y > f32(f.page.y) - 3.0) { return; } let mid = page[u32(q.y) * f.page.x + u32(q.x)].w; if (mid < length(w) - 0.6) { return; }
  let kind = s.w; let R = select(clamp(f.cam.w / z * 0.6, 1.7, 3.4) * f.mood.x, 0.9 * f.mood.x, kind > 1.0); let light = select(vec3f(1.0, 0.56, 0.12) * kind * 4.0, vec3f(1.0, 0.75, 0.42) * (kind - 1.0), kind > 1.0) ; let reach = i32(ceil(R + 0.5)); let c = vec2<i32>(floor(q));
  for (var y = -reach; y <= reach; y++) { for (var x = -reach; x <= reach; x++) { let g = c + vec2<i32>(x, y); if (g.x < 0 || g.y < 0 || g.x >= i32(f.page.x) || g.y >= i32(f.page.y)) { continue; } let k = clamp(R + 0.5 - length(vec2f(g) + 0.5 - q), 0.0, 1.0); if (k <= 0.01) { continue; } let j = u32(g.y * i32(f.page.x) + g.x) * 3u; let v = vec3<u32>(light * k * 1024.0); atomicAdd(&dots[j], v.x); atomicAdd(&dots[j + 1u], v.y); atomicAdd(&dots[j + 2u], v.z); } }
}
)";
static const char *const SMALL = R"(
@group(0) @binding(1) var<storage, read> page: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> dots: array<atomic<u32>>;
@group(0) @binding(3) var<storage, read_write> low: array<vec4f>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let w = (f.page.x + 7u) / 8u; if (id.x >= w || id.y >= (f.page.y + 7u) / 8u) { return; } var x = vec3f(0.0); for (var i = 0u; i < 64u; i++) { let q = min(id.xy * 8u + vec2<u32>(i % 8u, i / 8u), f.page.xy - 1u); let k = q.y * f.page.x + q.x; let v = page[k].rgb; x += v * smoothstep(1.6, 3.2, dot(v, vec3f(0.3, 0.6, 0.1))) * 0.5 + vec3f(f32(atomicLoad(&dots[k * 3u])), f32(atomicLoad(&dots[k * 3u + 1u])), f32(atomicLoad(&dots[k * 3u + 2u]))) / 1024.0; } low[id.y * w + id.x] = vec4f(x / 64.0, 1.0);
}
)";
static const char *const BLUR = R"(
@group(0) @binding(1) var<storage, read> from0: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> into: array<vec4f>;
@group(0) @binding(3) var<storage, read> way0: vec4<u32>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let size = vec2<i32>((f.page.xy + 7u) / 8u); let q = vec2<i32>(id.xy); if (q.x >= size.x || q.y >= size.y) { return; } var x = vec3f(0.0); var all = 0.0; for (var i = -14; i <= 14; i++) { let w = exp(-f32(i * i) * 0.35) + 0.12 * exp(-f32(i * i) * 0.018); let p = clamp(q + vec2<i32>(way0.xy) * i, vec2<i32>(0), size - 1); x += from0[p.y * size.x + p.x].rgb * w; all += w; } into[q.y * size.x + q.x] = vec4f(x / all, 1.0);
}
)";
// The page's own: a box, or a letter with a dark edge of its own so that it is read on anything.
static const char *const MARK = R"(
struct Mark { at: vec4f, colour: u32, letter: u32, size: f32, dark: f32 }
@group(0) @binding(1) var<storage, read> marks: array<Mark>;
@group(0) @binding(2) var<storage, read> cells: array<u32>;
@group(0) @binding(3) var<storage, read_write> ink: array<u32>;
@group(0) @binding(4) var<storage, read> which: vec4<u32>;
fn glyph(c: u32, p: vec2f) -> f32 { let q = clamp(p, vec2f(0.0), vec2f(0.999)) * vec2f(23.0, 47.0); let i = vec2<u32>(q); let k = fract(q); let base = u32(f.tune.w) + (c - 32u) * 288u; var v: array<f32, 4>; for (var n = 0u; n < 4u; n++) { let e = (i.y + n / 2u) * 24u + i.x + n % 2u; v[n] = f32(extractBits(cells[base + e / 4u], (e % 4u) * 8u, 8u)); } return (mix(mix(v[0], v[1], k.x), mix(v[2], v[3], k.x), k.y) - 128.0) / 255.0; }
@compute @workgroup_size(64) fn main(@builtin(workgroup_id) g: vec3<u32>, @builtin(local_invocation_id) l: vec3<u32>) {
  let first = which.x; let count = which.y; if (g.x >= count) { return; } let m = marks[first + g.x]; let from0 = vec2<i32>(floor(m.at.xy)); let to = vec2<i32>(ceil(m.at.xy + m.at.zw)); let wide = to.x - from0.x; let all = wide * (to.y - from0.y); let c = unpack4x8unorm(m.colour);
  for (var i = i32(l.x); i < all; i += 64) { let q = from0 + vec2<i32>(i % wide, i / wide); if (q.x < 0 || q.y < 0 || q.x >= i32(f.page.x) || q.y >= i32(f.page.y)) { continue; } let k = u32(q.y) * f.page.x + u32(q.x); let p = vec2f(q) + 0.5; var over = vec4f(c.rgb, 0.0);
    if (m.letter == 0u) { let e = min(p - m.at.xy, m.at.xy + m.at.zw - p); over.a = c.a * clamp(e.x + 0.5, 0.0, 1.0) * clamp(e.y + 0.5, 0.0, 1.0); }
    else { let s = glyph(m.letter, (p - m.at.xy) / m.at.zw) * m.size * 0.5; let body = clamp(s + 0.5, 0.0, 1.0); let halo = clamp(s / (1.0 + m.size * 0.07) + 1.0, 0.0, 1.0) * m.dark; let a = max(body, halo); over = vec4f(c.rgb * body / max(a, 0.001), a * c.a); }
    if (over.a <= 0.002) { continue; } let had = unpack4x8unorm(ink[k]); let a = over.a + had.a * (1.0 - over.a); ink[k] = pack4x8unorm(vec4f((over.rgb * over.a + had.rgb * had.a * (1.0 - over.a)) / max(a, 0.001), a)); }
}
)";
static const char *const SHOW = R"(
@group(0) @binding(1) var<storage, read> page: array<vec4f>;
@group(0) @binding(2) var<storage, read_write> dots: array<atomic<u32>>;
@group(0) @binding(3) var<storage, read> low: array<vec4f>;
@group(0) @binding(4) var<storage, read_write> ink: array<u32>;
@group(0) @binding(5) var<storage, read_write> lit: array<u32>;
@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let w = f.page.x; if (id.x >= w || id.y >= f.page.y) { return; } let i = id.y * w + id.x; let j = i * 3u; var x = page[i].rgb + vec3f(f32(atomicExchange(&dots[j], 0u)), f32(atomicExchange(&dots[j + 1u], 0u)), f32(atomicExchange(&dots[j + 2u], 0u))) / 1024.0;
  let lw = (w + 7u) / 8u; let lh = (f.page.y + 7u) / 8u; let g = clamp((vec2f(id.xy) + 0.5) / 8.0 - 0.5, vec2f(0.0), vec2f(f32(lw), f32(lh)) - 1.001); let c = vec2<u32>(g); let k = g - vec2f(c); let a = c.y * lw + c.x; x += mix(mix(low[a], low[a + 1u], k.x), mix(low[a + lw], low[a + lw + 1u], k.x), k.y).rgb * 0.8;
  let at = (vec2f(id.xy) / vec2f(f.page.xy) - 0.5) * 2.0; x *= 0.86 - 0.11 * dot(at, at); x = x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14); x = pow(clamp(x, vec3f(0.0), vec3f(1.0)), vec3f(1.0 / 2.2)); x += (hash1(i + f.page.z * 77u) - 0.5) * 0.010;
  let o = unpack4x8unorm(ink[i]); ink[i] = 0u; x = mix(x, o.rgb, o.a); lit[i] = pack4x8unorm(vec4f(clamp(x, vec3f(0.0), vec3f(1.0)), 1.0));
}
)";
} // namespace wood
