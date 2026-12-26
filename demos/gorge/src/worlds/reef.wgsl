// A coral reef under fifteen metres of clear water, and what is left of a ship. This file is the whole world: change it while
// you swim in it and it is made again, and the light with it. Lines with an at sign are for the engine.
//@ sun 0.5 0.98
//@ walk 12 128
//@ gaze 5 4 139 from 108
//@ fish 900 5.2 62
//@ key 0.13
//@ thing rod 8.40 0.27 135.72 16.46 2.43 129.61 thick 0.17 colour 0.13 0.10 0.06 rough 0.9
//@ thing rod 10.94 -0.21 130.77 15.64 3.14 134.54 thick 0.08 colour 0.13 0.10 0.06 rough 0.9
//@ from 2.85 2.98 20 0 2.6 2.95
//@ gate canyon -4.5 4.0 150 0 5.8 4.1
//@ light 2.75 36
//@ light 5.2 54
//@ light 0.4 74
//@ light 4.4 95
//@ light -4.5 116
//@ light 2.6 131
const SUN = vec3f(9.0, 11.2, 10.4); // what the water leaves of it
const HAZE = vec3f(0.09, 0.55, 1.0);
const DAWN = vec3f(0.05, 0.42, 0.72); // the picture shown while all this is compiled
const GLOSSY = 0.05;
const STEEP = 1.9;
const TOP = 16.0; // the water's surface

// Bright lines where the waves gather the sun.
fn caustic(at: vec2f, time: f32) -> f32 {
  var q = at * 0.75; var sum = 0.0;
  for (var i = 0; i < 3; i++) {
    let s = f32(i); q += vec2f(sin(q.y * 1.7 + time * (0.7 + 0.2 * s) + s), cos(q.x * 1.6 - time * (0.6 + 0.25 * s) + 2.0 * s)) * 0.55;
    sum += 1.0 - abs(sin(q.x + 0.6 * sin(q.y + s)));
    q = vec2f(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8) * 1.35;
  }
  return pow(sum / 3.0, 3.0) * 2.6;
}
// The same from near: a net of thin bright threads that opens and closes, where cells of water meet that each bend the sun their own way.
fn net(at: vec2f, time: f32) -> f32 {
  let q = at * 1.25 + 0.30 * sin(at.yx * 1.9 + vec2f(time * 0.7, 1.0 - time * 0.6)); let home = floor(q); var one = 9.0; var two = 9.0;
  for (var n = 0; n < 9; n++) {
    let c = home + vec2f(f32(n % 3 - 1), f32(n / 3 - 1)); let id = hash3(vec3i(i32(c.x), 83, i32(c.y))); let turn = 6.28 * vec2f(part(id, 1u), part(id, 2u)) + time * (0.6 + 0.5 * vec2f(part(id, 3u), part(id, 4u)));
    let o = c + 0.5 + 0.38 * sin(turn) - q; let d = length(o); if (d < one) { two = one; one = d; } else if (d < two) { two = d; }
  }
  let edge = two - one; return 1.9 * exp(-edge * 13.0) + 0.9 * exp(-edge * 4.0);
}
fn beam(p: vec3f, wide: f32) -> f32 { // the surface's point the sun came through; from afar the threads run together
  let s = sunward(); let at = p.xz + s.xz / max(s.y, 0.2) * (TOP - p.y); let near = 1.0 - smoothstep(0.02, 0.09, wide); let broad = caustic(at, now());
  if (near <= 0.0) { return broad; } return mix(broad, net(at, now()) * (0.55 + 0.6 * broad), near);
}
fn haze(p: vec3f, drift: f32) -> f32 { // more where a beam goes through: wide ones, and dark between
  let s = sunward(); let at = p.xz + s.xz / max(s.y, 0.2) * (TOP - p.y); let shaft = caustic(at * 0.42 + 7.0, now() * 0.5);
  return 0.017 * (0.7 + 0.6 * drift) * (0.25 + 2.6 * (1.0 + 1.6 * burning()) * shaft * shaft);
}
// How the surface slopes: waves of eight lengths, those left out that are too small to see from FAR away.
fn waves(at: vec2f, far: f32) -> vec2f {
  var slope = vec2f(0); var long = 0.42; var turn = 0.6; let warp = vec2f(sin(at.y * 0.23 + now() * 0.3), sin(at.x * 0.19 - now() * 0.24)) * 1.3;
  for (var i = 0; i < 8; i++) {
    let to = vec2f(cos(turn), sin(turn)); let phase = dot(at + warp, to) * long + now() * sqrt(long * 9.8) * 0.55;
    slope += to * (cos(phase) + 0.45 * cos(phase * 2.0 + 1.0)) * 0.085 * pow(0.9, f32(i)) * (1.0 - smoothstep(0.35, 1.3, long * far * 0.0028));
    long *= 1.67; turn += 2.4;
  }
  return slope;
}
fn sky(way: vec3f, sun: vec3f) -> vec3f { // what is left of the light where no rock is: the deep, or the surface from below
  let deep = mix(vec3f(0.02, 0.16, 0.30), vec3f(0.09, 0.62, 0.95), smoothstep(-0.2, 0.9, way.y)) * 1.5;
  if (way.y < 0.04) { return deep; }
  let far = max(TOP - viewer().y, 0.5) / way.y; let slope = waves(viewer().xz + way.xz * far, far); let face = normalize(vec3f(slope.x, -1.0, slope.y));
  // Straight up one sees out through a round window that the waves break; past its edge the surface mirrors the reef's floor.
  let out = refract(way, face, 1.333); var seen: vec3f;
  if (dot(out, out) < 0.5) {
    let back = reflect(way, face); let bed_ = 0.5 + 0.5 * caustic(viewer().xz * 0.2 + back.xz * 3.0, now() * 0.5); seen = mix(vec3f(0.05, 0.36, 0.56), vec3f(0.20, 0.72, 0.80), smoothstep(0.35, 0.95, -back.y)) * 1.5 * (0.75 + 0.35 * bed_);
  } else {
    let high = refract(sun, vec3f(0, -1, 0), 1.333); let near = max(dot(out, high), 0.0); let through = 1.0 - pow(1.0 - clamp(-dot(out, face), 0.0, 1.0), 4.0);
    seen = mix(vec3f(0.05, 0.36, 0.56) * 1.5, mix(vec3f(0.35, 1.7, 2.7), vec3f(2.3, 5.2, 6.4), pow(max(out.y, 0.0), 0.8)) * (0.8 + 0.5 * dot(slope, vec2f(1.8, 1.2))) + SUN * (0.5 * pow(near, 12.0) + 14.0 * pow(near, 700.0)), through) + vec3f(1.6, 3.6, 4.0) * exp(-max(out.y, 0.0) * 14.0) * 0.55; // the whole sky's rim, pressed into a line
  }
  return mix(deep, seen, exp(-far * 0.017) * smoothstep(0.04, 0.16, way.y));
}

