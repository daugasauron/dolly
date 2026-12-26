// What lives in the canyon: reeds at the water and dry grass, dust in the light, birds. All of it is worked out from numbers, blade by blade.
struct View { matrix: mat4x4f, kind: u32, finest: u32, most: u32, clusters: u32 }
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<uniform> view: View;
@group(0) @binding(2) var<storage, read> tufts: array<vec4f>; // where, and how tall
@group(0) @binding(3) var sunlit: texture_3d<f32>;
@group(0) @binding(4) var smoothly: sampler;
@group(0) @binding(5) var red: texture_3d<f32>;
@group(0) @binding(6) var green: texture_3d<f32>;
@group(0) @binding(7) var blue: texture_3d<f32>;
const BLADES = 40u;

struct Blade { @builtin(position) at: vec4f, @location(0) normal: vec3f, @location(1) along: f32 }
fn blade(corner: u32, i: u32, rows: f32) -> Blade {
  let tuft = tufts[i / BLADES]; let salt = scatter(vec2u(i, 9u)); let a = unpack4x8unorm(salt); let b = unpack4x8unorm(scatter(vec2u(salt, 5u)));
  let t = f32((corner % 3u + corner / 3u + 1u) / 2u) / rows; // a strip, as triangles: two sides narrowing to a tip
  let side = f32((corner % 3u + corner / 3u) & 1u) * 2.0 - 1.0;
  let turn = a.x * 2.0 * PI; let out = vec3f(cos(turn), 0, sin(turn));
  let tall = tuft.w * (0.45 + 0.55 * a.y); let lean = (0.12 + 0.75 * a.z * a.z) * tall;
  let swell = sin(frame.eye.w * 0.8 + tuft.x * 0.35 + tuft.z * 0.25) + 0.35 * sin(frame.eye.w * 1.9 + a.w * 6.0 + tuft.z);
  let gust = select(sin(frame.eye.w * 1.3 + tuft.x * 0.7 + tuft.z * 0.5) * 0.5 + sin(frame.eye.w * 3.7 + a.w * 6.0) * 0.18, swell * 3.2, FISH);
  let k = min(t, 1.0);
  var p = tuft.xyz + out * (b.x * 0.16 * sqrt(tuft.w)) + vec3f(0, tall * k * (1.0 - 0.25 * k * a.z), 0) + (out * lean + vec3f(0.07, 0, 0.04) * gust * tall) * k * k;
  if (FISH) { // it winds, and one swell goes through all of them, from the foot to the tip
    let across = vec3f(-out.z, 0, out.x); let on = frame.eye.w * 0.9 + tuft.x * 0.45 + tuft.z * 0.35 - 1.7 * k;
    p += (across * 0.16 * sin(k * 4.5 + a.w * 6.3) + vec3f(0.16, 0, 0.10) * sin(on) + out * 0.10 * sin(k * 5.5 + b.z * 6.3)) * tall * k; }
  let far = length(p - frame.eye.xyz);
  let wide = max(select(0.0055, 0.0125, FISH) * (0.6 + b.y) * sqrt(tuft.w), far * frame.jitter.z * 0.4) * select(1.0 - k * k, sqrt(max(1.0 - pow(k, 5.0), 0.0)) * (0.75 + 0.45 * k), FISH);
  let broad = normalize(cross(vec3f(0, 1, 0) + out * 0.5 * k, p - frame.eye.xyz)); p += broad * side * wide;
  return Blade(view.matrix * vec4f(p, 1), select(normalize(out * 0.7 + vec3f(0, 0.8, 0)), normalize(out * 0.3 + vec3f(0, 0.55, 0) + broad * side * 0.95), FISH), k); // an arm in the water is round
}
@vertex fn grass(@builtin(vertex_index) corner: u32, @builtin(instance_index) i: u32) -> Blade { return blade(corner, i, select(3.5, 5.0, FISH)); }
@vertex fn grass_shade(@builtin(vertex_index) corner: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return blade(corner, i, select(3.5, 3.0, FISH)).at; } // a shadow does without the finer bends
@fragment fn grass_surface(in: Blade) -> @location(0) vec4f {
  let v = normalize(in.normal); let n = v / (abs(v.x) + abs(v.y) + abs(v.z)); // leans up always
  return vec4f(n.xz * 0.5 + 0.5, select(in.along, 0.45 + 0.09 * in.along, SNOW), 0.0); // no wear at all: a plant
}

