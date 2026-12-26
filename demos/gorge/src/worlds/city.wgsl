// A street at night in the rain, lit by nothing but its own signs, lanterns and windows. This file is the whole world: change
// it while you stand in it and it is made again, and the light with it. Lines with an at sign are for the engine.
//@ sun 2.2 1.1
//@ walk 22 150 7
//@ rain
//@ traced
//@ taxi -2.9 30
//@ car 2.7 138 16
//@ train 10.95 158
//@ train 10.95 2
//@ pigeons 1.2 37
//@ pigeons -0.6 78
//@ pigeons 1.6 108
//@ pigeons -1.0 134
//@ dawn 3.09 0.165
//@ lift 1.12
//@ bloom 0.13
//@ rich 1.22
//@ key 0.075
//@ thing person 5.45 1.00 103.4 yaw 0.15 size 1.74 colour 0.34 0.25 0.15
//@ thing umbrella 5.45 1.00 103.4 yaw 0.15 size 2.706 colour 0.62 0.03 0.03
//@ thing person -0.55 0.90 147.6 yaw 0.12 size 1.8 colour 0.012 0.012 0.016 rough 0.82
//@ thing rod -0.77 0.93 147.70 -0.82 0.14 147.80 thick 0.034 colour 0.05 0.004 0.004 rough 0.5
//@ thing block 0 2.9 162.0 size 1.5 5.4 0.05 colour 0.08 0.60 1.00 glow 2
//@ thing person 5.85 1.03 127 yaw 2.9 size 1.8 colour 0.05 0.09 0.20 walk 1.2
//@ thing umbrella 5.85 1.03 127 yaw 2.9 size 2.8 colour 0.62 0.03 0.03 walk 1.2
//@ thing person -5.75 1.00 120 yaw 0.4 size 1.74 colour 0.20 0.21 0.12 walk 1.05
//@ thing umbrella -5.75 1.00 120 yaw 0.4 size 2.706 colour 0.05 0.12 0.30 walk 1.05
//@ thing person -5.95 1.03 82 yaw 3.0 size 1.8 colour 0.24 0.05 0.06 walk 1.3
//@ thing umbrella -5.95 1.03 82 yaw 3.0 size 2.8 colour 0.75 0.42 0.05 walk 1.3
//@ thing person 5.75 1.03 64 yaw 0.1 size 1.8 colour 0.30 0.30 0.31 walk 1.1
//@ thing umbrella 5.75 1.03 64 yaw 0.1 size 2.8 colour 0.62 0.03 0.03 walk 1.1
//@ thing person -5.55 1.00 45 yaw -0.3 size 1.74 colour 0.36 0.26 0.17 walk 0.95
//@ thing umbrella -5.55 1.00 45 yaw -0.3 size 2.706 colour 0.62 0.55 0.42 walk 0.95
//@ thing person 6.05 1.03 34 yaw 3.3 size 1.8 colour 0.10 0.16 0.17
//@ thing umbrella 6.05 1.03 34 yaw 3.3 size 2.8 colour 0.62 0.03 0.03
//@ thing person -6.15 1.03 143 yaw 1.2 size 1.8 colour 0.34 0.25 0.15
//@ thing umbrella -6.15 1.03 143 yaw 1.2 size 2.8 colour 0.05 0.12 0.30
//@ thing person 0.12 0.59 148.0 yaw -0.10 size 1.18 colour 0.020 0.014 0.004 rough 0.82
//@ thing bicycle 6.75 0.65 109.6 yaw 3.1
//@ thing bicycle -6.75 0.65 133.0 yaw 0.05 colour 0.35 0.04 0.03
//@ thing bicycle 6.75 0.65 86.5 yaw 0.03
//@ thing bicycle -6.75 0.65 71 yaw 3.2
//@ thing bicycle 6.75 0.65 54.7 yaw 0.0 colour 0.35 0.04 0.03
//@ thing bicycle -6.75 0.65 30 yaw 3.1
//@ thing bicycle 6.75 0.65 146.2 yaw 0.02
//@ from 0 3.9 22 0 1.7 3.9
//@ gate reef 0 2.93 157.6 0 2.6 2.95
//@ light -0.4 36
//@ light 4.9 60
//@ light -5.3 82
//@ light 5.3 107
const SUN = vec3f(0.035, 0.045, 0.07); // the moon, behind the clouds
const HAZE = vec3f(1.0, 1.0, 1.05);
const DAWN = vec3f(0.34, 0.16, 0.42); // the picture shown while all this is compiled
const GLOSSY = 0.45;
const STEEP = 1.35; // how much the field may rise in a metre
fn grate(z: f32) -> f32 { return round((z - 9.0) / 34.0) * 34.0 + 9.0; } // where the drains breathe
fn haze(p: vec3f, drift: f32) -> f32 {
  let up = max(p.y, 0.0); let from_ = vec2f(p.x - 2.3 - 0.10 * up * up * 0.4, p.z - grate(p.z) - 0.12 * up);
  let steam = exp(-dot(from_, from_) / (0.05 + 0.10 * up + 0.03 * up * up)) * exp(-up * 0.42) * smoothstep(0.30, 0.75, drift + 0.25 * exp(-up)) * 0.85 * (1.0 - 0.8 * smoothstep(0.80, 1.0, morning())); // by day the sun would make a wall of it
  return (0.0045 + 0.0050 * smoothstep(0.45, 0.85, morning()) * smoothstep(3.0, 45.0, distance(p, viewer())) * exp(-up * 0.10)) * (0.6 + 0.9 * drift) * (0.6 + 0.6 * exp(-up * 0.1)) + steam;
}
// The night goes with the lanterns: rain and the moon's faint light at first, then the blue hour, and the sun over the way one came when all burn.
fn shining() -> vec3f { let m = morning(); return SUN * (1.0 - smoothstep(0.55, 0.8, m)) + vec3f(17.0, 8.6, 3.7) * smoothstep(0.86, 1.0, m); }
fn raining() -> f32 { return 1.0 - smoothstep(0.35, 0.80, morning()); }
// The city beyond the railway: three rows of towers, their lit windows, a red lamp on the tall ones; w is how much they hide.
fn towers(way: vec3f, low: vec3f, day: f32) -> vec4f {
  let up = way.y / max(length(way.xz), 1e-4); if (up < 0.0 || up > 0.5) { return vec4f(0); }
  let turn = atan2(way.x, abs(way.z)) + select(0.0, 9.0, way.z < 0.0); var c = vec4f(0);
  for (var row = 0; row < 3; row++) {
    let far = 1.0 - f32(row) * 0.4; let wide = 0.050 + 0.022 * f32(row); let at = turn / wide + f32(row) * 17.37; let n = floor(at); let id = hash3(vec3i(i32(n), row, 77));
    let slim = 0.5 - 0.30 * part(id, 1u) * part(id, 1u); let off = at - n - 0.5; let r = part(id, 2u);
    var tall = (0.13 + 0.07 * far + 0.24 * r * r) * select(1.0, 0.5, way.z < 0.0); // lower where the sun comes up
    if (up > tall * 0.82) { tall *= step(abs(off), slim * 0.62); }
    if (abs(off) > slim || up > tall) { let lamp = vec2f(off * wide, up - tall - 0.002); if (r > 0.6) { c += vec4f(vec3f(5.0, 0.20, 0.10) * exp(-dot(lamp, lamp) * 2.5e5) * (1.0 - day), 0); } continue; }
    let grid = vec2f(off * wide / 0.0056, up / 0.0088); let cell = floor(grid); let pane = abs(fract(grid) - 0.5); let one = hash3(vec3i(vec2i(cell), i32(id & 4095u)));
    let lit = step(part(one, 1u), 0.12 + 0.34 * part(id, 3u)) * smoothstep(0.40, 0.30, pane.x) * smoothstep(0.36, 0.26, pane.y);
    let glow = mix(vec3f(1.0, 0.62, 0.30), vec3f(0.55, 0.80, 1.0), step(0.72, part(one, 2u))) * (0.35 + 1.1 * part(one, 3u) * part(one, 3u));
    let body = mix(vec3f(0.013, 0.014, 0.024), low * mix(0.9, 0.80, day), 0.25 + 0.5 * far) + vec3f(0.050, 0.030, 0.034) * exp(-up * 9.0) * (1.0 - day);
    c = vec4f(body + glow * lit * (1.0 - 0.45 * far) * (1.0 - day), 1);
  }
  return c;
}
fn sky(way: vec3f, sun: vec3f) -> vec3f {
  let day = smoothstep(0.80, 1.0, morning()); let on = towers(way, open_sky(vec3f(way.x, max(way.y, 0.02), way.z)), day);
  return mix(open_sky(way), vec3f(0), on.w) + on.rgb;
}
fn open_sky(way: vec3f) -> vec3f {
  let up = max(way.y, 0.0); let m = morning(); let blue = smoothstep(0.0, 0.75, m); let day = smoothstep(0.80, 1.0, m);
  let toward = clamp(0.5 + 0.5 * dot(normalize(way.xz + vec2f(1e-4)), vec2f(0.05, -1.0)), 0.0, 1.0); let low = exp(-up * 5.0);
  let cloud = grain_on(vec3f(way.xz / (up + 0.22) * vec2f(0.10, 0.045), 0.3), vec3f(1), 0.0).a + 0.5 * grain_on(vec3f(way.xz / (up + 0.22) * vec2f(0.31, 0.12), 0.8), vec3f(1), 0.0).a;
  var c = mix(vec3f(0.030, 0.034, 0.060), vec3f(0.006, 0.010, 0.026), pow(up, 0.4)) * (0.7 + 1.2 * (cloud + 0.5)) + vec3f(0.060, 0.034, 0.040) * low * (0.6 + 1.2 * max(cloud + 0.3, 0.0)); // the city's own light on its low clouds
  if (m > 0.0) {
    let open = smoothstep(0.02, 0.25, way.y) * smoothstep(0.3, 0.7, m) * (1.0 - day) * smoothstep(0.08, -0.08, cloud); // stars where the clouds part, until it is light
    let cell = floor(way * 190.0); let star = hash3(vec3i(cell)); let off = fract(way * 190.0) - 0.5;
    if ((star & 255u) == 7u) { c += open * vec3f(0.8, 0.9, 1.0) * (0.4 + 1.4 * part(star, 3u)) * smoothstep(0.30, 0.05, length(off)); }
    c = mix(c, mix(vec3f(0.030, 0.085, 0.27), vec3f(0.12, 0.17, 0.38), low) + vec3f(0.95, 0.26, 0.12) * pow(toward, 3.0) * low * blue * 0.55 + vec3f(0.30, 0.10, 0.16) * max(cloud, 0.0) * pow(toward, 2.0) * blue, blue);
    let high = mix(vec3f(0.42, 0.72, 1.35), vec3f(2.3, 1.75, 1.55), low) + vec3f(9.0, 3.9, 1.3) * pow(toward, 8.0) * exp(-up * 7.0);
    c = mix(c, mix(high, vec3f(3.4, 1.9, 1.35) * (0.6 + 1.6 * pow(toward, 4.0)), smoothstep(-0.02, 0.20, cloud) * 0.75 * smoothstep(0.03, 0.2, way.y)), day);
  }
  return c;
}

const FRONT = 7.4;   // the houses' line from the street's middle
const ROAD = 4.4;    // the kerb
const LOT = 9.6;     // a house's width
const FLOOR = 3.2;   // from one floor to the next
const SHOP = 3.7;    // the ground floor's height

struct House { id: u32, side: f32, from_: f32, to: f32, front: f32, tall: f32, style: u32 }
fn house(side: f32, n: i32) -> House {
  let id = hash3(vec3i(n, i32(side), 5));
  var from_ = f32(n) * LOT; var to = from_ + LOT;
  if (part(id, 1u) < 0.22) { to -= 2.4; } // an alley beside it
  let floors = 3.0 + floor(part(id, 2u) * 6.0);
  return House(id, side, from_, to, FRONT + 0.9 * floor(part(id, 3u) * 3.0) * 0.5, SHOP + floors * FLOOR, u32(part(id, 4u) * 3.999));
}
// Where a window is on a house's face: its number, and the place in it from -1 to 1 each way.
struct Pane { cell: vec2f, at: vec2f, half: vec2f, real: bool }
fn pane(h: House, z: f32, y: f32) -> Pane {
  let wide = h.to - h.from_; let across = array<f32, 4>(4.0, 3.0, 5.0, 2.0)[h.style];
  let step_ = (wide - 0.8) / across; let u = (z - h.from_ - 0.4) / step_; let v = (y - SHOP) / FLOOR;
  let half = vec2f(step_ * 0.5 - array<f32, 4>(0.34, 0.12, 0.30, 0.45)[h.style], array<f32, 4>(0.82, 0.95, 0.62, 1.1)[h.style]);
  let cell = vec2f(floor(u), floor(v));
  let at = vec2f((u - cell.x - 0.5) * step_, (v - cell.y - 0.52) * FLOOR) / half;
  return Pane(cell, at, half, u > 0.0 && u < across && v > 0.0 && y < h.tall - 0.5);
}
// A house's side towards an alley has windows too, and by the street a door and a small lit window with bars. S is how far in from the street.
fn side_pane(h: House, s: f32, y: f32) -> Pane {
  let low = y < SHOP; let u = (s - 0.35) / 2.3; let cell = vec2f(floor(u), select(floor((y - SHOP) / FLOOR), -1.0, low)); let door = low && cell.x == 1.0;
  let half = select(select(vec2f(0.55, 0.78), vec2f(0.62, 0.38), low), vec2f(0.50, 1.05), door);
  let at = vec2f((u - cell.x - 0.5) * 2.3, select(y - (SHOP + (cell.y + 0.52) * FLOOR), y - select(1.95, 1.17, door), low)) / half;
  return Pane(cell, at, half, u > 0.0 && u < 4.0 && y > 0.1 && y < h.tall - 0.6);
}
fn cloth(p: vec3f, a: vec3f, b: vec3f, sag: f32, r: f32) -> f32 { // a wire that hangs from A to B
  let t = clamp(dot(p.xz - a.xz, b.xz - a.xz) / dot(b.xz - a.xz, b.xz - a.xz), 0.0, 1.0);
  let q = mix(a, b, t) - vec3f(0, sag * 4.0 * t * (1.0 - t), 0); return length(p - q) - r;
}
// A sign that stands out from a house over the pavement: its middle and half its size.
struct Sign { at: vec3f, half: vec3f, real: bool }
fn blade_sign(h: House) -> Sign {
  let long = ((0xC033u >> ((h.id >> 11u) & 15u)) & 1u) == 1u; // as tall as its word of two or three characters
  let tall = select(1.38, 1.78, long) + 0.25 * part(h.id, 5u); let z = mix(h.from_ + 1.0, h.to - 1.0, part(h.id, 6u));
  return Sign(vec3f(h.front - 1.05, SHOP + 1.3 + tall, z), vec3f(0.62, tall, 0.16), part(h.id, 7u) < 0.8);
}
fn board_sign(h: House) -> Sign { return Sign(vec3f(h.front - 0.18, SHOP - 0.15, (h.from_ + h.to) * 0.5), vec3f(0.18, 0.48, (h.to - h.from_) * 0.5 - 0.5), true); }

