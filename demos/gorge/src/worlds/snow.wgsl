// A forest of pines at night, in falling snow, under northern lights: a lake that is frozen over, a hut whose windows are lit, and
// a wall of ice with a way through. This file is the whole world: change it while you stand in it and it is made again.
//@ sun 0.9 0.62
//@ walk 12 144 26 5
//@ snow
//@ trees 14 38
//@ prints 0 0.12
//@ key 0.10
//@ from 0 3.9 18 0 1.7 3.9
//@ gate cave 0 4.0 150 0 1.7 3.9
//@ thing person on 63.5 -2.7 yaw 0.5 size 1.74 colour 0.30 0.05 0.04
//@ thing person on 64.2 -3.6 yaw 0.7 size 1.15 colour 0.06 0.10 0.20
//@ thing person on 100.6 4.4 yaw 2.7 size 1.78 colour 0.05 0.09 0.07
//@ light 4.6 36
//@ light -1.5 62
//@ light 5.5 80
//@ light 5.6 102
//@ light -3.0 126
const SUN = vec3f(0.62, 0.78, 1.15); // the moon
const HAZE = vec3f(0.75, 0.95, 1.15);
const DAWN = vec3f(0.10, 0.30, 0.34); // the picture shown while all this is compiled
const GLOSSY = 0.30;
const STEEP = 2.0;
fn haze(p: vec3f, drift: f32) -> f32 { return 0.0050 * (0.5 + 0.9 * drift) * (0.5 + 1.3 * exp(-max(p.y, 0.0) * 0.35)); }
fn sky(way: vec3f, sun: vec3f) -> vec3f {
  let up = max(way.y, 0.0); var light = mix(vec3f(0.030, 0.060, 0.080), vec3f(0.006, 0.014, 0.034), pow(up, 0.45));
  if (way.y > 0.03) {
    let moon = max(dot(way, sun), 0.0); light += vec3f(0.5, 0.65, 0.9) * (0.10 * pow(moon, 40.0) + 0.5 * pow(moon, 900.0));
    // The lights: curtains that hang along the lines where a slow noise is nought, green below and violet above.
    let grained = grain_on(way * 3.0 + 0.37, vec3f(1), 0.0); let flat = all(grained == vec4f(0)); // where light is gathered there is no grain, and what the curtains give is even
    let more = 1.0 + 1.8 * burning(); // the lights grow when all lanterns burn
    if (flat) { light += vec3f(0.030, 0.052, 0.080) * more; }
    for (var i = 0; i < turns(6, way) && !flat; i++) {
      let high = f32(i) / 5.0; let q = way.xz / (way.y + 0.16) * (1.0 + 0.32 * high);
      let bend = grain_on(vec3f(q * 0.055 + 3.0, now() * 0.0035), vec3f(1), 0.0).a; let line = grain_on(vec3f(q.x * 0.050 + bend * 0.22, q.y * 0.085, 0.4 + now() * 0.0022), vec3f(1), 0.0).a;
      let folds = 0.55 + 0.9 * (grain_on(vec3f(q * 0.75 + bend * 2.0, now() * 0.02), vec3f(1), 0.0).a + 0.5);
      light += mix(vec3f(0.05, 0.62, 0.30), vec3f(0.34, 0.10, 0.52), high * high) * exp(-abs(line) * 26.0) * folds * (1.0 - 0.72 * high) * 0.42 * more * smoothstep(0.03, 0.22, way.y);
    }
    let cell = floor(way * 190.0); let star = hash3(vec3i(cell)); let off = fract(way * 190.0) - 0.5;
    if ((star & 511u) == 7u) { light += vec3f(0.8, 0.9, 1.0) * (0.3 + 1.4 * part(star, 3u)) * smoothstep(0.30, 0.05, length(off)) * smoothstep(0.05, 0.3, way.y); }
  }
  return light;
}

