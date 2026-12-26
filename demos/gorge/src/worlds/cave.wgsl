// A cavern under the mountain: what light there is comes from crystals, from small things that live here, and from one hole in
// the roof. This file is the whole world: change it while you stand in it and it is made again. Lines with an at sign are for the engine.
//@ sun 0.7 1.22
//@ walk 14 140 13 4
//@ water -0.12
//@ key 0.05
//@ steady 0.99
//@ glances
//@ from 0 3.9 18 0 1.7 3.9
//@ gate minster 0 4.0 146.5 0 1.7 3.9
//@ light 1.8 33
//@ light 5.2 52
//@ light 1.9 66
//@ light -2.6 79
//@ light -5.0 98
const SUN = vec3f(60.0, 53.0, 41.0);
const HAZE = vec3f(0.80, 0.92, 1.0);
const DAWN = vec3f(0.03, 0.10, 0.12); // the picture shown while all this is compiled
const GLOSSY = 0.05;
const STEEP = 1.7;
const SHAFT = vec3f(0.2214, 0.9391, 0.2629); // towards the sun of the first line above
const TOP = 25.0; // the mountain's back, which keeps the sun out
const PASSAGE = 5.4; // from the way to the rock beside it
const ROOF = 6.2;    // how high the rock hangs over it
const HALL = 14.5;   // from the middle of the great hall to its walls
const DOME = 14.0;   // how high the great hall is
const DRIPS = 3.6;   // the longest a dripstone hangs
fn middle(z: f32) -> f32 { return 3.6 * sin((z - 18.0) * 0.055) * (1.0 - smoothstep(116.0, 136.0, z)); } // the way
fn hall(z: f32) -> f32 { return smoothstep(56.0, 72.0, z) * (1.0 - smoothstep(98.0, 114.0, z)); }
// The day comes down one shaft: narrow, and as wide as its hole when all the lanterns burn.
fn aside(p: vec3f) -> f32 { let o = p - vec3f(-1.5, 0.0, 85.0); return length(o - SHAFT * dot(o, SHAFT)); }
fn day(p: vec3f) -> f32 { let wide = 1.9 + 3.6 * smoothstep(0.0, 1.0, burning()); return smoothstep(wide + 0.9, wide - 1.1, aside(p) + 0.45 * noise(p * vec3f(0.9, 0.1, 0.9))); }
// Who stands in the light sees out of it: the air is thinner round him than it looks from outside.
fn haze(p: vec3f, drift: f32) -> f32 { return select(0.013 * (0.4 + 1.3 * drift) * select(1.0 - 0.72 * hall(p.z), mix(0.1, mix(0.22, 1.0, smoothstep(3.0, 11.0, aside(viewer()))), day(p)), aside(p) < 7.0), 0.0, p.y > TOP); }
fn sky(way: vec3f, sun: vec3f) -> vec3f {
  if (all(grain_on(way * 3.0 + 0.37, vec3f(1), 0.0) == vec4f(0))) { return vec3f(0.10, 0.15, 0.22); } // where light is gathered: hardly any of the day gets down here
  let out = viewer() + way * (TOP - viewer().y) / max(way.y, 0.05); if (day(out) < 0.5 && viewer().z < 130.0) { return vec3f(0.012, 0.020, 0.018); } // what still covers the hole
  return vec3f(0.9, 1.4, 2.1) + vec3f(5.0, 4.0, 2.6) * pow(max(dot(way, sun), 0.0), 6.0);
}