const MOTES = 6000u;
const WHALE = 96u;
// What swims: its colour DYE in the sun, the water's light and the distance.
fn swims(p: vec3f, n: vec3f, dye: vec3f, wet: f32) -> Speck {
  let where_ = (p - frame.low.xyz) / (frame.probes.xyz * frame.low.w); let sun = textureSampleLevel(sunlit, smoothly, where_, 0.0).r;
  let fill = vec3f(textureSampleLevel(red, smoothly, where_, 0.0).w, textureSampleLevel(green, smoothly, where_, 0.0).w, textureSampleLevel(blue, smoothly, where_, 0.0).w);
  let far = length(p - frame.eye.xyz); let glint = pow(max(dot(n, normalize(frame.sun.xyz - normalize(p - frame.eye.xyz))), 0.0), 24.0);
  let lit = dye * exp(-far * vec3f(0.045, 0.012, 0.006)) * (shining() * sun * (0.30 + 0.45 * max(dot(n, frame.sun.xyz), 0.0)) + fill * 1.2) + shining() * sun * glint * wet;
  let mist = exp(-far * 0.019); return Speck(view.matrix * vec4f(p, 1), vec2f(0), vec4f(mix(sky(normalize(p - frame.eye.xyz) * vec3f(1, 0.3, 1), frame.sun.xyz) * 0.6, lit, mist), 1));
}
// One whale, ten metres long, that goes its slow round over the reef. Nothing it is made of hides what lies behind, so its far fin
// comes first, then of its body only what faces the eye, then the near fin.
fn whale(v: u32, i: u32) -> Speck {
  let t = frame.eye.w; let on = t * 0.065 + 2.6; let at = vec3f(2.85 + 13.0 * sin(on), 13.6 + 0.4 * sin(on * 3.0), SHOAL.y + 14.0 + 13.0 * cos(on)); // across the way, so that one sees its side
  let ahead = normalize(vec3f(13.0 * cos(on), 1.2 * cos(on * 3.0), -13.0 * sin(on))); let right = normalize(cross(vec3f(0, 1, 0), ahead)); let up = cross(ahead, right);
  let k = v % 6u; let corner = vec2f(f32(k == 1u || k == 2u || k == 4u), f32(k == 2u || k == 4u || k == 5u));
  let near = select(-1.0, 1.0, dot(frame.eye.xyz - at, right) > 0.0);
  if (i < 2u || i >= WHALE - 2u) { // a fin, twelve pieces from the shoulder to its tip
    let side = select(near, -near, i < 2u); let s = (f32((i & 1u) * 6u + v / 6u) + corner.y) / 12.0; let flap = 0.35 * sin(t * 0.55) - 0.35;
    let p = at + ahead * (1.9 - 1.5 * s * s + (0.5 - corner.x) * 1.0 * sqrt(1.0 - 0.97 * s)) + right * side * (0.75 + 2.7 * s * cos(flap)) + up * (-0.45 + 2.7 * s * sin(flap));
    let face = normalize(up * cos(flap) - right * side * sin(flap)); return swims(p, face * sign(dot(face, frame.eye.xyz - p)), vec3f(0.20, 0.27, 0.33), 0.0);
  }
  let piece = (i - 2u) * 6u + v / 6u; let cell = vec2f(f32(piece / 24u), f32(piece % 24u));
  let mid = (cell + 0.5) / vec2f(23.0, 24.0); let uv = (cell + corner) / vec2f(23.0, 24.0);
  let turn = uv.y * 2.0 * PI; let head = 1.0 - min(uv.x / 0.30, 1.0); let fluke = smoothstep(0.88, 1.0, uv.x);
  let r = 1.05 * sqrt(max(1.0 - head * head, 0.0)) * mix(1.0, 0.11, smoothstep(0.30, 0.90, uv.x)); let wide = 1.0 + 13.0 * fluke; let high = 1.0 - 0.75 * fluke;
  let wave = 0.55 * sin(t * 0.8 - uv.x * 2.6) * (0.10 + uv.x * uv.x);
  let p = at + ahead * ((0.5 - uv.x) * 10.0 - 0.7 * fluke * abs(cos(turn))) + right * (cos(turn) * r * wide) + up * (sin(turn) * r * high + wave);
  let n = normalize(right * cos(turn) / wide + up * sin(turn) / high + ahead * head * 1.2);
  let half_ = mid.y * 2.0 * PI; let flat = smoothstep(0.88, 1.0, mid.x); let out = right * cos(half_) / (1.0 + 13.0 * flat) + up * sin(half_) / (1.0 - 0.75 * flat) + ahead * (1.0 - min(mid.x / 0.30, 1.0)) * 1.2;
  if (dot(out, at + ahead * (0.5 - mid.x) * 10.0 - frame.eye.xyz) > 0.0) { return Speck(vec4f(0, 0, -1, 1), vec2f(0), vec4f(0)); }
  let belly = smoothstep(-0.15, -0.45, sin(turn)) * (1.0 - smoothstep(0.55, 0.8, uv.x));
  return swims(p, n, mix(vec3f(0.13, 0.19, 0.25), vec3f(0.62, 0.68, 0.68) * (0.8 + 0.2 * cos(turn * 24.0)), belly), 0.05);
}
struct Speck { @builtin(position) at: vec4f, @location(0) corner: vec2f, @location(1) light: vec4f }
@vertex fn flying(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Speck {
  burnt = frame.state.x; dawned = frame.state.y;
  if (i < MOTES && RAIN) {
    if (v > 5u || f32(i) >= f32(MOTES) * raining()) { // it stops as the night goes
      return Speck(vec4f(0, 0, -1, 1), vec2f(0), vec4f(0)); }
    let a = unpack4x8unorm(scatter(vec2u(i, 3u))); let b = unpack4x8unorm(scatter(vec2u(i, 4u)));
    let box = vec3f(9.0, 7.0, 9.0); let falling = vec3f(0.5, -7.5 - 2.0 * b.w, 0.3);
    let start = (a.xyz + b.xyz / 256.0) * box + falling * frame.eye.w;
    let off = fract((start - frame.eye.xyz) / box + 0.5) - 0.5; let p = frame.eye.xyz + off * box;
    let corner = vec2f(f32((v & 1u) ^ u32(v > 2u)), f32(((v + 1u) / 2u) % 2u)) * 2.0 - 1.0;
    let away = length(p - frame.eye.xyz); let wide = max(0.0014, away * frame.jitter.z * 0.5);
    let q = p + falling * 0.016 * corner.y + normalize(cross(falling, p - frame.eye.xyz)) * corner.x * wide;
    let at = (p - frame.low.xyz) / (frame.probes.xyz * frame.low.w);
    let light = vec3f(textureSampleLevel(red, smoothly, at, 0.0).w, textureSampleLevel(green, smoothly, at, 0.0).w, textureSampleLevel(blue, smoothly, at, 0.0).w);
    return Speck(view.matrix * vec4f(q, 1), corner, vec4f(light * 3.6 * 0.0014 / wide * smoothstep(0.5, 0.35, max(abs(off.x), max(abs(off.y), abs(off.z)))) * smoothstep(0.5, 1.2, away), 0));
  }
  if (i < MOTES) {
    if (v > 5u) { return Speck(vec4f(0, 0, -1, 1), vec2f(0), vec4f(0)); }
    let a = unpack4x8unorm(scatter(vec2u(i, 3u))); let b = unpack4x8unorm(scatter(vec2u(i, 4u)));
    let time = frame.eye.w; let box = 9.0;
    var p = (a.xyz + b.xyz / 256.0) * box + select(vec3f(0.05, -0.013, 0.07), vec3f(0.22, -0.62 - 0.35 * round(b.w), 0.13), SNOW) * time + select(0.12, 0.20, SNOW) * sin(time * vec3f(0.31, 0.43, 0.37) + b.xyz * 40.0);
    let off = fract((p - frame.eye.xyz) / box + 0.5) - 0.5;
    p = frame.eye.xyz + off * box;
    let sun = textureSampleLevel(sunlit, smoothly, (p - frame.low.xyz) / (frame.probes.xyz * frame.low.w), 0.0).r;
    let c = view.matrix * vec4f(p, 1);
    let corner = vec2f(f32((v & 1u) ^ u32(v > 2u)), f32(((v + 1u) / 2u) % 2u)) * 2.0 - 1.0;
    let pixel = 1.1 / frame.size.y; let true_size = select(0.0016, 0.0075, SNOW) * (0.5 + a.w) / max(c.w, 0.1);
    let r = max(true_size, pixel);
    let toward = max(dot(normalize(p - frame.eye.xyz), frame.sun.xyz), 0.0);
    let bright = min(true_size * true_size / (r * r) * 1.6, 1.0) * (0.35 + 2.0 * pow(toward, 5.0)) * smoothstep(0.5, 0.36, length(off)) * smoothstep(0.25, 0.6, c.w) * sun;
    var light = shining() * bright;
    if (SNOW) { let at = (p - frame.low.xyz) / (frame.probes.xyz * frame.low.w); let sky_ = vec3f(textureSampleLevel(red, smoothly, at, 0.0).w, textureSampleLevel(green, smoothly, at, 0.0).w, textureSampleLevel(blue, smoothly, at, 0.0).w); light = (shining() * (0.12 + 0.3 * sun) + sky_ * 1.2) * 1.5 * min(true_size * true_size / (r * r), 1.0) * smoothstep(0.5, 0.36, length(off)) * smoothstep(0.4, 1.0, c.w); }
    return Speck(vec4f(c.xy + corner * r * c.w * vec2f(frame.size.y / frame.size.x, 1.0) * 2.0, c.zw), corner, vec4f(light, 0));
  }
  if (FISH) { // shoals of sixty that go round, each fish after its own neighbours
    if (i < MOTES + WHALE) { return whale(v, i - MOTES); }
    let one_ = i - MOTES - WHALE; let shoal = one_ / 60u; let s = unpack4x8unorm(scatter(vec2u(shoal, 21u))); let a = unpack4x8unorm(scatter(vec2u(one_, 22u))); let b = unpack4x8unorm(scatter(vec2u(one_, 23u)));
    let sense = select(1.0, -1.0, (shoal & 1u) == 0u); let low = shoal % 3u == 0u; let r = select(2.5 + 7.0 * s.x, 2.4 + 0.8 * s.x, low);  let pace = (0.75 + 0.5 * s.y) / r; let t = frame.eye.w;
    let turn = (t * pace + s.z * 6.3 + (a.x - 0.5) * 2.4 / r) * sense; let centre = select(vec3f(0.0, SHOAL.x + 3.0 * (s.w - 0.3), SHOAL.y + (s.y - 0.5) * 80.0), vec3f(2.85, 1.7 + 0.5 * s.w, SHOAL.y - 26.0 + f32(shoal) * 6.0), low);
    let spread = (a.yzw + b.xyz - 1.0) * vec3f(0.9, 0.55, 0.9) + 0.12 * sin(t * vec3f(1.1, 1.7, 1.3) + b.xyz * 6.3);
    let free = centre + vec3f(cos(turn) * r * 0.75, select(0.6, 0.25, low) * sin(turn * 2.0 + s.x * 6.0), sin(turn) * r * 1.5) + spread;
    // They part before whoever comes: each goes aside from the eye, the more the nearer, and turns that way.
    let off = free - frame.eye.xyz; let shy = 1.0 - smoothstep(0.4, 3.4, length(off)); let aside = normalize(off * vec3f(1.0, 0.6, 1.0) + vec3f(0.001, 0.0, 0.0));
    let at = free + aside * shy * 2.1;
    let ahead = normalize(vec3f(-sin(turn) * 0.75, 0.12 * cos(turn * 2.0), cos(turn) * 1.5) * sense + aside * shy * 1.6); let right = normalize(cross(vec3f(0, 1, 0), ahead)); let up = cross(ahead, right);
    let size = (0.10 + 0.10 * s.z) * (0.8 + 0.4 * b.w); let wag = t * (9.0 + 4.0 * a.x) + b.x * 6.3;
    // Outline from nose to tail: along and up; two sides by the thickness.
    let body = array<vec2f, 18>(vec2f(1.0, 0.0), vec2f(0.45, 0.34), vec2f(0.45, -0.32), vec2f(0.45, 0.34), vec2f(-0.35, 0.26), vec2f(0.45, -0.32), vec2f(0.45, -0.32), vec2f(-0.35, 0.26), vec2f(-0.35, -0.24), vec2f(-0.35, 0.26), vec2f(-0.85, 0.05), vec2f(-0.35, -0.24), vec2f(-0.35, -0.24), vec2f(-0.85, 0.05), vec2f(-0.85, -0.05), vec2f(-0.80, 0.0), vec2f(-1.35, 0.36), vec2f(-1.30, -0.36));
    let o = body[v % 18u]; let side = select(1.0, -1.0, v >= 18u); let thick = side * 0.13 * max(1.0 - abs(o.x - 0.2) * 0.9, 0.0) * (1.0 - abs(o.y) * 1.8); let swing = 0.20 * sin(wag + o.x * 2.2) * (0.35 - 0.65 * min(o.x, 0.5));
    let p = at + (ahead * o.x + up * o.y + right * (thick + swing)) * size; let n = normalize(right * side + up * o.y * 1.5);
    let dye = mix(array<vec4f, 4>(vec4f(0.95, 0.62, 0.08, 0), vec4f(0.12, 0.35, 0.95, 0), vec4f(0.75, 0.80, 0.85, 0), vec4f(0.95, 0.30, 0.10, 0))[shoal & 3u].rgb, vec3f(0.9), smoothstep(0.0, -0.3, o.y) * 0.6) ;
    var fish = swims(p, n, dye, 0.35); fish.corner = vec2f(o.x + 10.0, o.y + 4.0 * f32(shoal & 3u)); return fish; // for its pattern
  }
  // Ravens over the court, gliding round and beating their wings now and then.
  let n = i - MOTES; let a = unpack4x8unorm(scatter(vec2u(n, 77u)));
  let speed = 0.42 + 0.12 * a.x; let turn = frame.eye.w * speed * select(1.0, -1.0, n % 5u == 0u) + a.y * 6.3;
  let r = 6.0 + 8.0 * a.z; let up = 21.0 + 12.0 * a.w + 1.6 * sin(frame.eye.w * 0.37 + a.x * 9.0);
  let sense = select(1.0, -1.0, n % 5u == 0u);
  let at = vec3f(cos(turn) * r, up, 110.0 + sin(turn) * r * 1.3);
  let ahead = normalize(vec3f(-sin(turn), 0.05 * cos(frame.eye.w * 0.37), cos(turn) * 1.3) * sense); let inward = normalize(vec3f(-cos(turn), 0, -sin(turn)));
  let bank = normalize(vec3f(0, 1, 0) + inward * 0.45); let wing = normalize(cross(bank, ahead)); 
  let beats = smoothstep(0.1, 0.5, sin(frame.eye.w * 0.6 + a.y * 20.0)); let beat = sin(frame.eye.w * 15.0 + a.x * 20.0) * 0.55 * beats + 0.16;
  // Two wings of two triangles each and a body with its tail.
  let shape = array<vec4f, 18>(vec4f(0, 0.10, 0, 0), vec4f(0, -0.12, 0, 0), vec4f(0.32, 0.12, 0.5, 0), vec4f(0, -0.12, 0, 0), vec4f(0.34, -0.10, 0.5, 0), vec4f(0.32, 0.12, 0.5, 0),
    vec4f(0.32, 0.12, 0.5, 0), vec4f(0.34, -0.10, 0.5, 0), vec4f(0.66, -0.12, 1.0, 0), vec4f(-0.045, 0.1, 0, 0), vec4f(0.045, 0.1, 0, 0), vec4f(0, 0.30, 0, 0), vec4f(-0.05, 0.12, 0, 0), vec4f(0.05, 0.12, 0, 0), vec4f(0, -0.2, 0, 0), vec4f(0, -0.1, 0, 0), vec4f(-0.09, -0.36, 0, 0), vec4f(0.09, -0.36, 0, 0));
  let one = shape[v % 18u];
  let mirror = select(1.0, -1.0, v >= 18u);
  let p = at + ahead * one.y + wing * one.x * mirror + bank * (one.z * beat * 0.6);
  let sun = textureSampleLevel(sunlit, smoothly, (p - frame.low.xyz) / (frame.probes.xyz * frame.low.w), 0.0).r;
  return Speck(view.matrix * vec4f(p, 1), vec2f(0), vec4f(vec3f(0.05, 0.05, 0.06) + shining() * sun * 0.025, 1));
}
@fragment fn speck(in: Speck) -> @location(0) vec4f {
  let soft = clamp(fwidth(in.corner.x), 0.01, 0.3);
  if (in.light.a > 0.5 && in.corner.x > 5.0) { // a fish: its kind's bands, an eye
    let sort = floor((in.corner.y + 2.0) / 4.0); let o = vec2f(in.corner.x - 10.0, in.corner.y - 4.0 * sort); var c = in.light.rgb; let grey = dot(c, vec3f(0.33));
    let band = max(1.0 - smoothstep(0.09 - soft, 0.09 + soft, abs(o.x - 0.30 + 0.1 * o.y)), 1.0 - smoothstep(0.08 - soft, 0.08 + soft, abs(o.x + 0.28)));
    if (sort < 0.5) { c *= 1.0 - 0.85 * band; } else if (sort < 1.5) { c = mix(c, vec3f(1.25, 1.02, 0.34) * grey, smoothstep(-0.40, -0.95, o.x)); }
    else if (sort < 2.5) { c *= 1.0 - 0.7 * smoothstep(0.2, 0.7, cos(o.y * 48.0)) * step(-0.8, o.x) * (1.0 - smoothstep(0.1, 0.3, soft)); } else { c = mix(c, vec3f(1.9) * grey, band); }
    let eye = length((o - vec2f(0.70, 0.07)) * vec2f(1.0, 1.0)); c = mix(c, vec3f(1.8) * grey, 1.0 - smoothstep(0.07, 0.07 + soft, eye)); c *= smoothstep(0.035, 0.035 + soft, eye);
    return vec4f(c, 1);
  }
  if (in.light.a > 0.5) { return in.light; }
  return vec4f(in.light.rgb * max(1.0 - dot(in.corner, in.corner), 0.0), 0);
}