const SNOWFALL = 0.50; // how deep the snow has fallen
const STONES = 0.35; // how big the smallest boulder is, half across
const FIRS = 5.0;    // the lowest a fir is
const WALL = 147.0;  // of ice, at the end
const HUT = vec3f(9.6, 0.75, 104.0);
const LAKE = vec2f(1.5, 76.0);
fn middle(z: f32) -> f32 { return (3.4 * sin((z - 18.0) * 0.062) + 1.2 * sin((z - 18.0) * 0.14)) * (1.0 - smoothstep(118.0, 140.0, z)); }
fn shore(at: vec2f) -> f32 { let q = (at - LAKE) / vec2f(12.0, 17.0); return length(q) - 1.0 + 0.10 * sin(atan2(q.y, q.x) * 3.0 + 1.0) + 0.06 * sin(atan2(q.y, q.x) * 7.0); } // less than nought on the ice
fn ground(x: f32, z: f32) -> f32 {
  let n = noises(array<vec3f, 8>(vec3f(x * 0.075, 1.0, z * 0.075), vec3f(x * 0.35, 2.0, z * 0.35), vec3f(x * 1.6, 3.0, z * 1.6), vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 3);
  let off = abs(x - middle(z)); let lake = shore(vec2f(x, z));
  let hills = SNOWFALL + 0.9 * n[0] * smoothstep(2.0, 9.0, off) + 0.16 * n[1] + 0.020 * n[2] + 5.5 * smoothstep(9.0, 27.0, off) * smoothstep(-0.1, 0.9, lake) + 4.0 * (1.0 - smoothstep(4.0, 13.0, z));
  let track = -0.10 * (1.0 - smoothstep(0.35, 0.8, off + 0.2 * n[1])); // where others went
  return mix(-0.22, hills + track, smoothstep(0.0, 0.16, lake));
}
// The tree of a cell for the engine, which gives it its boughs: its foot and its height; none has no height.
fn tree(c: vec2i) -> vec4f {
  let id = hash3(vec3i(c.x, 41, c.y)); let at = (vec2f(c) + 0.2 + 0.6 * vec2f(part(id, 1u), part(id, 2u))) * TREE_CELL; let high = tall(id);
  return vec4f(at.x, ground(at.x, at.y) - 0.1, at.y, select(0.0, high, grows(at, id, high * 0.215 + 0.3)));
}
const TREE_CELL = 4.4;
fn tall(id: u32) -> f32 { return FIRS + 9.5 * part(id, 3u) * part(id, 3u) + 2.0 * part(id, 9u); }
fn tier_wide(a: f32, tier: f32, down: f32, tiers: f32, high: f32, id: u32) -> f32 {
  let arms = pow(0.5 + 0.5 * cos(a * (7.0 + f32(id & 1u)) + tier * 2.4 + part(id, 5u) * 6.0), 0.7);
  return 0.45 * high * (0.155 + 0.045 * part(id, 6u)) * pow(max(1.0 - (tier + 0.15) / tiers, 0.0), 0.85) * (0.34 + 0.66 * down) * (0.50 + 0.58 * arms) + 0.015;
}
// The dark inside of a fir at the origin, as high as HIGH: what its boughs, which the engine draws, do not let through.
fn pine(o: vec3f, high: f32, id: u32) -> vec2f {
  let r = length(o.xz); let trunk = r - 0.17 * max(0.92 - o.y / high, 0.0) * (high * 0.09); let foot = 0.9 + 0.7 * part(id, 4u);
  if (o.y > high + 0.6 || o.y < foot - 1.2) { return vec2f(max(trunk, o.y - high), 0.45); }
  let t = clamp((o.y - foot) / (high - foot), 0.0, 1.0); let tiers = floor(high * 1.25); let k = t * tiers; let tier = floor(k); let down = 1.0 - fract(k);
  let a = atan2(o.z, o.x); let wide = tier_wide(a, tier, down, tiers, high, id);
  let twigs = 0.16 * noise(o * 4.0) + 0.09 * noise(o * 11.0);
  // The tier above hangs over this one's narrow end: its underside is near where its rim is.
  let above = max((r - tier_wide(a, tier + 1.0, 1.0, tiers, high, id) + twigs) * 0.46, down * (high - foot) / tiers * 0.7);
  let d = max(min((r - wide + twigs) * 0.46, above), max(foot - 0.35 + 0.35 * r - o.y, o.y - high * 0.90) * 0.7);
  return select(vec2f(d, 0.3), vec2f(trunk, 0.45), trunk < d);
}
fn grows(at: vec2f, id: u32, reach: f32) -> bool {
  let off = abs(at.x - middle(at.y)); if (off < 1.7 + reach + 1.4 * part(id, 7u) || (at.y < 58.0 && abs(at.x) < 0.8 + reach) || shore(at) < 0.20 || at.y > WALL - 5.0 || at.y < 5.0 || length(at - MAN) < 1.4 + reach) { return false; }
  if ((abs(at.x - HUT.x) < 6.4 && abs(at.y - HUT.z) < 6.4) || (at.x > 0.0 && at.x < HUT.x && abs(at.y - HUT.z + 3.0) < 8.0)) { return false; }
  return part(id, 8u) < 0.86 + 0.9 * noise(vec3f(at * 0.11, 4.0));
}
fn pines(p: vec3f) -> vec2f {
  let home = vec2i(floor(p.xz / TREE_CELL)); var best = vec2f(max(1.5, p.y - 26.0), 0.0); // no tree of a cell further off is nearer than that
  for (var n = 0; n < turns(9, p); n++) {
    let c = home + vec2i(n % 3 - 1, n / 3 - 1); let id = hash3(vec3i(c.x, 41, c.y)); let at = (vec2f(c) + 0.2 + 0.6 * vec2f(part(id, 1u), part(id, 2u))) * TREE_CELL;
    let flat = length(p.xz - at); let high = tall(id); let reach = high * 0.215 + 0.3;
    if (flat - reach > best.x || !grows(at, id, reach)) { continue; }
    if (flat - reach > 0.8) { best.x = min(best.x, (flat - reach) * 0.8); continue; }
    let d = pine(vec3f(p.x - at.x, p.y - ground(at.x, at.y) + 0.1, p.z - at.y), high, id); if (d.x < best.x) { best = d; }
  }
  return best;
}
fn boulders(p: vec3f, low: f32) -> f32 {
  const CELL = 7.0; let c = floor(p.xz / CELL); let id = hash3(vec3i(i32(c.x), 9, i32(c.y))); let at = (c + 0.3 + 0.4 * vec2f(part(id, 1u), part(id, 2u))) * CELL; let r = STONES + 0.8 * part(id, 3u);
  if (part(id, 4u) > 0.6 || abs(at.x - middle(at.y)) < 2.2 + r || shore(at) < -0.4 || at.y > 140.0) { return 3.0; }
  return (length((p - vec3f(at.x, low - 0.1 * r, at.y)) * vec3f(1.0, 1.25, 1.0)) - r + 0.22 * r * noise(p * 1.7 / r)) * 0.7;
}
// The hut: logs, a steep roof with half a metre of snow, a chimney. WHAT: 0.45 wood, 0.9 a lit window, 0 snow.
fn hut(p: vec3f) -> vec2f {
  let o = p - HUT; if (length(o) > 7.0) { return vec2f(length(o) - 6.2, 0.45); }
  let logs = 0.045 * abs(sin(o.y * 3.14159 / 0.26)); let walls = max(block(o, vec3f(0, 1.1, 0), vec3f(2.6, 1.75, 2.1)) + 0.05 - logs, 0.0 - o.y - 1.0);
  let gable = max(abs(o.z) * 0.72 + o.y * 0.69 - 3.35, max(abs(o.x) - 2.55, 2.0 - o.y));
  let slope = abs(o.z) * 0.72 + o.y * 0.69; let roof = max(max(slope - 3.52, 3.36 - slope), max(abs(o.x) - 3.1, 1.9 - o.y));
  let snow = max(max(slope - 3.86 - 0.05 * noise(p * 1.3), 3.50 - slope), max(abs(o.x) - 3.16, 2.05 - o.y));
  let chimney = block(o, vec3f(1.3, 4.4, 0.7), vec3f(0.32, 1.0, 0.32)); let cap = block(o, vec3f(1.3, 5.47, 0.7), vec3f(0.36, 0.09, 0.36)) - 0.03;
  // Windows and the door look to the way, which is where x is less.
  let pane = min(block(o, vec3f(-2.6, 1.45, -1.05), vec3f(0.10, 0.45, 0.42)), min(block(o, vec3f(-0.9, 1.45, -2.1), vec3f(0.5, 0.45, 0.10)), block(o, vec3f(1.2, 1.45, -2.1), vec3f(0.5, 0.45, 0.10))));
  let door = block(o, vec3f(-2.6, 0.95, 0.75), vec3f(0.09, 0.98, 0.45)); let step_ = block(o, vec3f(-3.2, -0.1, 0.75), vec3f(0.6, 0.16, 0.7));
  var best = vec2f(min(min(walls, gable), min(roof, min(door, step_))), 0.45); if (chimney < best.x) { best = vec2f(chimney, 0.6); }
  let white = min(snow, cap); if (white < best.x) { best = vec2f(white, 0.0); } if (pane < best.x) { best = vec2f(pane, 0.9); }
  return best;
}
// Ice at the end, blue and folded like a fall that froze, with a door's opening.
fn ice(p: vec3f) -> f32 {
  let away = WALL - p.z; if (away > 6.0) { return away - 3.0; }
  // Buttresses, ledges where snow lies, and on both the folds of water that ran and froze.
  let n = noises(array<vec3f, 8>(vec3f(p.x * 0.16, p.y * 0.09, 8.0), vec3f(p.x * 0.17, p.y * 0.03, 21.0), vec3f(p.x * 3.9, p.y * 0.17, 2.0), vec3f(p.x * 0.55, p.y * 0.05, 1.0), vec3f(p.x * 1.7, p.y * 0.12, 5.0), vec3f(p.x * 0.10, 0.0, 3.0), vec3f(p.x * 0.43, 0.0, 9.0), vec3f(p.x * 1.7, 1.0, 9.0)), 8);
  let steps = p.y / 3.4 + 0.9 * n[0]; let back = 1.25 * (floor(steps) + smoothstep(0.80, 1.0, fract(steps))) * smoothstep(5.8, 8.0, p.y) - 1.9 * abs(n[1]) * smoothstep(3.0, 7.0, abs(p.x));
  let folds = 0.16 * abs(n[2]) + 0.55 * abs(n[3]) + 0.30 * abs(n[4]); let top = 17.0 + 7.5 * n[5] + 2.2 * n[6] + 0.7 * n[7]; let foot = 1.6 * exp(-max(p.y, 0.0) * 0.5);
  let wall = max(away - 1.2 + back + folds * 2.2 - foot, (p.y - top) * 0.6); let q = vec2f(p.x, p.y - 4.2);
  let open = select(abs(q.x) - 1.75, length(q) - 1.75, q.y > 0.0) - 0.25 * smoothstep(1.5, -1.0, p.z - WALL);
  return max(wall, -open) * 0.62;
}
// A man of snow by the way, who looks to whoever comes: x and z from his middle, y from the snow he stands on.
const MAN = vec2f(-2.7, 41.0);
fn before_man(p: vec3f) -> vec3f { return vec3f((p.x - MAN.x) * 0.92 + (p.z - MAN.y) * 0.39, p.y - 0.42, (p.z - MAN.y) * 0.92 - (p.x - MAN.x) * 0.39); }
fn snowman(p: vec3f, low: f32) -> f32 {
  let far = length(p.xz - MAN); if (far > 1.6) { return far - 0.7; }
  let o = before_man(p) - vec3f(0, ground(MAN.x, MAN.y) - 0.42, 0);
  let body = soft_min(length(o - vec3f(0, 0.36, 0)) - 0.52, soft_min(length(o - vec3f(0, 1.02, 0)) - 0.37, length(o - vec3f(0, 1.52, 0)) - 0.25, 0.08), 0.10) + 0.02 * noise(p * 5.0);
  let hat = min(max(length(o.xz) - 0.19, abs(o.y - 1.90) - 0.17), max(length(o.xz) - 0.32, abs(o.y - 1.74) - 0.025));
  let nose = max(length(o.xy - vec2f(0, 1.52)) - 0.050 * (1.0 + (o.z + 0.24) * 3.0), abs(o.z + 0.36) - 0.18) * 0.8;
  return min(body, min(hat, nose));
}
fn field(p: vec3f) -> f32 {
  let low = ground(p.x, p.z); let snow = (p.y - low) * 0.72;
  var d = min(min(min(snow, snowman(p, low)), soft_min(boulders(p, low), 9.0, 0.1)), min(hut(p).x, ice(p))); let trees = pines(p).x;
  return min(select(d, soft_min(d, trees, 0.12), trees < 1.0), trees);
}
fn kind(p: vec3f, n: vec3f) -> f32 { // 0 snow, 0.3 needles, 0.45 wood, 0.6 stone, 0.75 ice, 0.9 a lit window
  let low = ground(p.x, p.z); if (p.y < low + 0.04) { return select(0.0, 0.75, shore(p.xz) < 0.03); }
  if (length(p.xz - MAN) < 1.2) { return 0.0; }
  let h = hut(p); let t = pines(p); let i = ice(p); let b = boulders(p, low); let least = min(min(h.x, t.x), min(i, b)); if (least > select(0.05, 0.16, i == least) && p.y < low + 0.5) { return 0.0; }
  if (h.x == least) { return h.y; } if (t.x == least) { return t.y; } if (i == least) { return 0.75; } return 0.6;
}
// Ice that has split: the edges of great plates and of the lesser ones in them, each a wall that goes down into the ice; and air that rose and froze, disc over disc.
fn split_ice(p: vec3f, way: vec3f, wide: f32) -> f32 {
  var all = 0.0; let slant = way.xz / max(-way.y, 0.12);
  for (var k = 0; k < 2; k++) {
    let size = select(1.35, 4.6, k == 0); let bend = vec2f(grain_on(vec3f(p.xz * 0.23, 0.3), vec3f(1), wide).a, grain_on(vec3f(p.xz * 0.23, 0.8), vec3f(1), wide).a) * 1.3;
    let q = (p.xz + bend) / size; let home = floor(q); var first = 9.0; var second = 9.0; var a = vec2f(0); var b = vec2f(0);
    for (var n = 0; n < turns(9, p); n++) { let c = home + vec2f(f32(n % 3 - 1), f32(n / 3 - 1)); let id = hash3(vec3i(vec2i(c), 90 + k)); let o = c + 0.1 + 0.8 * vec2f(part(id, 1u), part(id, 2u)); let d = dot(q - o, q - o); if (d < first) { second = first; b = a; first = d; a = o; } else if (d < second) { second = d; b = o; } }
    let across = normalize(b - a + 1e-5); let edge = dot((a + b) * 0.5 - q, across) * size; // to the split, in metres
    let lean = dot(slant, across) * 0.10; let reach = select(edge / lean, 9.0, abs(lean) < 1e-4); // the eye's ray meets that wall so far down
    let id = hash3(vec3i(vec2i((a + b) * 40.0), 7)); let much = select(0.5, 1.0, k == 0) * smoothstep(0.2, 0.7, part(id, 3u));
    all += much * (smoothstep(max(0.012, wide * 1.2), 0.0, abs(edge)) + 0.42 * smoothstep(0.0, 0.05, reach) * smoothstep(1.0, 0.1, reach) * (0.4 + 1.1 * (grain_on(p + way * 0.2, vec3f(3.0), wide).a + 0.5)));
  }
  for (var k = 1; k < 5; k++) {
    let at = (p.xz + slant * 0.055 * f32(k)) / 0.34; let c = floor(at); let id = hash3(vec3i(vec2i(c), 55)); if (part(id, 1u) > 0.20 || grain_on(vec3f(p.xz * 0.05, 0.2), vec3f(1), 0.0).a < 0.0) { continue; }
    let r = (0.10 + 0.22 * part(id, 2u)) * (0.6 + 0.6 * part(hash3(vec3i(vec2i(c), k)), 3u)); let d = length(at - c - 0.5) - r; all += 0.40 / f32(k) * smoothstep(0.03 + wide * 3.0, -0.02, d) * (0.70 + 0.30 * smoothstep(-0.10, 0.0, d));
  }
  return all;
}
fn coarse(p: vec3f, slope: vec3f) -> array<vec3f, 2> {
  let h = hut(p); if (h.x < 0.12 && h.y > 0.8) { return array<vec3f, 2>(vec3f(0.3), vec3f(1.0, 0.50, 0.17) * 5.0); }
  if (shore(p.xz) < 0.0 && p.y < 0.2) { return array<vec3f, 2>(vec3f(0.12, 0.20, 0.25), vec3f(0)); }
  return array<vec3f, 2>(mix(vec3f(0.05, 0.08, 0.06), vec3f(0.80, 0.84, 0.90), smoothstep(0.35, 0.75, slope.y)), vec3f(0));
}
// What lies on the snow and what has gone over it: a colour, how much of it, and the slope of the hollows.
struct Litter { base: vec3f, much: f32, slope: vec3f, deep: f32 }
fn pressed_in(o: vec2f, half: vec2f, deep: f32) -> vec3f { // a dent with a rim pushed up round it: its slope, and how deep it is here
  let q = o / half; let r = length(q); let within = smoothstep(1.0, 0.62, r); let edge = 6.0 * clamp((1.0 - r) / 0.38, 0.0, 1.0) * clamp((r - 0.62) / 0.38, 0.0, 1.0) / 0.38;
  let rim = -0.45 * exp(-pow((r - 1.22) / 0.16, 2.0)) * (r - 1.22) / 0.16; return vec3f(q / max(r, 1e-3) / half * deep * (edge * 0.62 + rim), within);
}
fn litter(p: vec3f, wide: f32, patch_: f32) -> Litter {
  var all = Litter(vec3f(0.02, 0.035, 0.022), 0.0, vec3f(0), 0.0);
  // Needles, three to a hand's breadth where the firs have shed them.
  for (var k = 0; k < turns(3, p); k++) {
    let one = laid(p.xz + 0.031 * f32(k), 0.075, 60 + k); if (part(one.id, 4u) > 0.75 * patch_) { continue; }
    let d = length(vec2f(max(abs(one.o.x) - 0.011, 0.0), one.o.y + 9.0 * one.o.x * one.o.x)) - 0.0011; let much = smoothstep(wide * 0.6, -wide * 0.4, d) * min(0.0030 / wide, 1.0);
    if (much > all.much) { all.much = much; all.base = mix(vec3f(0.020, 0.040, 0.020), vec3f(0.10, 0.055, 0.02), step(0.6, part(one.id, 5u))); }
  }
  // Sprigs the wind has broken off: a stalk and its needles, slanted to both sides.
  let sprig = laid(p.xz, 1.05, 70);
  if (part(sprig.id, 4u) < 0.22 + 0.4 * patch_) {
    let long = 0.11 + 0.10 * part(sprig.id, 5u); let o = vec2f(sprig.o.x, sprig.o.y + 0.8 * sprig.o.x * sprig.o.x); let blur = clamp(wide / 0.0045 - 0.4, 0.0, 1.0); var got = 0.0;
    for (var k = 0; k < turns(5, p); k++) { // the stalk's own needles, and four shoots by turns to its sides
      let a = select(select(-0.75, 0.75, k % 2 == 1), 0.0, k == 0); let reach = select(long * (0.62 - 0.09 * f32(k)), long, k == 0); let from_ = select(long * (0.38 * f32(k) - 1.12), -long, k == 0);
      let v = o - vec2f(from_, 0.0); let q = vec2f(v.x * cos(a) + v.y * sin(a), v.y * cos(a) - v.x * sin(a)); let t = q.x / (reach * select(1.0, 2.0, k == 0)); if (t < -0.05 || t > 1.05) { continue; }
      let row = (q.x - 0.9 * abs(q.y)) / 0.0062 + 7.0 * f32(k); let id = hash3(vec3i(i32(floor(row)), i32(sprig.id & 1023u), select(0, 1, q.y > 0.0))); let half = 0.017 * (0.65 + 0.5 * part(id, 1u)) * smoothstep(1.05, 0.80, t) * smoothstep(-0.05, 0.08, t);
      let leaf = smoothstep(wide, -wide, abs(q.y) - half) * mix(smoothstep(0.46, 0.30, abs(fract(row) - 0.5)), 0.72, blur); let stalk = smoothstep(wide, -wide, abs(q.y) - 0.0024 + 0.0012 * t); let much = max(leaf, stalk);
      if (much > got) { got = much; all.base = mix(all.base, mix(mix(vec3f(0.014, 0.040, 0.020), vec3f(0.040, 0.095, 0.045), part(id, 2u)), vec3f(0.11, 0.065, 0.035), stalk), much); }
    }
    let pressed = pressed_in(o, vec2f(long * 1.15, 0.050), 0.008); all.slope += lying(pressed.xy, sprig.turn) * (1.0 - got); all.deep = 0.35 * pressed.z * (1.0 - got); all.much = max(all.much, got);
  }
  // A cone in some places, scale over scale, sunk in a little.
  let cone = laid(p.xz + 5.3, 2.6, 80);
  if (part(cone.id, 4u) < 0.62) {
    let half = vec2f(0.052, 0.019) * (0.8 + 0.4 * part(cone.id, 5u)); let q = cone.o / (half * vec2f(1.0, 1.0 - 0.35 * cone.o.x / half.x)); let r = length(q); let much = smoothstep(1.0 + wide / half.y, 1.0 - wide / half.y, r);
    let turn = asin(clamp(q.y, -0.99, 0.99)); let a = fract(q.x * 4.5 + turn * 1.6) - 0.5; let b = fract(q.x * 4.5 - turn * 1.6) - 0.5; let scale = max(abs(a), abs(b));
    if (much > 0.0) { all.base = mix(all.base, mix(vec3f(0.17, 0.085, 0.035), vec3f(0.035, 0.018, 0.010), smoothstep(0.30, 0.48, scale)), much); all.much = max(all.much, much); all.slope = mix(all.slope, lying(vec2f(0.5 * q.x - a - b, 1.6 * q.y), cone.turn), much); }
    let pressed = pressed_in(cone.o, half * vec2f(1.35, 2.0), 0.016); all.slope += lying(pressed.xy, cone.turn) * (1.0 - much); all.deep = max(all.deep, 0.5 * pressed.z);
  }
  // A hare went by the way, a fox after it: hind feet side by side before the small ones; and one print before the other.
  for (var k = 0; k < turns(2, p); k++) {
    let hare = k == 0; let pace = select(0.34, 0.98, hare); let z = (floor(p.z / pace) + 0.5) * pace; let side = select(-0.75, 0.70, hare); let bend = select(0.21, 0.33, hare);
    let x = middle(z) + side + 0.45 * sin(z * bend) + 0.25 * sin(z * 0.9); let lean = bend * 0.45 * cos(z * bend) + 0.22 * cos(z * 0.9); let o = vec2f(p.x - x - lean * (p.z - z), p.z - z) / 1.35; if (abs(o.x) > 0.3 || shore(p.xz) < 0.12) { continue; }
    var print = vec3f(0);
    if (hare) { print = pressed_in(vec2f(abs(o.x) - 0.058, o.y - 0.16), vec2f(0.026, 0.066), 0.030); let small = select(vec2f(o.x + 0.016, o.y + 0.06), vec2f(o.x - 0.014, o.y + 0.21), o.y < -0.135); if (print.z == 0.0 && o.y < 0.03) { print = pressed_in(small, vec2f(0.021, 0.028), 0.022); } }
    else { // a pad and four toes in a shallow dent
      let q = vec2f(o.x - select(-0.022, 0.022, i32(floor(p.z / pace)) % 2 == 0), o.y); print = pressed_in(q, vec2f(0.034, 0.042), 0.006); let toe = vec2f(abs(q.x), q.y); var pad = pressed_in(q + vec2f(0.0, 0.012), vec2f(0.0135, 0.0115), 0.008);
      if (toe.y > 0.0 || toe.x > 0.015) { let outer = toe.x - 0.0135 > (toe.y - 0.013) * 0.5; pad = pressed_in(toe - select(vec2f(0.0072, 0.021), vec2f(0.0190, 0.008), outer), vec2f(0.0058, 0.0098), 0.006); pad.x *= sign(q.x); }
      print = vec3f(print.xy + pad.xy, 0.35 * print.z + 0.65 * pad.z);
    }
    all.slope += vec3f(print.x, 0.0, print.y) * 1.35; all.deep = max(all.deep, print.z);
  }
  return all;
}
fn matter(p: vec3f, face: vec3f, told: f32, wear: f32, way: vec3f, far: f32, wide: f32) -> Matter {
  let broad = grain_at(p, vec3f(0.31), wide); let grain = grain_at(p, vec3f(2.7), wide); let fine = grain_at(p, vec3f(11.0), wide); let other = grain_at(p.zyx + 3.7, vec3f(31.0), wide);
  let white = vec3f(0.84, 0.88, 0.94) * (0.90 + 0.18 * fine.a + 0.10 * broad.a); let wind = grain_on(vec3f(p.x * 0.82 + p.z * 0.57, p.y, p.z * 0.82 - p.x * 0.57), vec3f(0.55, 0.8, 2.3), wide); let ridges = hardened(wind, 0.44 - 0.5, 0.60 - 0.5); // what the wind has cut: long low ridges, steep on one side
  let drifts = bumped(face, ridges.xyz * vec3f(0.57, 0.3, 0.82) * 0.26 + grain.xyz * 0.26 + fine.xyz * 0.22 + other.xyz * 0.34, 0.8);
  // Where the snow ends on the ice is drawn here and not by the triangles, whose corners would show as teeth.
  var what = told; if (p.y < 0.30 && told < 0.82) { let brink = shore(p.xz) + 0.030 * grain.a + 0.012 * fine.a; if (abs(brink) < 0.09) { what = select(0.0, 0.75, brink < 0.015); } }
  // The hut's windows, likewise: a frame of planks, curtains, what stands on the sill, and the fire behind.
  let o = p - HUT; if (told > 0.30 && length(o) < 5.0 && o.y < 2.3) {
    let front = abs(face.x) > 0.6 && o.x < -2.0; let half = select(vec2f(0.50, 0.45), vec2f(0.42, 0.45), front); let u = select(vec2f(o.x - select(-0.9, 1.2, o.x > 0.15), o.y - 1.45), vec2f(o.z + 1.05, o.y - 1.45), front); let e = max(abs(u.x) - half.x, abs(u.y) - half.y);
    if (o.z > -2.24 && o.x > -2.76 && (front || o.z < -1.9) && e < 0.085) {
      let grainy = grain_on(vec3f(u.x * select(1.0, 9.0, abs(u.y) < half.y), u.y * select(9.0, 1.0, abs(u.y) < half.y), 0.4), vec3f(3.0), wide).a;
      if (e > -0.022 || min(abs(u.x), abs(u.y - 0.08)) < 0.018) { let snowy = smoothstep(0.02, 0.05, u.y * -1.0 - half.y + 0.02 * grain.a) * smoothstep(0.3, 0.8, face.y + 0.5); return Matter(mix(vec3f(0.20, 0.115, 0.06) * (0.8 + 0.9 * grainy), white, snowy), bumped(face, fine.xyz, 0.15), select(0.6, 0.95, e > 0.0), 0.6, 0.04, 1.0, vec3f(0)); }
      let v = u / half; let folds = 0.65 + 0.35 * sin(u.x * 75.0 + 1.5 * sin(u.y * 6.0)); let drawn = smoothstep(0.0, 0.03, abs(v.x) - 0.60 - 0.22 * v.y * v.y);
      let pot = min(max(abs(u.x - 0.19) - 0.055 - 0.15 * (u.y + 0.38), abs(u.y + 0.375) - 0.055), length((u - vec2f(0.19, -0.22)) * vec2f(1.0, 0.9)) - 0.085 - 0.03 * sin(atan2(u.y + 0.22, u.x - 0.19) * 9.0)); let fire = 1.0 + 0.10 * sin(now() * 7.0) * sin(now() * 3.1 + 1.0);
      var glow = vec3f(1.0, 0.46, 0.13) * (1.6 + 2.6 * exp(-1.3 * dot(v - vec2f(-0.2, -0.5), v - vec2f(-0.2, -0.5)))) * fire; glow = mix(glow, vec3f(0.85, 0.16, 0.05) * 1.3 * folds, drawn); glow *= mix(0.05, 1.0, smoothstep(0.0, 0.012, pot));
      let frost = smoothstep(0.75, 1.05, max(abs(v.x), abs(v.y)) + 0.5 * fine.a) * 0.35; return Matter(vec3f(0.08) + 0.5 * frost, face, 0.5, 0.25 + frost, 0.05, 1.0, glow * (1.0 - 0.6 * frost));
    }
    if (what > 0.82) { what = 0.45; }
  }
  if (what > 0.67) { // ice: dark over the lake, blue in the wall; cracks and frozen air in it, and snow blown over it
    let lake = p.y < 0.3 && face.y > 0.8; let deep = grain_at(p + way * 0.25, select(vec3f(0.55, 0.07, 0.55), vec3f(0.9), lake), wide).a + select(0.5 * grain_at(p + way * 0.1, vec3f(2.2, 0.20, 2.2), wide).a, 0.0, lake); var crack = smoothstep(0.012, 0.0, abs(grain_at(p + way * 0.10, vec3f(0.42, 0.10, 0.42), wide).a)) + 0.6 * smoothstep(0.010, 0.0, abs(deep));
    if (lake) { crack = split_ice(p, way, wide); }
    var base = select(vec3f(0.16, 0.36, 0.48) * (0.8 + 0.9 * deep), vec3f(0.030, 0.075, 0.095) * (1.0 + 1.4 * deep), lake); base = mix(base, vec3f(0.55, 0.68, 0.74), clamp(crack, 0.0, 1.0) * 0.55);
    let blown = smoothstep(0.02, 0.16, broad.a + 0.35 * grain.a - select(0.0, 0.05, lake)) * select(smoothstep(0.35, 0.8, face.y), 1.0, lake);
    return Matter(mix(base, white, blown), normalize(mix(bumped(face, (grain.xyz * 0.05 + fine.xyz * 0.03) * select(6.0, 1.0, lake), 0.5), drifts, blown)), 0.5, mix(select(0.24, 0.10, lake), 0.75, blown), 0.05, 1.0, select(vec3f(0.010, 0.045, 0.065) * (0.6 + 1.5 * deep), vec3f(0), lake));
  }
  var base = white; var n = drifts; var rough = 0.72;
  if (what > 0.15) {
    if (what > 0.52) { base = vec3f(0.17, 0.17, 0.18) * (0.7 + 0.8 * (grain.a + 0.5)); n = bumped(face, grain.xyz * 0.8 + fine.xyz * 0.6, 0.9); }
    else if (what > 0.38) { let along = grain_at(p, select(vec3f(14.0, 1.2, 14.0), vec3f(1.0, 11.0, 1.0), abs(p.x - HUT.x) < 3.4 && abs(p.z - HUT.z) < 3.4), wide); base = vec3f(0.17, 0.095, 0.05) * (0.6 + 1.0 * (along.a + 0.5)); n = bumped(face, along.xyz * 0.9, 0.9); }
    else { base = vec3f(0.012, 0.026, 0.018) * (0.6 + 1.3 * (fine.a + 0.5)); n = bumped(face, fine.xyz * 1.1 + other.xyz * 0.9, 1.0); }
    // Snow lies where it can: more the more level it is.
    let lies = smoothstep(0.30, 0.52, face.y + 0.55 * grain.a + 0.35 * fine.a) * select(1.0, 0.25, what < 0.38); base = mix(base, white, lies); n = normalize(mix(n, drifts, lies));
  }
  if (length(p.xz - MAN) < 0.8) { // coal for eyes, mouth and buttons; a hat; a carrot
    let o = before_man(p) - vec3f(0, ground(MAN.x, MAN.y) - 0.42, 0); let coal = min(min(length(vec2f(abs(o.x) - 0.09, o.y - 1.60)), min(length(vec2f(o.x, o.y - 1.16)), length(vec2f(o.x, o.y - 0.96)))) - 0.030, max(abs(length(o.xy - vec2f(0, 1.54)) - 0.13) - 0.012, o.y - 1.46));
    if ((coal < 0.0 && o.z < -0.1) || o.y > 1.712) { base = mix(vec3f(0.018), white, smoothstep(0.75, 0.95, face.y) * step(1.8, o.y)); n = face; rough = 0.7; }
    if (o.z < -0.245 && length(o.xy - vec2f(0, 1.52)) < 0.06) { base = vec3f(0.80, 0.23, 0.03); n = face; rough = 0.6; }
  }
  if (told < 0.15 && what < 0.15 && face.y > 0.6 && far < 16.0 && length(p.xz - MAN) > 0.9) {
    let fades = smoothstep(16.0, 9.0, far); let on = litter(p, wide, smoothstep(-0.10, 0.16, broad.a + 0.25 * grain.a)); let deep = on.deep * fades;
    let along = vec3f(p.x * 0.82 + p.z * 0.57, p.y, p.z * 0.82 - p.x * 0.57); let cut = grain_on(along + 2.0, vec3f(0.17, 0.4, 0.62), wide); let step_ = cut.a + 0.05 * grain.a + 0.012 * fine.a; let where_ = smoothstep(-0.12, 0.08, broad.a + 0.04) * (1.0 - deep) * fades;
    let edge = smoothstep(0.022, 0.0, abs(step_ - 0.008)); let up = normalize(vec3f(cut.x * 0.82 - cut.z * 0.57, 0.0, cut.z * 0.82 + cut.x * 0.57) + 1e-5); n = bumped(n, up * -0.38 * edge, 0.8 * where_);
    base *= mix(vec3f(1), mix(vec3f(0.80, 0.85, 0.91), vec3f(1.05), smoothstep(-0.10, 0.03, step_)) * (1.0 - 0.14 * smoothstep(-0.035, 0.0, step_) * smoothstep(0.012, 0.0, step_)), where_);
    n = bumped(n, on.slope, 0.9 * fades); base = mix(base * mix(vec3f(1), vec3f(0.50, 0.60, 0.76), deep), on.base, on.much * fades); rough = mix(rough, 0.6, on.much);
  }
  // Here and there a crystal turns the light into the eye.
  let spark = smoothstep(0.30, 0.36, other.a) * smoothstep(0.55, 0.80, fract(dot(way, vec3f(37.0, 51.0, 43.0)) + other.x * 9.0)) * (1.0 - smoothstep(3.0, 11.0, far)) * step(0.6, base.g);
  return Matter(base, n, clamp(0.5 + grain.a, 0.0, 1.0), rough, 0.04, 1.0, vec3f(0.30, 0.42, 0.55) * spark);
}