fn bed(x: f32, z: f32) -> f32 { // the floor: a dry way, and the lake on both sides of it
  let off = abs(x - middle(z)); let n = noise(vec3f(x * 0.35, 3.0, z * 0.35));
  return 0.12 + 0.16 * n + 0.05 * noise(vec3f(x * 1.7, 5.0, z * 1.7)) - 1.1 * smoothstep(1.7, 4.2, off + 1.6 * n) * hall(z) + 0.10 * max(off - 2.0, 0.0) * (1.0 - hall(z));
}
fn rubble(p: vec3f, ground: f32) -> f32 { // stones that fell from the roof, more of them along the walls
  let above = p.y - ground; if (above > 0.5) { return above - 0.3; } var d = 0.25;
  const CELL = 0.55; let home = vec2i(floor(p.xz / CELL));
  for (var n = 0; n < turns(4, p); n++) {
    let c = home + vec2i(select(-1, 0, fract(p.x / CELL) > 0.5) + n % 2, select(-1, 0, fract(p.z / CELL) > 0.5) + n / 2); let id = hash3(vec3i(c.x, 77, c.y)); let at = (vec2f(c) + 0.3 + 0.4 * vec2f(part(id, 1u), part(id, 2u))) * CELL;
    let off = abs(at.x - middle(at.y)); if (part(id, 3u) > 0.10 + 0.13 * max(off - 1.0, 0.0)) { continue; }
    let size = 0.03 + 0.13 * part(id, 4u) * part(id, 4u) * smoothstep(1.0, 2.4, off); let o = vec3f(p.x - at.x, above - size * 0.35, p.z - at.y); let a = part(id, 5u) * 6.28; let q = abs(vec3f(o.x * cos(a) + o.z * sin(a), o.y * 1.3 + 0.3 * o.x, o.z * cos(a) - o.x * sin(a)));
    d = min(d, max(max(dot(q, vec3f(0.62, 0.62, 0.48)), dot(q, vec3f(0.30, 0.80, 0.52))), max(q.x, q.z) * 0.92) - size);
  }
  return d * 0.7;
}
fn roof(x: f32, z: f32) -> f32 { // how high the hollow is there
  let big = hall(z); let wide = mix(PASSAGE, HALL, big) + 1.2 * sin(z * 0.31); let high = mix(ROOF, DOME, big) + 0.8 * sin(z * 0.23 + 1.0);
  let q = (x - middle(z)) / wide; return 0.6 + high * sqrt(max(1.0 - q * q, 0.0));
}
// Dripstone: in each cell of a grid one that hangs, one that stands, or both, and then sometimes a pillar.
fn dripstone(p: vec3f, ground: f32) -> f32 {
  const CELL = 2.3; let home = vec2i(floor(p.xz / CELL)); var d = 1.1;
  for (var n = 0; n < turns(9, p); n++) {
    let c = home + vec2i(n % 3 - 1, n / 3 - 1); let id = hash3(vec3i(c.x, 41, c.y)); let at = (vec2f(c) + 0.22 + 0.56 * vec2f(part(id, 1u), part(id, 2u))) * CELL;
    let r = length(p.xz - at); if (r > 1.9) { d = min(d, r - 0.8); continue; }
    let top = roof(at.x, at.y); let off = abs(at.x - middle(at.y)); if (top < 1.2 || at.y > 138.0 || length(at - vec2f(0.0, 86.5)) < 8.0) { continue; }
    let wave = 0.018 * abs(sin(atan2(p.z - at.y, p.x - at.x) * floor(5.0 + 5.0 * part(id, 10u)) + 1.5 * sin(p.y * 1.3))) + 0.050 * noise(vec3f(p.x * 1.5, p.y * 2.6, p.z * 1.5 + 9.0)) + 0.012 * sin(p.y * (13.0 + 8.0 * part(id, 3u)) + 2.0 * p.x);
    if (part(id, 4u) > 0.25) { // it hangs: thin at its tip, wider the higher
      let long = (0.5 + DRIPS * part(id, 5u) * part(id, 5u)) * (0.5 + top * 0.075); let up = p.y - max(top - long, 2.7);
      d = min(d, max(r - 0.035 - 0.15 * max(up, 0.0) * (0.6 + 0.6 * part(id, 6u)) - wave * smoothstep(0.0, 0.8, up), -up) * 0.85);
    }
    if (part(id, 7u) > 0.45 && off > 2.0 && off < 9.5) {
      let tall = 0.4 + 2.6 * part(id, 8u) * part(id, 8u) + select(0.0, 30.0, part(id, 9u) > 0.90 && off > 2.8); let left = tall - (p.y - ground);
      d = min(d, max(r - min(0.34 * sqrt(max(left, 0.0) * 0.35), 0.19) - min(0.12 * max(left, 0.0), 0.32) - wave - 0.25 * smoothstep(0.5, 0.0, p.y - ground), -left) * 0.8);
    }
  }
  return d;
}
// Where the crystals grow: a foot, and which colour.
fn druse(i: i32) -> vec4f {
  switch (i) { case 0: { return vec4f(-2.6, 0.0, 28.0, 0.0); } case 1: { return vec4f(5.6, 0.0, 44.0, 1.0); } case 2: { return vec4f(8.2, -0.5, 70.0, 0.0); }
    case 3: { return vec4f(-9.5, -0.6, 84.0, 1.0); } case 4: { return vec4f(3.8, -0.4, 99.0, 0.0); } default: { return vec4f(-3.4, 0.2, 118.0, 1.0); } }
}
fn crystals(p: vec3f) -> vec2f { // how far, and the colour
  var best = vec2f(9.0, 0.0);
  for (var i = 0; i < turns(6, p); i++) {
    let at = druse(i); let o = p - at.xyz; let far = length(o - vec3f(0, 0.8, 0)) - 2.4; if (far > 0.4) { best.x = min(best.x, far); continue; }
    for (var k = 0; k < turns(7, p); k++) {
      let id = hash3(vec3i(i, k, 13)); let a = f32(k) * 0.9 + 0.5 * part(id, 1u); let lean = select(0.30 + 0.45 * part(id, 2u), 0.06, k == 0); let axis = normalize(vec3f(cos(a) * lean, 1.0, sin(a) * lean));
      let q = o - vec3f(cos(a), 0.0, sin(a)) * 0.24 * f32(min(k, 1)); let t = dot(q, axis); let s = q - axis * t; let side = normalize(cross(axis, vec3f(0.0, 0.1, 1.0))); let u = vec2f(dot(s, side), dot(s, cross(axis, side)));
      let long = select(0.6 + 0.9 * part(id, 3u), 2.1, k == 0); let thick = 0.10 + 0.075 * long;
      let hex = max(abs(u.x) * 0.866 + abs(u.y) * 0.5, abs(u.y)) - thick; let d = max(max(hex, (hex + thick) * 0.75 + t - long), -t - 0.5) * 0.86; if (d < best.x) { best = vec2f(d, at.w); }
    }
  }
  return best;
}
// Mushrooms stand in groups with dark between them: how far AT is from the middle of its cell's group, and the group's number; far off where there is none.
fn group(at: vec2f) -> vec2f {
  let c = floor(at / 3.1); let id = hash3(vec3i(i32(c.x), 23, i32(c.y))); let foot = (c + 0.32 + 0.36 * vec2f(part(id, 1u), part(id, 2u))) * 3.1; let off = abs(foot.x - middle(foot.y));
  if (part(id, 3u) > 0.80 || off < 1.9 || off > 4.6 || bed(foot.x, foot.y) < 0.05) { return vec2f(9.0, 0.0); } return vec2f(length(at - foot), part(id, 4u));
}
fn gleam_of(one: f32) -> vec3f { return mix(mix(vec3f(0.16, 1.0, 0.36), vec3f(0.08, 0.72, 1.0), smoothstep(0.50, 0.52, one)), vec3f(1.0, 0.42, 0.10), smoothstep(0.80, 0.82, one)); }
fn mushrooms(p: vec3f, ground: f32) -> f32 {
  let above = p.y - ground; if (above > 1.0) { return above - 0.75; }
  const CELL = 0.62; let c = floor(p.xz / CELL); let id = hash3(vec3i(i32(c.x), 19, i32(c.y))); let q = p.xz - (c + 0.40 + 0.2 * vec2f(part(id, 1u), part(id, 2u))) * CELL; let foot = (c + 0.5) * CELL; let off = abs(foot.x - middle(foot.y));
  let from_ = group(foot).x; if (part(id, 3u) > 0.92 || from_ > 1.0 || off < 1.5 || bed(foot.x, foot.y) < 0.03) { return 0.10; }
  let tall = mix(0.60, 0.13, smoothstep(0.1, 0.95, from_)) * (0.65 + 0.5 * part(id, 4u)); let wide = min(0.070 + 0.24 * tall, 0.185); let bend = (vec2f(part(id, 5u), part(id, 6u)) - 0.5) * 0.16 * above * above / max(tall, 0.1); let r = length(q - bend); let o = vec3f(q.x - bend.x, above - tall, q.y - bend.y);
  let young = 0.45 + 0.55 * part(id, 7u); let dome = length(vec3f(o.x, o.y * mix(1.7, 1.15, young), o.z)) - wide * mix(1.12, 0.78, young); let gills = 0.004 * sin(atan2(o.z, o.x) * 26.0) * smoothstep(0.02, 0.05, r);
  let cap = -soft_min(-dome, o.y + 0.022 + gills - 0.22 * (wide - r) * (1.0 - young), 0.07); let stem = max(r - 0.022 - 0.040 * tall - 0.012 * smoothstep(0.08, 0.0, above) - 0.012 * exp(-pow((above - tall * 0.72) / 0.008, 2.0)), above - tall); return min(cap, stem) * 0.6;
}
fn walls(p: vec3f) -> f32 {
  let big = hall(p.z); let wide = mix(PASSAGE, HALL, big) + 1.2 * sin(p.z * 0.31); let high = mix(ROOF, DOME, big) + 0.8 * sin(p.z * 0.23 + 1.0);
  let q = vec2f(p.x - middle(p.z), p.y - 0.6); let r = length(q / vec2f(wide, high)); var d = (1.0 - r) * min(wide, high);
  d = min(d, (p.z - 11.0) * 0.8); d = min(d, (142.0 - p.z) * 0.8);
  if (abs(d) < 3.0) { let n = noises(array<vec3f, 8>(p * vec3f(0.22, 0.13, 0.22), p * vec3f(0.75, 0.22, 0.75) + 4.0, p * vec3f(2.3, 0.9, 2.3), vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 3); let bed_ = p.y * 1.1 + 0.25 * p.x + 2.2 * n[0]; let ledge = abs(fract(bed_) - 0.5); d += 2.4 * n[0] + 0.55 * abs(n[1]) + 0.13 * n[2] - 0.1 - 0.16 * smoothstep(0.12, 0.30, ledge) * smoothstep(-0.25, 0.15, n[1]); }
  // Hollows cut into it: the way on, and the hole the day comes through.
  let on = max(vec2f(abs(p.x), 0.0).x - 1.72, max(p.y - 7.6 + 0.9 * abs(p.x), 130.0 - p.z)); let hole = max(aside(p) - 5.2 - 0.5 * sin(p.y * 0.7), 8.0 - p.y);
  return max(d * 0.62, max(-on, -hole) * 0.8);
}
fn field(p: vec3f) -> f32 {
  let ground = bed(p.x, p.z) + 0.035 * smoothstep(0.55, 0.95, abs(sin(5.0 * bed(p.x, p.z) * 6.0 + 0.8 * p.z))) * (1.0 - hall(p.z)); var d = min(walls(p), (p.y - ground) * 0.85);
  if (d < -1.6) { return max(d, p.y - TOP); }
  return max(p.y - TOP, min(min(soft_min(min(d, rubble(p, ground)), dripstone(p, ground), 0.18), crystals(p).x), mushrooms(p, ground)));
}
fn kind(p: vec3f, n: vec3f) -> f32 { // 0 rock, 0.4 a mushroom, 0.7 and 1.0 the crystals
  let c = crystals(p); if (c.x < 0.025) { return 0.7 + 0.3 * c.y; }
  return select(0.0, 0.4, mushrooms(p, bed(p.x, p.z)) < 0.018);
}
fn colour(which: f32) -> vec3f { return mix(vec3f(0.10, 0.85, 1.0), vec3f(0.62, 0.20, 1.0), which); }
// What the crystals and the day's spot on the floor give the rock near by. They are small and bright: gathered by chance, as
// the rest of the light is, they would lie on the walls in blotches for as long as it takes to walk past.
fn lent(p: vec3f, face: vec3f, way: vec3f, wet: f32) -> array<vec3f, 2> { // and what wet stone shows of them
  var light = vec3f(0); var shine = vec3f(0); let back = reflect(way, face);
  for (var i = 0; i < turns(7, p); i++) {
    var at = vec3f(-3.9, 0.6, 81.0); var much = vec3f(1.0, 0.90, 0.74) * mix(30.0, 60.0, burning()); var reach = 38.0;
    if (i < 6) { let d = druse(i); at = d.xyz + vec3f(0.0, 1.0, 0.0); much = colour(d.w) * 5.0; reach = 13.0; }
    let v = at - p; let far = length(v); let fades = max(1.0 - far / reach, 0.0);
    light += much * fades * fades * max(0.72 * dot(face, v) / max(far, 0.1) + 0.28, 0.0) / (far * far + 1.0);
    if (wet > 0.0) { let near = max(dot(back, v) / max(far, 0.1), 0.0); shine += much * fades * wet * (0.10 * pow(near, 90.0) + 0.012 * pow(near, 9.0)) / (1.0 + 0.12 * far); }
  }
  return array<vec3f, 2>(light, shine);
}
fn worms(p: vec3f) -> f32 { return smoothstep(5.0, 7.5, p.y) * smoothstep(-0.05, 0.16, noise(p * 0.33 + 8.0)) * hall(p.z); } // where on the roof the glow-worms live
fn coarse(p: vec3f, slope: vec3f) -> array<vec3f, 2> {
  let c = crystals(p); if (c.x < 0.30) { return array<vec3f, 2>(vec3f(0.3), colour(c.y) * 1.0); }
  let m = select(0.0, 1.0, mushrooms(p, bed(p.x, p.z)) < 0.06);
  return array<vec3f, 2>(vec3f(0.42, 0.37, 0.32) * select(1.0, mix(0.02, 0.6 * burning(), day(p)), aside(p) < 7.0), vec3f(0.10, 0.80, 0.55) * 0.07 * worms(p) * smoothstep(0.2, -0.3, slope.y) + gleam_of(group(p.xz).y) * 0.35 * m);
}
// Stones that lie on the floor, angular, of two sizes: a slope, how much of one is here, the dark at its foot, its shade.
struct Stone { slope: vec3f, much: f32, foot: f32, shade: f32 }
fn stones(p: vec3f, wide: f32, many: f32) -> Stone {
  var all = Stone(vec3f(0), 0.0, 0.0, 1.0);
  for (var k = 0; k < turns(3, p); k++) {
    let cell = select(select(0.045, 0.12, k == 1), 0.31, k == 0); let one = laid(p.xz + 1.7 * f32(k), cell, 200 + k); if (part(one.id, 4u) > many * select(0.85, 0.42, k == 0)) { continue; }
    let size = cell * (0.11 + 0.17 * part(one.id, 5u)); let q = one.o / size * vec2f(1.0, 1.0 + 0.7 * part(one.id, 6u)); var r = 0.0; var side = vec2f(0);
    for (var n = 0; n < turns(5, p); n++) { let a = 1.2566 * f32(n) + 0.9 * part(one.id, 7u + u32(n)); let to = vec2f(cos(a), sin(a)); let d = dot(q, to) * (0.85 + 0.3 * part(one.id, 12u + u32(n))); if (d > r) { r = d; side = to; } }
    let blur = wide / size; let here = smoothstep(1.0 + blur, 1.0 - blur, r); let top = smoothstep(0.62, 0.50, r); // faces that fall off round a flat top
    if (here > all.much) { all.slope = lying(-side * (1.0 - top) * 1.25 + (vec2f(part(one.id, 18u), part(one.id, 19u)) - 0.5) * 0.5, one.turn); all.much = here; all.shade = 0.65 + 0.75 * part(one.id, 20u); }
    all.foot = max(all.foot, smoothstep(1.75, 1.0, r) * (1.0 - here));
  }
  return all;
}
fn matter(p: vec3f, face: vec3f, what: f32, wear: f32, way: vec3f, far: f32, wide: f32) -> Matter {
  let broad = grain_at(p, vec3f(0.27), wide); let grain = grain_at(p, vec3f(2.1), wide); let fine = grain_at(p, vec3f(12.0), wide);
  if (what > 0.6 && (p.y > 0.7 || crystals(p).x < 0.016)) { // crystal, and not the ground its triangles share: brightest within, its edges light
    let c = colour(smoothstep(0.8, 0.9, what)); let rim = pow(1.0 - abs(dot(face, way)), 2.0);
    // Within it: flat flaws that light up as one walks by, clouds near its foot, a clear and darker heart.
    let bent = refract(way, face, 0.65); var flaws = 0.0; for (var k = 1; k < turns(4, p); k++) { let q = p + bent * 0.10 * f32(k); let id = grain_at(q, vec3f(0.9, 2.4, 0.9), wide).a; flaws += smoothstep(0.03, 0.0, abs(id - 0.03 * f32(k))) / f32(k); }
    let cloud = smoothstep(0.05, 0.25, grain_at(p + bent * 0.12, vec3f(1.6), wide).a + 0.12); let sparkle = pow(max(dot(reflect(way, face), normalize(vec3f(0.3, 0.8, -0.4))), 0.0), 24.0);
    // Planes inside it that lie each its own way: some throw the light back, some stay dark, and it changes with every step.
    var broken = 0.0; for (var k = 0; k < turns(2, p); k++) { let q = p + bent * (0.10 + 0.17 * f32(k)); let id = hash3(vec3i(floor(vec3f(q.x * 0.8 + q.y * 0.45, q.y * 0.9 - q.z * 0.35, q.z * 0.8 + q.x * 0.3) * (6.5 - 2.5 * f32(k))) + 90.0 * f32(k))); let lies = normalize(vec3f(part(id, 1u), part(id, 2u), part(id, 3u)) - 0.5); broken += pow(abs(dot(bent, lies)), 5.0); }
    return Matter(c * 0.25, bumped(face, grain.xyz * 0.05, 0.6), 1.0, 0.05, 0.08, day(p), c * (0.05 + 0.30 * smoothstep(0.1, 2.3, p.y) + 0.75 * broken + 1.6 * rim + 0.22 * cloud * smoothstep(1.4, 0.0, p.y) + 0.6 * flaws) + mix(c, vec3f(1), 0.6) * (0.5 * rim + 0.8 * flaws * rim + 1.2 * sparkle));
  }
  if (what > 0.2 && what < 0.6) { let dots = smoothstep(0.05, 0.16, fine.a); // a mushroom: its flesh lit from within, brightest at the gills and the thin brim, pale warts on a dark skin
    let under = smoothstep(0.1, -0.3, face.y); let skin = smoothstep(0.25, 0.7, face.y); let thin = pow(1.0 - abs(dot(face, way)), 2.0); let streaks = 0.5 + grain_on(p * vec3f(1, 0.15, 1), vec3f(9.0), wide).a;
    let id = hash3(vec3i(i32(floor(p.x / 0.62)), 19, i32(floor(p.z / 0.62)))); // most groups are green, some blue, a few the colour of embers
    let g = gleam_of(group(p.xz).y) * (0.55 + 0.7 * part(id, 5u)); return Matter(mix(vec3f(0.42, 0.48, 0.34), mix(vec3f(0.05, 0.16, 0.12), vec3f(0.55, 0.62, 0.42), dots), skin), bumped(face, fine.xyz * 0.5, skin), 1.0, mix(0.6, 0.25, skin), 0.045, day(p),
      g * (1.5 * under * streaks + 0.34 * (1.0 - skin) * streaks + skin * (0.05 + 0.22 * dots) + 0.75 * thin * skin)); }
  // Limestone, wet, in curtains of ochre and white where water has run.
  let run = grain_on(p * vec3f(1.5, 0.16, 1.5) + 9.0, vec3f(1), wide); let floor_ = smoothstep(0.7, 0.9, face.y) * step(p.y, 1.5);
  var base = mix(vec3f(0.40, 0.29, 0.19), vec3f(0.66, 0.58, 0.47), smoothstep(-0.14, 0.18, run.a + 0.5 * broad.a)); base = mix(base, vec3f(0.24, 0.20, 0.17), smoothstep(0.02, 0.2, -broad.a) * 0.6); base = mix(base, vec3f(0.34, 0.29, 0.23), floor_ * 0.7) * (0.75 + 0.35 * wear + 0.5 * grain.a);
  let wet = smoothstep(-0.1, 0.12, broad.a + 0.4 * run.a); var glow = vec3f(0); var worm_light = vec3f(0);
  let much = worms(p); if (much > 0.01 && face.y < 0.3 && far < 60.0) { // glow-worms: a point of light in some cells of the roof
    let q = p / 0.34; let c = vec3i(floor(q)); let id = hash3(c); let o = (fract(q) - 0.25 - 0.5 * vec3f(part(id, 1u), part(id, 2u), part(id, 3u))) * 0.34; let size = 0.022 + wide * 0.7;
    worm_light += vec3f(0.12, 1.0, 0.72) * 9.0 * step(part(id, 4u), 0.55 * much) * exp(-dot(o, o) / (size * size)) * min(0.0006 / (size * size), 1.0) * (0.7 + 0.3 * sin(now() * 0.8 + 6.0 * part(id, 5u)));
  }
  // Relief: cracks that part the rock into blocks, beads of lime where it is damp, on the floor grit and still water.
  let web = grain_at(p + 0.05 * grain.xyz, vec3f(0.30, 0.95, 0.30), wide); let crack = mix(0.55, 0.22, hall(p.z)) * smoothstep(0.022, 0.0, abs(web.a)) * (1.0 - floor_) * smoothstep(0.02, 0.16, grain_at(p, vec3f(0.19), wide).a); let beads = hardened(grain_at(p, vec3f(5.5), wide), 0.02, 0.17); let damp = smoothstep(0.02, 0.16, -broad.a + 0.3 * grain.a) * (1.0 - floor_);
  let pool = floor_ * smoothstep(0.06, 0.13, broad.a + 0.25 * grain.a) * smoothstep(0.96, 0.99, face.y);
  base = mix(base * (1.0 - 0.65 * crack), vec3f(0.62, 0.55, 0.44), 0.45 * damp * (beads.a + 0.5)); base = mix(base, base * 0.35, pool);
  var rims = 0.0; var slope = run.xyz * vec3f(0.35, 0.06, 0.35) + grain.xyz * 0.34 + fine.xyz * 0.26 + sign(web.a) * web.xyz * crack * 1.1 - beads.xyz * 0.45 * damp;
  // From near: ridges of lime the water left as it ran down, one under the other, grains in the stone, and here and there one that glitters.
  let grit = grain_at(p.yzx + 1.7, vec3f(31.0), wide); let dust = grain_at(p.zxy + 4.1, vec3f(83.0), wide); let step_ = grain_at(p + 0.03 * grain.xyz, vec3f(1.1, 14.0, 1.1), wide); let rows = hardened(step_, -0.02, 0.10); let runs_ = smoothstep(0.0, 0.14, run.a) * (1.0 - floor_);
  slope += (grit.xyz * 0.30 + dust.xyz * 0.26) * (1.0 - 0.6 * wet) - rows.xyz * vec3f(0.12, 1.0, 0.12) * 0.55 * runs_; base *= (1.0 + 0.55 * grit.a + 0.45 * dust.a) * (1.0 + 0.30 * rows.a * runs_);
  let spark = step(0.33, dust.a) * step(0.10, grit.a) * (1.0 - smoothstep(0.002, 0.008, wide)) * pow(clamp(0.5 + 0.5 * sin(dot(way, vec3f(61.0, 47.0, 53.0)) + 40.0 * grit.a), 0.0, 1.0), 6.0); base += vec3f(0.5) * spark;
  // On the floor, from near: lime has grown in rims that hold water, terrace under terrace, and stones lie about.
  if (floor_ > 0.01 && far < 18.0) {
    let fades = floor_ * smoothstep(18.0, 10.0, far); let level = (0.9 * broad.a + 0.30 * grain.a + 0.035 * fine.a) * 11.0; let at = fract(level) - 0.5; let where_ = smoothstep(-0.06, 0.08, run.a - 0.3 * broad.a) * (1.0 - pool); let up = normalize(broad.xyz * 0.24 + grain.xyz * 0.63 + 1e-5);
    let rim = where_ * smoothstep(0.17, 0.05, abs(at)); let held = where_ * smoothstep(0.10, 0.22, at) * smoothstep(0.02, 0.10, grain_at(p, vec3f(0.9), wide).a + 0.03); let on = stones(p, wide, (1.0 - pool) * smoothstep(-0.16, 0.10, grain_at(p + 3.0, vec3f(0.7), wide).a) * (1.0 - 0.8 * held));
    slope = mix(slope, slope * 0.8 + up * clamp(at * 9.0, -1.0, 1.0) * -0.85 * rim, fades); base = mix(base, base * (1.0 + 0.9 * rim) * (1.0 - 0.55 * held), fades); slope *= 1.0 - 0.9 * held * fades; rims = held * fades;
    slope = mix(slope, on.slope + grit.xyz * 0.35 + dust.xyz * 0.3, on.much * fades); base = mix(base * (1.0 - 0.7 * on.foot * fades), mix(vec3f(0.30, 0.25, 0.20), vec3f(0.50, 0.45, 0.38), grit.a + 0.5) * on.shade, on.much * fades); rims *= 1.0 - on.much;
  }
  // Lichen where it is damp, in small rosettes that shine by themselves: the walls are to be seen where no crystal lights them.
  let patch_ = smoothstep(0.03, 0.13, grain_at(p + 11.0, vec3f(0.075), wide).a + 0.10 * run.a) * smoothstep(0.06, 0.22, grain_at(p, vec3f(0.55), wide).a + 0.35 * grain.a) * (1.0 - floor_) * smoothstep(6.5, 3.0, p.y); let q_ = p * 19.0 + 2.6 * grain.xyz; let cell_ = floor(q_); let id_ = hash3(vec3i(cell_) + 500); let o_ = fract(q_) - 0.3 - 0.4 * vec3f(part(id_, 1u), part(id_, 2u), part(id_, 3u));
  let size_ = 0.14 + 0.34 * part(id_, 4u) * patch_; let r_ = length(o_) + 0.10 * fine.a; let there_ = step(part(id_, 5u), 0.9 * patch_); let rosette = there_ * smoothstep(size_ + wide * 10.0, size_ * 0.6 - wide * 10.0, r_); let brim = rosette * smoothstep(size_ * 0.45, size_ * 0.9, r_);
  base = mix(base, vec3f(0.30, 0.42, 0.30), rosette * 0.7); slope -= normalize(o_ + 1e-4) * brim * 0.5; glow = mix(vec3f(0.03, 0.22, 0.20), vec3f(0.05, 0.10, 0.30), part(id_, 6u)) * (0.10 * patch_ + 0.35 * rosette + 0.30 * brim) * (0.8 + 0.2 * sin(now() * 0.5 + p.x + p.z));
  let relief = bumped(face, slope, 1.0 - pool); let near_ = lent(p, relief, way, wet * (1.0 - pool) * smoothstep(0.004, 0.0, wide - 0.03)); glow += base * near_[0] + near_[1];
  // What the glow-worms give the hall from above, and a group of mushrooms the ground round it.
  let from_ = group(p.xz); glow += base * (vec3f(0.03, 0.15, 0.15) * hall(p.z) * (0.72 - 0.35 * abs(relief.y)) * (0.5 + 0.5 * wear) + gleam_of(from_.y) * 1.1 * exp(-from_.x * from_.x * 1.9) * smoothstep(1.2, 0.2, p.y) * (0.5 + 0.5 * relief.y));
  return Matter(base, relief, clamp(0.6 + 1.4 * grain.a - 0.6 * crack, 0.0, 1.0), mix(mix(0.75, 0.24, wet), 0.05, max(pool, rims)), mix(0.04, 0.06, max(pool, rims)), day(p), glow + worm_light);
}
