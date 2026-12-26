// Things a program placed: each a box round it, in which the eye's ray, or the sun's, meets its shape.
struct View { matrix: mat4x4f, kind: u32, finest: u32, most: u32, clusters: u32 }
struct Thing { at: vec3f, shape: u32, half: vec3f, round: f32, turn: vec4f, colour: vec3f, glow: f32, rough: f32, mirror: f32, look: u32, gait: f32 }
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<uniform> view: View;
@group(0) @binding(2) var<storage, read> things: array<Thing>;
fn turned(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
fn back(q: vec4f, v: vec3f) -> vec3f { return turned(vec4f(-q.xyz, q.w), v); }

struct Box { @builtin(position) at: vec4f, @location(0) place: vec3f, @location(1) @interpolate(flat) which: u32 }
@vertex fn box(@builtin(vertex_index) i: u32, @builtin(instance_index) n: u32) -> Box {
  let t = things[n]; let face = i / 6u; let axis = face % 3u; let far = f32(face / 3u) * 2.0 - 1.0; let k = i % 6u;
  let a = f32(k == 1u || k == 2u || k == 4u) * 2.0 - 1.0; let b = f32(k == 2u || k == 4u || k == 5u) * 2.0 - 1.0;
  var p = vec3f(far, a * far, b); if (axis == 1u) { p = p.zxy; } if (axis == 2u) { p = p.yzx; }
  let place = t.at + turned(t.turn, p * t.half * 1.02);
  return Box(view.matrix * vec4f(place, 1), place, n);
}
fn rod(p: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 { let l = b - a; return length(p - a - l * clamp(dot(p - a, l) / dot(l, l), 0.0, 1.0)) - r; }
// A tube that narrows from A to B, and how far along it a place is.
fn limb(p: vec3f, a: vec3f, b: vec3f, wide: f32, narrow: f32) -> f32 { let l = b - a; let t = clamp(dot(p - a, l) / dot(l, l), 0.0, 1.0); return length(p - a - l * t) - mix(wide, narrow, t); }
fn soft(a: f32, b: f32, k: f32) -> f32 { let h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
// How one who stands moves: the weight goes from leg to leg, the breath, and now and then the head turns.
// Of one who walks, the gait has how much (in 64ths) before the point and where in two steps after it.
struct Pose { lean: f32, breath: f32, look: f32, nod: f32, walk: f32, step: f32 }
fn pose(t: Thing) -> Pose {
  let time = frame.eye.w + t.at.x * 1.7 + t.at.z * 0.9; let w = sin(time * 0.43) + 0.4 * sin(time * 0.97 + 1.0);
  // One who stands looks round at whoever comes near.
  let to = back(t.turn, frame.eye.xyz - t.at); let near = (1.0 - smoothstep(2.4, 4.2, length(to.xz))) * (1.0 - floor(t.gait) / 64.0); let toward = clamp(atan2(to.x, to.z), -1.25, 1.25);
  let glance = sin(time * 0.31 + 2.0); let walk = floor(t.gait) / 64.0; let k = 1.0 - walk;
  return Pose(k * 0.045 * clamp(w * 1.6, -1.0, 1.0), k * sin(time * 1.6), mix(k * (1.1 * smoothstep(0.25, 0.6, glance) - 0.8 * smoothstep(0.45, 0.75, -glance)), toward, near), k * 0.06 * sin(time * 0.7), walk, fract(t.gait) * 6.2831853);
}
fn of_head(q: vec3f, o: Pose) -> vec3f { let cn = cos(o.look); let sn = sin(o.look); let f = q - vec3f(0, 1.615, 0.01); return vec3f(f.x * cn - f.z * sn, f.y - f.z * o.nod, f.x * sn + f.z * cn); }
fn jacket(t: Thing) -> bool { return ((t.look >> 3u) & 1u) == 1u; } // short, without a belt; the others wear a coat
fn person(t: Thing, p: vec3f) -> f32 { // 1.8 high, looking along z
  let s = t.half.y / 0.9; let o = pose(t); var q = p / s + vec3f(0, 0.9, 0); let height = clamp(q.y / 1.5, 0.0, 1.0);
  q.x -= o.lean * smoothstep(0.0, 0.95, q.y) * (1.0 - 0.45 * smoothstep(1.0, 1.5, q.y)); q.z -= 0.02 * o.nod * height * 4.0;
  let bent = max(o.lean, 0.0) * 1.6; let bent2 = max(-o.lean, 0.0) * 1.6; // the leg that carries less gives at the knee
  q.y += o.walk * 0.018 * cos(o.step * 2.0); let swing = o.walk * sin(o.step); let raise = o.walk * vec2f(max(cos(o.step), 0.0), max(-cos(o.step), 0.0)); // left, right: each foot is lifted as it comes forward
  let left = vec3f(0.09, 0.07 + 0.07 * raise.x, 0.25 * swing); let right = vec3f(-0.09, 0.07 + 0.07 * raise.y, -0.25 * swing);
  let knee = vec3f(0.09, 0.42, bent2 + 0.15 * swing + 0.09 * raise.x); let knee2 = vec3f(-0.09, 0.42, bent - 0.15 * swing + 0.09 * raise.y);
  // Trousers: wide at the hem, a crease before and behind, folds where they rest on the shoe and at the knee.
  let mine = select(right, left, q.x > 0.0); let bend = select(knee2, knee, q.x > 0.0); let hip = vec3f(0.083 * sign(q.x + 1e-6), 0.82, 0); let near_leg = q.y < 0.95;
  var d = 9.0; if (near_leg) {
    let at_knee = exp(-pow((q.y - 0.44) * 9.0, 2.0)); let low = smoothstep(0.30, 0.10, q.y); let fold = 0.0035 * sin(q.y * 95.0 + 9.0 * q.z + 14.0 * q.x) * low + 0.0040 * sin(q.y * 60.0 + 22.0 * q.x * sign(q.z)) * at_knee;
    let hem = mine + vec3f(0, 0.005, -0.008); let c = q - vec3f(mix(mine.x, bend.x, clamp(q.y / 0.42, 0.0, 1.0)), 0, 0); let press = 0.010 * exp(-abs(c.x) * 60.0);
    d = min(limb(q, hem, bend, 0.077, 0.069), limb(q, bend, hip, 0.069, 0.090)) - press - fold; d = max(d, hem.y - 0.030 - q.y);
  }
  let foot = vec3f(abs(q.x) - 0.095, q.yz - select(right.yz, left.yz, q.x > 0.0) + vec2f(0.07, 0)); if (q.y < 0.25) { // a shoe: sole, heel, a cap over the toes, a tongue
    let toe = smoothstep(0.02, 0.15, foot.z); let wide_ = 0.040 + 0.010 * smoothstep(-0.05, 0.08, foot.z) - 0.018 * smoothstep(0.10, 0.18, foot.z); let sole = slab(foot, vec3f(0.004, 0.013, 0.045), vec3f(wide_ + 0.006, 0.012, 0.135), 0.010);
    let upper = slab(foot, vec3f(0.004, 0.036, 0.042), vec3f(wide_, 0.040 - 0.020 * toe, 0.126), 0.022); d = min(d, min(sole, soft(upper, limb(foot, vec3f(0, 0.03, -0.045), vec3f(0, 0.12, -0.035), 0.044, 0.042), 0.03) + 0.002 * exp(-pow((foot.z - 0.105) / 0.003, 2.0)))); }
  // A coat to the knee, belted, that swings a little behind the weight.
  let u = clamp((q.y - 0.52) / 0.92, 0.0, 1.0); let c = q - vec3f(-o.lean * 0.5 * (1.0 - u), 0, 0); let turn = atan2(c.z, c.x);
  let girth = mix(0.255, 0.150, smoothstep(0.0, 0.6, u)) + 0.035 * smoothstep(0.55, 0.85, u) + 0.004 * o.breath * smoothstep(0.6, 0.85, u);
  // It falls in folds from the belt, gathers under it, and is slit behind.
  let falls_ = 0.018 * cos(turn * 7.0 + 1.0) * (1.0 - u) * (1.0 - u) + 0.008 * cos(turn * 11.0 + 4.0 * sin(turn * 2.0 + 0.7) + 1.3 * u) * (1.0 - u) * (0.5 + 0.5 * sin(turn * 3.0 + 2.0)) + 0.005 * sin(turn * 23.0 + q.y * 9.0) * exp(-pow((q.y - 1.06) * 11.0, 2.0));
  let slit = 0.030 * exp(-abs(c.x) * 190.0) * step(c.z, 0.0) * smoothstep(0.86, 0.78, q.y) + 0.004 * exp(-pow(c.x / 0.004, 2.0)) * step(c.z, 0.0);
  let sides = length(c.xz * vec2f(0.86, 1.18)) - girth - falls_ + slit + 0.055 * smoothstep(1.20, 1.38, q.y); // it runs up into the shoulders, without an edge
  let coat = max(-soft(-sides, 1.375 - q.y, 0.11), select(0.52, 0.89, jacket(t)) - q.y) * 0.8;
  d = soft(d, coat, 0.02); d = soft(d, rod(q, vec3f(-0.125, 1.375, -0.005), vec3f(0.125, 1.375, -0.005), 0.070), 0.12); d = soft(d, rod(q, vec3f(-0.05, 1.42, -0.01), vec3f(0.05, 1.42, -0.01), 0.062), 0.08);
  if (jacket(t)) { d = min(d, rod(q * vec3f(1, 0.8, 1.05), vec3f(-0.062, 0.688, 0), vec3f(0.062, 0.688, 0), 0.108)); d = min(d, max(length(c.xz * vec2f(0.86, 1.14)) - 0.186, abs(q.y - 0.915) - 0.026)); } // hips, and the jacket's hem
  else { d = min(d, max(length(q.xz * vec2f(0.86, 1.12)) - 0.168, abs(q.y - 1.06) - 0.022)); } // the belt
  d = soft(d, rod(q, vec3f(0, 1.42, -0.01), vec3f(0, 1.50, 0), 0.056), 0.05);
  let f = of_head(q, o); let a = abs(f.x); let g = vec3f(a, f.yz);
  var head = length(f * vec3f(1.22, 0.94, 1.02)) - 0.112; head = soft(head, length((f - vec3f(0, -0.072, 0.040)) * vec3f(1.12, 1.0, 1.0)) - 0.058, 0.05);
  if (head < 0.06) { // brows over their sockets, a nose, lips, ears
    head = soft(head, rod(g, vec3f(0.018, 0.030, 0.094), vec3f(0.052, 0.027, 0.078), 0.010), 0.018); head = -soft(-head, length((g - vec3f(0.035, 0.004, 0.108)) * vec3f(0.8, 1.2, 1.0)) - 0.013, 0.014);
    head = min(head, length(g - vec3f(0.034, 0.004, 0.082)) - 0.0145); head = soft(head, rod(f, vec3f(0, 0.016, 0.100), vec3f(0, -0.026, 0.120), 0.0085), 0.014); head = soft(head, length(g - vec3f(0.010, -0.031, 0.108)) - 0.007, 0.008);
    head = soft(head, length((g - vec3f(0.050, -0.030, 0.064)) * vec3f(1.0, 0.9, 1.2)) - 0.020, 0.03); head = soft(head, rod(g, vec3f(0, -0.057, 0.101), vec3f(0.020, -0.060, 0.092), 0.0065), 0.008); head += 0.004 * exp(-pow((f.y + 0.0585) / 0.0022, 2.0)) * step(a, 0.026) * step(0.05, f.z);
    head = min(head, max(length((g - vec3f(0.096, -0.004, -0.004)) * vec3f(1.6, 0.8, 1.1)) - 0.027, 0.005 - length((g - vec3f(0.109, 0.0, 0.004)) * vec3f(1.0, 0.7, 1.0)) + 0.008));
  }
  let comb = atan2(f.x, -f.z - 0.03) + 0.35 * sin(f.y * 21.0 + f.x * 13.0); let lock = (0.0005 * sin(comb * 67.0) + 0.0004 * sin(comb * 113.0 + 2.0) + 0.0030 * sin(comb * 9.0 + 1.0)) * smoothstep(0.10, 0.02, f.z) * smoothstep(0.02, 0.06, length(f.xz));
  var hair = length((f - vec3f(0, 0.022, -0.026)) * vec3f(1.04, 0.93, 0.95)) - 0.112 - lock; let sort = t.look & 3u; // to the collar, cut short, under a hat, in a knot
  if (sort == 0u) { hair = soft(hair, length((f - vec3f(0, -0.055, -0.050)) * vec3f(1.05, 0.72, 1.0)) - 0.088 - lock, 0.05); } else if (sort == 3u) { hair = soft(hair, length(f - vec3f(0, 0.055, -0.140)) - 0.040 - 0.5 * lock, 0.012); }
  let line = 0.052 - 5.0 * (f.x - 0.022) * (f.x - 0.022); hair = max(hair, min(line - f.y, 0.0) + select(-1.0, (f.z - 0.030) * 0.7, f.y < line)); d = min(d, min(head, hair)); // it leaves the face free
  if (sort == 2u) { let rim = length(f.xz * vec2f(1.0, 0.90)); d = min(d, max(rim - 0.170, abs(f.y - 0.062 - 0.9 * rim * rim + 0.012) - 0.004)); d = min(d, max(rim - 0.118 + 0.10 * (f.y - 0.06), abs(f.y - 0.110) - 0.052 + 0.10 * exp(-900.0 * f.x * f.x) * 0.12) - 0.004); }
  // The coat's collar turned up, its lapels, seam, buttons and pockets.
  if (d < 0.05) {
    let ring = length(c.xz * vec2f(0.95, 1.05) + vec2f(0, 0.012)); let up = q.y - 1.40 - 0.03 * smoothstep(0.05, -0.05, q.z); let gone = q.z - 0.075 + 0.6 * max(up, 0.0);
    d = min(d, max(max(abs(ring - 0.088 - 0.22 * abs(up - 0.03)) - 0.006, abs(up - 0.035) - 0.05), gone));
    if (q.z > 0.0 && q.y < 1.42) {
      let lapel = 0.030 + 0.30 * max(q.y - 1.17, 0.0); let inner = max(q.y - 1.17, 0.0) * 0.18; let folded = max(max(abs(q.x) - lapel - 0.028 * step(0.0, q.y - 1.30), inner - abs(q.x)), 1.17 - q.y); d -= 0.007 * smoothstep(0.004, -0.003, folded);
      if (q.y < 1.17) { d += 0.004 * exp(-pow((q.x - 0.045) / 0.004, 2.0)); let b = vec2f(abs(q.x + 0.005) - 0.038, (fract((q.y - 0.56) / 0.125) - 0.5) * 0.125); d -= 0.005 * smoothstep(0.013, 0.009, length(b)) * step(select(0.70, 0.93, jacket(t)), q.y); }
      d += 0.004 * exp(-pow((q.y - 0.90 - 0.25 * (a - 0.12)) / 0.004, 2.0)) * step(0.075, a) * step(a, 0.165);
    }
  }
  let hand = vec3f(0.13, 1.20, 0.22); d = soft(d, min(limb(q, vec3f(0.180, 1.375, 0), vec3f(0.235, 1.10, 0.05), 0.066, 0.054), limb(q, vec3f(0.235, 1.10, 0.05), hand + vec3f(0.02, -0.02, -0.035), 0.054, 0.045)) + 0.0030 * sin(q.y * 80.0 + q.z * 50.0) * exp(-pow((q.y - 1.12) * 12.0, 2.0)), 0.025); // Four fingers and a thumb round the handle.
  let g_ = q - hand; if (length(g_) < 0.12) { let row = g_.y / 0.0205 + 0.5; let yy = (row - clamp(round(row), -1.0, 2.0)) * 0.0205; let bent = length(g_.xz * vec2f(1.0, 0.94)); let fingers = length(vec2f(bent - 0.0235, yy)) - 0.0112 - 0.0012 * cos(atan2(g_.x, g_.z) * 3.0);
    let palm_ = limb(g_, vec3f(0.018, -0.034, -0.030), vec3f(0.015, 0.024, -0.024), 0.026, 0.023); d = min(d, min(soft(fingers, palm_, 0.012), limb(g_, vec3f(0.018, 0.030, -0.012), vec3f(-0.014, 0.041, 0.024), 0.0125, 0.0095))); }
  if (scarfed(t)) { d = min(d, scarf(q)); }
  d = soft(d, min(limb(q, vec3f(-0.180, 1.375, 0), vec3f(-0.25, 1.09, -0.02 + 0.10 * swing), 0.066, 0.055), limb(q, vec3f(-0.25, 1.09, -0.02 + 0.10 * swing), vec3f(-0.20, 0.92, mix(0.10, 0.04, o.walk) + 0.22 * swing), 0.055, 0.050)) + 0.0030 * sin(q.y * 85.0 - q.z * 40.0) * exp(-pow((q.y - 1.09) * 10.0, 2.0)), 0.025);
  let palm = vec3f(-0.198, 0.885, mix(0.105, 0.045, o.walk) + 0.23 * swing); d = min(d, rod(q, palm, palm + vec3f(0.006, -0.055, 0.012), 0.027)); d = min(d, rod(q, palm + vec3f(0.012, -0.01, 0.022), palm + vec3f(0.016, -0.05, 0.036), 0.010));
  return d * s * 0.85;
}
fn umbrella(t: Thing, p: vec3f) -> f32 { // held by a person who stands in the same place
  let s = t.half.y / 1.4; let o = pose(t); var q = p / s - vec3f(0.12 + o.lean * 0.55, 0.30, 0.20); // from the hand
  let tilt = 0.10 + 0.05 * o.nod * 6.0 + o.lean * 1.2; q = vec3f(q.x * cos(tilt) + q.y * sin(tilt), q.y * cos(tilt) - q.x * sin(tilt), q.z);
  var d = min(rod(q, vec3f(0, -0.12, 0), vec3f(0, 1.02, 0), 0.009), rod(q, vec3f(0, -0.13, 0), vec3f(0, -0.05, 0), 0.016)); q.y -= 0.26;
  let rho = length(q.xz); let rib = abs(cos(atan2(q.z, q.x) * 4.0)); let sag = 1.0 - 0.035 * (1.0 - rib) * smoothstep(0.1, 0.6, rho); let a = min(atan2(rho, q.y), 0.96 + 0.07 * rib);
  d = min(d, length(vec2f(rho, q.y) - 0.70 * sag * vec2f(sin(a), cos(a))) - 0.007);
  return d * s * 0.8;
}
// A taxi, three boxes long, that drives along z: half is 0.86 0.73 2.25, its wheels stand on the ground.
fn soft_max(a: f32, b: f32, k: f32) -> f32 { return -soft(-a, -b, k); }
fn slab(p: vec3f, c: vec3f, h: vec3f, r: f32) -> f32 { let q = abs(p - c) - h + r; return length(max(q, vec3f(0))) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
fn cabin(p: vec3f) -> vec3f { // how far within its planes: the sides, before and behind
  let up = p.y - 0.80; return vec3f(0.775 - up * 0.26 - 0.04 * up * up - abs(p.x), 0.88 - up * 0.95 - 0.10 * p.x * p.x - p.z, p.z + 1.34 - up * 0.62 - 0.06 * p.x * p.x);
}
fn pane(p: vec3f) -> f32 { // how far within a pane's edge, its corners round
  let c = cabin(p); let high = min(p.y - 0.885, 1.345 - p.y); let side = c.x < min(c.y * 0.725, c.z * 0.85);
  let along = select(c.x - 0.085, min(min(c.y, c.z) - 0.075, abs(p.z + 0.21) - 0.032), side); let q = max(0.05 - vec2f(high, along), vec2f(0)); return select(min(high, along), 0.05 - length(q), all(q > vec2f(0)));
}
fn car(at: vec3f) -> f32 {
  let p = at + vec3f(0, 0.73, 0); let x = abs(p.x); let z = abs(p.z);
  let slope = 0.05 * smoothstep(0.6, 2.2, p.z) + 0.022 * smoothstep(-1.2, -2.2, p.z) + 0.018 * x * x; // the bonnet falls a little, and to its sides
  let waist = 0.838 - 0.035 * smoothstep(0.60, 0.86, p.y) - 0.045 * smoothstep(0.52, 0.28, p.y) - 0.07 * smoothstep(1.4, 2.25, z) - 0.008 * smoothstep(0.012, 0.0, abs(p.y - 0.60));
  var d = slab(p, vec3f(0, 0.545, 0), vec3f(waist, 0.300 - slope, 2.17 - 0.05 * x * x), 0.10);
  let c = cabin(p); let house = max(soft_max(soft_max(-c.x, soft_max(-c.y * 0.725, -c.z * 0.85, 0.05), 0.09), p.y - 1.44 + 0.03 * x * x, 0.09), 0.6 - p.y); d = soft(d, house, 0.045);
  let r_pane = pane(p); if (p.y > 0.86) { d += 0.016 * smoothstep(-0.004, 0.006, r_pane); }
  let seam = min(min(abs(p.z - 0.74), abs(p.z + 0.21)), abs(p.z + 1.12)); if (x > 0.68 && p.y > 0.32 && p.y < 0.86) { d += 0.007 * (1.0 - smoothstep(0.002, 0.009, seam)); }
  if (p.y > 0.76 && p.y < 0.90) { let lid = select(vec2f(abs(p.z - 0.96), 1.0), vec2f(abs(p.z + 1.46), 1.0), p.z < 0.0).x; if (z > 0.9) { d += 0.006 * (1.0 - smoothstep(0.002, 0.009, min(lid, abs(x - 0.68)))); } }
  // Lamps and plate lie in frames of their own; the arches have a lip.
  if (p.z > 1.9) { d += 0.012 * smoothstep(0.006, -0.002, max(abs(p.y - 0.645) - 0.072, abs(x - 0.60) - 0.115)) + 0.02 * smoothstep(0.006, -0.002, max(abs(p.y - 0.645) - 0.066, x - 0.455)) * (0.6 + 0.4 * step(0.4, fract(p.y / 0.026))); }
  if (p.z < -1.9) { d += 0.010 * smoothstep(0.006, -0.002, max(abs(p.y - 0.650) - 0.078, abs(x - 0.585) - 0.19)) + 0.012 * smoothstep(0.006, -0.002, max(abs(p.y - 0.640) - 0.088, x - 0.19)); }
  let wheel = vec2f(p.y - 0.31, abs(p.z - 0.03) - 1.36); let r = length(wheel);
  d = min(d, max(max(abs(r - 0.385) - 0.014, abs(x - 0.80) - 0.045), 0.24 - p.y)); d = max(d, -max(r - 0.372, 0.52 - x));
  let tyre = length(max(vec2f(abs(r - 0.235) - 0.055, abs(x - 0.725) - 0.075), vec2f(0))) - 0.022; let turn = atan2(wheel.y, wheel.x);
  let hub = max(r - 0.198, abs(x - 0.755 - 0.030 * smoothstep(0.19, 0.0, r) + 0.018 * smoothstep(0.35, 0.0, abs(cos(turn * 5.0))) * smoothstep(0.05, 0.10, r) * smoothstep(0.18, 0.13, r)) - 0.025);
  d = min(d, min(tyre, hub));
  d = min(d, slab(p, vec3f(0, 0.405, (2.165 - 0.05 * x * x) * sign(p.z)), vec3f(0.83, 0.070, 0.085), 0.045)); // bumpers
  d = min(d, slab(vec3f(x, p.yz), vec3f(0.80, 0.945, 1.42), vec3f(0.075, 0.050, 0.045), 0.04)); d = min(d, rod(vec3f(x, p.yz), vec3f(0.76, 0.80, 1.38), vec3f(0.80, 0.91, 1.42), 0.011)); // mirrors on the wings
  d = min(d, rod(vec3f(x, p.yz), vec3f(0.808, 0.772, -0.02), vec3f(0.808, 0.772, 0.10), 0.012)); d = min(d, rod(vec3f(x, p.yz), vec3f(0.808, 0.772, -0.98), vec3f(0.808, 0.772, -0.86), 0.012)); // handles
  d = min(d, rod(p, vec3f(-0.05, 0.872, 0.86), vec3f(0.42, 0.885, 0.835), 0.008)); d = min(d, rod(p, vec3f(-0.55, 0.872, 0.84), vec3f(-0.08, 0.885, 0.855), 0.008)); // wipers
  d = min(d, rod(p, vec3f(-0.62, 0.80, 1.05), vec3f(-0.66, 1.55, 0.88), 0.004)); // an aerial
  return d * 0.8;
}
// Which of the looks from 232 on lies at a place of it; the paint is the thing's own.
fn car_look(at: vec3f, own: u32, burns: u32) -> u32 {
  let p = at + vec3f(0, 0.73, 0); let x = abs(p.x); let r = length(vec2f(p.y - 0.31, abs(p.z - 0.03) - 1.36));
  if (r < 0.315 && x > 0.52) { return select(241u, 242u, r < 0.20 && x > 0.70); }
  if (r < 0.375 && x < 0.76) { return 247u; }
  if (p.y > 0.86 && p.z < 1.2) { let w = pane(p); if (w > 0.012) { return 240u; } if (w > -0.012) { return 247u; } if (p.z > 0.75 && p.y < 0.90) { return 247u; } }
  if (p.y > 0.90 && p.z > 0.7 && abs(p.x + 0.64) < 0.04) { return 242u; }
  let blinks = (burns & 2u) != 0u && fract(frame.eye.w * 1.4) < 0.5;
  if (p.z > 1.98 && abs(p.y - 0.645) < 0.082 && x < 0.80) {
    if (max(abs(p.y - 0.645) - 0.064, abs(x - 0.60) - 0.107) < 0.0) { return 243u; } if (x > 0.725) { return select(238u, 246u, blinks); } if (x > 0.475) { return 242u; } return select(247u, 242u, max(abs(p.y - 0.645) - 0.056, x - 0.445) > 0.0 || fract(p.y / 0.026) < 0.4);
  }
  if (p.z < -1.98 && x < 0.80) { let e = max(abs(p.y - 0.650) - 0.070, abs(x - 0.585) - 0.182); if (e < 0.0) { return select(select(244u, 245u, (burns & 1u) != 0u), select(238u, 246u, blinks), x > 0.69); } if (e < 0.012) { return 242u; } if (max(abs(p.y - 0.640) - 0.080, x - 0.175) < 0.0) { return 236u; } }
  if (abs(p.y - 0.405) < 0.072 && abs(p.z) > 1.99) { return select(247u, 242u, abs(p.y - 0.405) < 0.012); }
  if (p.y < 0.275) { return 247u; }
  if ((burns & 4u) == 0u && x > 0.7 && abs(p.y - 0.665) < 0.045 && p.z < 1.9 && p.z > -1.95) { return select(247u, own, fract(p.z / 0.18 + select(0.0, 0.5, p.y > 0.665)) < 0.5); } // chequers down the side
  if (x > 0.792 && abs(p.y - 0.772) < 0.016 && min(abs(p.z - 0.04), abs(p.z + 0.92)) < 0.08) { return 242u; }
  return own;
}
// A scarf wound round the neck, knitted in ribs, one end over the other.
fn scarfed(t: Thing) -> bool { return (t.look & 5u) != 1u; }
fn scarf(q: vec3f) -> f32 {
  let o = q - vec3f(0, 1.448, 0.004); let turn = atan2(o.x, o.z); let y = o.y + 0.020 * cos(turn) + 0.010 * sin(turn * 2.0); let ring = vec2f(length(o.xz * vec2f(0.92, 1.0)) - 0.083, y * 0.80); let ribs = 0.0022 * cos(turn * 46.0 + y * 40.0) + 0.004 * sin(turn * 3.0 + y * 60.0);
  let end = q - vec3f(-0.030, 1.33, 0.150 + 0.20 * (1.33 - q.y) * 0.25); let hangs = length(max(abs(end) - vec3f(0.036, 0.092, 0.006), vec3f(0))) - 0.009 + 0.0018 * cos(end.x * 420.0);
  return min(length(ring) - 0.033 - ribs, hangs) * 0.8;
}
// One who stands: skin, hair, trousers and shoes; the coat is the thing's own.
fn person_look(t: Thing, p: vec3f) -> u32 {
  let s = t.half.y / 0.9; let o = pose(t); var q = p / s + vec3f(0, 0.9, 0); q.x -= o.lean * smoothstep(0.0, 0.95, q.y) * (1.0 - 0.45 * smoothstep(1.0, 1.5, q.y));
  if (scarfed(t) && q.y > 1.22 && q.y < 1.52 && scarf(q) < 0.004) { return 237u; }
  if (q.y > 1.455) {
    let f = of_head(q, o); let a = abs(f.x); if (length(q.xz) > 0.078 && q.y < 1.50 && f.z < 0.06) { return t.look; }
    let line = 0.052 - 5.0 * (f.x - 0.022) * (f.x - 0.022); let ear = length((vec3f(a, f.yz) - vec3f(0.100, -0.004, -0.004)) * vec3f(1.0, 0.8, 1.1)) < 0.030;
    let sort = t.look & 3u; let own = 228u + ((t.look >> 2u) & 1u); if (sort == 2u && f.y > 0.046 + 0.9 * dot(f.xz, f.xz) - 0.006 && (length(f.xz) > 0.112 || f.y > 0.066)) { return select(231u, 235u, length(f.xz) < 0.13 && f.y < 0.084 && f.y > 0.066); }
    if (!ear && (f.y > line || f.z < 0.031 - select(0.0, 1.7 * max(0.008 - f.y, 0.0), sort != 0u)) && !(q.y < 1.52 && (f.z > -0.02 || sort != 0u)) && !(sort != 0u && f.y < -0.036 - 0.42 * max(-f.z - 0.02, 0.0))) { return select(select(233u, own, sort == 1u), 230u, sort == 3u); }
    if (f.z > 0.05) {
      let e = vec2f(a - 0.034, f.y - 0.003); let open = select(1.0, 0.05, fract(frame.eye.w * 0.21 + t.at.z * 0.37) > 0.965); let lid = (select(0.0046, 0.0056, e.y > 0.0) - 17.0 * e.x * e.x) * open;
      if (abs(e.y) < lid) { let to = f.x - 0.034 * sign(f.x); return select(236u, 233u, length(vec2f(to, e.y - 0.0008)) < 0.0068); } if (e.y > 0.0 && e.y < lid + 0.0028 && abs(e.x) < 0.018) { return 233u; }
      if (abs(e.y - 0.0245 + 6.0 * (a - 0.034) * (a - 0.034)) < 0.0032 && a > 0.015 && a < 0.054) { return 233u; }
      if (abs(f.y + 0.0585) < 0.0085 - 9.0 * f.x * f.x && a < 0.026) { return 239u; }
    }
    return 232u;
  }
  let palm = vec3f(-0.195, 0.858, mix(0.110, 0.050, o.walk) + 0.23 * o.walk * sin(o.step)); if (length((q - palm) * vec3f(1.0, 0.62, 0.8)) < 0.040 && q.y < 0.893) { return 232u; }
  if (q.z > 0.08 && q.y > select(0.68, 0.93, jacket(t)) && q.y < 1.17) { let b = vec2f(abs(q.x + 0.005) - 0.038, (fract((q.y - 0.56) / 0.125) - 0.5) * 0.125); if (length(b) < 0.0105) { return 235u; } }
  if (length(q - vec3f(0.13, 1.20, 0.22)) < 0.058) { return 232u; } if (q.y > 1.17 && q.z > 0.02 && abs(q.x) < max(q.y - 1.17, 0.0) * 0.18 + 0.004) { return 237u; }
  if (q.y < 0.095) { return 235u; } if (q.y < select(0.525, 0.888, jacket(t))) { return 234u; } if (!jacket(t) && abs(q.y - 1.06) < 0.024 && abs(q.x) < 0.19) { return 235u; }
  return t.look;
}
// A pigeon that looks along z: it stands and pecks, or flies (pigeons.rs).
fn pigeon(p: vec3f, gait: f32) -> f32 {
  let flies = gait >= 1.0; let peck = select(smoothstep(0.55, 0.62, gait), 0.0, flies); var q = p; if (!flies) { q.y += 0.005; }
  let lean = select(mix(0.42, -0.10, peck), 0.12, flies); let b = vec3f(q.x, q.y * cos(lean) - q.z * sin(lean), q.z * cos(lean) + q.y * sin(lean));
  let e = b / vec3f(0.052, 0.050, 0.105); let k = length(e); var d = k * (k - 1.0) / max(length(b / vec3f(0.0027, 0.0025, 0.011)), 1e-3);
  let bob = select(0.012 * sin(frame.eye.w * 9.0) * step(0.2, gait) * step(gait, 0.5), 0.0, flies); let head = select(mix(vec3f(0, 0.088, 0.105 + bob), vec3f(0, -0.055, 0.135 + 0.015 * sin(frame.eye.w * 14.0)), peck), vec3f(0, 0.045, 0.135), flies);
  d = soft(d, rod(q, vec3f(0, 0.02, 0.06), head, 0.022), 0.03); d = soft(d, length(q - head) - 0.027, 0.012); d = min(d, rod(q, head, head + vec3f(0, -0.010, 0.040), 0.005));
  d = soft(d, slab(b, vec3f(0, 0.006, -0.135), vec3f(select(0.022, 0.050, flies), 0.005, 0.050), 0.004), 0.02);
  if (flies) {
    let a = 0.25 + 0.95 * sin(fract(gait) * 6.2831853); let x = abs(p.x) - 0.035; let w = vec2f(x * cos(a) + (p.y - 0.02) * sin(a), (p.y - 0.02) * cos(a) - x * sin(a));
    let sweep = p.z + 0.35 * max(w.x - 0.12, 0.0) - 0.015; d = min(d, max(slab(vec3f(w.x, w.y, sweep), vec3f(0.135, 0, 0), vec3f(0.145, 0.006, 0.070 - 0.16 * max(w.x - 0.12, 0.0)), 0.005), -x - 0.02));
  } else { let l = vec3f(abs(q.x) - 0.018, q.yz); d = min(d, rod(l, vec3f(0, -0.03, 0.0), vec3f(0, -0.093, 0.008), 0.0045)); d = min(d, rod(l, vec3f(0, -0.093, 0.0), vec3f(0, -0.093, 0.035), 0.004)); }
  return d * 0.7;
}
// One car of a train, long along x: ten windows a side, two of them in its doors.
fn train_pane(p: vec3f) -> vec2f { return vec2f(p.x - (floor(p.x / 1.9) + 0.5) * 1.9, p.y - 0.40); }
fn train(p: vec3f) -> f32 {
  let h = vec3f(9.40, 1.50 - 0.10 * smoothstep(0.7, 1.4, abs(p.z)) * step(0.0, p.y), 1.38); var d = slab(p, vec3f(0, 0.05, 0), h, 0.22); let w = abs(train_pane(p));
  d += 0.05 * smoothstep(0.012, -0.012, max(w.x - 0.80, w.y - 0.45)); let door = abs(abs(p.x) - 4.75); if (p.y < 1.1) { d += 0.03 * smoothstep(0.02, 0.0, min(abs(door - 1.0), door)); }
  d += 0.015 * smoothstep(0.02, 0.0, abs(p.y + 0.18)); d = min(d, slab(p, vec3f(0, 1.60, 0), vec3f(2.6, 0.16, 0.9), 0.08)); return d;
}
fn train_look(p: vec3f, own: u32) -> u32 {
  let w = abs(train_pane(p)); if (abs(p.z) > 1.1 && w.x < 0.80 && w.y < 0.45) { return 227u; } if (abs(p.x) > 9.3 || p.y < -1.3) { return 247u; }
  if (p.y > -0.52 && p.y < -0.20) { return 237u; } let door = abs(abs(p.x) - 4.75); if (p.y < 1.1 && min(abs(door - 1.0), door) < 0.018) { return 247u; } return own;
}
fn shaped(t: Thing, p: vec3f) -> f32 {
  let h = t.half; let r = min(t.round, min(h.x, min(h.y, h.z)));
  switch t.shape {
    case 0u: { let k = length(p / h); return k * (k - 1.0) / max(length(p / (h * h)), 1e-4); }
    case 1u: { let q = abs(p) - h + r; return length(max(q, vec3f(0))) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
    case 2u: { return length(vec3f(p.x, max(abs(p.y) - h.y + h.x, 0.0), p.z)) - h.x; }
    case 3u: { let q = vec2f(length(p.xz) - h.x, abs(p.y) - h.y) + r; return length(max(q, vec2f(0))) + min(max(q.x, q.y), 0.0) - r; }
    case 4u: { let s = normalize(vec2f(2.0 * h.y, h.x)); return max(dot(vec2f(length(p.xz), p.y - h.y), s), -p.y - h.y); }
    case 5u: { return length(vec2f(length(p.xz) - h.x + h.y, p.y)) - h.y; }
    case 6u: { return person(t, p); }
    case 8u: { return car(p); }
    case 9u: { return pigeon(p, t.gait); }
    case 10u: { return train(p); }
    default: { return umbrella(t, p); }
  }
}
struct Met { at: vec3f, face: vec3f }
// The shape is asked at one place, on the way as for its face: the compiler copies people and cars out at each. FACED: whether its face is wanted; a shadow has none.
fn meet(in: Box, faced: bool) -> Met {
  let t = things[in.which]; let sun = view.kind == 2u;
  let way = back(t.turn, select(normalize(in.place - frame.eye.xyz), -frame.sun.xyz, sun)); let here = back(t.turn, in.place - t.at);
  let long = select(length(in.place - frame.eye.xyz), 1e3, sun); let from_ = here - way * min(long, 3.0 * length(t.half));
  let slow = select(way, vec3f(1e-6), abs(way) < vec3f(1e-6)); let near = (-sign(slow) * t.half * 1.02 - from_) / slow;
  var far = max(max(near.x, max(near.y, near.z)), 0.0); let end = length(here - from_) + 0.01; var hit = false;
  let e = vec2f(1, -1) * 0.0008; var n = vec3f(0); var side = 0;
  for (var i = 0; i < 68; i++) {
    let to = select(select(select(e.xxx, e.yxy, side == 2), e.yyx, side == 1), e.xyy, side == 0);
    let d = shaped(t, from_ + way * far + select(vec3f(0), to, hit));
    if (hit) { n += to * d; side++; if (side == 4) { break; } continue; }
    if (d < 0.0006) { hit = true; if (!faced) { break; } continue; }
    far += d; if (far > end || i > 62) { break; }
  }
  if (!hit) { discard; }
  return Met(t.at + turned(t.turn, from_ + way * far), turned(t.turn, normalize(n + vec3f(0, 1e-12, 0))));
}
struct Seen { @location(0) surface: vec4f, @builtin(frag_depth) depth: f32 }
@fragment fn thing(in: Box) -> Seen {
  let m = meet(in, true); let c = view.matrix * vec4f(m.at, 1); let n = m.face / (abs(m.face.x) + abs(m.face.y) + abs(m.face.z));
  var o = n.xz; if (n.y < 0.0) { o = (1.0 - abs(n.zx)) * select(vec2f(-1), vec2f(1), n.xz >= vec2f(0)); }
  let t = things[in.which]; let on = back(t.turn, m.at - t.at); var look = t.look; if (t.shape == 8u) { look = car_look(on, t.look, u32(t.gait)); } else if (t.shape == 6u) { look = person_look(t, on); } else if (t.shape == 10u) { look = train_look(on, t.look); } else if (t.shape == 7u && on.y < 0.55 * t.half.y && length(on.xz) < 0.4 * t.half.x) { look = 247u; }
  return Seen(vec4f(o * 0.5 + 0.5, f32(look) / 255.0, 1.0 / 255.0), c.z / c.w); // that little wear says: a thing
}
@fragment fn thing_shade(in: Box) -> @builtin(frag_depth) f32 { let c = view.matrix * vec4f(meet(in, false).at, 1); return c.z / c.w; }