// What the shops put out on the pavement: a lit sign that stands there, plants in pots at the other end.
fn standing_sign(h: House, side: f32) -> Sign {
  let z = h.to - 1.15; let cell = floor(z / 5.3); let salt = hash3(vec3i(i32(cell), i32(side), 31)); let bin = (cell + 0.3 + 0.4 * part(salt, 2u)) * 5.3; // not where a bin and its bag stand
  let free = part(salt, 1u) >= 0.45 || z < bin - 0.6 || z > bin + 1.3; let m = machine(z, side);
  return Sign(vec3f(h.front - 0.85, 0.87, z), vec3f(0.20, 0.66, 0.10), free && (m.y < 0.5 || abs(m.x - z) > 0.8) && part(h.id ^ 0x5a5u, 1u) < 0.62);
}
fn potted(h: House) -> bool { return part(h.id ^ 0x5a5u, 2u) < 0.70; }
fn pot(q: vec3f, h: House) -> vec4f { // from the nearest pot's foot, and which it is
  let k = clamp(round((q.z - h.from_ - 0.45) / 0.52), 0.0, 1.0 + 2.0 * step(0.5, part(h.id ^ 0x5a5u, 3u))); return vec4f(q - vec3f(h.front - 0.27, 0.12, h.from_ + 0.45 + 0.52 * k), k);
}
fn plants(q: vec3f, h: House) -> f32 {
  let o = pot(q, h); let salt = scatter(vec2u(h.id, u32(o.w) + 3u)); let r = length(o.xz); let big = 0.8 + 0.35 * part(salt, 1u);
  var d = max(max(r - 0.145 - 0.10 * o.y, abs(o.y - 0.15) - 0.15), -max(r - 0.15, 0.25 - o.y)); d = min(d, max(abs(r - 0.18) - 0.018, abs(o.y - 0.285) - 0.025));
  let rough = noise(q * 15.0) * 0.075 + noise(q * 37.0 + 5.0) * 0.045; let sort = part(salt, 2u); var leaves = 0.0;
  if (sort < 0.4) { leaves = length((o.xyz - vec3f(0, 0.30 + 0.24 * big, 0)) * vec3f(1.0, 0.92, 1.0)) - 0.23 * big; } // a round bush
  else if (sort < 0.7) { let up = (o.y - 0.32) / (0.95 * big); leaves = max((r - 0.21 * (1.0 - up) - 0.02) * 0.9, abs(up - 0.5) - 0.5); } // a small conifer
  else { d = min(d, max(length(o.xz - vec2f(0.012 * sin(o.y * 9.0), 0)) - 0.024, abs(o.y - 0.5) - 0.3)); leaves = length(o.xyz - vec3f(0, 0.62 + 0.36 * big, 0)) - 0.205 * big; } // a ball on a stem
  return min(d, (leaves + rough) * 0.62);
}
fn facade(q: vec3f, h: House) -> f32 { // q.x is from the street's middle outwards
  let mid = (h.from_ + h.to) * 0.5; let half = (h.to - h.from_) * 0.5;
  var d = block(q, vec3f(h.front + 20.0, h.tall * 0.5 - 1.0, mid), vec3f(20.0, h.tall * 0.5 + 1.0, half));
  if (d > 2.6) { return d - 1.3; } // farther than anything on it
  let out = h.front - q.x; // how far before the wall
  let beside = abs(q.z - mid) - half; if (abs(beside) < 0.4 && out < 0.0) {
    let w = side_pane(h, -out, q.y); if (w.real) { let e = (abs(w.at) - 1.0) * w.half; let hole = max(e.x, e.y); d = max(d, -max(hole, -beside - 0.16)); d = min(d, max(max(e.x - 0.10, abs((w.at.y + 1.0) * w.half.y + 0.05) - 0.05), abs(beside) - 0.09)); }
  }
  if (q.y < SHOP && q.y > 0.0) {
    // The shop: a recess behind its glass, a door in it, a sill.
    d = max(d, -block(q, vec3f(h.front, 1.72, mid), vec3f(0.55, 1.45, half - 0.45)));
    let bar = abs(q.z - mid - round((q.z - mid) / 1.6) * 1.6) - 0.035;
    d = min(d, max(max(bar, abs(q.x - h.front - 0.42) - 0.05), max(q.y - 3.17, abs(q.z - mid) - half + 0.45)));
  } else if (q.y > SHOP) {
    let w = pane(h, q.z, q.y);
    if (w.real) {
      let e = (abs(w.at) - 1.0) * w.half; let hole = max(e.x, e.y);
      d = max(d, -max(hole, -out - 0.24));
      let frame = max(max(abs(hole + 0.03) - 0.03, abs(out + 0.16) - 0.05), -out - 0.4);
      d = min(d, min(frame, max(max(abs(w.at.x) * w.half.x - 0.025, hole), abs(out + 0.18) - 0.03)));
      d = min(d, max(max(abs(q.y - (SHOP + (w.cell.y + 0.52) * FLOOR - w.half.y - 0.05)) - 0.045, e.x - 0.08), out - 0.09)); // sill
      // Now and then an air conditioner under the window, dripping.
      let id = hash3(vec3i(i32(w.cell.x), i32(w.cell.y), i32(h.id & 4095u)));
      if (part(id, 1u) < 0.38 && h.style != 3u && w.cell.y > 0.0) { // none over the shop's board
        let c = vec3f(h.front - 0.24, SHOP + (w.cell.y + 0.52) * FLOOR - w.half.y - 0.48, h.from_ + 0.4 + (w.cell.x + 0.5) * (h.to - h.from_ - 0.8) / array<f32, 4>(4.0, 3.0, 5.0, 2.0)[h.style] + 0.2);
        var box_ = block(q, c, vec3f(0.22, 0.27, 0.40)); let fan = length(q.yz - c.yz) - 0.21;
        box_ = max(box_, -max(fan, abs(out - 0.46) - 0.05)); box_ = min(box_, max(abs(fan + 0.09) - 0.012, abs(out - 0.44) - 0.02));
        d = min(d, box_);
      }
    }
    if (h.style == 3u) { // balconies with rails
      let level = (floor((q.y - SHOP) / FLOOR + 0.5)) * FLOOR + SHOP; let y = q.y - level;
      if (level > SHOP + 0.1 && level < h.tall - 1.0) { // none over the board of the shop
        let deep = max(abs(q.z - mid) - half + 0.3, abs(out - 0.5) - 0.5);
        d = min(d, max(deep, abs(y) - 0.07));
        let edge = max(abs(deep + 0.03) - 0.025, abs(y - 1.0) - 0.03); let along = select(q.z, out, abs(q.z - mid) > half - 0.36);
        let post = max(max(abs(deep + 0.03) - 0.014, abs(along - round(along / 0.13) * 0.13) - 0.014), abs(y - 0.5) - 0.5);
        d = min(d, max(min(edge, post), -out));
      }
    }
    // Bands between the floors and a cornice on top.
    let band = abs(q.y - SHOP - round((q.y - SHOP) / FLOOR) * FLOOR) - 0.09;
    if (h.style != 2u) { d = min(d, max(max(band, abs(q.z - mid) - half), abs(out) - 0.06)); }
    d = min(d, block(q, vec3f(h.front + 0.1, h.tall - 0.12, mid), vec3f(0.42, 0.14, half + 0.02)));
    d = min(d, block(q, vec3f(h.front + 0.02, h.tall - 0.36, mid), vec3f(0.22, 0.10, half)));
  }
  // The board over the shop, an awning, the sign that stands out, pipes.
  let board = board_sign(h); d = min(d, block(q, board.at, board.half));
  if (part(h.id, 9u) < 0.6) {
    let y = q.y - (SHOP - 0.72) + (out - 0.4) * 0.35; let scallop = 0.03 * abs(sin(q.z * 9.0));
    d = min(d, max(max(abs(y) - 0.03, abs(q.z - mid) - half + 0.6), abs(out - 0.75) - 0.75) * 0.9 - 0.012);
    d = min(d, max(max(abs(out - 1.48) - 0.034, abs(q.z - mid) - half + 0.6), max(y, -y - 0.22 - scallop)));
  }
  let sign_ = blade_sign(h);
  if (sign_.real) {
    let b = block(q, sign_.at, sign_.half); d = min(d, max(b, -block(q, sign_.at, vec3f(sign_.half.xy - 0.07, 0.4)) - 0.0) );
    d = min(d, block(q, sign_.at, sign_.half - vec3f(0.05, 0.05, 0.05)));
    d = min(d, block(q, sign_.at + vec3f(0.8, sign_.half.y * 0.7, 0), vec3f(0.3, 0.03, 0.03))); d = min(d, block(q, sign_.at + vec3f(0.8, -sign_.half.y * 0.7, 0), vec3f(0.3, 0.03, 0.03)));
  }
  let pipe = vec2f(q.x - h.front + 0.10, q.z - h.from_ - 0.22);
  let joint = 0.02 * step(abs(q.y - round(q.y / 2.1) * 2.1), 0.06);
  d = min(d, max(length(pipe) - 0.065 - joint, q.y - h.tall + 0.4));
  d = min(d, max(length(pipe - vec2f(0.03, 0.22)) - 0.035, q.y - h.tall + 2.4));
  return d;
}
fn lamp_row(z: f32) -> f32 { return round((z - 6.0) / 12.0) * 12.0 + 6.0; } // where strings of lanterns cross the street
fn lanterns(p: vec3f) -> vec4f { // the nearest: from its middle, and its number
  let row = lamp_row(p.z); let n = clamp(round(p.x / 1.9), -3.0, 3.0); let t = (n * 1.9 + FRONT) / (2.0 * FRONT);
  let y = 7.4 + 0.6 * sin(row) - 1.5 * 4.0 * t * (1.0 - t) - 0.42;
  return vec4f(p - vec3f(n * 1.9, y, row), n + row);
}
fn paper_colour(n: f32) -> vec3f { return select(vec3f(1.0, 0.20, 0.05), vec3f(1.0, 0.62, 0.22), fract(n * 0.37) > 0.72); }
// The sea behind the gate until the reef itself is there: its light in shafts, over sand and rock that fade into it, and fish that go by.
fn sea(p: vec3f) -> vec3f {
  let high = p.y / 6.0; let lean = p.x + p.y * 0.35; let shaft = noise(vec3f(lean * 1.6, now() * 0.25, 3.0)) * 0.6 + noise(vec3f(lean * 4.1, now() * 0.4, 9.0)) * 0.4;
  var c = SEA * (0.10 + 0.75 * high * high) * (1.0 + 0.9 * shaft * high);
  // Two ridges in the distance, each deeper in the blue than the one before it, with corals along them.
  for (var row = 0; row < 2; row++) {
    let f = f32(row); let x = p.x * (0.55 + 0.25 * f) + f * 31.0; let grown = abs(noise(vec3f(x * 5.0, p.y * 2.5, f))) * 0.45 + abs(noise(vec3f(x * 13.0, p.y * 6.0, f))) * 0.16;
    let ridge = 2.7 - 0.8 * f + 1.1 * noise(vec3f(x, 11.0, f)) + 0.10 * p.x * p.x + grown;
    c = mix(SEA * mix(vec3f(0.55, 0.30, 0.26), vec3f(0.42, 0.18, 0.15), f) * (0.75 + 0.35 * shaft), c, smoothstep(ridge - 0.05, ridge + 0.10 - 0.04 * f, p.y));
  }
  let reef = 0.9 + 0.5 * abs(noise(vec3f(p.x * 7.0, p.y * 4.0, 2.0))) + 0.7 * noise(vec3f(p.x * 0.9, 5.0, 1.0)) + 0.25 * noise(vec3f(p.x * 3.7, 2.0, 1.0)) + 0.12 * p.x * p.x;
  c = mix(SEA * vec3f(0.5, 0.16, 0.13), c, smoothstep(reef - 0.12, reef + 0.25, p.y)); c = mix(SEA * vec3f(1.6, 0.42, 0.28), c, smoothstep(0.35, 0.75, p.y));
  for (var k = 0; k < 14; k++) {
    let id = hash3(vec3i(k, 7, 1)); let to = select(-1.0, 1.0, part(id, 3u) < 0.7); let size = 0.09 + 0.13 * part(id, 2u) * part(id, 2u);
    let along = fract(now() * (0.05 + 0.05 * part(id, 1u)) + part(id, 0u)) * 8.0 - 4.0; let q = vec2f((p.x * to - along) / size, (p.y - 1.9 - 3.0 * part(id, 4u) - 0.12 * sin(now() + f32(k))) / size);
    let beat = 0.12 * sin(now() * 7.0 + f32(k) * 2.0); let body = abs(q.y) - 0.46 * sqrt(max(1.0 - q.x * q.x, 0.0)) * (0.62 + 0.38 * q.x) - select(0.0, 9.0, abs(q.x) > 1.0) * -1.0; let tail = max(max(-q.x - 1.45 + 0.35 * (0.4 - abs(q.y + beat)), q.x + 0.80), abs(q.y + beat * (-q.x - 0.8)) - 0.05 - 0.75 * max(-q.x - 0.85, 0.0));
    c = mix(c, select(SEA * 0.07, vec3f(1.1, 0.50, 0.06), part(id, 5u) < 0.3) * (0.7 + 0.5 * q.y), 0.9 * (1.0 - smoothstep(1.9, 2.3, abs(p.x))) * // not along the arch's own sides
      (1.0 - smoothstep(0.0, 0.12, min(body, tail))));
  }
  return c;
}
fn paper(o: vec3f) -> f32 { return length(o * vec3f(1.0, 0.86, 1.0)) - 0.27 - 0.008 * sin(o.y * 90.0); }
fn machine(z: f32, side: f32) -> vec2f { // a vending machine before every third house or so
  let n = floor(z / LOT); let id = hash3(vec3i(i32(n), i32(side), 5)); return vec2f((n + 0.5) * LOT + 2.6 * (part(id, 11u) - 0.5), select(0.0, 1.0, part(id, 12u) < 0.42));
}
fn paving(p: vec3f) -> f32 {
  let x = abs(p.x); let rise = 0.13 * smoothstep(ROAD - 0.012, ROAD + 0.012, x);
  let dip = 0.05 * noise(vec3f(p.x * 0.45, 1.0, p.z * 0.33)) - 0.035 * smoothstep(ROAD - 0.9, ROAD, x) + 0.012 * noise(vec3f(p.x * 2.1, 4.0, p.z * 2.1)) - 0.018 * x / ROAD;
  if (x < ROAD) { return dip; }
  let slab = abs(fract(vec2f(x - ROAD, p.z) / vec2f(0.74, 0.60)) - 0.5) * vec2f(0.74, 0.60);
  let seam = min(0.37 - slab.x, 0.30 - slab.y);
  let kerb = smoothstep(0.17, 0.18, x - ROAD);
  return rise + 0.25 * dip - 0.012 * (1.0 - smoothstep(0.004, 0.016, mix(abs(x - ROAD - 0.17), seam, kerb)));
}
fn rod(p: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 { let l = b - a; return length(p - a - l * clamp(dot(p - a, l) / dot(l, l), 0.0, 1.0)) - r; }
// What closes the street at both ends: the railway on its arches. E is how far from the end.
fn from_end(z: f32) -> f32 { return select(z, 160.0 - z, z > 80.0); }
fn railway(x: f32, y: f32, e: f32) -> f32 {
  let u = x - round(x / 6.4) * 6.4; let arch = select(length(vec2f(u, y - 3.3)), abs(u), y < 3.3) - 2.55;
  var d = max(max(e - 4.0, y - 8.6), -max(arch, 0.5 - e));
  d = min(d, max(max(abs(arch - 0.16) - 0.16, abs(e - 4.02) - 0.09), 0.3 - y)); // a ring of stones round each
  d = min(d, max(abs(e - 4.05) - 0.16, abs(y - 8.55) - 0.14)); d = min(d, max(abs(e - 3.95) - 0.05, max(y - 9.7, 8.5 - y)) + 0.035 * step(abs(fract(x / 0.32) - 0.5), 0.36));
  return d;
}
fn field(p: vec3f) -> f32 {
  let side = select(-1.0, 1.0, p.x > 0.0); let q = vec3f(abs(p.x), p.yz);
  var d = p.y - paving(p);
  let n = i32(floor(p.z / LOT)); let other = select(n - 1, n + 1, fract(p.z / LOT) > 0.5);
  if (q.x > FRONT - 3.2) { d = min(d, min(facade(q, house(side, n)), facade(q, house(side, other)))); } else { d = min(d, FRONT - 1.7 - q.x); }
  let e = from_end(p.z); if (e < 8.0) { d = min(d, railway(p.x, p.y, e)); } else { d = min(d, e - 4.6); }
  let string = lamp_row(p.z);
  let high = 7.4 + 0.6 * sin(string);
  if (abs(p.y - 6.5) < 3.0) {
    d = min(d, cloth(p, vec3f(-FRONT - 1.0, high, string), vec3f(FRONT + 1.0, high, string), 1.5, 0.022));
    let o = lanterns(p); d = min(d, min(paper(o.xyz), max(length(o.xz) - 0.10, abs(abs(o.y) - 0.30) - 0.03)));
  }
  // Wires along and across, thick as ropes.
  if (p.y > 5.5 && p.y < 13.0) {
    let span = floor(p.z / 24.0) * 24.0;
    for (var k = 0; k < 3; k++) { let x = f32(k) * 0.35; d = min(d, cloth(p, vec3f(-6.1 + x, 9.6 + x, span), vec3f(-6.1 + x, 9.6 + x, span + 24.0), 0.7, 0.022)); }
    let cross_ = round(p.z / 17.0) * 17.0; d = min(d, cloth(p, vec3f(-8.0, 11.5, cross_ - 3.0), vec3f(8.0, 9.8, cross_ + 2.0), 0.6, 0.022));
    let post = round(p.z / 24.0) * 24.0; // from each pole to the houses, slack
    d = min(d, min(cloth(p, vec3f(-5.7, 10.4, post), vec3f(8.2, 7.6, post + 4.0), 0.9, 0.020), cloth(p, vec3f(-5.7, 10.0, post), vec3f(8.2, 9.2, post - 5.5), 1.2, 0.018)));
    d = min(d, min(cloth(p, vec3f(-5.7, 9.3, post), vec3f(-8.2, 6.4, post + 6.0), 0.5, 0.020), cloth(p, vec3f(-5.7, 9.1, post), vec3f(-8.0, 8.4, post - 4.0), 0.7, 0.018)));
  }
  let pole = vec2f(p.x + 5.7, p.z - round(p.z / 24.0) * 24.0);
  d = min(d, max(length(pole) - 0.13 + 0.003 * p.y, p.y - 11.0));
  d = min(d, block(vec3f(pole.x, p.y, pole.y), vec3f(0.2, 10.0, 0), vec3f(0.75, 0.06, 0.06))); d = min(d, max(length(pole - vec2f(0.0, 0.42)) - 0.24, abs(p.y - 8.6) - 0.42));
  let m = machine(p.z, side);
  if (m.y > 0.5) {
    let c = vec3f(FRONT - 0.62, 1.05, m.x); var b = block(q, c - vec3f(0, 0.15, 0), vec3f(0.33, 1.04, 0.47)) - 0.03;
    b = max(b, -block(q, c + vec3f(-0.36, 0.24, 0), vec3f(0.05, 0.58, 0.42))); b = max(b, -block(q, c + vec3f(-0.36, -0.66, 0), vec3f(0.12, 0.09, 0.30)));
    d = min(d, b);
  }
  if (q.x > FRONT - 1.4 && p.y < 2.1) {
    let h = house(side, n); if (potted(h)) { d = min(d, plants(q, h)); }
    let s = standing_sign(h, side); if (s.real) { d = min(d, block(q, s.at, s.half - 0.02) - 0.02); d = min(d, block(vec3f(q.xy, abs(q.z - s.at.z)), vec3f(s.at.x, 0.16, 0.09), vec3f(0.17, 0.025, 0.02))); d = min(d, block(q, vec3f(s.at.x, 0.19, s.at.z), vec3f(0.02, 0.06, 0.09))); }
  }
  // Boxes and bags put out for the morning.
  let place = floor(p.z / 5.3); let salt = hash3(vec3i(i32(place), i32(side), 31));
  let stand = (place + 0.3 + 0.4 * part(salt, 2u)) * 5.3; let sells = machine(stand + 0.35, side);
  if (part(salt, 1u) < 0.45 && (sells.y < 0.5 || abs(sells.x - stand - 0.35) > 1.35)) { // not where a machine is
    let c = vec3f(FRONT - 0.9, 0.38, stand);
    if (part(salt, 3u) < 0.55) { // a bin with ribs, its lid not quite on
      let o = q - c; let r = length(o.xz); let round_ = r - 0.25 - 0.02 * o.y; let rib = 0.008 * cos(atan2(o.z, o.x) * 22.0) * step(abs(o.y - 0.02), 0.27);
      d = min(d, max(round_ - rib, abs(o.y - 0.05) - 0.36) * 0.9); let lid = vec3f(o.x, o.y - 0.43 - 0.16 * o.x, o.z); let across = length(lid.xz);
      d = min(d, max(across - 0.29, abs(lid.y - 0.05 * (1.0 - across * across * 11.0)) - 0.02) * 0.9); d = min(d, max(abs(length(lid.xy - vec2f(0, 0.06)) - 0.06) - 0.012, abs(lid.z) - 0.015));
    } else { // crates of slats, one on the other
      for (var k = 0; k < 2; k++) {
        let o = q - c - vec3f(0.06 * f32(k), -0.08 + 0.33 * f32(k), 0.05 * f32(k)); let b = block(o, vec3f(0), vec3f(0.22, 0.15, 0.31));
        let slat = abs(fract(o.y / 0.10 + 0.5) - 0.5) * 0.10 - 0.034; d = min(d, max(max(b, -block(o, vec3f(0, 0.05, 0), vec3f(0.195, 0.16, 0.285))), min(slat, 0.05 - min(0.22 - abs(o.x), 0.31 - abs(o.z)) - 0.02)));
      }
    }
    // Bags, tied at the neck.
    let o = q - c - vec3f(-0.05, -0.10, 0.70); let knot = length((o - vec3f(0, 0.31, 0)) * vec3f(1.0, 0.7, 1.0)) - 0.045;
    d = min(d, soft_min(length(o * vec3f(1.0, 1.15 + 0.4 * step(o.y, 0.0), 0.92)) - 0.25 - 0.028 * noise(p * 9.0) - 0.012 * noise(p * 21.0) - 0.014 * sin(atan2(o.z, o.x) * 11.0) * smoothstep(0.0, 0.25, o.y), knot, 0.08) * 0.85);
  }
  return d;
}

// What a place is made of: 0 plaster, 0.2 metal, 0.4 what shines, 0.6 paving, 0.8 road, 1 cloth.
fn kind(p: vec3f, n: vec3f) -> f32 {
  let q = vec3f(abs(p.x), p.yz);
  if (p.y < paving(p) + 0.02) { return select(0.6, 0.8, q.x < ROAD); }
  if (abs(p.y - 6.5) < 3.0 && paper(lanterns(p).xyz) < 0.03) { return 0.4; }
  let e = from_end(p.z);
  if (e < 4.4) { return select(0.0, 0.2, p.y > 8.75); }
  let side = select(-1.0, 1.0, p.x > 0.0); let h = house(side, i32(floor((p.z - n.z * 0.05) / LOT))); let out = h.front - q.x; // a wall may stand on the line between two
  let blade_ = blade_sign(h); if (blade_.real && block(q, blade_.at, blade_.half) < 0.03) { return select(0.2, 0.4, abs(n.z) > 0.7 && all(abs(q.xy - blade_.at.xy) < blade_.half.xy - 0.075)); }
  if (p.y < 2.1 && q.x > FRONT - 1.4) {
    let s = standing_sign(h, side); if (s.real && block(q, s.at, s.half) < 0.03) { return select(0.2, 0.4, abs(n.z) > 0.7 && all(abs(q.xy - s.at.xy) < s.half.xy - 0.03)); }
    if (potted(h) && plants(q, h) < 0.03) { return 1.0; }
  }
  let board = board_sign(h); if (block(q, board.at, board.half) < 0.03) { return select(0.2, 0.4, abs(n.x) > 0.7); }
  let m = machine(p.z, side); if (m.y > 0.5 && block(q, vec3f(FRONT - 0.62, 0.98, m.x), vec3f(0.38, 1.01, 0.52)) < 0.02) { return select(0.2, 0.4, q.x > FRONT - 0.95 && abs(q.y - 1.27) < 0.61 && abs(q.z - m.x) < 0.43); }
  if (p.y < SHOP - 0.45 && p.y > 0.30 && out < -0.33 && out > -0.50 && abs(p.z - (h.from_ + h.to) * 0.5) < (h.to - h.from_) * 0.5 - 0.40) { return 0.2; } // the bars of the shop's window
  if (p.y < SHOP && out < -0.45 && out > -0.75 && abs(n.x) > 0.8 && abs(p.z - (h.from_ + h.to) * 0.5) < (h.to - h.from_) * 0.5 - 0.45) { return 0.4; }
  if (p.y > SHOP) { let w = pane(h, p.z, p.y); if (w.real && all(abs(w.at) < vec2f(1.0)) && out < -0.21 && out > -0.5) { return 0.4; } }
  if (p.y < SHOP - 0.3 && out > 0.03 && out < 1.6 && p.y > 2.3 && part(h.id, 9u) < 0.6 && abs(p.z - (h.from_ + h.to) * 0.5) < (h.to - h.from_) * 0.5 - 0.50) { return 1.0; } // the awning, not the pipe beside it
  return select(0.0, 0.2, out > 0.02);
}

// The signs' sheet: sixteen upright words in its upper half, twenty that lie below. AT is from the word's middle, in points of the
// sheet, to the right and down; how far inside the letters that is.
fn wording(n: u32, upright: bool, at: vec2f) -> f32 {
  let half = select(vec2f(255.0, 63.0), vec2f(63.0, 255.0), upright); if (any(abs(at) > half)) { return -8.0; }
  let m = select(vec2f(f32(n & 3u) * 512.0 + 256.0, 512.0 + f32(n >> 2u) * 128.0 + 64.0), vec2f(f32(n & 15u) * 128.0 + 64.0, 256.0), upright); return lettered(m + at, 1.0);
}
// How a sign is made: glass tubes on black, a lit box with dark letters, or a coloured one with white. Its ground, its letters, what it gives the street.
struct Look { tubes: bool, ground: vec3f, ink: vec3f, light: vec3f }
fn sign_look(id: u32) -> Look {
  let c = bright(id); let how = part(id, 1u);
  if (how < 0.42) { return Look(true, vec3f(0.004), c, c * 5.0); }
  if (how < 0.76) { let paper_ = select(vec3f(1.0, 0.86, 0.62), vec3f(0.86, 0.95, 1.0), (id & 1u) == 0u); return Look(false, paper_, select(vec3f(0.55, 0.01, 0.01), vec3f(0.01, 0.01, 0.02), (id & 6u) == 0u), paper_ * 6.0); }
  let deep = mix(c, vec3f(dot(c, vec3f(0.3, 0.6, 0.1))), 0.08); return Look(false, deep * deep * 0.8, select(vec3f(1.0, 0.95, 0.85), vec3f(0.05, 0.004, 0.004), dot(deep * deep, vec3f(0.3, 0.6, 0.1)) > 0.36), deep * deep * 5.0);
}
// D is how many metres inside the letters, EDGE how many from the sign's rim, ALONG where on it, in metres.
fn sign_shown(l: Look, d: f32, edge: f32, along: vec2f, wide: f32, second: vec3f) -> vec3f {
  let soft = max(wide * 0.7, 0.0015);
  if (l.tubes) { return (mix(l.ink, vec3f(1), 0.75 * smoothstep(0.0, 0.022, d)) * smoothstep(-soft, soft, d + 0.002) * 15.0 + l.ink * exp(min(d, 0.0) * 26.0) * 1.1) + tube(abs(edge - 0.055) / 0.075, second) * 0.55 + l.ink * 0.02; }
  let lamps = 0.62 + 0.38 * cos((along.y - 0.35) * 8.0) * exp(-abs(along.x) * 0.5) + 0.25 * exp(-edge * 7.0) * 0.0; let ink = smoothstep(-soft, soft, d);
  return mix(l.ground * 11.0 * (0.75 + 0.25 * lamps), l.ink * 10.0, ink) * smoothstep(0.022, 0.03, edge) * (0.7 + 0.3 * smoothstep(0.0, 0.25, edge));
}
fn bright(h: u32) -> vec3f {
  return array<vec4f, 6>(vec4f(1.0, 0.09, 0.16, 0), vec4f(0.06, 0.65, 1.0, 0), vec4f(1.0, 0.42, 0.06, 0), vec4f(1.0, 0.12, 0.62, 0), vec4f(0.10, 1.0, 0.55, 0), vec4f(1.0, 0.80, 0.45, 0))[h % 6u].rgb;
}
fn tube(d: f32, colour: vec3f) -> vec3f { return mix(colour, vec3f(1), 0.55 * (1.0 - smoothstep(0.0, 0.16, d))) * (1.0 - smoothstep(0.14, 0.24, d)) * 9.0 + colour * exp(-d * 2.4) * 0.8; }

fn home_colour(h: House) -> vec3f { return array<vec4f, 5>(vec4f(0.26, 0.27, 0.29, 0), vec4f(0.33, 0.15, 0.11, 0), vec4f(0.17, 0.23, 0.27, 0), vec4f(0.36, 0.33, 0.30, 0), vec4f(0.18, 0.19, 0.17, 0))[(h.id >> 9u) & 3u].rgb; }
fn window_light(id: u32) -> vec3f { // most are dark, until people wake
  let much = part(id, 3u); let awake = 0.42 + 0.42 * smoothstep(0.1, 0.8, morning()); if (much > awake) { return vec3f(0); }
  return smoothstep(awake, awake - 0.02, much) * mix(vec3f(1.0, 0.56, 0.24), vec3f(0.75, 0.88, 1.0), step(0.34, much)) * (0.35 + 1.1 * part(id, 4u));
}
// What is behind a shop's glass, by the word on its board: 0.1 books, 0.4 a place to eat, 0.7 goods on shelves; 2 a coffee house, 3 a cinema's hall, 4 radios and screens, 5 a bar.
fn trade_of(h: House) -> f32 { return array<vec4f, 4>(vec4f(0.4, 2.0, 0.4, 5.0), vec4f(0.7, 3.0, 0.4, 0.7), vec4f(4.0, 0.7, 0.4, 0.7), vec4f(4.0, 0.1, 2.0, 5.0))[(h.id >> 17u) & 3u][(h.id >> 15u) & 3u]; }
fn shop_light(h: House) -> vec3f {
  let t = trade_of(h); let much = 1.5 + 1.6 * part(h.id, 10u); if (t == 0.7 || t == 4.0) { return vec3f(0.80, 0.95, 1.0) * much; } if (t == 5.0) { return vec3f(1.0, 0.42, 0.22) * 1.3; } return vec3f(1.0, 0.62, 0.30) * much;
}

// What light finds that has come a long way: the colour, and what shines by itself.
// Behind the gate: the wall one never sees, which gives the street the sea's light.
const SEA = vec3f(0.10, 0.75, 1.25);
fn gated(p: vec3f) -> bool { return p.z > 158.4 && abs(p.x) < 2.7 && p.y < 6.0; }
fn coarse(p: vec3f, slope: vec3f) -> array<vec3f, 2> {
  let q = vec3f(abs(p.x), p.yz); let side = select(-1.0, 1.0, p.x > 0.0);
  if (slope.y > 0.6 && p.y < 0.6) { return array<vec3f, 2>(vec3f(0.07), vec3f(0)); }
  if (abs(p.y - 6.5) < 3.0) { let o = lanterns(p); if (length(o.xyz) < 0.55) { return array<vec3f, 2>(vec3f(0.5, 0.1, 0.05), vec3f(1.0, 0.22, 0.05) * 5.0); } }
  let h = house(side, i32(floor(p.z / LOT))); let base = home_colour(h);
  let s = blade_sign(h); if (s.real && block(q, s.at, s.half) < 0.25) { return array<vec3f, 2>(vec3f(0.1), sign_look(h.id >> 5u).light * 1.6); }
  let st = standing_sign(h, side); if (st.real && block(q, st.at, st.half) < 0.22) { return array<vec3f, 2>(vec3f(0.1), sign_look((h.id >> 5u) | 0x40000000u).light * 0.9); }
  let b = board_sign(h); if (block(q, b.at, b.half) < 0.22) { return array<vec3f, 2>(vec3f(0.1), sign_look(h.id >> 13u).light * 0.8); }
  let m = machine(p.z, side); if (m.y > 0.5 && block(q, vec3f(FRONT - 0.95, 1.27, m.x), vec3f(0.1, 0.6, 0.42)) < 0.2) { return array<vec3f, 2>(vec3f(0.3), vec3f(0.75, 0.92, 1.0) * 4.0); }
  if (gated(p)) { return array<vec3f, 2>(vec3f(0.1), SEA * 2.0); }
  let e = from_end(p.z);
  if (e < 4.4) { return array<vec3f, 2>(vec3f(0.14, 0.09, 0.07), vec3f(1.0, 0.72, 0.38) * select(0.0, 2.2, e > 2.6 && abs(p.y - 11.35) < 0.7)); }
  if (p.y < SHOP - 0.5 && q.x > h.front - 0.35) { return array<vec3f, 2>(base, shop_light(h) * 2.4); }
  let w = pane(h, p.z, p.y); if (w.real && all(abs(w.at) < vec2f(1.0)) && q.x > h.front - 0.3) { return array<vec3f, 2>(base * 0.3, window_light(hash3(vec3i(i32(w.cell.x), i32(w.cell.y), i32(h.id & 4095u)))) * 0.5); }
  return array<vec3f, 2>(base, vec3f(0));
}

// A room behind the glass that is not there: the eye's ray in a box of the window's width, its walls, a lamp, what stands about.
// A shelf of a chemist's, packed: W along it and V up in metres; boxes and bottles side by side in runs of one kind, a rail with prices.
fn wares(w: f32, v: f32, id: u32) -> vec3f {
  let high = 0.34; let level = floor(v / high); let y = v - level * high; let at = w + 0.37 * level; let run_ = floor(at / 0.62); let kind_ = hash3(vec3i(i32(run_), i32(level), i32(id & 1023u))); let u = at - run_ * 0.62;
  if (y < 0.042) { let tag = abs(fract(u / 0.155) - 0.5) * 0.155; let sale = part(kind_, 11u) > 0.72; let paper_ = select(vec3f(0.95, 0.94, 0.88), vec3f(1.0, 0.86, 0.10), sale); return mix(vec3f(0.62, 0.65, 0.68), mix(paper_, vec3f(0.55, 0.05, 0.04), step(abs(y - 0.021), 0.006) * step(tag, 0.020)), step(tag, 0.034) * step(abs(y - 0.021), 0.016)) * (0.75 + 9.0 * y); }
  let many = 4.0 + floor(5.0 * part(kind_, 6u)); let n = floor(u / 0.62 * many); let wide = 0.62 / many; let one = hash3(vec3i(i32(n), i32(level), i32(kind_ & 1023u))); let x = (u / wide - n - 0.5 + 0.05 * (part(one, 1u) - 0.5)) * 2.0; let h = y - 0.042; let tall = (0.13 + 0.13 * part(kind_, 1u)) * (0.985 + 0.02 * part(one, 2u));
  let dye = bright(kind_ >> 3u); let second = bright(kind_ >> 11u); let dark = vec3f(0.10, 0.11, 0.12) * (0.5 + 1.6 * smoothstep(0.30, 0.0, h)); let sold = part(one, 3u) > 0.94; if (h > tall || sold) { return dark; }
  let t = h / tall; let bottle = part(kind_, 7u) < 0.45; let half_ = select(0.95, select(mix(0.80, 0.34, smoothstep(0.60, 0.74, t)), 0.40, t > 0.80), bottle); if (abs(x) > half_) { return dark; }
  let b = x / half_; var c = mix(dye * 0.75 + 0.10, vec3f(0.86), step(part(kind_, 8u), 0.45));
  if (bottle) { if (t > 0.80) { c = mix(vec3f(0.9), second, step(0.5, part(kind_, 9u))) * 0.8; } else if (abs(t - 0.32) < 0.20) { c = mix(vec3f(0.92), second, step(abs(t - 0.40 - 0.05 * b), 0.05)); } return c * (1.0 - 0.72 * b * b) + 0.35 * exp(-pow((b + 0.42) * 6.0, 2.0)); }
  c = mix(c, second, step(t, 0.30 + 0.12 * b * step(0.5, part(kind_, 10u)))); let word = step(abs(t - 0.66), 0.07) * step(abs(b), 0.68) * step(0.35, fract(b * 4.0 + 0.3)); c = mix(c, select(vec3f(0.95), dye * 0.3, dot(c, vec3f(0.33)) > 0.45), word);
  c = mix(c, vec3f(0.9, 0.75, 0.15), step(length(vec2f(b + 0.5, (t - 0.42) * tall / wide * 2.0)), 0.22) * step(0.6, part(kind_, 12u))); return c * (0.80 + 0.20 * step(abs(b), 0.94)) * (0.75 + 0.30 * t);
}
fn room(at: vec3f, way: vec3f, half: vec2f, deep: f32, id: u32, light: vec3f, trade: f32) -> vec3f { // at: across, up, 0; way: across, up, inwards
  let size = vec3f(half * vec2f(1.25, 1.12), deep); let o = vec3f(at.xy, 0.0);
  let t = (sign(way) * size - o + vec3f(0, 0, size.z * 0.0)) / (way + vec3f(1e-5)); let far = min(t.x, min(t.y, (size.z) / max(way.z, 0.02)));
  let hit = o + way * far; let back = hit.z > size.z * 0.98;
  var c = mix(vec3f(0.55, 0.50, 0.44), vec3f(0.40, 0.48, 0.52), part(id, 6u)); var lamp = 0.16 + 0.55 * exp(-0.8 * length(hit - vec3f(0, size.y * 0.9, size.z * 0.4)) / size.y);
  if (hit.y > size.y * 0.97) { // tubes in rows under a ceiling of panels
    let g = abs(fract(hit.xz / vec2f(1.2, 0.6)) - 0.5); c = vec3f(0.40) * (0.75 + 0.25 * step(0.02, min(0.5 - g.x, 0.5 - g.y))); if (trade >= 0.55 && trade < 2.0) { c = mix(c, vec3f(9.0), step(abs(fract(hit.x / 1.8) - 0.5), 0.035) * step(0.08, abs(fract(hit.z / 1.5) - 0.5) * 0.9 + 0.05)); } }
  else if (hit.y < -size.y * 0.97) { let g = abs(fract(hit.xz / 0.45) - 0.5); let one = part(hash3(vec3i(vec2i(floor(hit.xz / 0.45)), 12)), 1u); c *= (0.32 + 0.16 * one) * (0.55 + 0.45 * smoothstep(0.485, 0.47, max(g.x, g.y))); }
  else if (back || abs(hit.x) > size.x * 0.97) { // shelves with things on them
    // Boards with a lamp under each, and goods that come in rows of the same.
    let v = hit.y / (0.36 + 0.14 * part(id, 12u)); let level = i32(floor(v)); let broad = select(hit.z, hit.x, back) * 1.1 + part(hash3(vec3i(level, 3, i32(id & 1023u))), 0u);
    let kind_ = hash3(vec3i(i32(floor(broad)), level, i32(id & 1023u))); let u = fract(broad) * floor(4.0 + 9.0 * part(kind_, 6u));
    let one = hash3(vec3i(i32(floor(u)), level, i32(kind_ & 1023u))); let y = fract(v); let x = abs(fract(u) - 0.5);
    let tall = (0.30 + 0.45 * part(kind_, 1u)) * (0.92 + 0.12 * part(one, 1u)); let neck = select(0.40, 0.17, part(kind_, 7u) < 0.45 && y > tall * 0.62);
    let stands = step(0.09, y) * step(y, tall) * step(x, neck) * step(part(one, 2u), 0.93) * step(part(kind_, 8u), 0.85);
    let tone = mix(vec3f(0.62, 0.50, 0.36), vec3f(part(kind_, 2u), part(kind_, 3u), part(kind_, 4u)), 0.45) * (0.25 + 0.8 * part(kind_, 5u)) * (0.85 + 0.3 * part(one, 3u));
    let label = step(abs(y - tall * 0.36), tall * 0.13) * step(0.4, part(kind_, 9u));
    c = mix(c * 0.38, mix(tone, vec3f(0.75, 0.70, 0.60), label * 0.7) * (1.15 - 0.8 * x * x * 4.0 * 0.5), stands);
    let gleam = pow(max(1.0 - abs(x - 0.10) * 9.0, 0.0), 2.0) * stands; c = c * (1.0 - 0.55 * smoothstep(0.55, 1.0, x / max(neck, 0.05)) * stands) + 0.22 * gleam * (1.0 - label); // round, with a light on the shoulder
    let ticket = step(abs(fract(broad * 2.6) - 0.5), 0.17) * step(0.02, y) * step(y, 0.08); let rail = mix(vec3f(0.55, 0.52, 0.47), mix(vec3f(1.5, 1.4, 1.1), vec3f(1.6, 0.25, 0.12), step(0.7, part(kind_, 11u))), ticket);
    c = select(c, rail, y < 0.09) * (0.45 + 0.75 * smoothstep(0.1, 1.0, y) + 0.35 * step(y, 0.09));
    let w = select(hit.z, hit.x, back);
    if (trade < 0.30) { // books, spine by spine
      let shelf = hit.y / 0.34; let row_ = i32(floor(shelf)); let s = w * 26.0 + 5.0 * noise(vec3f(w * 3.0, f32(row_) * 7.1, 0.5)); let spine = hash3(vec3i(i32(floor(s)), row_, i32(id & 1023u))); let up = fract(shelf);
      let full = step(0.08, up) * step(up, 0.60 + 0.28 * part(spine, 1u)) * step(0.10, fract(s)) * step(part(hash3(vec3i(i32(floor(s / 9.0)), row_, 5)), 2u), 0.9);
      let dye = mix(vec3f(0.45, 0.30, 0.18), vec3f(part(spine, 2u), part(spine, 3u) * 0.8, part(spine, 4u) * 0.7), 0.5) * (0.3 + 0.7 * part(spine, 5u)); let band = step(abs(up - 0.45), 0.03) * step(0.5, part(spine, 6u));
      c = mix(vec3f(0.10, 0.06, 0.04), mix(dye, vec3f(0.8, 0.65, 0.3), band), full); if (up < 0.08) { c = vec3f(0.30, 0.18, 0.10); }
    } else if (trade < 0.55) { // a place to eat: slips of paper over a wooden wall, a counter
      let slip = vec2f(fract(w / 0.34) - 0.5, (hit.y - 0.55 * size.y) / 0.42); let note = hash3(vec3i(i32(floor(w / 0.34)), 2, i32(id & 1023u)));
      let ink = step(abs(slip.x), 0.10) * step(0.3, fract(slip.y * 5.0 + part(note, 1u))) * step(abs(slip.y), 0.36) * step(part(hash3(vec3i(i32(floor(slip.x * 22.0)), i32(floor(slip.y * 15.0)), i32(note & 255u))), 1u), 0.6);
      c = mix(vec3f(0.36, 0.19, 0.09), vec3f(0.26, 0.13, 0.06), step(0.5, fract(w / 0.18))); c = mix(c, mix(vec3f(0.85, 0.78, 0.60), vec3f(0.10, 0.02, 0.02), ink), step(abs(slip.x), 0.36) * step(abs(slip.y), 0.5));
      if (hit.y < -0.25 * size.y) { c = vec3f(0.20, 0.09, 0.045) * (1.0 + 1.5 * step(abs(hit.y + 0.27 * size.y), 0.03)); }
    } else if (trade == 2.0) { // panels of wood below, plaster and a few framed prints over them, a board with what there is today
      let up = hit.y + 0.22 * size.y; let lit_ = 0.55 + 0.75 * exp(-2.2 * pow(fract(w / 1.9 + 0.5) - 0.5, 2.0) * 6.0) * smoothstep(-0.2, 0.9, up);
      let panel = abs(vec2f((fract(w / 0.62) - 0.5) * 0.62, up + 0.45 * size.y - 0.05)) - vec2f(0.24, 0.36 * size.y); let edge_ = max(panel.x, panel.y);
      let wood = vec3f(0.17, 0.075, 0.032) * (0.75 + 0.5 * noise(vec3f(w * 31.0, hit.y * 1.6, 0.5))) * (1.0 - 0.55 * smoothstep(0.014, 0.0, abs(edge_)) + 0.45 * smoothstep(0.012, 0.0, abs(edge_ - 0.016)));
      let plaster = vec3f(0.50, 0.38, 0.23) * lit_ * (0.92 + 0.16 * noise(vec3f(w * 1.7, hit.y * 1.7, 3.0)));
      c = mix(plaster, wood, step(up, 0.0)); c = mix(c, vec3f(0.26, 0.12, 0.05) * (1.0 + step(0.0, up)), step(abs(up), 0.035));
      let cell = floor(w / 1.9); let n = hash3(vec3i(i32(cell), 6, i32(id & 1023u))); let many = part(n, 9u); let half_ = select(vec2f(0.17, 0.23), vec2f(0.34, 0.24), many < 0.5) * (0.8 + 0.35 * part(n, 1u)); let o = vec2f((fract(w / 1.9) - 0.5) * 1.9 - 0.3 * (part(n, 2u) - 0.5), hit.y - 0.24 * size.y); let e = max(abs(o.x) - half_.x, abs(o.y) - half_.y);
      c *= 1.0 - 0.45 * smoothstep(0.05, 0.0, e) * step(0.0, e) * step(o.y, half_.y);
      if (e < 0.0) {
        if (many > 0.78) { c = vec3f(0.025, 0.032, 0.028); let line = floor((o.y + half_.y) / 0.062); let t = fract((o.y + half_.y) / 0.062); c = mix(c, vec3f(0.55, 0.52, 0.45), step(abs(t - 0.5), 0.17) * step(abs(o.x + 0.03 * line * 0.2), half_.x * (0.45 + 0.4 * part(hash3(vec3i(i32(line), 4, i32(n & 255u))), 1u))) * step(0.42, fract(o.x * 31.0 + sin(line * 7.0) + 0.6 * sin(o.x * 90.0)))); }
        else { let u = o / half_; let ground = 0.18 * noise(vec3f(u.x * 1.6, f32(n & 31u), 1.0)) - 0.15; let far_ = ground + 0.22 + 0.25 * noise(vec3f(u.x * 2.7 + 5.0, f32(n & 31u), 2.0)); let tone = vec3f(0.34, 0.30, 0.22) + 0.25 * (vec3f(part(n, 3u), part(n, 4u), part(n, 5u)) - 0.5);
          var f = mix(tone * 1.9, tone * vec3f(1.2, 1.5, 1.9), smoothstep(0.0, 1.0, u.y + 0.2 * noise(vec3f(u * vec2f(1.5, 4.0), 7.0)))); f = mix(f, tone * vec3f(0.65, 0.80, 0.95), smoothstep(0.03, -0.03, u.y - far_)); f = mix(f, tone * vec3f(0.55, 0.50, 0.30) * (0.8 + 0.5 * noise(vec3f(u * 9.0, 2.0))), smoothstep(0.02, -0.02, u.y - ground)); f = mix(f, vec3f(0.9, 0.55, 0.25), smoothstep(0.02, 0.0, length(o - vec2f(0.3 * half_.x, 0.45 * half_.y)) - 0.025) * step(0.5, part(n, 7u)));
          c = select(f * 0.8, vec3f(0.62, 0.58, 0.50), max(abs(u.x) * half_.x - half_.x, abs(u.y) * half_.y - half_.y) > -0.055); } // behind a mount
        if (e > -0.020) { c = vec3f(0.07, 0.040, 0.020) * (1.0 + 2.0 * step(-0.006, e)); }
      }
    } else if (trade == 3.0) { // a red curtain, and what is shown, in lit frames
      c = vec3f(0.42, 0.018, 0.022) * (0.45 + 0.55 * pow(0.5 + 0.5 * sin(w * 24.0 + sin(hit.y * 1.3)), 0.7)); let cell = (fract(w / 1.7) - 0.5) * 1.7; let n = hash3(vec3i(i32(floor(w / 1.7)), 8, i32(id & 1023u))); let o = vec2f(cell, hit.y - 0.05); let e = max(abs(o.x) - 0.44, abs(o.y) - 0.64);
      if (e < 0.06) { c = vec3f(0.5, 0.33, 0.10) * (0.5 + 3.0 * step(abs(fract((o.x + o.y) / 0.11) - 0.5), 0.2)); } if (e < 0.0) {
        let dye = bright(n); let far_ = mix(dye * 0.25, dye.zxy, smoothstep(-0.6, 0.6, o.y + 0.25 * sin(o.x * 5.0 + f32(n & 7u)))); let face = length((o - vec2f(0.12 * (part(n, 2u) - 0.5) * 2.0, 0.12)) * vec2f(1.2, 1.0)); let neck = max(abs(o.x) - 0.24 - 0.3 * max(-0.1 - o.y, 0.0), o.y + 0.10);
        var f = mix(far_, vec3f(0.02), step(min(face - 0.20, neck), 0.0)); f = mix(f, vec3f(0.95, 0.9, 0.7), step(abs(o.y + 0.48), 0.055) * step(abs(o.x), 0.34) * step(0.25, fract(o.x * 9.0))); f = mix(f, dye.yzx, step(abs(o.y + 0.36), 0.022) * step(abs(o.x), 0.28)); c = f * 3.4; }
    } else if (trade == 4.0) { // sets on every shelf, each with its own picture
      let row = floor(hit.y / 0.66); let wide_ = select(0.80, 1.16, (i32(row) & 1) == 0); let cell = vec2f(wide_, 0.66); let shift = 0.31 * row; let g = vec2f(floor((w + shift) / wide_), row); let o = (fract(vec2f((w + shift) / wide_, hit.y / 0.66)) - 0.5) * cell; let n = hash3(vec3i(vec2i(g), i32(id & 1023u)));
      let half_ = vec2f(wide_ * 0.5 - 0.055 - 0.05 * part(n, 3u), 0.235); let e = max(abs(o.x) - half_.x, abs(o.y - 0.015) - half_.y); let board = step(o.y, -0.285); let old = part(n, 4u) < 0.35;
      c = mix(vec3f(0.030, 0.032, 0.038) * (0.6 + 1.2 * smoothstep(0.33, -0.28, o.y)), vec3f(0.30, 0.31, 0.33), board); let tag = max(abs(o.x - 0.6 * half_.x) - 0.075, abs(o.y + 0.300) - 0.028); c = mix(c, mix(vec3f(1.3, 1.1, 0.12), vec3f(0.7, 0.03, 0.02), step(abs(o.y + 0.300), 0.012) * step(0.3, fract(o.x * 38.0))), step(tag, 0.0));
      if (e < 0.0) { c = select(vec3f(0.022), select(vec3f(0.13, 0.07, 0.035), vec3f(0.19, 0.19, 0.20), part(n, 5u) < 0.5), old) * (0.8 + 0.6 * step(-0.012, e)); let sh = half_ - select(vec2f(0.022, 0.026), vec2f(0.075, 0.045), old); let at_ = vec2f(o.x + select(0.0, 0.045, old), o.y - 0.02); let u = at_ / sh; if (max(abs(u.x), abs(u.y)) < 1.0) {
        let t = now() * (0.5 + 0.5 * part(n, 1u)); let on = floor(t * 0.22 + part(n, 2u) * 7.0); let m = hash3(vec3i(i32(on), i32(n & 7u), 4)); let show = m % 7u; let mood = mix(vec3f(0.75, 0.80, 0.90), vec3f(1.0, 0.72, 0.50), part(m, 3u)); let side_ = u.x * sh.x / sh.y; let sweep = noise(vec3f(u.x * 2.0 + t * 0.3, u.y * 2.5, f32(m & 63u))); var f = vec3f(0);
        switch (show) {
          case 0u: { let line = fract(side_ * 0.8 + 0.3 * u.y + t * 0.05); f = vec3f(0.05, 0.30, 0.07) * (0.85 + 0.3 * step(0.5, line)); f = mix(f, vec3f(0.7), step(abs(u.y - 0.2 * side_ - 0.1), 0.02)); for (var k = 0; k < 4; k++) { let who = vec2f(sin(t * (0.7 + 0.2 * f32(k)) + f32(k) * 2.1), 0.5 * cos(t * 0.6 + f32(k) * 1.7)); f = mix(f, select(vec3f(0.8, 0.05, 0.04), vec3f(0.85), (k & 1) == 0), step(length((vec2f(side_, u.y) - who) * vec2f(1.6, 0.8)), 0.09)); } } // a match
          case 1u, 2u: { let bob = 0.02 * sin(t * 5.0); let head = length(vec2f(side_ + 0.15, u.y - 0.12 - bob) * vec2f(1.25, 1.0)); let hair = length(vec2f(side_ + 0.15, u.y - 0.22 - bob) * vec2f(1.1, 1.0)); f = mix(vec3f(0.04, 0.10, 0.28), vec3f(0.10, 0.30, 0.55), 0.5 + 0.5 * sweep + 0.3 * u.x); f = mix(f, vec3f(0.05, 0.05, 0.09) + 0.35 * step(abs(side_ + 0.15), 0.06), step(max(abs(side_ + 0.15) - 0.42 - 0.3 * (-0.3 - u.y), u.y + 0.28), 0.0)); f = mix(f, vec3f(0.03, 0.02, 0.02), step(hair, 0.36)); f = mix(f, vec3f(0.62, 0.40, 0.29) * (0.8 + 0.4 * u.x), step(head, 0.30)); f = mix(f, mix(vec3f(0.75, 0.05, 0.05), vec3f(0.9), step(0.4, fract(side_ * 9.0)) * step(abs(u.y + 0.72), 0.06)), step(abs(u.y + 0.72), 0.14)); } // the news
          case 3u: { let waves = u.y + 0.05 + 0.04 * sin(side_ * 9.0 + t * 2.0) * step(u.y, 0.0); f = mix(mix(vec3f(0.75, 0.42, 0.22), vec3f(0.12, 0.20, 0.42), smoothstep(0.0, 0.9, u.y)), vec3f(0.03, 0.10, 0.16) + vec3f(0.7, 0.4, 0.2) * smoothstep(0.35, 0.0, abs(side_)) * step(0.3, fract(u.y * 9.0 + sweep * 2.0)), step(waves, 0.0)); f = mix(f, vec3f(1.6, 0.9, 0.4), step(length(vec2f(side_, u.y - 0.12)), 0.17) * step(0.0, waves)); } // the sea at evening
          case 4u: { let tower = part(hash3(vec3i(i32(floor(side_ * 5.0 + t * 0.4)), 3, 1)), 1u); f = mix(vec3f(0.08, 0.05, 0.14) + 0.1 * u.y, vec3f(0.015) + vec3f(0.9, 0.6, 0.25) * step(0.6, fract(side_ * 20.0 + t * 1.6)) * step(0.5, fract(u.y * 9.0)) * step(0.4, sweep + 0.5), step(u.y, tower * 1.2 - 0.6)); } // a town by night
          case 5u: { let d = length(vec2f(side_ - 0.1, u.y + 0.1)); f = mix(vec3f(0.30, 0.05, 0.02), vec3f(0.75, 0.55, 0.35), smoothstep(-0.3, 0.6, sweep + u.y * 0.5)); f = mix(f, vec3f(0.8, 0.8, 0.76), step(d, 0.62)); f = mix(f, vec3f(0.42, 0.20, 0.06) * (1.0 + 0.8 * noise(vec3f(u * 9.0, 1.0))), step(d, 0.50)); f = mix(f, vec3f(0.75, 0.55, 0.12), step(length(vec2f(side_ - 0.25, u.y)), 0.16)); } // a bowl of noodles
          default: { f = mood * (0.35 + 0.6 * sweep) * mix(vec3f(0.35, 0.55, 0.30), vec3f(0.6, 0.8, 1.0), smoothstep(-0.2, 0.3, u.y + 0.4 * sweep)); }
        }
        c = f * (0.90 + 0.10 * sin(at_.y * 700.0)) * 4.6 * (1.0 - 0.25 * dot(u, u) * f32(old)) + 0.10 * smoothstep(0.3, 1.2, u.x + u.y); } }
    } else if (trade == 5.0) { // bottles before a lit wall
      c = mix(vec3f(1.6, 0.70, 0.18) * (0.5 + 0.9 * smoothstep(0.1, 1.0, y)), tone * vec3f(0.9, 0.5, 0.25), stands); if (y < 0.09) { c = vec3f(0.05, 0.02, 0.01); } if (hit.y < -0.25 * size.y || hit.y > 0.62 * size.y) { c = vec3f(0.07, 0.025, 0.015); }
    } else if (trade > 0.94) { c = vec3f(0.30, 0.27, 0.24); }
  }
  if (trade == 0.7) { // a chemist's: white, bright, its shelves full, and an aisle of lower ones across the middle
    lamp = 0.62 + 0.25 * hit.y / size.y; var shelf = vec2f(select(hit.z, hit.x, back), hit.y + size.y); var which = id; var full = abs(hit.y) < size.y * 0.97; var dim = 0.85;
    if (full && hit.y > size.y * 0.62) { full = false; c = mix(vec3f(0.75, 0.80, 0.80), bright(id >> 7u) * 0.8, step(abs(hit.y - size.y * 0.80), size.y * 0.07)); }
    for (var k = 0; k < 2; k++) { let a = o + way * (size.z * select(0.62, 0.34, k == 1) / max(way.z, 0.05)); let y = a.y + size.y; let gap = abs(a.x + select(0.35, -0.55, k == 1) * half.x) - 0.42;
      if (a.z < hit.z && y < select(1.52, 1.18, k == 1) && gap > 0.0 && abs(a.x) < half.x * 1.05) { full = gap >= 0.03 && y <= select(1.49, 1.15, k == 1); shelf = vec2f(a.x + 3.7 * f32(k + 1), y); which = id ^ u32(k + 5); dim = 1.0; c = vec3f(0.80); lamp = 0.72; } }
    if (full) { c = wares(shelf.x, shelf.y, which) * dim; }
  }
  // A lamp or two on its cord elsewhere, and what it lights round it.
  if (trade < 0.30 || (trade >= 0.55 && trade != 0.7 && trade != 3.0 && trade != 4.0)) {
    let near_ = o + way * (size.z * 0.42 / max(way.z, 0.05)); let many = select(1.0, 2.0, half.x > 2.0); let apart = half.x * 2.0 / many;
    let l = vec2f(near_.x - (floor(near_.x / apart + 0.5 * many) + 0.5 - 0.5 * many) * apart, near_.y - 0.55 * size.y);
    let to = vec3f(hit.x - near_.x + l.x, hit.y - 0.5 * size.y, hit.z - 0.42 * size.z); let warm = 1.6 / (0.35 + dot(to, to)); c *= vec3f(1.0) + warm * vec3f(1.3, 0.85, 0.45);
    if (near_.z < hit.z && abs(near_.x) < half.x) { c = mix(c, vec3f(0.01), step(abs(l.x), 0.007) * step(0.0, l.y)); let bulb = 1.0 - smoothstep(0.0, 0.02, length(l * vec2f(1.0, 1.2)) - 0.10); c = mix(c, vec3f(22.0, 14.0, 7.0), bulb); }
  }
  // Lamps hang in a row where one eats.
  let plane = o + way * (size.z * 0.35 / max(way.z, 0.05));
  if (trade >= 0.30 && trade < 0.55 && plane.z < hit.z) {
    let l = vec2f(plane.x - round(plane.x / 1.1) * 1.1, plane.y - 0.42 * size.y); let shade_ = length(l * vec2f(1.0, 1.5)) - 0.15;
    if (abs(plane.x) < half.x * 1.05) { c = mix(c, vec3f(0.02), step(abs(l.x), 0.008) * step(0.0, l.y)); c = mix(c, vec3f(1.6, 1.1, 0.7) * (1.6 - 3.0 * abs(l.x)), 1.0 - smoothstep(0.0, 0.02, shade_)); lamp += 1.2 * exp(-dot(l, l) * 5.0); }
  }
  // Tables with their chairs, a cup and a small lamp on each; in the bar a counter with its stools.
  if (trade == 2.0 || trade == 5.0 || trade == 0.4) {
    let a = o + way * (size.z * 0.30 / max(way.z, 0.05)); let pitch = select(1.9, 0.72, trade != 2.0); let n = hash3(vec3i(i32(floor(a.x / pitch)), 9, i32(id & 1023u))); let q = vec2f((fract(a.x / pitch) - 0.5) * pitch, a.y + size.y); let floor_ = -0.05;
    if (abs(a.x) < half.x * 1.1 && a.z < hit.z) {
      var d = 9.0; if (trade == 2.0) {
        d = max(abs(q.x) - 0.36, abs(q.y - 0.74) - 0.018); d = min(d, max(abs(q.x) - 0.025, max(q.y - 0.74, floor_ - q.y))); let chair = vec2f(abs(q.x) - 0.56, q.y); d = min(d, max(abs(chair.x - 0.02 * chair.y) - 0.018, max(chair.y - 0.92, -chair.y))); d = min(d, max(abs(chair.x + 0.17) - 0.18, abs(chair.y - 0.45) - 0.02)); d = min(d, max(abs(chair.x + 0.33) - 0.014, abs(chair.y - 0.22) - 0.22));
        d = min(d, max(abs(q.x - 0.12) - 0.032, abs(q.y - 0.79) - 0.03));
      } else { d = min(max(abs(q.x) - 0.16, abs(q.y - 0.66) - 0.035), max(abs(q.x) - 0.018, abs(q.y - 0.32) - 0.32)); d = min(d, max(abs(q.x) - 0.11, abs(q.y - 0.02) - 0.02)); if (a.y + size.y < 1.02) { let front = max(abs(q.y - 0.5) - 0.52, 0.0); if (d > 0.0) { c = vec3f(0.16, 0.065, 0.03) * (0.8 + 0.2 * step(0.06, fract(a.x / 0.3))) + 0.12 * step(0.96, q.y) + front; } } }
      let shade_ = vec3f(0.115, 0.058, 0.030) * (0.55 + 0.7 * smoothstep(0.0, 1.0, q.y) + 1.6 * smoothstep(0.72, 0.76, q.y) * step(q.y, 0.77));
      if (part(n, 1u) < 0.62) { // somebody: hair, a face to the table, shoulders, an arm on it
        let flip = select(1.0, -1.0, part(n, 3u) < 0.5); let o = vec2f((q.x - select(0.43, 0.0, trade != 2.0) * flip) * -flip, q.y); let lean = o - vec2f(0.07 * max(o.y - 0.5, 0.0), 0.0); let dye = mix(vec3f(0.12, 0.13, 0.16), vec3f(part(n, 4u), part(n, 5u), part(n, 6u)) * 0.45, 0.65); let glow_ = 0.55 + 0.9 * smoothstep(-0.22, 0.20, lean.x) * exp(-abs(q.y - 0.95) * 1.2);
        let head = length((lean - vec2f(0.045, 1.215)) * vec2f(1.22, 1.0)) - 0.108; let jaw = length(lean - vec2f(0.075, 1.165)) - 0.062; let hair = min(length((lean - vec2f(0.012, 1.245)) * vec2f(1.05, 1.0)) - 0.122, max(length((lean - vec2f(-0.055, 1.14)) * vec2f(1.0, 0.65)) - 0.085, lean.x - 0.01) + 0.2 * step(0.5, part(n, 7u)));
        let wide = 0.155 + 0.03 * sin((o.y - 0.5) * 5.0); let body = max(length(max(abs(lean - vec2f(-0.01, 0.78)) - vec2f(wide - 0.09, 0.20), vec2f(0))) - 0.09, 0.42 - o.y); let arm = min(rod(vec3f(lean, 0), vec3f(-0.02, 0.98, 0), vec3f(0.06, 0.80, 0), 0.050), rod(vec3f(lean, 0), vec3f(0.06, 0.80, 0), vec3f(0.27, 0.80, 0), 0.036));
        let legs = min(rod(vec3f(o, 0), vec3f(0.0, 0.50, 0), vec3f(0.30, 0.52, 0), 0.075), rod(vec3f(o, 0), vec3f(0.31, 0.50, 0), vec3f(0.29, 0.05, 0), 0.050)); let flesh = vec3f(0.42, 0.25, 0.165);
        c = mix(c, vec3f(0.035, 0.036, 0.045) * glow_, smoothstep(0.006, 0.0, legs)); c = mix(c, dye * glow_ * (0.85 + 0.3 * noise(vec3f(o * vec2f(17.0, 9.0), 2.0))), smoothstep(0.006, 0.0, body)); c = mix(c, flesh * glow_, smoothstep(0.006, 0.0, min(rod(vec3f(lean, 0), vec3f(0, 1.0, 0), vec3f(0.02, 1.12, 0), 0.045), jaw)));
        c = mix(c, flesh * glow_ * (0.8 + 2.2 * max(lean.x, 0.0)), smoothstep(0.006, 0.0, head)); c = mix(c, vec3f(0.030, 0.020, 0.014) * (0.7 + glow_), smoothstep(0.006, 0.0, max(hair, min(lean.x * 1.0 - 0.055, 0.0) + 0.0 + (lean.x - 0.055) * step(0.055, lean.x) - 0.04 * step(1.28, o.y)))); c = mix(c, dye * glow_ * 1.25, smoothstep(0.006, 0.0, arm)); c = mix(c, flesh * glow_ * 1.2, smoothstep(0.006, 0.0, length(lean - vec2f(0.29, 0.805)) - 0.034));
      }
      c = mix(shade_, c, smoothstep(-0.004, 0.008, d));
      if (trade == 2.0) { let l = vec2f(q.x + 0.10, q.y - 0.92); c += vec3f(1.0, 0.45, 0.15) * 0.35 * exp(-dot(l, l) * 14.0); if (max(abs(l.x) - 0.05 - 0.25 * (0.06 - l.y), abs(l.y) - 0.055) < 0.0) { c = vec3f(5.0, 3.0, 1.3); } }
    }
  }
  // Somebody, or a plant, as a shape against the light.
  let near = o + way * (deep * 0.45 / max(way.z, 0.05)); let x = near.x - (part(id, 8u) - 0.5) * half.x * 1.2;
  let head = length(vec2f(x, near.y - 0.25 * half.y)) - 0.13; let body = length(max(abs(vec2f(x, near.y + 0.62 * half.y)) - vec2f(0.13, 0.55 * half.y), vec2f(0))) - 0.12;
  let someone = (1.0 - smoothstep(0.0, 0.03, min(head, body))) * step(part(id, 9u), select(0.4, -1.0, trade == 2.0 || trade == 5.0));
  return c * light * lamp * (1.0 - 0.9 * someone);
}
// What a machine has to sell, behind its glass: four shelves of cans and bottles, a price under each and a button that glows.
fn goods(at: vec3f, way: vec3f, id: u32, wide: f32) -> vec3f { // at: across and up from the window's middle; way: across, up, inwards
  let back = at.xy + way.xy / max(way.z, 0.03) * 0.10; let near = at.xy + way.xy / max(way.z, 0.03) * 0.035;
  let glow = vec3f(0.85, 0.95, 1.0); var c = glow * (2.6 + 1.6 * exp(-abs(back.y - 0.55) * 5.0));
  let row = floor((near.y + 0.58) / 0.29); let y = near.y + 0.58 - row * 0.29; let u = near.x / 0.105; let n = floor(u); let x = (u - n - 0.5) * 0.105;
  if (abs(near.x) < 0.42 && y > 0.062) {
    let one = hash3(vec3i(i32(floor(n * 0.5)), i32(row), i32(id & 255u))); let bottle = part(one, 1u) < 0.4 && row > 0.5; let v = (y - 0.062) / select(0.125, 0.185, bottle);
    let r = select(0.034 * (1.0 - 0.18 * smoothstep(0.90, 1.0, v) - 0.10 * (1.0 - smoothstep(0.0, 0.06, v))), mix(0.032, 0.012, smoothstep(0.62, 0.84, v)), bottle);
    let e = r - abs(x); if (v < 1.0 && e > 0.0) {
      let bend = x / r; let dye = bright(one >> 3u); let tint = select(dye, select(vec3f(0.9), vec3f(0.12, 0.07, 0.04), part(one, 5u) < 0.4), part(one, 4u) < 0.35);
      var t = mix(tint, vec3f(0.95), step(abs(v - 0.42 - 0.10 * sin(bend * 2.0) * step(part(one, 7u), 0.5)), 0.10) * 0.85); if (bottle && v > 0.86) { t = vec3f(0.9); } if (!bottle && v > 0.93) { t = vec3f(0.6); }
      c = t * (1.0 - 0.75 * bend * bend) * 3.2 + vec3f(1.6) * exp(-pow((bend + 0.45) * 7.0, 2.0)); }
  }
  let tag = vec2f(abs(x), y - 0.030); if (y < 0.060) { c = vec3f(0.30, 0.32, 0.34); if (tag.x < 0.036 && abs(tag.y - 0.012) < 0.011) { c = vec3f(3.0, 2.9, 2.6) * (1.0 - 0.8 * step(tag.x, 0.022) * step(abs(tag.y - 0.012), 0.005)); }
    if (length(vec2f(x, tag.y + 0.014) * vec2f(0.5, 1.0)) < 0.008) { c = select(vec3f(0.1, 0.5, 5.0), vec3f(6.0, 0.4, 0.2), part(hash3(vec3i(i32(n), i32(row), 9)), 1u) < 0.2); } }
  return c * 0.75;
}
// A bill of 28 by 40 centimetres: a ground, a figure or a sun on it, a word, small print; its corners torn. How much of it is there comes last.
fn bill(o: vec2f, id: u32, wide: f32, torn: f32) -> vec4f {
  let half = vec2f(0.14, 0.20); let edge = min(half.x - abs(o.x), half.y - abs(o.y)) - max(torn + 0.02, 0.0) * 0.10; if (edge < 0.0) { return vec4f(0); }
  let ink = bright(id >> 3u) * vec3f(0.55, 0.42, 0.45); let paper_ = mix(vec3f(0.74, 0.70, 0.60), mix(vec3f(0.35), ink, 0.6), step(0.55, part(id, 4u))); let u = o / half; var c = paper_ * (0.92 + 0.25 * torn);
  let how = part(id, 5u); let second = mix(vec3f(0.22, 0.20, 0.18), bright(id >> 9u).zxy, 0.45) * 0.42; // print that has stood in the rain
  if (how < 0.4) { c = mix(c, second, smoothstep(wide * 1.5, 0.0, length(o - vec2f(0.03, 0.05)) - 0.075)); c = mix(c, vec3f(0.03), step(abs(u.y + 0.12 + 0.18 * sin(u.x * 3.0)), 0.05)); }
  else if (how < 0.7) { let head = length((o - vec2f(0.0, 0.075)) * vec2f(1.15, 1.0)) - 0.045; let bust = max(abs(o.x) - 0.045 - 0.42 * max(0.045 - o.y, 0.0), abs(o.y + 0.02) - 0.055); c = mix(c, vec3f(0.04, 0.03, 0.03), step(min(head, bust), 0.0)); c = mix(c, second, step(0.0, -o.y - 0.075) * step(-o.y, 0.165)); }
  else { c = mix(c, second, step(0.5, fract((u.x + u.y) * 2.2))); c = mix(c, paper_, step(abs(u.y - 0.1), 0.36)); }
  let word = wording(id >> 13u, false, vec2f(o.x, -(o.y - select(0.045, -0.115, how < 0.7))) / 0.00105) * 0.00105; c = mix(c, select(vec3f(0.04, 0.01, 0.01), vec3f(0.62, 0.58, 0.50), how < 0.7), smoothstep(-wide, wide, word));
  c = mix(c, vec3f(0.05), 0.7 * step(u.y, -0.80) * step(-0.95, u.y) * step(0.45, fract(u.x * 14.0 + 3.0 * floor(u.y * 30.0))) * step(abs(u.x), 0.85));
  return vec4f(c * 0.8, smoothstep(0.0, max(wide, 0.001), edge));
}
// What lies on the ground: a strip of ribbed yellow for those who do not see, leaves the rain has brought down, gum, a slip of paper. Its colour and how much of it covers; its slope.
struct Strewn { dye: vec4f, slope: vec2f }
fn strewn(p: vec3f, road: bool, worn: f32, wide: f32) -> Strewn {
  var on = Strewn(vec4f(0), vec2f(0)); let x = abs(p.x);
  if (!road && x > 5.25 && x < 5.57) {
    let u = x - 5.26; let block_ = floor(p.z / 0.30); let v = p.z - block_ * 0.30; let stop = (i32(block_) % 19) == 0; let joint = min(min(u, 0.30 - u), min(v, 0.30 - v));
    let g = select(vec2f(u - 0.0375, 0.0), vec2f(u - 0.03, v - 0.03), stop); let pitch = select(vec2f(0.075, 1.0), vec2f(0.06), stop); let o = g - round(g / pitch) * pitch; let long = select(abs(v - 0.15) - 0.125, 0.0, stop);
    let d = select(max(abs(o.x) - 0.013, long), length(o) - 0.013, stop); let rim = smoothstep(0.007, 0.002, abs(d - 0.002)) * (1.0 - smoothstep(0.002, 0.008, wide));
    on.dye = vec4f(vec3f(0.46, 0.30, 0.025) * (0.72 + 0.9 * (worn + 0.25)) * select(0.80, 1.15, d < 0.0), 0.92 * smoothstep(0.30, 0.12, worn) * smoothstep(0.0, 0.004, joint)); on.slope = normalize(o + 1e-5) * vec2f(sign(p.x), 1.0) * rim * 0.9;
  }
  if (!road && wide < 0.02) { let g = p.xz / 0.37; let id = hash3(vec3i(vec2i(floor(g)), 71)); let d = length((fract(g) - 0.3 - 0.4 * vec2f(part(id, 1u), part(id, 2u))) * 0.37) - 0.008 - 0.012 * part(id, 3u); if (part(id, 4u) < 0.42) { on.dye = mix(on.dye, vec4f(vec3f(0.018), 1.0), 0.5 * smoothstep(max(0.004, wide), 0.0, d)); } }
  let drift = select(0.05 + 0.24 * smoothstep(ROAD + 0.5, ROAD + 0.22, x) + 0.16 * smoothstep(6.3, 7.1, x), 0.015 + 0.40 * smoothstep(ROAD - 0.9, ROAD - 0.1, x), road) * (0.10 + 2.3 * smoothstep(0.0, 0.42, noise(vec3f(p.x * 0.55, 2.0, p.z * 0.31)) + 0.35 * noise(vec3f(p.x * 2.1, 4.0, p.z * 1.7))));
  for (var k = 0; k < 3; k++) {
    let size = 0.105 + 0.035 * f32(k); let g = p.xz / size + f32(k) * 13.7; let id = hash3(vec3i(vec2i(floor(g)), 81 + k)); if (part(id, 1u) > drift * 1.3) { continue; }
    let a = part(id, 2u) * 6.28; let o0 = (fract(g) - 0.5 - (vec2f(part(id, 3u), part(id, 4u)) - 0.5) * 0.4) * size; let o = vec2f(o0.x * cos(a) + o0.y * sin(a), o0.y * cos(a) - o0.x * sin(a)); let long = 0.017 + 0.014 * part(id, 5u); let kind_ = part(id, 6u);
    var d = 0.0; var vein = 0.0; if (kind_ < 0.6) { let q = o + vec2f(0.0, long * 0.7); let r = length(q); let t = atan2(q.x, q.y); d = max(r - long * (1.55 - 0.35 * exp(-abs(t) * 9.0) + 0.05 * sin(t * 13.0)), (abs(t) - 1.02) * r); d = min(d, max(abs(q.x) - 0.0016, abs(q.y + 0.012) - 0.018)); vein = 0.5 + 0.5 * cos(t * 46.0); } // ginkgo
    else { d = abs(o.x) - 0.46 * long * (1.0 - pow(abs(o.y) / (long * 1.25), 2.0)) * (0.92 + 0.12 * sin(o.y * 900.0)); vein = smoothstep(0.0015, 0.0004, min(abs(o.x), abs(fract((abs(o.x) * 0.8 - o.y) / 0.010) - 0.5) * 0.010)); }
    let c = select(mix(vec3f(0.20, 0.075, 0.025), vec3f(0.30, 0.035, 0.020), step(0.8, kind_)), vec3f(0.40, 0.245, 0.030) * mix(vec3f(1), vec3f(0.50, 0.38, 0.6), step(0.45, part(id, 7u))), kind_ < 0.6); let much = smoothstep(max(wide, 0.0008), 0.0, d);
    on.dye = mix(on.dye, vec4f(c * (0.75 + 0.45 * part(id, 8u)) * (1.0 - 0.28 * vein), 1.0), much); on.slope = mix(on.slope, o0 * 9.0 * (part(id, 9u) - 0.2), much);
  }
  let g = p.xz / 2.7; let id = hash3(vec3i(vec2i(floor(g)), 91)); if (part(id, 1u) < 0.16) {
    let a = part(id, 2u) * 6.28; let o0 = (fract(g) - 0.3 - 0.4 * vec2f(part(id, 3u), part(id, 4u))) * 2.7; let o = vec2f(o0.x * cos(a) + o0.y * sin(a), o0.y * cos(a) - o0.x * sin(a)) * 1.9; let b = bill(o, id >> 2u, wide * 1.9, worn * 0.6); on.dye = mix(on.dye, vec4f(b.rgb * 0.55, 1.0), b.a * 0.95); on.slope *= 1.0 - b.a;
  }
  return on;
}
// The room behind a pane is looked into at one place: written into every kind of window, it was most of what a card's compiler had to do.
struct Behind { at: vec2f, half: vec2f, way: vec3f, deep: f32, light: vec3f, trade: f32, drawn: f32, id: u32 }
var<private> behind: Behind;
// Leaves of a clipped bush, one over the other in four layers, each with its rib and its own tilt; the dark between them is the inside.
fn foliage(p: vec3f, face: vec3f, wide: f32, hue: f32, grit: f32) -> Matter {
  let a = abs(face); var u = p.xy; var ex = vec3f(1, 0, 0); var ey = vec3f(0, 1, 0);
  if (a.x > a.z && a.x > a.y) { u = p.zy; ex = vec3f(0, 0, 1); } else if (a.y > a.z) { u = p.xz; ey = vec3f(0, 0, 1); }
  let young = mix(vec3f(0.045, 0.115, 0.022), vec3f(0.105, 0.165, 0.032), hue); var c = young * 0.10; var n = face; var high = 0.15; var gloss = 0.7;
  for (var k = 0; k < 4; k++) {
    let turn = 0.6 + 1.1 * f32(k); let g = mat2x2f(cos(turn), sin(turn), -sin(turn), cos(turn)) * u / (0.046 + 0.004 * f32(k)) + 7.3 * f32(k); let cell = floor(g); let id = hash3(vec3i(vec2i(cell), k + 40));
    let at = 6.2832 * part(id, 1u); let o = (g - cell - 0.5 - 0.16 * (vec2f(part(id, 2u), part(id, 3u)) - 0.5)); let l = vec2f(cos(at) * o.x + sin(at) * o.y, cos(at) * o.y - sin(at) * o.x) / vec2f(0.50, 0.235);
    let brim = 1.0 - l.x * l.x - abs(l.y) * (1.0 + 0.25 * l.x); if (brim < 0.0) { continue; }
    let rib = smoothstep(0.16, 0.03, abs(l.y)); let vein = smoothstep(0.35, 0.0, abs(fract(l.x * 3.0 + abs(l.y) * 0.9) - 0.5)); let depth_ = 1.0 - 0.21 * f32(k);
    c = young * (0.75 + 0.65 * part(id, 4u)) * depth_ * (1.0 + 0.45 * rib - 0.15 * vein) * (0.75 + 0.25 * smoothstep(0.0, 0.25, brim)); if (part(id, 5u) > 0.965) { c = vec3f(0.22, 0.13, 0.03) * depth_; }
    let tilt = vec2f(part(id, 6u) - 0.5, part(id, 7u) - 0.5) * 1.3 + vec2f(-sin(at), cos(at)) * sign(l.y) * 0.35; n = normalize(face + ex * tilt.x + ey * tilt.y); high = 0.25 + 0.75 * depth_; gloss = 0.30; break;
  }
  let far_ = smoothstep(0.006, 0.020, wide); return Matter(mix(c, young * (0.45 + 0.9 * clamp(grit + 0.4, 0.0, 1.0)), far_), normalize(mix(n, face, far_ * 0.7)), mix(high, 0.75, far_), mix(gloss, 0.5, far_), 0.05, 1.0, vec3f(0));
}
fn matter(p: vec3f, face: vec3f, told: f32, wear: f32, way: vec3f, far: f32, wide: f32) -> Matter {
  behind.deep = 0.0; var m = front_of(p, face, told, wear, way, far, wide);
  if (behind.deep > 0.0) {
    let b = behind; m.glow = room(vec3f(b.at, 0), b.way, b.half, b.deep, b.id, b.light, b.trade);
    if (b.drawn < 0.5) { // curtains
      let open = b.drawn * 1.7; let across = b.at.x / b.half.x; let folds = 0.75 + 0.25 * sin(b.at.x * 42.0 + sin(b.at.y / b.half.y * 3.0));
      m.glow = mix(m.glow, (b.light - 0.004) * 0.55 * folds * mix(vec3f(1.0, 0.85, 0.65), vec3f(0.9, 0.5, 0.4), part(b.id, 10u)), smoothstep(open - 0.01, open + 0.01, abs(across)));
    }
  }
  return m;
}
fn front_of(p: vec3f, face: vec3f, told: f32, wear: f32, way: vec3f, far: f32, wide: f32) -> Matter {
  if (gated(p)) { return Matter(vec3f(0), face, 1.0, 1.0, 0.0, 1.0, sea(p)); }
  let what = select(told, 0.2, told > 0.25 && told < 0.5 && p.y < 0.24); // between metal and paving lies no glass
  let q = vec3f(abs(p.x), p.yz); let side = select(-1.0, 1.0, p.x > 0.0);
  let broad = grain_on(p, vec3f(0.11), 0.0); let grain = grain_at(p, vec3f(5.3), wide); let grit = grain_at(p, vec3f(29.0), wide);
  if (what > 0.5 && what < 0.9) { // the road and the paving, wet, with water standing where it is low
    let road = what > 0.7;
    let level = grain_on(vec3f(p.x, 0.0, p.z), vec3f(0.12, 1, 0.09), 0.0).a + 0.5 * grain_on(vec3f(p.x, 3.0, p.z), vec3f(0.41, 1, 0.33), 0.0).a + 0.35 * smoothstep(ROAD - 1.3, ROAD - 0.1, q.x) * f32(road);
    let depth_ = level + grit.a * 0.10 + grain.a * 0.05; let pool = smoothstep(-0.02, 0.16, depth_); let damp = smoothstep(-0.10, 0.10, depth_); // the stone round a puddle is dark already
    // Rings where drops fall, each its own time.
    var rings = vec3f(0);
    if (far < 24.0) { for (var k = 0; k < 3; k++) {
      let g = p.xz * (3.1 + f32(k) * 1.7) + f32(k) * 7.7; let cell = floor(g); let h = scatter(vec2u(vec2i(cell) + 30000)); let a = unpack4x8unorm(h);
      let time = now() * 1.3 + a.x; let age = fract(time); let salt = unpack4x8unorm(scatter(vec2u(h, u32(time))));
      let o = g - cell - 0.25 - 0.5 * salt.xy; let r = length(o); let wave = sin((r - age * 0.48) * 52.0) * exp(-abs(r - age * 0.48) * 26.0) * (1.0 - age);
      rings += vec3f(o.x, 0, o.y) / max(r, 0.01) * wave * step(a.w, raining());
    } }
    // The wind on what stands there: what it shows wavers and widens with the distance.
    let wind = grain_on(vec3f(p.x * 1.0 + now() * 0.16, now() * 0.13, p.z * 0.55), vec3f(0.55), wide).xyz + 0.6 * grain_on(vec3f(p.x * 1.0 - now() * 0.22, now() * 0.2, p.z * 0.6), vec3f(1.9), wide).xyz;
    var base = select(vec3f(0.085, 0.084, 0.082), vec3f(0.038, 0.039, 0.042), road) * (0.75 + 1.1 * (grain.a + 0.5) * (0.6 + grit.a));
    if (road) { // worn white lines at the crossings, a line down the side
      let z = p.z - round((p.z - 30.0) / 48.0) * 48.0 - 30.0; let stripe = step(abs(z), 1.5) * step(fract(p.x / 0.9), 0.5) * step(q.x, ROAD - 0.5) + step(abs(q.x - ROAD + 0.55), 0.06);
      base = mix(base, vec3f(0.34), min(stripe, 1.0) * smoothstep(-0.12, 0.06, grain.a + broad.a * 0.6));
    }
    let drain = vec2f(p.x - 2.3, p.z - grate(p.z)); // an iron grate, its slots black
    if (road && max(abs(drain.x), abs(drain.y)) < 0.36) {
      let slot = step(abs(fract(drain.x / 0.075) - 0.5), 0.26) * step(abs(abs(drain.y) - 0.16), 0.13);
      return Matter(vec3f(0.07) * (1.0 - slot), bumped(face, grit.xyz, 0.3), 1.0 - slot, 0.35, 0.10 * (1.0 - slot), 1.0, vec3f(0));
    }
    if (road) { // tar poured into its cracks, a patch laid where it was opened, a cover of iron
      let web = abs(grain_on(vec3f(p.x, 5.0, p.z), vec3f(0.17), 0.0).a + 0.10 * grain.a); let tar = smoothstep(0.012, 0.007, web) * smoothstep(0.0, 0.08, broad.a); base = mix(base, vec3f(0.012), tar);
      let cell = floor(p.z / 13.0); let id = hash3(vec3i(i32(cell), 33, 1)); let o = abs(vec2f(p.x - 5.0 * (part(id, 1u) - 0.5), p.z - (cell + 0.5) * 13.0)) - vec2f(0.5 + 0.7 * part(id, 2u), 0.8 + 1.6 * part(id, 3u)); let d = max(o.x, o.y) + 0.02 * grain.a; if (part(id, 4u) < 0.7) { base *= mix(1.0, 0.62 + 0.4 * grit.a, step(d, 0.0)); base = mix(base, vec3f(0.010), smoothstep(0.035, 0.015, abs(d))); }
      let lid = vec2f(p.x + 1.45, p.z - round((p.z - 9.0) / 21.0) * 21.0 - 9.0); let r = length(lid); if (r < 0.345) {
        let t = atan2(lid.y, lid.x); let ring = abs(fract(r / 0.075) - 0.5); let spoke = abs(fract(t / 6.2831853 * floor(6.0 + 6.0 * floor(r / 0.075))) - 0.5); let up_ = step(0.16, ring) * step(0.10, spoke) * step(r, 0.30); let gap = smoothstep(0.012, 0.006, abs(r - 0.318));
        return Matter(vec3f(0.085, 0.078, 0.070) * (0.5 + 0.7 * up_ + 0.8 * grain.a) * (1.0 - gap), normalize(bumped(face, grit.xyz, 0.25) + vec3f(lid.x, 0, lid.y) / max(r, 0.01) * (0.35 * smoothstep(0.10, 0.18, ring) * smoothstep(0.24, 0.18, ring))), 0.3 + 0.7 * up_, 0.30, 0.10, 1.0, vec3f(0)); }
    }
    let rocky = bumped(face, grain.xyz * 0.4 + grit.xyz * 0.8, select(0.22, 0.12, road)); // water lies in the stone's pores
    let up = normalize(mix(rocky, vec3f(0, 1, 0), pool * 0.98) + rings * mix(0.05, 0.50, pool) * (1.0 - smoothstep(12.0, 24.0, far)) + vec3f(wind.x, 0, wind.z) * mix(0.025, 0.09, smoothstep(6.0, 30.0, far)) * pool);
    var ground = Matter(mix(base * mix(1.15, 0.80, damp), vec3f(0.040, 0.041, 0.042), 0.55 * pool), up, mix(0.5 + grit.a, 1.0, pool), mix(select(0.30, 0.22, road), 0.05, pool), mix(0.07, 0.12, pool), 1.0, vec3f(0));
    if (face.y > 0.88 && far < 34.0) { let on = strewn(p, road, grain.a, wide); let much = on.dye.a; ground.base = mix(ground.base, on.dye.rgb * mix(1.0, 0.75, damp), much); ground.face = normalize(mix(ground.face, rocky, 0.7 * much) - vec3f(on.slope.x, 0.0, on.slope.y) * -1.0); ground.rough = mix(ground.rough, 0.26, much); ground.mirror = mix(ground.mirror, 0.05, much); }
    else if (face.y < 0.88) { ground.face = rocky; ground.rough = 0.62; ground.mirror = 0.04; let joint = abs(fract(p.z / 1.0) - 0.5); ground.base *= 0.42 * (0.7 + 0.9 * (grain.a + 0.4)) * smoothstep(0.499, 0.488, joint) * smoothstep(-0.02, 0.10, p.y); }
    return ground;
  }
  let h = house(side, i32(floor((p.z - face.z * 0.05) / LOT)));
  let metal = Matter(vec3f(0.10, 0.105, 0.11) * (0.8 + 0.8 * (broad.a + 0.5)), bumped(face, grain.xyz, 0.15), 0.6, 0.38, 0.12, 1.0, vec3f(0));
  if (what > 0.9 && p.y < 2.1) {
    let o = pot(q, h); let leafy = o.y > 0.31 || (o.y > 0.27 && length(o.xz) < 0.15); let hue = part(scatter(vec2u(h.id, u32(o.w) + 3u)), 4u);
    if (length(o.xz) < 0.157 && o.y > 0.20 && o.y < 0.285) { return Matter(vec3f(0.035, 0.022, 0.014), bumped(face, grit.xyz, 0.6), 0.5, 0.8, 0.03, 1.0, vec3f(0)); }
    if (!leafy) { return Matter(mix(vec3f(0.34, 0.13, 0.07), vec3f(0.10, 0.12, 0.16), step(0.6, hue)) * (0.8 + 0.8 * (broad.a + grain.a * 0.5 + 0.4)), bumped(face, grit.xyz, 0.2), 0.9, 0.45, 0.05, 1.0, vec3f(0)); }
    return foliage(p, face, wide, hue, grit.a);
  }
  if (what > 0.9) { let stripes = step(fract(p.z / 0.5), 0.5); return Matter(mix(vec3f(0.42, 0.38, 0.32), bright(h.id >> 7u) * 0.35, stripes), bumped(face, grain.xyz, 0.3), 0.6, 0.6, 0.04, 1.0, vec3f(0)); }
  let e = from_end(p.z);
  if (what > 0.3) {
    if (abs(p.y - 6.5) < 3.0) { let o = lanterns(p); if (length(o.xyz) < 0.36) {
      let up = 1.0 - smoothstep(0.0, 0.30, abs(o.y)); let red = paper_colour(o.w);
      return Matter(red * 0.3, face, 1.0, 0.7, 0.04, 1.0, red * (1.6 + 5.0 * up * up) * (0.85 + 0.15 * sin(o.y * 90.0)));
    } }
    let s = blade_sign(h);
    if (s.real && block(q, s.at, s.half) < 0.05) {
      let mirror = sign(face.z); let u = (p.x - side * s.at.x) * mirror; let v = s.at.y - p.y; let k = (s.half.x - 0.09) / 64.0;
      let blink = select(1.0, step(0.12, fract(sin(floor(now() * 9.0) * 12.9898) * 43758.5)), part(h.id, 13u) < 0.12);
      let shown = sign_shown(sign_look(h.id >> 5u), wording(h.id >> 11u, true, vec2f(-u, v) / k) * k, min(s.half.x - abs(u), s.half.y - abs(v)), vec2f(u, v), wide, bright(h.id >> 17u));
      return Matter(vec3f(0.02), face, 1.0, 0.2, 0.05, 1.0, shown * blink);
    }
    let stands = standing_sign(h, side);
    if (stands.real && block(q, stands.at, stands.half) < 0.05) {
      let u = (p.x - side * stands.at.x) * sign(face.z); let v = stands.at.y - p.y; let k = 0.0024;
      return Matter(vec3f(0.02), face, 1.0, 0.2, 0.05, 1.0, sign_shown(sign_look((h.id >> 5u) | 0x40000000u), wording(h.id >> 11u, true, vec2f(-u, v) / k) * k, min(stands.half.x - abs(u), stands.half.y - abs(v)), vec2f(u, v), wide, bright(h.id >> 17u)) * 0.8);
    }
    let b = board_sign(h);
    if (block(q, b.at, b.half) < 0.05) {
      let at = vec2f((b.at.z - p.z) * side, b.at.y - p.y); let k = 0.0072;
      var inked = wording((h.id >> 15u) & 15u, false, at / k) * k;
      if (b.half.z > 3.35 && abs(at.x) > 1.95) { inked = max(inked, wording(select(18u, 19u, trade_of(h) == 3.0), false, vec2f(at.x - sign(at.x) * (b.half.z - 1.05), at.y) / 0.0040) * 0.0040); }
      let shown = sign_shown(sign_look(h.id >> 13u), inked, min(b.half.z - abs(at.x), b.half.y - abs(at.y)), at.yx, wide, bright(h.id >> 19u));
      return Matter(vec3f(0.03), face, 1.0, 0.25, 0.05, 1.0, shown * 0.6);
    }
    let m = machine(p.z, side);
    if (m.y > 0.5 && q.x < FRONT - 0.2 && abs(p.z - m.x) < 0.55 && p.y < 2.0) { return Matter(vec3f(0.03), face, 1.0, 0.05, 0.05, 1.0, goods(vec3f((m.x - p.z) * side, p.y - 1.29, 0), vec3f(-way.z * side, way.y, way.x * side), h.id, wide)); }
    // Glass: what it mirrors, drops on it, and the room behind.
    let inwards = vec3f(way.z * side, way.y, way.x * side);
    let drops = grain_on(p, vec3f(3.1, 1.3, 3.1), wide); let wet = smoothstep(0.10, 0.16, drops.a + grain.a * 0.4);
    let glass = bumped(face, drops.xyz * wet + grain.xyz * 0.04, 0.5);
    if (p.y < SHOP) {
      let mid = (h.from_ + h.to) * 0.5; let half = vec2f((h.to - h.from_) * 0.5 - 0.45, 1.45);
      behind = Behind(vec2f((p.z - mid) * side, p.y - 1.72), half, inwards, 4.5, shop_light(h) * vec3f(1.5, 1.2, 0.95), trade_of(h), 1.0, h.id);
      return Matter(vec3f(0.02), glass, 1.0, 0.06, 0.06, 1.0, vec3f(0));
    }
    let w = pane(h, p.z, p.y); let id = hash3(vec3i(i32(w.cell.x), i32(w.cell.y), i32(h.id & 4095u))); let light = window_light(id);
    behind = Behind(w.at * w.half * vec2f(side, 1), w.half, inwards, 3.2, light + 0.004, part(id, 7u), part(id, 5u), id);
    return Matter(vec3f(0.015), glass, 1.0, 0.07, 0.06, 1.0, vec3f(0));
  }
  if (what > 0.1) {
    let m = machine(p.z, side); let on = vec2f((m.x - p.z) * side, p.y);
    if (m.y > 0.5 && q.x < FRONT - 0.2 && q.x > FRONT - 1.02 && abs(on.x) < 0.53 && p.y < 2.0) {
      let paint = array<vec4f, 4>(vec4f(0.55, 0.02, 0.025, 0), vec4f(0.62, 0.63, 0.62, 0), vec4f(0.02, 0.10, 0.38, 0), vec4f(0.55, 0.02, 0.025, 0))[(h.id >> 6u) & 3u].rgb; var c = paint; var lit = vec3f(0);
      if (abs(face.x) > 0.7) { let name = wording(4u, false, vec2f(on.x, 0.585 - on.y) / 0.0019) * 0.0019; c = mix(paint, vec3f(0.9), smoothstep(-wide, wide, name)); if (on.y < 0.50 && on.y > 0.28 && abs(on.x) < 0.30) { c = vec3f(0.01); } }
      else if (abs(face.z) > 0.7) { let name = wording(1u, false, vec2f((q.x - FRONT + 0.62) * -sign(face.z) * side, 1.2 - on.y) / 0.0017) * 0.0017; c = mix(paint, vec3f(0.85), smoothstep(-wide, wide, name)); }
      return Matter(c, bumped(face, grain.xyz * 0.05, 0.3), 0.9, 0.16, 0.05, 1.0, lit);
    }
    let pole = vec2f(p.x + 5.7, p.z - round(p.z / 24.0) * 24.0);
    if (p.y < 10.9 && length(pole) < 0.16) { // concrete, a sleeve of stripes where cars might touch it, a plate with its number
      let turn = atan2(pole.y, pole.x); let round_ = turn * 0.13; var c = vec3f(0.30, 0.29, 0.27) * (0.75 + 0.7 * (broad.a + 0.4 * grain.a + 0.35)); var rough = 0.55; let streak = grain_on(vec3f(turn * 1.7, p.y * 0.12, pole.x), vec3f(1), 0.0).a; c *= 1.0 - 0.45 * smoothstep(0.0, 0.25, streak);
      if (p.y > 0.45 && p.y < 1.75) { let stripe = fract((round_ * 1.3 + p.y) / 0.30); let soft = max(wide / 0.30, 0.01); c = mix(vec3f(0.62, 0.40, 0.03), vec3f(0.02), smoothstep(0.5 - soft, 0.5 + soft, stripe) * (1.0 - smoothstep(1.0 - soft, 1.0, stripe))) * (0.75 + 0.5 * (broad.a + 0.4)) * (1.0 - 0.5 * smoothstep(0.03, 0.22, grain.a + grit.a * 0.4)); rough = 0.4; }
      let on = vec2f((abs(abs(turn) - 1.5707963) - 0.0) * 0.13 * sign(turn) * sign(abs(turn) - 1.5707963), p.y - 2.25); if (all(abs(on) < vec2f(0.065, 0.26))) { let name = wording(5u, true, vec2f(on.x, -on.y) / 0.00085) * 0.00085; c = mix(vec3f(0.03, 0.12, 0.30), vec3f(0.75), smoothstep(-wide, wide, name)); rough = 0.3; }
      return Matter(c, bumped(face, grain.xyz * 0.25 + grit.xyz * 0.4, 0.22), 0.9, rough, 0.045, 1.0, vec3f(0));
    }
    return metal;
  }
  if (abs(face.z) > 0.7 && q.x > h.front + 0.3 && e > 8.0) {
    let w = side_pane(h, q.x - h.front, p.y); let in_ = w.half * (1.0 - abs(w.at)); let edge = min(in_.x, in_.y);
    if (w.real && edge > 0.0) {
      let id = hash3(vec3i(i32(w.cell.x) + 50, i32(w.cell.y), i32(h.id & 4095u)));
      if (w.cell.y < 0.0 && w.cell.x == 1.0) { let paint = mix(vec3f(0.03, 0.10, 0.09), vec3f(0.22, 0.05, 0.03), step(0.5, part(id, 1u))) * (0.8 + 0.8 * (broad.a + 0.5)); let fold = smoothstep(0.012, 0.0, abs(edge - 0.10)); let knob = step(length((w.at - vec2f(0.78, -0.05)) * w.half), 0.035); return Matter(mix(paint * (1.0 - 0.6 * fold), vec3f(0.4), knob), bumped(face, grain.xyz * 0.1, 0.3), knob, 0.35, 0.06, 1.0, vec3f(0)); }
      let bars = w.cell.y < 0.0 && abs(fract(w.at.x * w.half.x / 0.16) - 0.5) < 0.09; if (edge < 0.05 || bars || (w.cell.y >= 0.0 && abs(w.at.x) * w.half.x < 0.022)) { return Matter(vec3f(0.06), face, 0.5, 0.45, 0.05, 1.0, vec3f(0)); }
      let light = select(window_light(id), vec3f(1.0, 0.66, 0.34) * 0.9, w.cell.y < 0.0); let drops = grain_on(p, vec3f(3.1, 1.3, 3.1), wide);
      behind = Behind(w.at * w.half * vec2f(-sign(face.z) * side, 1), w.half, vec3f(-way.x * sign(face.z), way.y, -way.z * sign(face.z)), 2.8, light + 0.004, part(id, 7u), 1.0, id);
      return Matter(vec3f(0.015), bumped(face, drops.xyz * 0.5, 0.4), 1.0, 0.08, 0.06, 1.0, vec3f(0));
    }
  }
  // Walls: tiles, brick or plaster, streaked by years of rain.
  let arch = e < 4.4; let inside_ = arch && q.x < 2.75 && face.z > -0.5; var base = select(home_colour(h), vec3f(0.24, 0.13, 0.095) * select(1.0, mix(0.03, 0.25, smoothstep(155.8, 158.4, p.z)), inside_), arch) * (0.8 + 0.6 * (broad.a + 0.5)); var n = bumped(face, grain.xyz * 0.35 + grit.xyz * 0.35, 0.35); var rough = 0.42; var deep = 0.6 + grain.a * 0.5;
  let along = select(p.x, p.z, abs(face.x) > 0.5);
  let across = select(vec3f(1, 0, 0), vec3f(0, 0, 1), abs(face.x) > 0.5); let made = select(h.style, 1u, arch); let plinth = !arch && p.y < 0.52;
  if (abs(face.y) < 0.5 && (made != 0u || plinth)) { // stones, one by one, each with its own tone, set a little askew, its edges worn round
    let stone = select(array<vec4f, 4>(vec4f(1), vec4f(0.24, 0.075, 0.5, 0.0048), vec4f(0.10, 0.10, 0, 0.0020), vec4f(1.20, 0.80, 0, 0.0045))[made], vec4f(0.86, 0.60, 0.5, 0.0030), plinth);
    let row = floor(p.y / stone.y); let u = vec2f(along / stone.x + stone.z * (row - 2.0 * floor(row * 0.5)), p.y / stone.y); let f = (fract(u) - 0.5) * stone.xy; let in_ = stone.xy * 0.5 - abs(f);
    let one = hash3(vec3i(vec2i(floor(u)), 3)); let each = part(one, 1u); let gap = min(in_.x, in_.y) - stone.w * (1.0 + 1.4 * grit.a); let seam = 1.0 - smoothstep(0.0, max(wide, 0.0016), gap); let fade = 1.0 - smoothstep(0.02, 0.05, wide);
    if (plinth) { base = vec3f(0.115, 0.112, 0.110) * (0.7 + 1.5 * (grit.a + 0.35)); rough = 0.30; } else { rough = array<vec4f, 4>(vec4f(0.6), vec4f(0.62), vec4f(0.20), vec4f(0.55))[made].x; }
    let round_ = min(stone.x, stone.y) * 0.11; let bevel = vec2f(1.0 - smoothstep(0.0, round_, in_.x), 1.0 - smoothstep(0.0, round_, in_.y)) * sign(f) * fade;
    let lean = (vec2f(part(one, 4u), part(one, 5u)) - 0.5) * select(0.05, 0.10, made == 1u) * fade;
    n = normalize(n + (across * (bevel.x * 0.55 + lean.x) + vec3f(0, 1, 0) * (bevel.y * 0.55 + lean.y)) * (1.0 - seam) + (grain.xyz * across + grain.yyy * vec3f(0, 1, 0)) * 0.2 * f32(made == 1u) * fade);
    let tone = select(0.80 + 0.40 * each, 0.55 + 0.80 * each + 0.5 * smoothstep(0.93, 0.97, part(one, 6u)), made == 1u && !plinth) * (1.0 - 0.45 * step(0.985, part(one, 7u)));
    base *= mix(1.0, tone, fade); base = mix(base, select(vec3f(0.17, 0.165, 0.155), base * 0.42, made != 1u) * (0.8 + 0.6 * (grit.a + 0.3)), seam * fade); deep = mix(deep, 0.12, seam * fade); rough = mix(rough, 0.8, seam * fade);
    if (made == 3u && !plinth) { let hole = length(abs(f) - vec2f(0.36, 0.22)); base *= 1.0 - 0.75 * smoothstep(0.016, 0.012, hole); base *= 0.9 + 0.35 * grain_on(vec3f(along * 0.4, p.y * 7.0, 0.5), vec3f(1), wide).a; } // cast in boards, where the ties went through
  } else if (abs(face.y) < 0.5) { // plaster: cracked, patched, and off it in places
    let web = abs(grain_at(p, vec3f(0.42), wide).a); let crack = smoothstep(max(0.006, wide * 0.5), 0.0, web) * smoothstep(-0.02, 0.10, broad.a); let gone = smoothstep(0.215, 0.235, grain_at(p, vec3f(0.33), wide).a + grain.a * 0.16);
    base *= 1.0 - 0.6 * crack; base = mix(base, vec3f(0.19, 0.15, 0.12) * (0.7 + 0.8 * (grit.a + 0.4)), gone); deep -= 0.4 * crack + 0.25 * gone; rough = 0.62;
  }
  // Rain that splashed up, and what drips from sills.
  if (!arch) { base *= 1.0 - 0.45 * smoothstep(0.9, 0.0, p.y + 0.5 * grain.a) * (1.0 - abs(face.y)); }
  // Bills pasted where people pass: on the pillars between shops and along the alleys.
  if (!arch && p.y > 0.75 && p.y < 2.2) {
    let alley = abs(face.z) > 0.7; let u = select(select(p.z - h.from_ - 0.225, p.z - h.to + 0.225, p.z > (h.from_ + h.to) * 0.5), fract((q.x - h.front) / 0.62) * 0.62 - 0.31, alley); let row = floor((p.y - 0.80) / 0.50);
    let id = hash3(vec3i(i32(h.id & 4095u) + select(0, i32(floor((q.x - h.front) / 0.62)) + 9, alley), i32(row) + select(0, 7, p.z > (h.from_ + h.to) * 0.5), 61));
    if (part(id, 1u) < 0.42 && abs(face.y) < 0.3) { let tilt = 0.10 * (part(id, 2u) - 0.5); let o = vec2f(u * select(side, 1.0, alley) * -1.0, p.y - 0.80 - row * 0.50 - 0.25); let b = bill(vec2f(o.x + tilt * o.y, o.y - tilt * o.x), id, wide, grain.a); base = mix(base, b.rgb, b.a); n = normalize(mix(n, bumped(face, grain.xyz, 0.12), b.a)); rough = mix(rough, 0.42, b.a); deep = mix(deep, 0.85, b.a); }
  }
  let streak = grain_on(vec3f(p.x * 1.3, p.y * 0.05, p.z * 1.3), vec3f(1), 0.0).a; base *= 1.0 - 0.38 * smoothstep(-0.06, 0.22, streak) * (1.0 - abs(face.y));
  return Matter(base * 0.75, n, clamp(deep, 0.0, 1.0), rough, 0.04, 1.0, vec3f(0));
}
