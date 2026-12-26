// Firs with boughs: a list of trees for the eye and for each cascade, by how far they are, then every bough a spray of twigs that
// droops, a roof of two sides over a fringe that hangs. What is a needle and what is a gap is worked out where it is drawn.
struct View { matrix: mat4x4f, kind: u32, finest: u32, most: u32, clusters: u32 }
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<uniform> view: View;
@group(0) @binding(2) var<storage, read> stands: array<vec4f>; // foot and height, 600 to a list, after the 900 tufts of grass
@group(0) @binding(8) var<storage, read_write> listed: array<vec4f>;
@group(0) @binding(9) var<storage, read_write> calls: array<atomic<u32>>; // of a draw: vertices, instances, the first vertex, nought

@compute @workgroup_size(64) fn pick(@builtin(global_invocation_id) id: vec3u) {
  if (id.x >= u32(TREES.x * TREES.y)) { return; }
  let t = tree(vec2i(i32(id.x) % TREES.x - TREES.x / 2, i32(id.x) / TREES.x)); if (t.w <= 0.0) { return; }
  let middle = t.xyz + vec3f(0, t.w * 0.5, 0); let round_ = t.w * 0.56; let far = length(t.xz - frame.eye.xz);
  for (var v = 0u; v < 4u; v++) {
    var m = frame.view; if (v > 0u) { m = frame.shadow[v - 1u]; }
    let c = m * vec4f(middle, 1.0); let x = length(vec3f(m[0].x, m[1].x, m[2].x)); let y = length(vec3f(m[0].y, m[1].y, m[2].y)); let w = length(vec3f(m[0].w, m[1].w, m[2].w));
    if (abs(c.x) > c.w + round_ * (x + w) || abs(c.y) > c.w + round_ * (y + w) || c.w < -round_) { continue; }
    let coarse_ = select(select(2u, 1u, far < 44.0), 0u, far < 15.0); let slot = v * 3u + select(coarse_, max(coarse_, v), v > 0u && v < 3u);
    let n = atomicAdd(&calls[slot * 4u + 1u], BOUGHS[slot % 3u]) / BOUGHS[slot % 3u]; if (n < 600u) { listed[900u + slot * 600u + n] = t; }
  }
}