const BANKS = 6.6;   // how high the old coral stands beside the sand
const CHANNEL = 3.6; // half the sand between the banks
const ARCH = 8.0;    // how wide an arch of rock spans
const LANE = 2.85;   // how far aside the way to the wreck lies, with nothing on it
fn lane(x: f32, z: f32) -> f32 { return max(abs(x - LANE), (z - 128.0) * 0.5); }
fn middle(z: f32) -> f32 { return LANE + 1.9 * sin((z - 20.0) * 0.068) + 0.8 * sin(z * 0.17); }
// The bed: sand between two banks of old coral that rise to within a few metres of the surface.
// The second number is how far the rock stands over the sand, or lies under it: they meet in an edge, where the water has dug a hollow.
fn bed(x: f32, z: f32) -> f32 { return floor_(x, z).x; }
fn floor_(x: f32, z: f32) -> vec2f {
  let n = noises(array<vec3f, 8>(vec3f(x * 0.11, 1.0, z * 0.09), vec3f(x * 0.33, 2.0, z * 0.33), vec3f(x * 1.3, 3.0, z * 1.3), vec3f(x * 0.6, 7.0, z * 0.6), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 4);
  let open = smoothstep(104.0, 122.0, z) * (1.0 - smoothstep(156.0, 162.0, z));
  let off = abs(x - middle(z) * (1.0 - open)) + n[0] * 2.6 + n[1] * 0.8; let edge = mix(CHANNEL, 11.0, open);
  let bank = BANKS * smoothstep(edge, edge + 7.0, off) + 4.4 * smoothstep(edge - 1.0, edge + 1.1, off) + 3.0 * smoothstep(edge + 6.0, edge + 14.0, off);
  let ends = 9.0 * (1.0 - smoothstep(2.0, 9.0, z)) + 9.0 * smoothstep(155.0, 162.0, z);
  let rock = max(bank, ends) - 1.1 + 1.2 * n[1] + 0.45 * n[2] + 0.7 * n[3] - 4.2 * (1.0 - smoothstep(1.0, 3.1, lane(x, z) - 0.9 * (1.0 - smoothstep(42.0, 46.0, z)))) * smoothstep(9.0, 14.0, z);
  let sand = 0.16 * n[0] + 0.022 * sin((z * 1.2 + x * 0.5 + n[3] * 1.4) * 7.0) - 0.16 * smoothstep(-0.9, 0.0, rock);
  return vec2f(max(rock, sand), rock - sand);
}
fn rod(p: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 { let l = b - a; return length(p - a - l * clamp(dot(p - a, l) / dot(l, l), 0.0, 1.0)) - r; }

// What has broken off lies on the sand before the rock: stones, and pieces of branches. OVER as floor_ tells it.
fn rubble(p: vec3f, ground: vec2f) -> f32 {
  if (ground.y > 0.1 || ground.y < -1.5 || p.y - ground.x > 0.5) { return 9.0; }
  const CELL = 0.40; let c = floor(p.xz / CELL); let id = hash3(vec3i(i32(c.x), 77, i32(c.y))); let q = (p.xz - (c + 0.5) * CELL) - (vec2f(part(id, 1u), part(id, 2u)) - 0.5) * 0.14;
  if (part(id, 3u) > 0.85 - 0.62 * smoothstep(0.1, 1.4, -ground.y)) { return 0.14; }
  let o = vec3f(q.x, p.y - ground.x, q.y); let turn = part(id, 5u) * 6.28; let along = vec3f(cos(turn), 0.25 * (part(id, 6u) - 0.5), sin(turn)) * (0.05 + 0.07 * part(id, 7u));
  if (part(id, 4u) < 0.45) { let knee = along * 0.4 + vec3f(-along.z, 0.02, along.x) * 0.7; return min(rod(o, -along, along, 0.020), rod(o, along * 0.1, knee, 0.016)); }
  return (length(o * vec3f(1.0, 1.5, 1.0) + vec3f(0.0, 0.01, 0.0) + 0.012 * sin(p.zxy * 31.0)) - 0.035 - 0.085 * part(id, 7u) * part(id, 8u)) * 0.6;
}
// One coral of its own kind, its foot at nothing, about a metre tall: how far, and what it is.
fn coral(o: vec3f, id: u32, which: f32) -> vec2f {
  let far = length(o - vec3f(0, 0.5, 0)) - 1.05;
  if (far > 0.6) { return vec2f(far, 0.0); }
  if (which < 0.24) { // a brain: a half ball with winding grooves
    let r = 0.45 + 0.4 * part(id, 2u); let q = o * vec3f(1.0, 1.25, 1.0); let g = noise(o * 2.1 + part(id, 3u) * 40.0);
    return vec2f((length(q) - r - 0.10 * g) * 0.75, 0.2); // its grooves are drawn on it: finer than the mesh
  }
  if (which < 0.44) { // tubes, open at the top
    var d = 9.0;
    for (var k = 0; k < turns(6, o); k++) {
      let a = f32(k) * 1.05 + 6.0 * part(id, 4u); let s = 0.5 + 0.5 * part(id, 5u + u32(k)); let lean = vec2f(cos(a), sin(a)) * (0.13 + 0.16 * s); let tall = 0.35 + 0.85 * s;
      let c = o.xz - lean * (1.0 + 0.55 * o.y); let r = length(c); let wide = 0.085 + 0.045 * s + 0.03 * smoothstep(tall - 0.25, tall, o.y) + 0.008 * sin(o.y * 38.0);
      d = min(d, max(max(abs(r - wide + 0.022) - 0.028, o.y - tall), wide * 0.0 - o.y - 0.3));
      d = min(d, max(r - wide, abs(o.y - tall + 0.22) - 0.02));
    }
    return vec2f(d * 0.8, 0.35);
  }
  if (which < 0.60) { // a table on its stem
    let up = 0.42 + 0.35 * part(id, 2u); let r = length(o.xz); let edge = 0.72 + 0.10 * sin(atan2(o.z, o.x) * 5.0 + part(id, 3u) * 6.0) + 0.05 * sin(atan2(o.z, o.x) * 13.0);
    let dish = max(abs(o.y - up - 0.16 * r * r) - 0.045 - 0.016 * noise(o * 14.0), r - edge); return vec2f(min(dish * 0.75, max(r - 0.09 - 0.35 * pow(clamp(o.y / up, 0.0, 1.0), 3.0), abs(o.y - up * 0.5) - up * 0.5)), 0.5);
  }
  if (which < 0.84) { // staghorn: each branch folds into two
    var q = o; var d = 9.0; var size = 1.0; let c = 0.86 - 0.1 * part(id, 2u); let s = sqrt(1.0 - c * c);
    let turn = part(id, 3u) * 6.0; q = vec3f(q.x * cos(turn) - q.z * sin(turn), q.y, q.x * sin(turn) + q.z * cos(turn));
    for (var k = 0; k < turns(6, o); k++) {
      d = min(d, rod(q, vec3f(0, -0.05, 0), vec3f(0, 0.34, 0), 0.062 - 0.03 * clamp(q.y, 0.0, 1.0)) / size);
      q.y -= 0.24; q.x = abs(q.x); q = vec3f(q.x * c - q.y * s, q.x * s + q.y * c, q.z); q = vec3f(q.x * 0.5 - q.z * 0.866, q.y, q.x * 0.866 + q.z * 0.5) * 1.17; size *= 1.17;
    }
    return vec2f(d * 0.85, 0.65);
  }
  // A fan that stands across the current, full of holes.
  let turn = part(id, 3u) * 3.0; let q = vec3f(o.x * cos(turn) - o.z * sin(turn), o.y, o.x * sin(turn) + o.z * cos(turn));
  let at = vec2f(q.x, q.y - 0.05); let r = length(at); let a = atan2(at.x, at.y); let bend = 0.10 * sin(q.x * 3.0 + 1.0) + 0.04 * sin(q.y * 5.0);
  let vein = abs(sin(a * 9.0 + 0.6 * sin(r * 7.0))) * r * 0.10 - 0.034; let ring = abs(fract(r * 9.0 + 0.3 * sin(a * 14.0)) - 0.5) * 0.11 - 0.024;
  let outline = max(r - 1.05 - 0.07 * sin(a * 7.0), abs(a) - 1.15 + 0.12 * sin(r * 9.0));
  return vec2f(min(max(max(min(vein, ring), outline), abs(q.z - bend) - 0.042), rod(q, vec3f(0, -0.2, 0.08), vec3f(0, 0.3, 0.1), 0.045)) * 0.7, 0.8);
}
fn corals(p: vec3f, ground: f32) -> vec3f { // how far, what it is, and how far the knob is it grows on
  let above = p.y - ground; if (above > 3.0) { return vec3f(above * 0.45 - 0.4, 0.0, 9.0); }
  const CELL = 1.26; let home = vec2i(floor(p.xz / CELL)); var best = vec3f(9.0, 0.0, 9.0);
  for (var n = 0; n < turns(9, p); n++) {
    let c = home + vec2i(n % 3 - 1, n / 3 - 1); let id = hash3(vec3i(c.x, 5, c.y));
    let at = (vec2f(c) + 0.25 + 0.5 * vec2f(part(id, 20u), part(id, 21u))) * CELL; let flat = length(p.xz - at);
    if (flat > 1.7) { if (flat - 1.2 < best.x) { best.x = flat - 1.2; } continue; }
    let under = floor_(at.x, at.y); let foot = under.x; if (under.y < 0.10 && part(id, 22u) > 0.05) { continue; }
    if (lane(at.x, at.y) < 1.7 + 2.3 * (1.0 - smoothstep(42.0, 46.0, at.y))) { continue; } // and none in the whole width of the gate one comes in by, as far as the first lantern
    let low = 1.0 - smoothstep(1.6, 3.4, foot); // near the way it grows thicker, and there are more branches and fans than balls
    if (part(id, 24u) > 0.75 * low + 0.25 + 2.4 * noise(vec3f(at.x * 0.19, 9.0, at.y * 0.19)) + 0.25) { continue; } // gardens, and bare rock between
    let size = 0.50 + 0.80 * part(id, 23u); let which = mix(part(id, 1u), 0.18 + 0.82 * part(id, 1u), low);
    let d = coral((p - vec3f(at.x, foot - 0.10 - 0.22 * smoothstep(0.8, 2.0, foot), at.y)) / size, id, which); if (d.x * size < best.x) { best.x = d.x * size; best.y = d.y; }
    // It grows on a knob of the reef that reaches into the wall, however far the sea has hollowed that.
    if (under.y > 0.1) { best.z = min(best.z, rod(p, vec3f(at.x, foot - 1.15, at.y), vec3f(at.x, foot - 0.42, at.y), 0.30)); }
  }
  return best;
}
// The ship on her side, her deck gone: ribs, what planks are left, a mast in the sand.
fn wreck(p: vec3f) -> f32 {
  var o = p - vec3f(7.5, -0.7, 138.0); let c = 0.94; let s = 0.342; o = vec3f(o.x * 0.97 - o.z * 0.24, o.y, o.x * 0.24 + o.z * 0.97); o = vec3f(o.x * c - o.y * s, o.x * s + o.y * c, o.z);
  let t = o.z / 13.5; if (abs(t) > 1.15 || o.y > 8.5) { return (max(abs(o.z) - 13.0, o.y - 7.0) + 0.4); }
  let wide = 4.0 * sqrt(max(1.0 - t * t * abs(t), 0.0)); let up = clamp(o.y / 5.6, 0.0, 1.3); let half = wide * pow(up, 0.42) + 0.02;
  let skin = (abs(o.x) - half) * 0.62; let n = noises(array<vec3f, 8>(vec3f(o.z * 0.35, o.y * 0.5, sign(o.x) * 3.0), vec3f(o.z * 0.12, floor(o.y / 0.32) * 2.3, sign(o.x) * 9.0), o * 5.0, vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 3);
  let rail = o.y - 4.6 - 1.6 * t * t - 1.6 * n[0]; let seam = smoothstep(0.125, 0.15, abs(fract(o.y / 0.32) - 0.5) * 0.32);
  let gone = 0.16 + 0.55 * n[1] + 0.9 * n[0] - 0.25 * smoothstep(1.5, 4.5, o.y); // planks end where the noise says
  let planks = max(max(abs(skin) - 0.075 + 0.045 * seam, rail), -gone * 0.8);
  let rib = max(max(abs(o.z - round(o.z / 1.15) * 1.15) - 0.09, abs(skin + 0.13) - 0.13), o.y - 5.6 - 1.4 * t * t - 0.8 * n[0]);
  let keel = max(max(abs(o.x) - 0.17, abs(o.y - 0.1 - 2.5 * pow(abs(t), 5.0)) - 0.28), abs(o.z) - 13.4); let stem = rod(o, vec3f(0, 0.2, -12.6), vec3f(0, 6.4, -15.0), 0.17);
  let beams = max(max(abs(o.y - 3.5) - 0.10, abs(o.z - round(o.z / 2.3) * 2.3) - 0.11), max(skin, 0.1 - abs(fract(o.z / 13.8 + 0.3)) + 0.2));
  return (min(min(planks, rib), min(min(keel, stem), beams)) + 0.02 * n[2]);
}
// Three great arches the reef has grown over the way, the last one the gate.
fn arch(p: vec3f) -> f32 {
  let z = select(select(88.0, 47.0, p.z < 67.0), 150.0, p.z > 119.0); let last = p.z > 119.0; let x = select(middle(z) + select(1.0, -0.5, p.z < 67.0), -4.5, last);
  let o = p - vec3f(x, 0.0, z + select(0.25, 0.0, last) * (p.x - x));
  let far = length(o) - ARCH - 5.0; if (far > 1.0) { return far; }
  let r = length(o.xy * vec2f(1.0, 0.92)); let a = atan2(o.y, o.x); let thick = 1.7 + 0.7 * sin(a * 3.0 + z) + 1.1 * abs(cos(a));
  return (length(vec2f(r - ARCH, o.z)) - thick) * 0.75;
}
// Colonies that cover the old reef: knobs side by side, in patches. How high they stand here, 0 to 1, and how much of a patch it is.
fn colony(p: vec3f) -> vec2f {
  let much = smoothstep(0.02, 0.16, noise(p * 0.8 + 21.0)); if (much == 0.0) { return vec2f(0); }
  let w = noise(p * 1.9 + 5.0); let q = p * 13.0 + vec3f(4.0, 3.0, -4.0) * w;
  return vec2f(sqrt(abs(sin(q.x + 0.6 * sin(q.y)) * sin(q.y + 0.6 * sin(q.z)) * sin(q.z + 0.6 * sin(q.x)))), much);
}
// Shelves of plate coral, one over the other, that stand out from the wall in places: how far P is from one, WALL from the wall itself; and how much of such a place it is.
// None farther off than one sees them well: they took a quarter of the world's vertices there.
fn plates(p: vec3f, wall: f32) -> vec2f {
  let of_wall = select(0.0, 40.0, p.x > 0.0); // where they are and how long changes along the wall only: outwards one would break off and go on as a loose stone
  let much = smoothstep(0.02, 0.14, noise(vec3f(of_wall, p.y * 0.22, p.z * 0.33) + 31.0)) * smoothstep(2.6, 3.6, lane(p.x, p.z)) * (1.0 - smoothstep(9.0, 11.0, lane(p.x, p.z))) * max(smoothstep(2.3, 2.9, p.y), smoothstep(0.5, 1.0, p.y) * smoothstep(5.5, 7.0, min(abs(p.x - middle(p.z)), lane(p.x, p.z))) * (1.0 - smoothstep(100.0, 104.0, p.z))); /* over the head of who walks there */ if (much <= 0.0) { return vec2f(9.0, 0.0); }
  let lie = p.y / 0.62 + 1.1 * noise(vec3f(of_wall, 4.0, p.z * 0.5)) - 0.28 * max(wall, 0.0); let row = floor(lie); let up = abs(fract(lie) - 0.5) * 0.62;
  let long = (0.30 + 0.34 * noise(vec3f(of_wall, row * 3.7, p.z * 1.1)) + 0.05 * noise(vec3f(of_wall, row, p.z * 5.0))) * much * 1.7;
  return vec2f(max(up - 0.055 - 0.05 * smoothstep(long, 0.0, wall), wall - long) * 0.7, much);
}
fn field(p: vec3f) -> f32 {
  let both = floor_(p.x, p.z); let ground = both.x; var d = min((p.y - ground) * 0.36, arch(p));
  if (abs(d) < 2.0) { // the banks: ledges and holes the animals before these have left
    let n = noises(array<vec3f, 8>(p * vec3f(0.42, 0.75, 0.42), p * vec3f(1.1, 1.7, 1.1), p * 3.1, vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 3);
    d += (0.62 * abs(n[0]) + 0.30 * abs(n[1]) + 0.05 * n[2] - 0.22) * max(smoothstep(0.05, 0.9, both.y), smoothstep(1.0, 2.0, p.y));
    if (abs(d) < 0.4 && both.y > 0.15) { let k = colony(p); d -= 0.11 * k.x * k.y; }
    if (d < 1.2 && d > -0.3) { // over the crest there is no wall a step farther in, and a shelf there would hang loose
      let within = floor_(p.x + 1.2 * sign(p.x - LANE), p.z).x - p.y;
      if (within > -0.3 || arch(p) < 0.9) { d = min(d, plates(p, d + 1.2 * min(smoothstep(0.3, -0.3, within), smoothstep(0.3, 0.9, arch(p)))).x); }
    }
  }
  let c = corals(p, ground); d = min(min(soft_min(d, c.z, 0.45), c.x), rubble(p, both)); if (p.z < 108.0) { return d; }
  return min(d, wreck(p));
}
fn kind(p: vec3f, n: vec3f) -> f32 { // 0 sand, by 0.15 the kinds of coral, 0.95 wood, 0.1 the old reef
  let both = floor_(p.x, p.z); let ground = both.x; let c = corals(p, ground); if (p.z > 108.0 && wreck(p) < 0.03) { return 0.95; }
  if (c.x < 0.024) { return c.y; }
  if (rubble(p, both) < 0.015) { return 0.055; }
  return 0.1 * max(smoothstep(-0.03, 0.10, both.y), smoothstep(0.10, 0.35, p.y - ground));
}
fn living(p: vec3f, what: f32) -> vec3f { // the reef's colours, in patches
  let a = noise(p * 0.55 + 3.0); let b = noise(p * 0.45 + 17.0);
  if (what < 0.27) { return mix(vec3f(0.62, 0.55, 0.16), vec3f(0.26, 0.60, 0.34), smoothstep(-0.15, 0.2, a)); }
  if (what < 0.42) { return mix(vec3f(0.80, 0.24, 0.62), vec3f(0.95, 0.62, 0.12), smoothstep(-0.1, 0.15, b)); }
  if (what < 0.57) { return mix(vec3f(0.44, 0.36, 0.62), vec3f(0.60, 0.46, 0.28), smoothstep(-0.1, 0.2, a)); }
  if (what < 0.72) { return mix(vec3f(0.92, 0.50, 0.30), vec3f(0.34, 0.42, 0.92), smoothstep(-0.05, 0.15, b)); }
  return mix(vec3f(0.85, 0.14, 0.20), vec3f(0.78, 0.38, 0.80), smoothstep(-0.05, 0.15, a));
}
fn coarse(p: vec3f, slope: vec3f) -> array<vec3f, 2> {
  let sand = 1.0 - smoothstep(0.15, 0.5, p.y);
  return array<vec3f, 2>(mix(vec3f(0.36, 0.30, 0.30), vec3f(0.66, 0.62, 0.48), sand), vec3f(0));
}
// The animals side by side, one in each cell of SIZE metres: how far P is from the nearest one's middle, in cells; its number; which way that middle lies.
struct Polyp { far: f32, id: f32, to: vec3f }
fn polyps(p: vec3f, size: f32) -> Polyp {
  let q = p / size; let home = floor(q - 0.5); var best = Polyp(9.0, 0.0, vec3f(0));
  for (var n = 0; n < turns(8, p); n++) { let c = home + vec3f(f32(n & 1), f32((n >> 1) & 1), f32(n >> 2)); let id = hash3(vec3i(c)); let o = q - c - 0.25 - 0.5 * vec3f(part(id, 1u), part(id, 2u), part(id, 3u)); let d = dot(o, o); if (d < best.far) { best = Polyp(d, part(id, 4u), o); } }
  best.far = sqrt(best.far); return best;
}
// The skin such animals make: cups with a pale rim and a dark mouth, small ridges running to it. SLOPE leans by it; X darkens or lightens.
fn skin(p: vec3f, face: vec3f, size: f32, wide: f32) -> vec4f {
  let near = 1.0 - smoothstep(size * 0.16, size * 0.45, wide); if (near <= 0.0) { return vec4f(0); }
  let c = polyps(p, size); let flat = c.to - face * dot(c.to, face); let r = length(flat); let side = normalize(cross(face, vec3f(0.31, 0.83, 0.47))); let t = atan2(dot(flat, side), dot(flat, cross(face, side)));
  let rim = exp(-pow((r - 0.36) * 9.0, 2.0)); let mouth = smoothstep(0.20, 0.08, r); let ridges = cos(t * 12.0) * smoothstep(0.12, 0.25, r) * smoothstep(0.62, 0.45, r);
  return vec4f(flat / max(r, 0.01) * (r - 0.36) * rim * -7.0, (0.55 * rim - 0.60 * mouth + 0.20 * ridges + 0.35 * (c.id - 0.5) - 0.25 * smoothstep(0.5, 0.75, r))) * near;
}
// A brain coral's ridges: waves of one length on the skin, each stretch of it with a direction of its own; where two meet they bend and fork.
// How high the ridge stands, 0 to 1.
fn ridges_(p: vec3f, face: vec3f) -> f32 {
  const LONG = 0.052; let q = p / 0.115; let home = floor(q - 0.5); var sum = vec2f(0);
  for (var n = 0; n < turns(8, p); n++) {
    let c = home + vec3f(f32(n & 1), f32((n >> 1) & 1), f32(n >> 2)) + 0.5; let id = hash3(vec3i(c * 2.0)); let o = (q - c) * 0.115; let d = dot(q - c, q - c); let much = max(1.0 - d * 0.62, 0.0); if (much <= 0.0) { continue; }
    let to = vec3f(part(id, 1u), part(id, 2u), part(id, 3u)) - 0.5; let along = normalize(to - face * dot(to, face) + 1e-4) * 6.2832 / LONG; let turn = dot(along, o) + 6.2832 * part(id, 4u); let w = much * much;
    sum += w * vec2f(cos(turn), sin(turn));
  }
  return 0.5 + 0.5 * sum.x / max(length(sum), 1e-4);
}
fn matter(p: vec3f, face: vec3f, what: f32, wear: f32, way: vec3f, far: f32, wide: f32) -> Matter {
  let broad = grain_at(p, vec3f(0.31), wide); let grain = grain_at(p, vec3f(2.7), wide); let fine = grain_at(p, vec3f(11.0), wide); let other = grain_at(p.zyx + 3.7, vec3f(23.0), wide);
  var base = vec3f(0.74, 0.69, 0.53) * (0.80 + 0.5 * (fine.a + 0.5)); var n = bumped(face, grain.xyz * 0.35 + fine.xyz * 0.4 + other.xyz * 0.4, 0.8); var glow = vec3f(0); var rough = 0.8;
  if (what > 0.9) { // wood, green with what grows on it
    let along = grain_at(p, vec3f(3.0, 9.0, 0.7), wide); base = vec3f(0.17, 0.12, 0.08) * (0.6 + 1.1 * (along.a + 0.5)); base = mix(base, vec3f(0.16, 0.26, 0.10), smoothstep(-0.02, 0.14, broad.a + 0.35 * face.y + 0.3 * grain.a));
    base = mix(base, living(p * 1.7, 0.7), smoothstep(0.16, 0.22, grain.a + 0.4 * broad.a)); n = bumped(face, along.xyz * 0.8 + fine.xyz * 0.6, 0.9);
  } else if (what > 0.17 && abs(fract((what - 0.2) / 0.15 + 0.5) - 0.5) < 0.12) { // between two kinds' numbers lies an edge: it counts as reef
    base = living(p + 0.25 * grain.xyz, what); let cup = skin(p, face, select(0.030, 0.046, what < 0.27), wide); let polyp = 0.55 * cup.w + grain_at(p, vec3f(17.0), wide).a; // the animals themselves, dot by dot
    base *= 0.62 + 0.55 * wear + 0.9 * polyp; base = mix(base, vec3f(0.92, 0.88, 0.78), smoothstep(0.62, 0.95, wear) * 0.45); n = bumped(face, fine.xyz * 0.6 + other.xyz * 0.5 - cup.xyz * 0.55, 0.8);
    if (what < 0.27) { // a brain's ridges, side by side and winding, a pale crest and a dark groove
      let near = 1.0 - smoothstep(0.004, 0.012, wide); let e = 0.004; let side = normalize(cross(face, vec3f(0.31, 0.83, 0.47))); let other_ = cross(face, side); let ridge = ridges_(p, face); let rise = vec2f(ridges_(p + side * e, face), ridges_(p + other_ * e, face)) - ridge;
      base = mix(base, living(p * 0.4, what) * mix(0.30, 1.08, smoothstep(0.02, 0.42, ridge)) * (0.85 + 0.6 * other.a), near); n = normalize(mix(n, bumped(face, (side * rise.x + other_ * rise.y) / e * 0.011 + other.xyz * 0.25, 1.0), near));
    }
    glow = base * vec3f(0.05, 0.10, 0.09) * smoothstep(0.05, 0.2, polyp); rough = 0.6;
  } else {
    // Sand: ripples the swell has made, their backs finer than their hollows; shells, a star now and then.
    let bend = 0.9 * grain_at(p, vec3f(0.23), wide).a * 4.0; let u = (p.z * 0.94 + p.x * 0.34) / 0.115 + bend; let fine_away = 1.0 - smoothstep(0.010, 0.035, wide); let ripple = cos(u * 6.2832) + 0.35 * cos(u * 12.5664 + 1.0); let steep = -(sin(u * 6.2832) + 0.7 * sin(u * 12.5664 + 1.0));
    let sandy = smoothstep(0.75, 0.93, face.y) * smoothstep(0.03, 0.0, what) * fine_away; n = normalize(n + vec3f(0.34, 0, 0.94) * -steep * 0.26 * sandy); base *= 1.0 + 0.11 * ripple * sandy;
    if (sandy > 0.02 && wide < 0.03) { for (var k = 0; k < turns(2, p); k++) {
      let size = select(1.7, 0.33, k == 0); let g = p.xz / size; let id = hash3(vec3i(vec2i(floor(g)), 61 + k)); if (part(id, 1u) > 0.32) { continue; }
      let o = (fract(g) - 0.3 - 0.4 * vec2f(part(id, 2u), part(id, 3u))) * size; let a = part(id, 4u) * 6.28; let q = vec2f(o.x * cos(a) + o.y * sin(a), o.y * cos(a) - o.x * sin(a)); let r = length(q); let t = atan2(q.y, q.x); var d = 0.0; var dye = vec3f(0); var up = 0.0;
      if (k == 0) { let one = 0.012 + 0.016 * part(id, 5u); d = max(r - one, -q.y - 0.55 * one); let ribs = cos(atan2(q.x, q.y + one * 0.55) * 22.0); dye = mix(vec3f(0.80, 0.70, 0.60), vec3f(0.55, 0.26, 0.20), part(id, 6u)) * (0.72 + 0.28 * ribs); up = 1.0; }
      else { let one = 0.10 + 0.06 * part(id, 5u); let arm = abs(fract(t / 1.25664 + 0.5) - 0.5) * 1.25664; let along_ = r * cos(arm); let off = r * sin(arm); d = max(off - 0.30 * one * (1.0 - along_ / one) - 0.005, along_ - one); dye = mix(vec3f(0.70, 0.16, 0.04), vec3f(0.45, 0.08, 0.30), step(0.5, part(id, 6u))) * (0.7 + 0.7 * smoothstep(0.004, 0.001, abs(off)) + 0.5 * fine.a); up = 0.8; }
      let much = smoothstep(max(wide, 0.001), 0.0, d); base = mix(base * (1.0 - 0.35 * smoothstep(0.02, 0.0, d)), dye, much); n = normalize(mix(n, normalize(face + vec3f(o.x, 0.0, o.y) / max(r, 0.004) * smoothstep(-0.012, 0.0, d) * up), much)); rough = mix(rough, 0.45, much);
    } }
    let old = smoothstep(0.02, 0.08, what + 0.05 * grain.a); let patch_ = smoothstep(0.02, 0.10, broad.a + 0.35 * grain.a); var crust = mix(mix(vec3f(0.30, 0.20, 0.15), vec3f(0.52, 0.32, 0.40), smoothstep(-0.12, 0.12, grain.a + 0.6 * broad.a)), living(p + 5.0, 0.3 + 0.5 * step(0.0, noise(p * 0.2))), patch_ * 0.35) * (0.55 + 0.75 * wear);
    let knobs = colony(p); let torn = 0.11 * grain.a + 0.05 * fine.a; let seam = noise(p * 0.31 + 2.0) + torn; let cup = skin(p, face, 0.038, wide); let alive = living(p * 0.8 + 11.0 + 0.35 * grain.xyz, 0.3 + 0.55 * step(0.0, seam)) * (1.0 + 0.8 * cup.w) * (0.45 + 0.55 * smoothstep(0.0, 0.012, abs(seam))) * mix(0.22, 1.05, smoothstep(0.15, 0.85, knobs.x)) + vec3f(0.12) * smoothstep(0.8, 1.0, knobs.x);
    let covers = smoothstep(0.25, 0.42, knobs.y + 0.8 * grain.a + 0.4 * fine.a); crust = mix(crust, alive, covers);
    // Bare rock is never bare: thin crusts grow over each other, each with a pale edge and its own colour, and barnacles sit on them.
    let level = (grain_at(p + 1.7, vec3f(0.95), wide).a + 0.16 * grain.a + 0.035 * fine.a) * 5.5; let at = fract(level) - 0.5; let plate = hash3(vec3i(i32(floor(level + 0.5)), 91, 3)); let bare = 1.0 - covers; let up = normalize(broad.xyz * 0.23 + grain.xyz * 0.8 + fine.xyz * 0.5 + 1e-5);
    let over = smoothstep(0.0, 0.03, at) * smoothstep(0.14, 0.04, at); let under = smoothstep(-0.13, -0.01, at) * smoothstep(0.012, -0.004, at); let tint = mix(mix(vec3f(0.78, 0.26, 0.42), vec3f(0.36, 0.42, 0.12), step(0.38, part(plate, 1u))), mix(vec3f(0.86, 0.40, 0.14), vec3f(0.70, 0.58, 0.40), step(0.84, part(plate, 1u))), step(0.66, part(plate, 1u)));
    crust = mix(crust, crust * 0.35 + tint * 0.62 * (0.50 + 0.65 * wear), bare); crust *= 1.0 + bare * (0.75 * over - 0.62 * under);
    let shells = skin(p + 3.0, face, 0.021, wide); let few = bare * smoothstep(0.06, 0.15, grain_at(p + 9.0, vec3f(1.1), wide).a); let shell = few * smoothstep(0.10, 0.45, shells.w); crust = mix(crust, vec3f(0.62, 0.58, 0.50) * (0.5 + 0.7 * wear), shell * 0.75) * (1.0 - 0.45 * few * smoothstep(0.0, -0.4, shells.w));
    base = mix(base, crust * mix(0.55 + 0.9 * (fine.a + 0.5), 0.75 + 0.5 * (other.a + 0.5), bare), old); n = normalize(mix(n, bumped(face, broad.xyz * 0.5 + grain.xyz * mix(0.9, 0.55, bare) + fine.xyz * mix(0.9, 0.55, bare) + other.xyz * 0.5 * bare - cup.xyz * 0.6 * covers - shells.xyz * 0.7 * few - up * 0.9 * (over + under) * bare, 0.9), old));
  }
  base *= exp(-far * vec3f(0.045, 0.012, 0.006)); // the water takes the red first
  return Matter(base, n, clamp(0.4 + wear * 0.4 + grain.a, 0.0, 1.0), rough, 0.03, 0.20 + 1.45 * beam(p, wide), glow);
}
