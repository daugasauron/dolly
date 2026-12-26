// What is seen on the taxi and through its panes. Q is from the ground under its middle.
fn tall(p: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 { let l = b - a; return length(p - a - l * clamp(dot(p - a, l) / dot(l, l), 0.0, 1.0)) - r; }
fn in_car(q: vec3f) -> vec2f { // how far, and what: 1 seats, 2 their white covers, 3 the driver's jacket, 4 his skin, 5 his cap, 6 the dash
  let x = abs(q.x) - 0.36; var d = vec2f(block(vec3f(x, q.y, q.z), vec3f(0, 0.80, -0.12 - 0.10 * (q.y - 0.8)), vec3f(0.22, 0.27, 0.045)) - 0.03, select(1.0, 2.0, q.y > 0.94));
  let head = block(vec3f(x, q.yz), vec3f(0, 1.17, -0.17), vec3f(0.10, 0.05, 0.025)) - 0.02; if (head < d.x) { d = vec2f(head, 2.0); }
  let back = block(q, vec3f(0, 0.80, -1.02 - 0.15 * (q.y - 0.8)), vec3f(0.62, 0.28, 0.06)) - 0.04; if (back < d.x) { d = vec2f(back, select(1.0, 2.0, q.y > 0.90)); }
  let dash = block(q, vec3f(0, 0.80, 0.80), vec3f(0.66, 0.11, 0.16)) - 0.03; if (dash < d.x) { d = vec2f(dash, 6.0); }
  let o = q - vec3f(0.36, 0, 0.06); let body = soft_min(tall(o, vec3f(-0.13, 0.98, 0), vec3f(0.13, 0.98, 0), 0.075), tall(o, vec3f(0, 0.70, 0), vec3f(0, 0.95, 0), 0.14), 0.08); let arm = tall(vec3f(abs(o.x), o.yz), vec3f(0.19, 0.95, 0.02), vec3f(0.16, 0.90, 0.40), 0.045);
  if (min(body, arm) < d.x) { d = vec2f(min(body, arm), 3.0); }
  let face = min(length((o - vec3f(0, 1.165, 0.015)) * vec3f(1.15, 0.92, 1.0)) - 0.095, tall(o, vec3f(0, 1.0, 0), vec3f(0, 1.1, 0), 0.05)); if (face < d.x) { d = vec2f(face, 4.0); }
  let cap = max(length((o - vec3f(0, 1.225, 0.01)) * vec3f(1, 1.6, 1)) - 0.115, 1.215 - o.y); let peak = max(length((o - vec3f(0, 1.215, 0.07)).xz) - 0.09, abs(o.y - 1.213) - 0.008); if (min(cap, peak) < d.x) { d = vec2f(min(cap, peak), 5.0); }
  let w = vec3f(o.x, (o.y - 0.90) * 0.90 + (o.z - 0.44) * 0.42, (o.z - 0.44) * 0.90 - (o.y - 0.90) * 0.42); let wheel = length(vec2f(length(w.xy) - 0.17, w.z)) - 0.012; if (wheel < d.x) { d = vec2f(wheel, 6.0); }
  return d;
}
fn turned_round(v: vec3f) -> vec3f { return v * vec3f(turned, 1, turned); } // between the street and a car that may stand the other way
fn through_pane(q: vec3f, way: vec3f, p: vec3f) -> vec3f {
  var far = 0.02; var d = vec2f(1.0, 0.0);
  for (var i = 0; i < 26; i++) { d = in_car(q + way * far); if (d.x < 0.004 || far > 2.6) { break; } far += max(d.x, 0.006); }
  let lit = around(p, vec3f(0)) * 0.55; if (d.x > 0.02) { return around(p + turned_round(way) * 3.0, vec3f(0)) * 0.28; }
  let h = q + way * far; let e = vec2f(1, -1) * 0.004; let n = normalize(e.xyy * in_car(h + e.xyy).x + e.yyx * in_car(h + e.yyx).x + e.yxy * in_car(h + e.yxy).x + e.xxx * in_car(h + e.xxx).x + vec3f(0, 1e-6, 0));
  let what = u32(d.y + 0.5); var c = array<vec4f, 7>(vec4f(0.02), vec4f(0.10, 0.075, 0.055, 0), vec4f(0.62, 0.60, 0.55, 0), vec4f(0.022, 0.030, 0.055, 0), vec4f(0.42, 0.25, 0.17, 0), vec4f(0.02, 0.025, 0.04, 0), vec4f(0.022, 0.02, 0.02, 0))[min(what, 6u)].rgb;
  if (what == 2u) { c *= 0.75 + 0.25 * step(0.3, length(fract(h.xy * 38.0) - 0.5)); } // lace
  let lamp = vec3f(0, 1.40, -0.15) - h; let dome = vec3f(1.0, 0.74, 0.42) * (0.10 + 0.9 * max(dot(n, normalize(lamp)), 0.0)) * 0.55 / (0.12 + dot(lamp, lamp));
  let meter = vec3f(0.0, 0.93, 0.66) - h; var glow = vec3f(0.15, 1.0, 0.45) * 0.010 / (0.004 + dot(meter, meter)) * (0.2 + 0.8 * max(dot(n, normalize(meter)), 0.0));
  if (what == 6u && h.z > 0.6 && h.z < 0.70) { let on = vec2f(h.x, h.y - 0.84); if (abs(on.x) < 0.09 && abs(on.y) < 0.03) { glow += vec3f(0.1, 2.4, 0.9) * step(0.5, fract(on.x * 40.0)); } if (abs(on.x - 0.36) < 0.15 && abs(on.y) < 0.04) { glow += vec3f(1.6, 0.9, 0.35) * step(abs(length(vec2f(abs(on.x - 0.36) - 0.07, on.y)) - 0.032), 0.004); } }
  return c * (lit + dome * 0.8 + glow) + select(vec3f(0), glow * 0.4, what == 6u);
}
fn of_car(on: Matter, p: vec3f, q: vec3f, from_eye: vec3f, look: u32, wide: f32) -> Matter {
  let way = turned_round(from_eye); var m = of_the(on, p, q, way, look, wide); m.face = turned_round(m.face); return m;
}
fn of_the(on: Matter, p: vec3f, q: vec3f, way: vec3f, look: u32, wide: f32) -> Matter {
  var m = on; m.face = turned_round(m.face); let x = abs(q.x); let end = sign(q.z);
  // Rain stands on it in drops and runs down it.
  let up = max(m.face.y, 0.0); let bead = grain_on(q, vec3f(4.3, select(1.1, 4.3, up > 0.5), 4.3), wide); let fine = grain_on(q, vec3f(11.0, select(4.0, 11.0, up > 0.5), 11.0), wide);
  let wet = smoothstep(0.06, 0.13, fine.a + 0.4 * bead.a) * (1.0 - smoothstep(0.004, 0.012, wide)); let slope = (fine.xyz * 0.9 + bead.xyz * 0.5) * wet;
  if (look != 241u && look != 247u) { m.face = normalize(m.face - (slope - m.face * dot(slope, m.face)) * 0.42); }
  if (look == 240u) { m.base = vec3f(0); m.mirror = 0.06; m.rough = 0.05; m.glow = through_pane(q, way, p) * (1.0 - 0.18 * wet); return m; }
  if (look == 243u) { // a lens with ribs over a mirror with its bulb
    let o = vec2f(x - 0.60, q.y - 0.645); let rib = 0.75 + 0.25 * cos(o.x * 520.0); let r = length(o * vec2f(0.75, 1.1)); m.glow *= select(1.0, 2.2, turned < 0.0) * rib * (0.10 + 1.5 * exp(-r * r * 900.0) + 0.25 * step(r, 0.062)) * (0.35 + 0.65 * smoothstep(-0.3, 0.9, -way.z)); m.base = vec3f(0.3); return m; }
  if (look == 244u || look == 245u || look == 246u) { let o = vec2f(x, q.y - 0.650); let cell = abs(fract(vec2f(o.x / 0.070, o.y / 0.0467 + 0.5)) - 0.5); let prism = 0.62 + 0.38 * cos(o.x * 700.0) * cos(o.y * 700.0);
    let bulb = exp(-dot(o - vec2f(0.60, 0), o - vec2f(0.60, 0)) * 90.0) + 0.6 * exp(-dot(o - vec2f(0.49, 0), o - vec2f(0.49, 0)) * 120.0); m.glow *= prism * (0.12 + bulb) * step(max(cell.x, cell.y), 0.46); if (x < 0.455 && look != 246u) { m.glow *= 0.05; m.base = vec3f(0.5); } return m; }
  if (look == 236u) { let name = wording(17u, false, vec2f(-q.x * end * -1.0 * -1.0, 0.640 - q.y) / 0.00118) * 0.00118; m.base = mix(vec3f(0.72, 0.74, 0.70), vec3f(0.01, 0.16, 0.05), smoothstep(-wide, wide, name)); m.glow = m.base * 0.35; return m; }
  if (turned > 0.0 && q.y > 1.475 && x < 0.26 && abs(q.z + 0.25) < 0.11) { if (abs(m.face.z) > 0.7) { let name = wording(16u, false, vec2f(-q.x * sign(q.z + 0.25), 1.535 - q.y) / 0.00098) * 0.00098; m.glow *= mix(1.0, 0.02, smoothstep(-wide, wide, name)); } return m; }
  if (turned > 0.0 && look < 232u && x > 0.74 && abs(q.y - 0.50) < 0.08) { let name = wording(4u, false, vec2f(-q.z * sign(q.x) - 0.22 * sign(q.x) * 1.0, 0.505 - q.y) / 0.00125) * 0.00125; m.base = mix(m.base, vec3f(0.012), smoothstep(-wide, wide, name)); }
  return m;
}

// What one sees through a train's windows, some heads in them. AT is from the middle of its car, N which car.
fn in_train(at: vec2f, n: i32) -> vec3f {
  let w = vec2f(at.x - (floor(at.x / 1.9) + 0.5) * 1.9, at.y); let seat = hash3(vec3i(i32(floor(at.x / 1.9)), n, 3));
  let head = min(length((w - vec2f(-0.3, -0.12)) * vec2f(1.1, 0.9)) - 0.13 + 9.0 * step(0.4, part(seat, 1u)), length((w - vec2f(0.34, -0.16)) * vec2f(1.1, 0.9)) - 0.12 + 9.0 * step(0.3, part(seat, 2u)));
  let body = length(max(abs(w - vec2f(select(-0.3, 0.34, part(seat, 1u) > 0.4), -0.45)) - vec2f(0.12, 0.12), vec2f(0))) - 0.08 + 9.0 * step(0.4, part(seat, 1u)) * step(0.3, part(seat, 2u));
  return vec3f(1.0, 0.70, 0.36) * (0.62 + 0.9 * smoothstep(0.1, 0.45, w.y) - 0.3 * step(0.36, abs(fract(w.x * 1.25) - 0.5)) + 0.5 * step(abs(w.y - 0.36), 0.03)) * mix(0.10, 1.0, smoothstep(0.0, 0.03, min(head, body)));
}
