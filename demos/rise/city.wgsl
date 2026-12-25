diagnostic(off, derivative_uniformity);
// The city's picture (rise.c): boxes drawn many at a time, their windows and floors made here, by night and by day.
struct Frame {
  view: mat4x4f, mirrored: mat4x4f, sun_view: mat4x4f,
  eye: vec4f,     // and the time
  sun: vec4f,     // where the sun or the moon stands, and how strong
  light: vec4f,   // its colour, and how much night it is
  size: vec4f,    // the picture's width and height
  chosen: vec4f,  // the house looked at (its number plus one), 1 where only what it reaches is bright
  right: vec4f, up: vec4f, forward: vec4f, // the eye's; forward's w is the lens
  over: vec4f,                             // the middle of all land and half its side
  lands: array<vec4f, 2>,                  // each island's middle and half sides
}
struct House {
  at: vec4f,      // middle x, z, half width, half depth
  up: vec4f,      // foot, height, the height it had, a number of its own
  how: vec4f,     // kind (0 a source, 1 a header, 2 the program), state (0 a lot, 1 waits, 2 built now, 3 stands, 4 failed), heat, dim
}
struct Line { a: vec4f, b: vec4f, ink: vec4f } // a's w is its width, b's w how high it arches, ink's w where its bright end is
struct Spark { at: vec4f, ink: vec4f }         // at's w its size
struct Road { a: vec4f, b: vec4f }             // a: x, z from; x, z to. b: half its width, lanes, how lit, 0
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<storage, read> houses: array<House>;
@group(0) @binding(2) var<storage, read> lines: array<Line>;
@group(0) @binding(3) var<storage, read> sparks: array<Spark>;
@group(0) @binding(4) var<storage, read> roads: array<Road>;
@group(1) @binding(0) var shade: texture_depth_2d;
@group(1) @binding(1) var compares: sampler_comparison;
@group(1) @binding(2) var ground_light: texture_2d<f32>;
@group(1) @binding(3) var smooth_: sampler;
@group(2) @binding(0) var mirror: texture_2d<f32>;

fn hash(n: f32) -> f32 { return fract(sin(n * 127.1 + 11.7) * 43758.547); }
fn hash2(p: vec2f) -> f32 { let q = fract(p * vec2f(0.1031, 0.1130)); let r = q + dot(q, q.yx + 33.33); return fract((r.x + r.y) * r.x * 17.0); }
fn noise(p: vec2f) -> f32 {
  let i = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash2(i), hash2(i + vec2f(1, 0)), u.x), mix(hash2(i + vec2f(0, 1)), hash2(i + vec2f(1, 1)), u.x), u.y);
}

fn sky(d: vec3f) -> vec3f {
  let night = frame.light.w; let up = max(d.y, 0.0);
  let toward = max(dot(normalize(vec3f(d.x, 0.04, d.z)), normalize(vec3f(frame.sun.x, 0.0, frame.sun.z))), 0.0);
  let dark = mix(vec3f(0.010, 0.017, 0.036), vec3f(0.0015, 0.003, 0.010), smoothstep(0.0, 0.5, up)) + vec3f(0.034, 0.017, 0.010) * exp(-up * 14.0) * (0.35 + 0.65 * toward);
  let bright = mix(vec3f(0.20, 0.33, 0.52), vec3f(0.035, 0.11, 0.34), smoothstep(-0.02, 0.40, up)) + vec3f(0.95, 0.46, 0.16) * exp(-up * 8.0) * (0.10 + 0.9 * pow(toward, 4.0));
  let dusk = night * (1.0 - night) * 4.0;
  return mix(bright, dark, smoothstep(0.0, 0.75, night)) + (vec3f(0.62, 0.21, 0.10) * exp(-up * 7.0) * (0.16 + 0.9 * pow(toward, 2.0)) + vec3f(0.10, 0.045, 0.12) * exp(-up * 2.2)) * dusk;
}
// The sky with its clouds, lit from the sun's side.
fn clouded(d: vec3f) -> vec3f {
  let clear = sky(d); let day = 1.0 - smoothstep(0.35, 0.9, frame.light.w);
  if (d.y < 0.015 || day <= 0.0) { return clear; }
  let p = d.xz / (d.y + 0.16) * 1.15 + vec2f(frame.eye.w * 0.004, 3.7); let to_sun = normalize(frame.sun.xz) * 0.22;
  let shape = noise(p * vec2f(0.9, 1.5)) * 0.50 + noise(p * vec2f(2.3, 3.4) + 5.0) * 0.27 + noise(p * 6.1 + 11.0) * 0.15 + noise(p * 13.7) * 0.08;
  let shape2 = noise((p + to_sun) * vec2f(0.9, 1.5)) * 0.50 + noise((p + to_sun) * vec2f(2.3, 3.4) + 5.0) * 0.27 + 0.115;
  let there = smoothstep(0.50, 0.74, shape) * smoothstep(0.015, 0.14, d.y) * day;
  let lit = clamp(0.55 + (shape - shape2) * 3.2, 0.0, 1.0); let toward = pow(max(dot(d, frame.sun.xyz), 0.0), 6.0);
  let ink = mix(vec3f(0.22, 0.27, 0.40), frame.light.xyz * vec3f(1.05, 1.0, 1.05), lit) + frame.light.xyz * toward * 0.7;
  return mix(clear, ink, there * 0.88);
}
fn disc(d: vec3f) -> vec3f {
  let near = dot(d, frame.sun.xyz);
  let night = frame.light.w;
  var c = frame.light.xyz * (smoothstep(0.99975, 0.99990, near) * mix(14.0, 3.0, night) + pow(max(near, 0.0), 700.0) * 0.5);
  if (night > 0.3 && d.y > 0.02) {
    let p = d.xz / (d.y + 0.35) * 190.0; let cell = floor(p); let h = hash2(cell);
    c += vec3f(0.8, 0.9, 1.0) * step(0.985, h) * exp(-dot(fract(p) - 0.5, fract(p) - 0.5) * 26.0) * (night - 0.3) * 1.1 * fract(h * 913.0);
  }
  return c;
}
fn on_map(p: vec2f) -> vec2f { return clamp((p - frame.over.xy) / (frame.over.z * 2.4) + 0.5, vec2f(0.0), vec2f(1.0)); }
// The air between: thick at the water, lit by the sky at its rim and by the city from below.
fn air(c: vec3f, p: vec3f) -> vec3f {
  let away = p - frame.eye.xyz; let far = length(away); let d = away / max(far, 0.001);
  let low = exp(-max(p.y, 0.0) * 0.012);
  let much = 1.0 - exp(-far * mix(0.00005, 0.00012, frame.light.w) * (0.25 + low));
  let g = textureSampleLevel(ground_light, smooth_, on_map(p.xz), 0.0).rgb;
  return mix(c, sky(vec3f(d.x, max(d.y, 0.0), d.z)), much) + g * low * (1.0 - exp(-far * 0.0009)) * 0.22 * frame.light.w;
}
fn sunlit(p: vec3f, n: vec3f) -> f32 {
  let q = frame.sun_view * vec4f(p + n * 0.9, 1.0);
  let uv = q.xy * vec2f(0.5, -0.5) + 0.5;
  if (any(uv < vec2f(0.001)) || any(uv > vec2f(0.999))) { return 1.0; }
  var sum = 0.0; let step_ = 1.0 / 2048.0;
  for (var i = 0; i < 4; i++) {
    let o = vec2f(f32(i & 1) - 0.5, f32(i >> 1u) - 0.5) * step_ * 1.3;
    sum += textureSampleCompareLevel(shade, compares, uv + o, q.z - 0.0005);
  }
  return sum * 0.25;
}
fn glow_at(p: vec2f) -> vec4f { return textureSampleLevel(ground_light, smooth_, on_map(p), 0.0); }