struct Bough { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) @interpolate(flat) size: vec4f, @location(2) normal: vec3f, @location(3) @interpolate(flat) salt: u32, @location(4) hangs: f32 }
@vertex fn bough(@builtin(vertex_index) index: u32, @builtin(instance_index) i: u32) -> Bough {
  let slot = index >> 16u; let lod = slot % 3u; let many = BOUGHS[lod]; let v = index & 65535u; let steps = array<u32, 3>(4u, 2u, 1u)[lod];
  let t = stands[900u + slot * 600u + i / many]; let high = t.w; let n = i % many;
  let salt = scatter(vec2u(bitcast<u32>(t.x) ^ bitcast<u32>(t.z), n)); let a = unpack4x8unorm(salt); let b = unpack4x8unorm(scatter(vec2u(salt, 5u)));
  // From the foot up, each a golden turn on from the last, shorter and steeper to the top.
  let u = (f32(n) + a.x) / f32(many); let up = 1.0 - pow(1.0 - u, 0.72); let foot = 0.055 * high + 0.15;
  let turn = f32(n) * 2.399963 + (a.y - 0.5) * 0.9; let out = vec3f(cos(turn), 0.0, sin(turn)); let aside = vec3f(-out.z, 0.0, out.x);
  let long = (high * 0.222 * pow(1.0 - up, 0.72) * (0.74 + 0.44 * a.z) + 0.16) * select(1.0, 1.08, lod == 2u); let wide = (0.30 * long + 0.05) * array<f32, 3>(1.0, 1.25, 1.9)[lod];
  let rises = mix(-0.30, 1.35, up * up * up) + 0.25 * (a.w - 0.5); let sags = mix(0.42, 0.10, up);
  let k = v % 6u; let e = vec2f(f32(k == 1u || k == 2u || k == 4u), f32(k == 2u || k == 4u || k == 5u));
  let part_ = v / 6u; let hangs = part_ >= steps * 2u; let side = select(1.0, -1.0, (part_ / steps) == 1u);
  let s = (f32(part_ % steps) + e.x) / f32(steps);
  let sway = 0.012 * long * s * sin(frame.eye.w * 0.9 + t.x + a.x * 6.0);
  var p = t.xyz + vec3f(0, foot + (high - foot) * up, 0) + out * long * s * (1.0 - 0.12 * s) + aside * sway; p.y += long * (rises * s - sags * s * s * (1.3 - 0.45 * s));
  let slope = rises - sags * s * (2.6 - 1.35 * s); let spine = normalize(out + vec3f(0, slope, 0));
  var o: Bough; let drop = 0.20 * long + 0.10;
  if (hangs) { p -= vec3f(0, 1, 0) * e.y * drop; o.uv = vec2f(s * long, e.y * drop); o.normal = normalize(aside * select(1.0, -1.0, dot(aside, frame.eye.xyz - p) < 0.0) + vec3f(0, 0.35, 0)); }
  else { p += aside * side * e.y * wide * 0.90 - vec3f(0, 1, 0) * e.y * wide * 0.44; o.uv = vec2f(s * long, side * e.y * wide); o.normal = normalize(cross(aside, spine) * -sign(cross(aside, spine).y) * -1.0 + aside * side * 0.42 * e.y); if (o.normal.y < 0.0) { o.normal = -o.normal; } }
  o.at = view.matrix * vec4f(p, 1.0); o.size = vec4f(long, wide, drop, up); o.salt = salt; o.hangs = f32(hangs); return o;
}
fn at_random(p: vec2f, salt: u32) -> f32 { return f32(scatter(vec2u(vec2i(floor(p)) + 4096) ^ vec2u(salt & 0xffffu, salt >> 16u)) >> 8u) / 16777216.0; }
fn lumps(p: vec2f, salt: u32) -> f32 {
  let f = fract(p); let w = f * f * (3.0 - 2.0 * f); return mix(mix(at_random(p, salt), at_random(p + vec2f(1, 0), salt), w.x), mix(at_random(p + vec2f(0, 1), salt), at_random(p + vec2f(1, 1), salt), w.x), w.y);
}
// How far inside a needle's green a place is, in metres; then how near the twig's tip; and how thick the snow over it.
fn spray(b: Bough, pixel: f32) -> vec3f {
  let long = b.size.x; let pitch = max(0.046, pixel * 3.6) * (0.85 + 0.4 * at_random(vec2f(1.0, 3.0), b.salt)); let far = abs(b.uv.y);
  if (b.hangs > 0.5) {
    let n = floor(b.uv.x / pitch); let h = at_random(vec2f(n, 7.0), b.salt); let tip = b.size.z * (0.35 + 0.65 * h) * smoothstep(0.0, 0.25, b.uv.x / long) * (1.0 - 0.7 * smoothstep(0.55, 1.0, b.uv.x / long));
    let off = abs(b.uv.x / pitch - n - 0.5 + 0.22 * sin(b.uv.y * 19.0 + h * 6.0)) * pitch; let k = far / max(tip, 0.01);
    return vec3f(min(pitch * (0.40 - 0.24 * k) - off + 0.006 * (abs(fract(far * 70.0) - 0.5) - 0.25), tip - far), k, -1.0);
  }
  // Twigs leave the stem forwards; the outline is their tips'.
  let root = b.uv.x - far * (0.62 + 0.45 * at_random(vec2f(2.0, 3.0), b.salt)); let n = floor(root / pitch); let h = at_random(vec2f(n, select(1.0, 2.0, b.uv.y > 0.0)), b.salt); let s = clamp((n + 0.5) * pitch / long, 0.0, 1.0);
  let tip = b.size.y * (0.62 + 0.38 * h) * smoothstep(-0.12, 0.22, s) * pow(1.0 - s, 0.62) * 1.12; let k = far / max(tip, 0.01);
  let off = abs(root / pitch - n - 0.5) * pitch * 0.78; let comb = 0.007 * (abs(fract(far * 62.0) - 0.5) - 0.25);
  let green = max(min(pitch * (0.36 - 0.17 * k) - off + comb, tip - far), 0.012 + 0.020 * (1.0 - b.uv.x / long) - far);
  let snow = lumps(b.uv * vec2f(7.0, 9.0), b.salt) * 0.62 + lumps(b.uv * vec2f(19.0, 23.0), b.salt ^ 77u) * 0.30 - 0.30 * k * k - 0.36 + 0.16 * b.size.w;
  return vec3f(max(green, min(snow * 0.16, tip * 0.94 - far)), k, snow);
}
@fragment fn bough_surface(b: Bough) -> @location(0) vec4f {
  let pixel = length(fwidth(b.uv)) * 0.7; let f = spray(b, pixel);
  let much = clamp(0.5 + f.x / max(pixel, 0.0012), 0.0, 1.0); let turn = fract(52.9829189 * fract(dot(b.at.xy + 5.588238 * f32(u32(frame.sun.w) % 64u), vec2f(0.06711056, 0.00583715))));
  if (much <= turn * 0.98 + 0.01) { discard; }
  var n = normalize(b.normal); let white = f.z > 0.0;
  let rough = vec2f(lumps(b.uv * 31.0 + 0.5, b.salt) - lumps(b.uv * 31.0, b.salt), lumps(b.uv * 31.0 + vec2f(9.0, 0.0), b.salt) - 0.5); n = normalize(n + vec3f(rough.x, 0.0, rough.y) * select(0.9, 0.55, white)); n.y = max(n.y, 0.06); n = n / (abs(n.x) + n.y + abs(n.z));
  let shade_ = select(0.04 + 0.08 * at_random(vec2f(3.0, 3.0), b.salt) + 0.36 * clamp(f.y, 0.0, 1.0) * smoothstep(0.05, 0.75, b.uv.x / b.size.x), 0.62 + 0.36 * smoothstep(0.0, 0.16, f.z), white);
  return vec4f(n.xz * 0.5 + 0.5, shade_, 0.0);
}
@fragment fn bough_shadow(b: Bough) {
  let pixel = length(fwidth(b.uv)) * 0.7; let f = spray(b, pixel); let turn = fract(52.9829189 * fract(dot(b.at.xy, vec2f(0.06711056, 0.00583715))));
  if (clamp(0.5 + f.x / max(pixel, 0.0012), 0.0, 1.0) <= turn * 0.98 + 0.01) { discard; }
}