// ---- houses: a lot, a foot, a shaft, a crown and a mast, each a box ----
struct Wall {
  @builtin(position) place: vec4f,
  @location(0) p: vec3f, @location(1) @interpolate(flat) n: vec3f, @location(2) @interpolate(flat) house: u32,
  @location(3) on: vec2f, @location(4) @interpolate(flat) part: u32, @location(5) @interpolate(flat) span: vec2f,
}
const PARTS = 6u;
fn corner(i: u32) -> vec2f { return vec2f(f32(((0x34u >> i) & 1u)), f32(((0x1Au >> i) & 1u))); }
struct Solid { low: vec3f, high: vec3f }
fn part_of(h: House, part: u32) -> Solid {
  let half = h.at.zw; let tall = h.up.y; let s = h.up.w; let y = h.up.x;
  var a = vec2f(1.0); var from_ = 0.0; var to = 0.0; var shift = vec2f(0.0);
  let slim = h.how.x == 1.0 || h.how.x == 2.0;
  switch part {
    case 0u: { a = vec2f(1.0); from_ = -1.2; to = 0.35; }                                   // the lot, its pavement
    case 1u: { a = vec2f(0.86); from_ = 0.35; to = min(tall, 4.0 + 5.0 * hash(s)); }        // the foot
    case 2u: { a = select(vec2f(0.60 + 0.20 * hash(s + 1.0), 0.60 + 0.20 * hash(s + 2.0)), vec2f(0.62), slim); shift = (vec2f(hash(s + 3.0), hash(s + 4.0)) - 0.5) * 0.12 * select(1.0, 0.0, slim); from_ = 0.35; to = tall * select(0.80, 0.72, slim); }
    case 3u: { a = select(vec2f(0.46, 0.44), vec2f(0.46), slim); from_ = tall * 0.6; to = tall * select(0.95, 0.90, slim); }
    case 4u: { a = select(vec2f(0.20, 0.26), vec2f(0.28), slim); from_ = tall * 0.8; to = tall; }
    default: { a = vec2f(0.0); from_ = tall; to = tall + select(0.0, 6.0 + tall * 0.16, tall > 34.0); }
  }
  var wide = half * a;
  if (part == 5u) { wide = vec2f(0.35 + tall * 0.003); }
  if (part > 0u && (tall < 0.5 || (part > 2u && tall < 16.0) || h.how.x > 2.5)) { return Solid(vec3f(0.0), vec3f(0.0)); }
  let m = h.at.xy + shift * half;
  return Solid(vec3f(m.x - wide.x, y + from_, m.y - wide.y), vec3f(m.x + wide.x, y + max(to, from_), m.y + wide.y));
}
fn wall(vertex: u32, instance: u32, view: mat4x4f) -> Wall {
  let part = vertex / 36u; let face = (vertex % 36u) / 6u; let c = corner(vertex % 6u);
  let h = houses[instance]; let b = part_of(h, part); let size = b.high - b.low;
  var q = vec3f(0.0); var n = vec3f(0.0); var span = vec2f(0.0);
  switch face {
    case 0u: { q = vec3f(c.x, 1.0, 1.0 - c.y); n = vec3f(0, 1, 0); span = size.xz; }
    case 1u: { q = vec3f(1.0 - c.x, 0.0, 1.0 - c.y); n = vec3f(0, -1, 0); span = size.xz; }
    case 2u: { q = vec3f(1.0, c.y, 1.0 - c.x); n = vec3f(1, 0, 0); span = size.zy; }
    case 3u: { q = vec3f(0.0, c.y, c.x); n = vec3f(-1, 0, 0); span = size.zy; }
    case 4u: { q = vec3f(c.x, c.y, 1.0); n = vec3f(0, 0, 1); span = size.xy; }
    default: { q = vec3f(1.0 - c.x, c.y, 0.0); n = vec3f(0, 0, -1); span = size.xy; }
  }
  var o: Wall;
  o.p = b.low + size * q; o.n = n; o.house = instance; o.part = part; o.on = c * span; o.span = span;
  o.place = view * vec4f(o.p, 1.0);
  return o;
}
@vertex fn wall_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Wall { return wall(v, i, frame.view); }
@vertex fn wall_mirrored(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Wall { return wall(v, i, frame.mirrored); }
@vertex fn wall_shades(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return wall(v, i, frame.sun_view).place; }

const clays = array<vec3f, 8>(vec3f(0.44, 0.17, 0.10), vec3f(0.42, 0.33, 0.21), vec3f(0.17, 0.23, 0.32), vec3f(0.50, 0.31, 0.12), vec3f(0.40, 0.37, 0.33), vec3f(0.24, 0.13, 0.10), vec3f(0.22, 0.31, 0.25), vec3f(0.52, 0.28, 0.22));
// The build is done: light runs from the plaza outwards, once.
fn done_wave(p: vec2f) -> f32 {
  let t = frame.over.w; if (t > 9.0) { return 0.0; }
  let ring = length(p) - t * frame.size.z * 0.16; let wide = frame.size.z * 0.035;
  return exp(-ring * ring / (wide * wide)) + 0.22 * step(ring, 0.0) * exp(ring / (frame.size.z * 0.12));
}
fn wall_light(w: Wall, seen: bool) -> vec3f {
  let h = houses[w.house]; let kind = h.how.x; let state = h.how.y; let heat = h.how.z; let dim = h.how.w; let s = h.up.w;
  let night = frame.light.w; let roof = w.n.y > 0.5; let time = frame.eye.w;
  let d = normalize(w.p - frame.eye.xyz);
  let high = w.p.y - h.up.x;
  // What it is built of.
  let grain = hash(s + 7.0);
  // Each district has three of these eight, and the highest houses are of glass.
  let clay = u32(h.up.z * 8.0) + u32(grain * 2.999) * 3u;
  var stone = clays[clay % 8u] * (0.80 + 0.42 * hash(s + 8.0));
  let glassy = select(0.0, smoothstep(0.42, 0.60, h.up.y / max(frame.chosen.y, 40.0)) * step(0.25, hash(s + 12.0)), kind == 0.0);
  stone = mix(stone, vec3f(0.055, 0.085, 0.11) + 0.05 * hash(s + 13.0), glassy);
  var glass = mix(0.35 + 0.35 * step(0.6, hash(s + 9.0)), 0.95, glassy);
  var lamp = mix(vec3f(1.0, 0.62, 0.26), vec3f(1.0, 0.80, 0.52), hash(s + 10.0));
  if (kind == 1.0) { stone = vec3f(0.10, 0.17, 0.20); glass = 0.82; lamp = vec3f(0.38, 0.80, 1.0); }
  if (kind == 2.0) { stone = vec3f(0.42, 0.31, 0.12); glass = 0.7; lamp = vec3f(1.0, 0.74, 0.24); }
  var own = stone; var shines = vec3f(0.0); var smooth_part = 0.0;
  if (w.part == 0u) {
    // The lot: pavement, its edge lit while nothing stands on it.
    own = vec3f(0.115, 0.12, 0.13) * (0.8 + 0.4 * noise(w.p.xz * 0.7));
    let edge = min(min(w.on.x, w.span.x - w.on.x), min(w.on.y, w.span.y - w.on.y));
    let wide = max(fwidth(edge) * 0.8, 0.22);
    if (roof && h.up.y < 0.5) {
      let ink = select(vec3f(0.10, 0.28, 0.40), vec3f(1.0, 0.68, 0.20) * 0.55, state == 1.0);
      shines += ink * (1.0 - smoothstep(wide, wide * 2.0, edge)) * (0.08 + 0.92 * night) * 0.55 * min(1.0, 0.45 / wide);
      own = own * 0.55;
    }
    if (roof && state == 5.0) { // Files no compiler took: gardens, trees in rows and lamps between them.
      let p = w.p.xz / 5.2; let cell = floor(p); let q = fract(p) - 0.5 + (vec2f(hash2(cell), hash2(cell + 7.0)) - 0.5) * 0.45;
      let there = step(0.38, hash2(cell + 3.0)) * step(3.0, edge); let crown = 1.0 - smoothstep(0.30, 0.42, length(q)); let sun_side = 0.55 + 0.9 * clamp(dot(q, frame.sun.xz) * 2.2 + 0.4, 0.0, 1.0);
      let grass = vec3f(0.050, 0.085, 0.030) * (0.7 + 0.6 * noise(w.p.xz * 0.5)); let path = step(edge, 2.6) * step(1.2, edge);
      own = mix(mix(grass, vec3f(0.20, 0.17, 0.12), path), vec3f(0.028, 0.075, 0.024) * sun_side * (0.7 + 0.7 * noise(w.p.xz * 2.7)), crown * there);
      own *= 1.0 - 0.5 * there * (1.0 - smoothstep(0.40, 0.62, length(q + frame.sun.xz * 0.22))) * (1.0 - crown);
      let lamp_ = fract(w.p.xz / 13.0) - 0.5; shines = vec3f(1.0, 0.72, 0.38) * exp(-dot(lamp_, lamp_) * 260.0) * 1.6 * night * step(1.0, edge) + vec3f(1.0, 0.7, 0.35) * own * exp(-dot(lamp_, lamp_) * 26.0) * 5.0 * night;
    }
  } else if (!roof && w.part < 5u) {
    // Floors and windows. Far away several are drawn as one, so that they never flicker.
    let floor_high = select(1.9, 1.5, kind == 1.0); let bay = select(1.5, 1.05, kind == 1.0);
    let f = max(fwidth(w.on.x) / bay, fwidth(w.p.y) / floor_high);
    let lod = max(log2(max(f, 1e-4) * 2.6), 0.0); let coarse = exp2(floor(lod));
    let g = vec2f(w.on.x / bay, high / floor_high) / coarse; let cell = floor(g); let q = fract(g);
    let side = abs(w.n.x) * 3.0 + w.n.z + 5.0;
    let r = hash2(cell + vec2f(s * 37.0 + side * 17.0, s * 11.0 + coarse * 5.0));
    let frame_ = vec2f(mix(0.20, 0.10, glass), mix(0.26, 0.09, glass));
    let blur = clamp(vec2f(f / coarse), vec2f(0.02), vec2f(0.5));
    let in2 = smoothstep(frame_ - blur, frame_ + blur, q) * smoothstep(frame_ - blur, frame_ + blur, 1.0 - q);
    let pane = in2.x * in2.y;
    let lit_share = select(0.30, 0.42, kind == 1.0) + 0.25 * h.how.z;
    let lit = smoothstep(1.0 - lit_share - 0.02, 1.0 - lit_share + 0.02, r) * (0.35 + 0.9 * hash(r * 91.0));
    own = mix(stone * (0.85 + 0.15 * step(0.5, fract(high / floor_high))), vec3f(0.035, 0.045, 0.055), pane);
    smooth_part = pane * glass;
    let on = select(0.0, 1.0, state >= 3.0 || kind == 1.0) * (0.10 + 0.90 * night);
    shines += lamp * pane * lit * on * 1.25;
    // Shops along the street.
    if (w.part == 1u && high < 3.0) { shines += mix(lamp, vec3f(1.0, 0.35, 0.30), step(0.8, hash(floor(w.on.x / 5.0) + s))) * smoothstep(0.7, 1.0, high) * (1.0 - smoothstep(2.0, 2.6, high)) * on * 1.5; }
    if (kind != 0.0) { // Its corners are drawn in light.
      let rim = min(w.on.x, w.span.x - w.on.x); let thick = max(fwidth(w.on.x), 0.16);
      shines += lamp * (1.0 - smoothstep(thick, thick * 2.0, rim)) * min(1.0, 0.3 / thick) * (0.12 + 0.55 * night + heat * 1.6);
    }
  } else if (roof && w.part < 5u) {
    let cover = hash(s + 14.0);
    let deck = mix(mix(vec3f(0.13, 0.135, 0.14), vec3f(0.27, 0.11, 0.07), step(0.55, cover)), mix(vec3f(0.10, 0.22, 0.18), vec3f(0.06, 0.12, 0.03), step(0.88, cover)), step(0.76, cover));
    own = select(deck, vec3f(0.13, 0.15, 0.16), kind != 0.0) * (0.7 + 0.5 * noise(w.p.xz * 1.3 + s));
    let edge = min(min(w.on.x, w.span.x - w.on.x), min(w.on.y, w.span.y - w.on.y));
    own = mix(stone * 1.1, own, smoothstep(0.3, 0.45, edge));
    let box = step(0.45, hash2(floor(w.on / 2.6) + s * 13.0)) * step(0.8, edge);
    own = mix(own, vec3f(0.24, 0.25, 0.26), box * 0.5);
    if (kind != 0.0 && w.part == 4u) { shines += lamp * (0.25 + 0.5 * night + 1.6 * heat); }
  } else if (w.part == 5u) {
    own = vec3f(0.2);
    shines += vec3f(1.0, 0.06, 0.03) * step(0.96, w.on.y / max(w.span.y, 0.1)) * (2.0 + 4.0 * step(0.5, fract(time * 0.5 + s))) * night;
  }
  let top = h.up.x + h.up.y;
  if (state == 2.0 && w.part > 0u) {
    // Built now: raw below, and its last floors a frame in the workers' lamps.
    let below = top - w.p.y;
    let grid_ = max(smoothstep(0.86, 0.95, fract(w.on.x / 3.0)), smoothstep(0.80, 0.92, fract(high / 1.9)));
    own = mix(vec3f(0.10, 0.095, 0.09), vec3f(0.30, 0.25, 0.18), grid_);
    shines = shines * 0.15 + vec3f(1.0, 0.66, 0.26) * (exp(-below * 0.09) * (0.22 + 1.6 * grid_) + 0.10 * grid_) * (0.8 + 0.2 * sin(time * 9.0 + s * 40.0));
  }
  if (state == 1.0 && h.up.y > 0.5 && w.part > 0u) { shines = shines * 0.12 + vec3f(0.5, 0.26, 0.05) * 0.10; }
  if (state == 4.0 && w.part > 0u) {
    let flick = 0.7 + 0.3 * sin(time * 13.0 + w.p.y * 0.7) * sin(time * 7.3 + w.p.x);
    own = own * 0.3; shines = vec3f(1.0, 0.16, 0.03) * flick * (0.25 + 1.6 * noise(vec2f(w.on.x * 0.5, high * 0.35 - time * 3.0)));
  }
  // The light on it: the sky's, the sun's or the moon's, the streets'.
  let facing = max(dot(w.n, frame.sun.xyz), 0.0);
  var direct = facing * frame.sun.w;
  if (seen && facing > 0.0 && w.part < 5u) { direct *= sunlit(w.p, w.n); }
  let around = glow_at(w.p.xz + w.n.xz * 6.0);
  let shut = 1.0 - clamp(around.a, 0.0, 1.0) * 0.72 * exp(-max(high, 0.0) * 0.045);
  let ambient = sky(normalize(w.n + vec3f(0.0, 0.35, 0.0))) * (0.55 + 0.45 * w.n.y) * shut * mix(0.9, 1.5, night);
  var c = own * (ambient * mix(vec3f(0.86, 0.66, 0.50), vec3f(1.0), night) + frame.light.xyz * direct + around.rgb * exp(-max(high, 0.0) * 0.055) * select(2.6, 1.2, roof));
  // Panes mirror the sky.
  let r = reflect(d, w.n); let edge_on = 0.04 + 0.96 * pow(1.0 - max(dot(-d, w.n), 0.0), 5.0);
  let mirrors = 0.10 + 0.34 * max(glassy, select(0.0, 0.6, kind == 1.0)) * (1.0 - night);
  c += (clouded(normalize(vec3f(r.x, abs(r.y) + 0.02, r.z))) + frame.light.xyz * pow(max(dot(r, frame.sun.xyz), 0.0), 60.0) * 5.0 * frame.sun.w) * smooth_part * (mirrors + edge_on) * shut;
  c += shines;
  if (w.part > 0u) {
    let wave = done_wave(w.p.xz);
    c += vec3f(1.0, 0.66, 0.22) * wave * (0.25 + 1.3 * smooth_part) * 0.8;
    if (kind == 2.0 && frame.over.w < 9.0) { c += lamp * (0.35 + 1.5 * smooth_part) * exp(-frame.over.w * 0.35) * smoothstep(-0.2, 0.0, frame.over.w - high / max(h.up.y, 1.0) * 1.2); }
  }
  if (u32(frame.chosen.x) == w.house + 1u && w.part > 0u) {
    let rim = min(min(w.on.x, w.span.x - w.on.x), min(w.on.y, w.span.y - w.on.y)); let thick = max(fwidth(w.on.x + w.on.y), 0.25);
    c += vec3f(1.0, 0.72, 0.22) * (0.10 + 1.6 * (1.0 - smoothstep(thick, thick * 2.0, rim)));
  }
  return c * dim;
}
@fragment fn wall_lit(w: Wall) -> @location(0) vec4f { return vec4f(air(wall_light(w, true), w.p), 1.0); }
@fragment fn wall_lit_mirrored(w: Wall) -> @location(0) vec4f { if (w.p.y < 0.0) { discard; } return vec4f(wall_light(w, false), 1.0); }

// ---- the ground: the island with its quay, the streets, the water ----
struct Flat { @builtin(position) place: vec4f, @location(0) p: vec3f, @location(1) on: vec2f, @location(2) @interpolate(flat) i: u32 }
@vertex fn ground_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Flat {
  // The land's top and its four walls down to the water.
  let c = corner(v % 6u); let face = v / 6u; let land = frame.lands[i]; let s = 1.0;
  var p = vec3f((c.x * 2.0 - 1.0) * s, 0.0, (1.0 - c.y * 2.0) * s);
  switch face {
    case 1u: { p = vec3f(s, -7.0 * (1.0 - c.y), (1.0 - c.x * 2.0) * s); }
    case 2u: { p = vec3f(-s, -7.0 * (1.0 - c.y), (c.x * 2.0 - 1.0) * s); }
    case 3u: { p = vec3f((c.x * 2.0 - 1.0) * s, -7.0 * (1.0 - c.y), s); }
    case 4u: { p = vec3f((1.0 - c.x * 2.0) * s, -7.0 * (1.0 - c.y), -s); }
    default: {}
  }
  p = vec3f(land.x + p.x * land.z, p.y, land.y + p.z * land.w);
  var o: Flat; o.p = p; o.i = face; o.on = c; o.place = frame.view * vec4f(p, 1.0); return o;
}
@fragment fn ground_lit(f: Flat) -> @location(0) vec4f {
  let around = glow_at(f.p.xz); let night = frame.light.w;
  if (f.i > 0u) {
    let block = step(0.06, fract(f.p.y * 0.5)) * 0.4 + 0.6;
    return vec4f(air(vec3f(0.16, 0.15, 0.14) * block * (sky(vec3f(0, 0.4, 0)) + around.rgb * 1.5), f.p), 1.0);
  }
  let own = vec3f(0.060, 0.062, 0.068) * (0.8 + 0.4 * noise(f.p.xz * 0.35));
  let shut = 1.0 - clamp(around.a, 0.0, 1.0) * 0.6;
  let lit = own * (sky(vec3f(0, 1, 0)) * shut * mix(0.9, 1.6, night) + frame.light.xyz * frame.sun.w * frame.sun.y * sunlit(f.p, vec3f(0, 1, 0)) + around.rgb * 4.2);
  return vec4f(air(lit, f.p), 1.0);
}
@vertex fn road_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Flat {
  let r = roads[i]; let c = corner(v); let way = r.a.zw - r.a.xy; let long = length(way); let along = way / max(long, 0.001);
  let p = r.a.xy + along * long * c.x + vec2f(-along.y, along.x) * (c.y * 2.0 - 1.0) * r.b.x;
  var o: Flat; o.p = vec3f(p.x, 0.10 + r.b.w, p.y); o.on = vec2f(c.x * long, (c.y * 2.0 - 1.0) * r.b.x); o.i = i; o.place = frame.view * vec4f(o.p, 1.0); return o;
}
@fragment fn road_lit(f: Flat) -> @location(0) vec4f {
  let r = roads[f.i]; let half = r.b.x; let across = f.on.y; let night = frame.light.w; let long = length(r.a.zw - r.a.xy);
  let px = max(fwidth(across), 0.02);
  var own = vec3f(0.050, 0.052, 0.058) * (0.85 + 0.3 * noise(f.p.xz * 0.9));
  let lanes = max(r.b.y, 1.0); let lane = half * 2.0 / lanes;
  let to_line = abs(fract((across + half) / lane + 0.5) - 0.5) * lane;
  let middle = abs(across);
  let dash = step(0.5, fract(f.on.x / 9.0));
  let paint = (1.0 - smoothstep(0.16, 0.16 + px, to_line)) * dash * step(1.5, half - middle) + (1.0 - smoothstep(0.2, 0.2 + px, abs(middle - 0.4))) * step(3.5, lanes);
  let cross_ = step(min(f.on.x, long - f.on.x), 5.0) * step(1.2, min(f.on.x, long - f.on.x)) * step(0.5, fract(across / 1.8));
  own = mix(own, vec3f(0.42, 0.41, 0.36), clamp(max(paint, cross_ * step(2.5, lanes)), 0.0, 1.0) * min(1.0, 0.35 / px));
  // A lamp every so often at both sides, and its pool of light.
  let lamp_at = vec2f((fract(f.on.x / 22.0) - 0.5) * 22.0, half - middle);
  let pool = exp(-dot(lamp_at, lamp_at) * 0.018);
  let around = glow_at(f.p.xz);
  let lit = own * (sky(vec3f(0, 1, 0)) * mix(0.8, 1.5, night) + frame.light.xyz * frame.sun.w * frame.sun.y * sunlit(f.p, vec3f(0, 1, 0)) + around.rgb * 4.2 + vec3f(1.0, 0.62, 0.28) * pool * night * 3.4 * r.b.z);
  // The cars: a lane each way, white toward one, red from one.
  var cars = vec3f(0.0);
  if (r.b.z > 0.2) {
    let way = select(-1.0, 1.0, across > 0.0); let row = floor(middle / lane);
    let q = f.on.x * way - frame.eye.w * (13.0 + 5.0 * hash(row + f32(f.i))) + hash(f32(f.i) * 3.0 + row + way) * 300.0;
    let slot = floor(q / 17.0); let u = fract(q / 17.0) * 17.0; let there = step(1.0 - 0.55 * frame.chosen.z, hash2(vec2f(slot, f32(f.i) * 7.0 + row + way)));
    let v = middle - (row + 0.5) * lane; let soft = max(px, 0.25);
    let near = exp(-v * v / (0.5 + soft * soft));
    let facing = dot(normalize(vec3f(f.p.x - frame.eye.x, 0.0, f.p.z - frame.eye.z)).xz, normalize(r.a.zw - r.a.xy)) * way;
    cars = there * near * mix(vec3f(1.0, 0.92, 0.75) * 2.0, vec3f(1.0, 0.05, 0.02) * 1.4, step(0.0, facing)) * exp(-(u - 4.0) * (u - 4.0) * 0.5) + there * near * vec3f(0.9, 0.85, 0.7) * 0.10 * smoothstep(3.0, 5.0, u) * exp(-max(u - 5.0, 0.0) * 0.35);
  }
  return vec4f(air(lit + vec3f(1.0, 0.66, 0.22) * done_wave(f.p.xz) * 0.55 + cars * (0.10 + 0.9 * night), f.p), 1.0);
}
@vertex fn water_seen(@builtin(vertex_index) v: u32) -> Flat {
  let c = corner(v) * 2.0 - 1.0; var o: Flat;
  o.p = vec3f(frame.eye.x + c.x * 9000.0, -7.0, frame.eye.z - c.y * 9000.0); o.i = 0u; o.on = c; o.place = frame.view * vec4f(o.p, 1.0); return o;
}
@fragment fn water_lit(f: Flat) -> @location(0) vec4f {
  let away = f.p - frame.eye.xyz; let far = length(away); let d = away / far; let time = frame.eye.w;
  let calm = 1.0 / (1.0 + far * 0.0016);
  let p = f.p.xz;
  let a = noise(p * 0.06 + time * 0.22) + noise(p * 0.021 - time * 0.09) * 1.6 + noise(vec2f(p.x * 0.17, p.y * 0.17) + time * 0.5) * 0.45;
  let bx = noise((p + vec2f(1.5, 0)) * 0.06 + time * 0.22) + noise((p + vec2f(1.5, 0)) * 0.021 - time * 0.09) * 1.6 + noise(vec2f(p.x + 1.5, p.y) * 0.17 + time * 0.5) * 0.45;
  let bz = noise((p + vec2f(0, 1.5)) * 0.06 + time * 0.22) + noise((p + vec2f(0, 1.5)) * 0.021 - time * 0.09) * 1.6 + noise(vec2f(p.x, p.y + 1.5) * 0.17 + time * 0.5) * 0.45;
  let slope = vec2f(a - bx, a - bz) * 0.26 * calm;
  let n = normalize(vec3f(slope.x, 1.0, slope.y));
  let r = reflect(d, n);
  let uv = f.place.xy / frame.size.xy + vec2f(dot(slope, frame.right.xz), abs(dot(slope, frame.forward.xz)) + 0.0) * vec2f(0.25, 0.55);
  let m = textureSampleLevel(mirror, smooth_, clamp(uv, vec2f(0.001), vec2f(0.999)), 0.0);
  let above = clouded(normalize(vec3f(r.x, abs(r.y), r.z))) + frame.light.xyz * pow(max(dot(vec3f(r.x, abs(r.y), r.z), frame.sun.xyz), 0.0), 220.0) * 3.0 * frame.sun.w;
  let much = 0.05 + 0.95 * pow(1.0 - max(dot(-d, n), 0.0), 5.0);
  let deep = mix(vec3f(0.020, 0.055, 0.070), vec3f(0.002, 0.006, 0.011), frame.light.w);
  let g = glow_at(p * 0.97).rgb;
  let c = deep * (1.0 - much) + mix(above, m.rgb, m.a) * max(much, 0.22 * m.a) + g * 0.03;
  let haze = 1.0 - exp(-far * 0.00030);
  return vec4f(mix(c, sky(vec3f(d.x, 0.0, d.z)), haze), 1.0);
}
@vertex fn sky_seen(@builtin(vertex_index) v: u32) -> Flat {
  let c = corner(v) * 2.0 - 1.0; var o: Flat; o.place = vec4f(c, 0.0, 1.0); o.on = c; o.i = 0u;
  o.p = frame.forward.xyz * frame.forward.w + frame.right.xyz * c.x * frame.size.x / frame.size.y + frame.up.xyz * c.y; return o;
}
@fragment fn sky_lit(f: Flat) -> @location(0) vec4f { let d = normalize(f.p); return vec4f(clouded(d) + disc(d), 1.0); }

// ---- light in the air: what is read flies in arches, cranes are thin lines, fire and smoke are points ----
struct Glow { @builtin(position) place: vec4f, @location(0) on: vec2f, @location(1) ink: vec4f, @location(2) more: vec2f }
@vertex fn line_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Glow {
  let l = lines[i]; let piece = v / 6u; let c = corner(v % 6u);
  let t0 = f32(piece) / 16.0; let t1 = f32(piece + 1u) / 16.0;
  let p0 = mix(l.a.xyz, l.b.xyz, t0) + vec3f(0.0, 4.0 * t0 * (1.0 - t0) * l.b.w, 0.0);
  let p1 = mix(l.a.xyz, l.b.xyz, t1) + vec3f(0.0, 4.0 * t1 * (1.0 - t1) * l.b.w, 0.0);
  let s0 = frame.view * vec4f(p0, 1.0); let s1 = frame.view * vec4f(p1, 1.0);
  var o: Glow;
  if (s0.w < 1.0 || s1.w < 1.0) { o.place = vec4f(0.0, 0.0, -1.0, 1.0); return o; }
  let shape = vec2f(frame.size.x / frame.size.y, 1.0);
  let way = normalize((s1.xy / s1.w - s0.xy / s0.w) * shape + vec2f(1e-6, 0.0)); let across = vec2f(-way.y, way.x) / shape;
  let s = select(s0, s1, c.x > 0.5);
  let true_wide = l.a.w * frame.forward.w / s.w; let wide = max(true_wide, 1.5 / frame.size.y);
  o.place = vec4f(s.xy + across * (c.y * 2.0 - 1.0) * wide * 2.0 * s.w, s.zw);
  let t = select(t0, t1, c.x > 0.5);
  var much = min(1.0, true_wide / wide + 0.25);
  if (l.ink.w >= 0.0) { much *= exp(-abs(t - l.ink.w) * select(5.0, 26.0, t > l.ink.w)) + 0.05; }
  much *= smoothstep(l.a.w * 30.0, l.a.w * 130.0, s.w); // One that passes by the eye would fill the picture.
  o.on = vec2f(t, c.y * 2.0 - 1.0); o.ink = vec4f(l.ink.rgb * much, 0.0); o.more = vec2f(0.0); return o;
}
@fragment fn line_lit(g: Glow) -> @location(0) vec4f { return vec4f(g.ink.rgb * exp(-g.on.y * g.on.y * 5.0), 0.0); }
@vertex fn spark_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Glow {
  let s = sparks[i]; let c = corner(v) * 2.0 - 1.0;
  let tongue = select(0.0, 1.0, s.at.w > 1.5 && s.ink.w == 0.0);
  var o: Glow; o.place = frame.view * vec4f(s.at.xyz + (frame.right.xyz * c.x + frame.up.xyz * (c.y * (1.0 + tongue) + tongue * 0.7)) * s.at.w, 1.0);
  o.on = c; o.ink = s.ink; o.more = vec2f(f32(i), tongue); return o;
}
@fragment fn spark_lit(g: Glow) -> @location(0) vec4f {
  let far = dot(g.on, g.on); if (far > 1.0) { discard; }
  let soft = (1.0 - far) * (1.0 - far);
  if (g.ink.w > 0.0) { // Smoke: it hides what is behind.
    let much = soft * g.ink.w * (0.4 + 0.9 * noise(g.on * 2.0 + g.more.x));
    return vec4f(g.ink.rgb * much, much);
  }
  if (g.more.y > 0.5) { // A tongue of fire: thin above, torn by the air that rises.
    let up = g.on.y * 0.5 + 0.5; let time = frame.eye.w; let seed = g.more.x * 1.37;
    let torn = noise(vec2f(g.on.x * 2.2 + seed, g.on.y * 1.8 - time * 3.1 + seed)) * 0.65 + noise(vec2f(g.on.x * 5.1 - seed, g.on.y * 3.6 - time * 5.3)) * 0.35;
    let across = g.on.x / (1.05 - 0.85 * up);
    let body = clamp((1.0 - across * across) * (1.0 - pow(abs(up - 0.3) * 1.35, 2.0)) - torn * (0.35 + 1.1 * up), 0.0, 1.0);
    return vec4f(g.ink.rgb * vec3f(1.0, 0.45 + 1.1 * body, 0.2 + 2.2 * body * body) * body * 1.5, 0.0);
  }
  return vec4f(g.ink.rgb * soft * (0.6 + 0.4 * exp(-far * 12.0)), 0.0);
}

// ---- the streets' light, from above: what shines there, and in alpha how built up it is ----
struct Pool { @builtin(position) place: vec4f, @location(0) on: vec2f, @location(1) @interpolate(flat) ink: vec4f }
@vertex fn pool_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Pool {
  let h = houses[i]; let c = corner(v) * 2.0 - 1.0; let night = frame.light.w; let state = h.how.y;
  let p = (h.at.xy + c * (h.at.zw + 12.0) - frame.over.xy) / (frame.over.z * 1.2);
  var ink = vec3f(1.0, 0.60, 0.28) * 0.055 * select(0.0, 1.0, state >= 3.0 && h.up.y > 0.5);
  if (h.how.x == 1.0) { ink = vec3f(0.25, 0.60, 0.80) * (0.030 * min(h.up.y * 0.05, 1.0) + 0.50 * h.how.z); }
  if (h.how.x == 2.0 && state == 3.0) { ink = vec3f(1.0, 0.70, 0.25) * 0.5; }
  if (state == 2.0) { ink = vec3f(1.0, 0.66, 0.28) * 0.75; }
  if (state == 4.0) { ink = vec3f(1.0, 0.16, 0.03) * 2.6; }
  var o: Pool; o.place = vec4f(p.x, -p.y, 0.0, 1.0); o.on = c;
  o.ink = vec4f(ink * (0.06 + 0.94 * night) * h.how.w, 0.30 * clamp(h.up.y / 30.0, 0.0, 1.0)); return o;
}
@fragment fn pool_lit(p: Pool) -> @location(0) vec4f { let e = 1.0 - smoothstep(0.35, 1.0, max(abs(p.on.x), abs(p.on.y))); return p.ink * e; }

struct Whole { @builtin(position) place: vec4f, @location(0) uv: vec2f }
@vertex fn whole(@builtin(vertex_index) v: u32) -> Whole { let c = corner(v); var o: Whole; o.place = vec4f(c * 2.0 - 1.0, 0.0, 1.0); o.uv = vec2f(c.x, 1.0 - c.y); return o; }
@group(0) @binding(0) var from_: texture_2d<f32>;
@group(0) @binding(1) var soft_: sampler;
@group(0) @binding(2) var second: texture_2d<f32>;
@group(0) @binding(3) var<uniform> after: vec4f; // width, height, seconds, night
@group(0) @binding(4) var<storage, read_write> pixels: array<u32>;
fn tent(t: texture_2d<f32>, uv: vec2f, by: f32) -> vec4f {
  let p = by / vec2f(textureDimensions(t));
  var c = textureSampleLevel(t, soft_, uv, 0.0) * 4.0;
  c += (textureSampleLevel(t, soft_, uv + vec2f(p.x, 0), 0.0) + textureSampleLevel(t, soft_, uv - vec2f(p.x, 0), 0.0) + textureSampleLevel(t, soft_, uv + vec2f(0, p.y), 0.0) + textureSampleLevel(t, soft_, uv - vec2f(0, p.y), 0.0)) * 2.0;
  c += textureSampleLevel(t, soft_, uv + p, 0.0) + textureSampleLevel(t, soft_, uv - p, 0.0) + textureSampleLevel(t, soft_, uv + vec2f(p.x, -p.y), 0.0) + textureSampleLevel(t, soft_, uv + vec2f(-p.x, p.y), 0.0);
  return c / 16.0;
}
@fragment fn halve(w: Whole) -> @location(0) vec4f { return min(tent(from_, w.uv, 1.0), vec4f(30.0)); }
@fragment fn spread(w: Whole) -> @location(0) vec4f { return tent(from_, w.uv, 1.3); }
@compute @workgroup_size(8, 8) fn finish(@builtin(global_invocation_id) id: vec3u) {
  let size = vec2u(after.xy); if (id.x >= size.x || id.y >= size.y) { return; }
  let uv = (vec2f(id.xy) + 0.5) / after.xy;
  let bloom = tent(second, uv, 1.0).rgb;
  var c = textureSampleLevel(from_, soft_, uv, 0.0).rgb * 0.93 + bloom * 0.075;
  let q = uv - 0.5; c *= 1.0 - 0.55 * dot(q, q);
  c *= 1.35;
  c = clamp(c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
  let grain = fract(sin(dot(vec2f(id.xy) + after.z, vec2f(12.9898, 78.233))) * 43758.547) - 0.5;
  pixels[id.y * size.x + id.x] = pack4x8unorm(vec4f(pow(c, vec3f(0.4545)) + grain / 255.0, 1.0));
}
