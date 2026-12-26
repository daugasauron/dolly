// A gorge with a temple cut in its end, after the Treasury at Petra. This file is the whole world: change it while you stand
// in it and it is made again, and the light with it. Lines with an at sign are for the engine.
//@ water -0.17
//@ sun 2.6 0.95
//@ walk 40 118
//@ gaze 0 9 134 from 96
//@ grass 104
//@ birds 14
//@ key 0.15
//@ prints 0.55 1
//@ from 0 3.9 102 0 1.7 3.9
//@ gate snow 0 5.0 137.4 0 1.7 3.9
//@ light -8.0 112
//@ light 9.0 120
//@ light -10.0 130
//@ light 5.0 128
//@ light -9.0 84
//@ door
const SUN = vec3f(14.0, 11.6, 8.6);
const HAZE = vec3f(1.0, 0.94, 0.86);
const DAWN = vec3f(1.0, 0.50, 0.22); // the picture shown while all this is compiled
const GLOSSY = 0.25;
const STEEP = 3.0; // how much the field may rise in a metre
fn haze(p: vec3f, drift: f32) -> f32 { return 0.0085 * (0.35 + 1.5 * smoothstep(0.35, 0.72, drift)) * (0.55 + 1.1 * exp(-max(p.y, 0.0) * 0.12)); }
fn clear_sky(way: vec3f, sun: vec3f) -> vec3f {
  let up = max(way.y, 0.0);
  let toward = max(dot(way, sun), 0.0);
  let blue = mix(vec3f(0.86, 1.02, 1.22), vec3f(0.16, 0.36, 0.86), pow(up, 0.42)) * 1.5;
  return blue * mix(vec3f(1), vec3f(1.0, 0.95, 0.88), 1.0 - up) + vec3f(1.0, 0.72, 0.42) * (0.9 * pow(toward, 8.0) + 3.0 * pow(toward, 90.0));
}
fn sky(way: vec3f, sun: vec3f) -> vec3f {
  var colour = clear_sky(way, sun);
  if (way.y <= 0.02) { return colour; }
  // High thin cloud.
  let q = way.xz / (way.y + 0.25); let drift = vec3f(q.x * 0.16 + now() * 0.0004, 0.3, q.y * 0.34);
  let bend = (grain_on(drift * 0.7, vec3f(1), 0.0).a + 0.5) - 0.5;
  let cloud = (grain_on(drift + bend * 0.35, vec3f(1), 0.0).a + 0.5) * 0.55 + (grain_on(drift * vec3f(3.1, 1, 2.3) + bend, vec3f(1), 0.0).a + 0.5) * 0.28 + (grain_on(drift * vec3f(9.0, 1, 6.0) + bend * 2.0, vec3f(1), 0.0).a + 0.5) * 0.17;
  colour = mix(colour, vec3f(3.4, 3.3, 3.2) + SUN * 0.25 * pow(max(dot(way, sun), 0.0), 6.0), smoothstep(0.47, 0.72, cloud) * 0.75 * smoothstep(0.02, 0.3, way.y));
  return colour;
}

const COLUMN = 0.78; // how thick the temple's columns are
const CLIFF = 134.0; // the rock wall the temple is cut in
const NARROWS = 1.75; // from the path to the rock beside it
const BENDS = 7.5;   // how far the gorge swings to the sides
const DUNES = 0.35;  // how high the sand lies in waves

fn middle(z: f32) -> f32 { return (BENDS * sin(z * 0.052) + 3.2 * sin(z * 0.117 + 1.0)) * (1.0 - smoothstep(92.0, 118.0, z)); }
fn ground(x: f32, z: f32) -> f32 {
  let n = noises(array<vec3f, 8>(vec3f(x * 0.35, 8.0, z * 0.35), vec3f(x * 0.4, 5.0, z * 0.4), vec3f(x * 0.21, 3.1, z * 0.13), vec3f(x * 7.0, 1.0, z * 7.0), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 4);
  let warp = 1.6 * n[0];
  // A basin before the temple, where the last flood stands.
  let basin = 0.62 * (1.0 - smoothstep(0.35, 1.0, length(vec2f((x + 0.8) / 9.5, (z - 118.5) / 9.0)) + 0.16 * n[1]));
  return -basin + DUNES * n[2] + 0.016 * pow(sin((z * 1.3 + x * 0.35 + warp) * 8.48), 3.0) + 0.01 * n[3];
}

fn column(p: vec3f, x: f32, z: f32, low: f32, high: f32, r: f32) -> f32 {
  let d = vec2f(p.x - x, p.z - z); let far = length(d);
  if (far > r * 2.5) { return far - r * 1.6; }
  let t = clamp((p.y - low) / (high - low), 0.0, 1.0);
  // Twenty flutes, a swelling shaft, a round base and a capital that opens.
  let flute = 0.055 * r * (abs(sin(atan2(d.y, d.x) * 10.0)) - 0.6) * smoothstep(0.05, 0.08, t) * (1.0 - smoothstep(0.86, 0.88, t));
  let opens = smoothstep(0.87, 0.99, t);
  let shaft = r * (1.0 - 0.14 * t * t) + 0.32 * r * opens * opens + 0.28 * r * (1.0 - smoothstep(0.02, 0.05, t)) + 0.1 * r * max(1.0 - abs((t - 0.885) * 90.0), 0.0);
  return max(max(far - shaft + flute, low - p.y), p.y - high);
}
fn moulding(at: f32) -> f32 { let t = clamp(at, 0.0, 1.0); return 0.25 * smoothstep(0.0, 0.12, t) + 0.35 * smoothstep(0.3, 0.42, t) + 0.4 * smoothstep(0.62, 0.9, t); }
fn temple(p: vec3f) -> f32 {
  let x = abs(p.x); let q = vec3f(x, p.yz); let front = CLIFF + 1.0; let base = 1.2;
  var d = 1e9;
  for (var n = 0; n < 5; n++) { let i = f32(n); d = min(d, block(q, vec3f(0, base * 0.5 - i * 0.12, front), vec3f(11.6 + i * 0.35, base * 0.5 - i * 0.12, 2.0 + i * 0.4))); }
  for (var n = 0; n < 3; n++) {
    let cx = 2.35 + 3.275 * f32(n);
    d = min(d, column(q, cx, front - 0.6, base, 12.4, COLUMN));
    d = min(d, min(block(q, vec3f(cx, base + 0.2, front - 0.6), vec3f(1.12, 0.2, 1.12)), block(q, vec3f(cx, 12.45, front - 0.6), vec3f(1.15, 0.16, 1.15))));
  }
  let t = (p.y - 12.6) / 2.4;
  var out = moulding(t) * 0.9;
  if (t > 0.36 && t < 0.6) { let cell = abs(p.x / 0.82 - round(p.x / 0.82)) * 0.82; out += select(0.0, 0.09 - 0.05 * max(cos(cell * 48.0), 0.0), cell < 0.2); }
  d = min(d, block(q, vec3f(0, 13.8, front + 0.4), vec3f(10.0 + out, 1.2, 1.2 + out)));
  let rise = 15.0 + (10.6 - x) * 0.33;
  d = min(d, max(max(max(p.y - rise, 14.9 - p.y), x - 10.6), abs(p.z - front - 0.4) - (1.5 + 0.5 * smoothstep(-0.55, -0.35, p.y - rise))));
  // The round upper storey between two half pediments.
  let c = vec2f(p.x, p.z - front - 1.6); let far = length(c);
  d = min(d, max(max(far - 2.0, 18.0 - p.y), p.y - 25.4));
  let turn = PI / 4.0; let a = (floor(atan2(c.y, c.x) / turn) + 0.5) * turn;
  d = min(d, column(p, 2.7 * cos(a), front + 1.6 + 2.7 * sin(a), 18.4, 24.4, 0.34));
  d = min(d, max(max(far - 3.0 - moulding((p.y - 24.4) / 1.2) * 0.6, 24.4 - p.y), p.y - 25.6));
  d = min(d, max(max(far - 3.3, 17.6 - p.y), p.y - 18.4));
  d = min(d, max(max(far - 3.4 + p.y - 25.6, 25.6 - p.y) * 0.72, p.y - 28.6));
  let urn = clamp((p.y - 29.6) / 1.25, -1.0, 1.0);
  d = min(d, max(max(far - 0.75 * sqrt(max(1.0 - urn * urn, 0.0)) - 0.16, 28.3 - p.y), p.y - 31.2) * 0.8);
  d = min(d, min(column(q, 5.6, front + 0.8, 18.4, 24.4, 0.42), column(q, 8.9, front + 0.8, 18.4, 24.4, 0.42)));
  d = min(d, block(q, vec3f(7.3, 18.0, front + 1.0), vec3f(2.6, 0.4, 1.4)));
  let ring = moulding((p.y - 24.4) / 1.2) * 0.55;
  d = min(d, block(q, vec3f(7.3, 25.0, front + 1.0), vec3f(2.3 + ring, 0.6, 1.2 + ring)));
  return min(d, max(max(max(p.y - 25.6 - (x - 4.6) * 0.45, 25.5 - p.y), max(x - 9.7, 4.9 - x)), abs(p.z - front - 1.0) - 1.5));
}
// Two thousand years of wind and sand: edges chipped, the lower parts most, the soft beds hollowed.
fn worn(p: vec3f) -> f32 {
  let low = 1.0 - smoothstep(1.0, 9.0, p.y);
  let n = noises(array<vec3f, 8>(p * 1.15 + 5.0, p * 3.1, vec3f(3.5, p.y * 1.9, p.x * 0.04), vec3f(1.5, p.y * 6.0, p.x * 0.05), p * 6.0, vec3f(0), vec3f(0), vec3f(0)), 5);
  let chips = smoothstep(0.18, 0.62, n[0]) * 0.13 + smoothstep(0.2, 0.6, n[1]) * 0.05;
  let beds = max(n[2], 0.0) * 0.05 + max(n[3], 0.0) * 0.02;
  return (chips + beds) * (0.6 + 1.2 * low) + n[4] * 0.012;
}
// What is cut out of the wall for it: air where more than nothing.
fn cut(p: vec3f) -> f32 {
  let q = vec3f(abs(p.x), p.yz);
  let porch = -block(q, vec3f(0, 17.0, CLIFF + 1.0), vec3f(12.4, 16.0, 3.6));
  let door = -block(q, vec3f(0, 5.0, CLIFF + 7.0), vec3f(1.7, 3.9, 4.0));
  let room = -block(q, vec3f(0, 5.8, CLIFF + 12.4), vec3f(6.5, 4.6, 5.0));
  let side = -block(q, vec3f(5.6, 5.0, CLIFF + 5.0), vec3f(1.0, 1.9, 1.4));
  return max(max(porch, door), max(room, side));
}
fn boulders(p: vec3f) -> f32 {
  if (p.y > 2.6) { return p.y - 1.8; }
  const CELL = 2.4; var d = 1e9;
  let home = vec2i(floor(p.xz / CELL));
  for (var n = 0; n < turns(9, p); n++) {
    let c = home + vec2i(n % 3 - 1, n / 3 - 1); let h = hash3(vec3i(c.x, 77, c.y));
    let at = (vec2f(c) + 0.2 + 0.6 * vec2f(part(h, 1u), part(h, 2u))) * CELL;
    if ((at.y > CLIFF - 4.0 && abs(at.x) < 14.0) || at.y < 9.0) { continue; }
    let size = 0.12 + 0.75 * pow(part(h, 3u), 4.0) * smoothstep(0.6, 1.8, abs(at.x - middle(at.y)));
    let q = vec3f(p.x - at.x, 0.0, p.z - at.y); let flat = length(q);
    if (flat > size * 2.0) { d = min(d, (flat - size * 1.35) * 0.6); continue; }
    let r = vec3f(q.x, (p.y - ground(at.x, at.y) - size * 0.25) * (1.2 + part(h, 4u) * 0.6), q.z); let far = length(r);
    if (far > size * 2.0) { d = min(d, (far - size * 1.35) * 0.6); continue; }
    let s = 1.3 / size;
    let n = noises(array<vec3f, 8>(p * s + vec3f(0, part(h, 5u) * 40.0, 0), p * s * 2.7, vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec3f(0)), 2); let rough = n[0] * 0.42 + n[1] * 0.13;
    let plane = dot(r, vec3f(part(h, 6u) - 0.5, 0.6, part(h, 7u) - 0.5)) * 1.3 - size * 0.42; // broken, not round
    d = min(d, max(far - size * (1.0 + rough), plane) * 0.62);
  }
  return d;
}

// What people left in the passage. A channel for water along both walls, broken off in places, and niches with a god's
// block in each: how much deeper the wall lies there, DEEP metres at most.
fn chiselled(p: vec3f, side: f32) -> f32 {
  if (p.y > 4.0 || p.y < 0.4 || p.z > 122.0) { return 0.0; }
  let gone = noise(vec3f(3.0 + side * 9.0, 2.0, p.z * 0.16));
  let level = 1.30 + 0.001 * p.z + 0.18 * side; let run = 0.15 - abs(p.y - level); // the lip in front of it stands lower than the wall
  var deep = 0.30 * smoothstep(0.0, 0.05, run) * smoothstep(-0.16, -0.08, gone);
  let n = round(p.z / 7.5 + 0.23 * side); let h = hash3(vec3i(i32(n), 41, i32(side))); let at = vec2f(p.z - (n - 0.23 * side) * 7.5 - 1.6 * (part(h, 2u) - 0.5), p.y - 2.35 - 0.35 * part(h, 3u));
  if (part(h, 1u) < 0.72) {
    let size = 0.75 + 0.6 * part(h, 4u); let q = at / size;
    let arch = 0.34 - max(abs(q.x), select(length(vec2f(q.x, q.y - 0.30)), 0.34 * -q.y / 0.42, q.y < 0.30)); // round above, level below
    deep = max(deep, 0.10 * smoothstep(-0.10, -0.06, arch) + 0.32 * smoothstep(0.0, 0.05, arch));
    let god = max(abs(q.x) - 0.13, q.y - 0.16); deep = min(deep, mix(0.13, 9.0, smoothstep(0.0, 0.05, god)));
  }
  return deep;
}
// The paving of the road, as far as it still lies there: how high a slab stands over the sand.
fn paved(p: vec3f) -> f32 {
  let aside = p.x - middle(p.z) * 0.9; if (abs(aside) > 5.0 || p.z > 117.0) { return 0.0; }
  let there = noise(vec3f(p.x * 0.17, 6.0, p.z * 0.15)) + 0.10 - 0.02 * abs(aside);
  if (there < -0.06) { return 0.0; }
  let row = floor(p.z / 0.72); let along = p.x / 1.05 + 0.5 * fract(row * 0.5) + 0.31 * fract(row * 0.618); let h = hash3(vec3i(i32(floor(along)), 19, i32(row)));
  let edge = min(min(fract(along), 1.0 - fract(along)) * 1.05, min(fract(p.z / 0.72), 1.0 - fract(p.z / 0.72)) * 0.72) - 0.02 - 0.03 * part(h, 5u);
  let sunk = 0.17 * part(h, 1u) + (part(h, 2u) - 0.5) * 0.10 * (fract(along) - 0.5); // each has settled in its own way
  return max(0.15 - sunk, 0.0) * smoothstep(0.0, 0.07, edge) * smoothstep(-0.06, 0.02, there);
}

fn field(p: vec3f) -> f32 {
  let open = smoothstep(94.0, 116.0, p.z);
  // The walls lean and bulge as water cut them, then the beds stand out by their hardness.
  let w = noises(array<vec3f, 8>(vec3f(4.2, p.y * 0.105, p.z * 0.045), vec3f(9.7, p.y * 0.27, p.z * 0.09), vec3f(1.5, p.y * 0.12, p.z * 0.085), vec3f(2.0, p.y * 0.1, p.z * 0.1), vec3f(p.x * 0.06, 2.0, p.z * 0.06), vec3f(p.x * 0.3, 2.0, p.z * 0.3), vec3f(0), vec3f(0)), 6);
  let sway = (1.7 * w[0] + 0.8 * w[1]) * (1.0 - open);
  let width = mix(NARROWS + 0.55 * sin(p.z * 0.19) + 0.085 * p.y + 1.1 * w[2], 13.0 + 1.5 * w[3], open);
  let away = width - abs(p.x - middle(p.z) - sway);
  var d = soft_min(away, CLIFF - p.z - 0.02 * max(p.y - 8.0, 0.0), 5.0);
  if (abs(d) < 3.0) {
    let rough = 1.0 + 0.9 * open;
    let n = noises(array<vec3f, 8>(p * 0.17, vec3f(p.x * 0.045, 5.0, p.z * 0.045), p * vec3f(3.3, 5.0, 3.3), p * vec3f(9.0, 11.0, 9.0), vec3f(p.x * 0.23, p.y * 0.16 + 31.0, p.z * 0.23), vec3f(p.x, p.y * 0.9, p.z), vec3f(0), vec3f(0)), 6);
    let warp = n[0]; let bed = p.y + 1.3 * n[1] + 0.06 * p.x + 0.4 * warp;
    let b = noises(array<vec3f, 8>(vec3f(p.x * 0.42 + warp, p.y * 0.95 + warp * 2.0, p.z * 0.30), vec3f(p.x * 1.1, p.y * 2.1 + warp * 3.0, p.z * 0.7), vec3f(0.5, bed * 0.75, 0.5), vec3f(1.5, bed * 2.3, 7.5), vec3f(3.5, bed * 6.5, p.x * 0.05), vec3f(7.5, bed * 17.0, p.z * 0.1), vec3f(4.0, bed * 0.8, 2.0), vec3f(8.0, bed * 3.1, 2.0)), 8);
    let flutes = b[0] * 0.42 + b[1] * 0.15;
    let hard = b[2] * 0.36 + b[3] * 0.14;
    let ledge = min(abs(b[4]) * 2.0, 1.0) * 0.06 + b[5] * 0.02;
    let grit = n[2] * 0.04 + n[3] * 0.014;
    d += (flutes + hard + ledge) * rough + grit;
    // Joints: they step sideways from bed to bed, open and close, and end.
    let step_ = b[6] * 0.10 + b[7] * 0.035;
    let crack = abs(noise(vec3f(p.x * 0.31 + 7.0 + step_, p.y * 0.06, p.z * 0.31 + step_)));
    let gape = smoothstep(-0.05, 0.55, n[4] + 0.4 * n[5]);
    d += gape * (0.24 * (1.0 - smoothstep(0.0, 0.012 + 0.03 * gape, crack)) + 0.07 * (1.0 - smoothstep(0.0, 0.12, crack))) * rough;
    if (d < 0.4) { d = max(d, min(d + chiselled(p, sign(p.x - middle(p.z) - sway)), 0.2)); }
  }
  d = soft_min(d, p.y - ground(p.x, p.z), 0.7);
  if (p.y < 1.4) { d = min(d, p.y - ground(p.x, p.z) - paved(p)); }
  let rim = 31.0 + 4.0 * w[4] + 1.2 * w[5];
  d = max(d, (p.y - rim) * 0.8);
  if (p.z > CLIFF - 8.0) {
    d = max(d, min(cut(p), p.y - 0.02));
    if (p.z < CLIFF + 6.5 && abs(p.x) < 14.0) { d = min(d, temple(p) + worn(p)); }
  }
  return min(d, boulders(p));
}

// How much of it is sand: 1 where it lies level or low.
fn kind(p: vec3f, n: vec3f) -> f32 { return max(1.0 - clamp((p.y - ground(p.x, p.z)) / 0.09, 0.0, 1.0), clamp((n.y - 0.86) * 9.0, 0.0, 1.0) * (1.0 - clamp(p.y / 9.0, 0.0, 1.0)) * 0.9 * (1.0 - smoothstep(0.02, 0.05, paved(p)))); }

fn carved(p: vec3f) -> f32 { return smoothstep(125.0, 131.0, p.z); }
// What the canyon is made of, from the place alone: NOISE is a value and its slope, repeating.
fn rock_colour(p: vec3f, broad: f32, fine: f32) -> vec3f {
  // The passage was cut through folded beds; where the temple stands they lie level through columns, gable and wall.
  let bed = p.y + 0.06 * p.x + broad * mix(1.3, 0.22, carved(p));
  let slow = sin(bed * 0.55) * 0.5 + 0.5; let quick = sin(bed * 3.1 + broad * mix(2.0, 0.5, carved(p)) + sin(bed * 1.3) * 2.0) * 0.5 + 0.5;
  var c = mix(vec3f(0.62, 0.24, 0.10), vec3f(0.80, 0.43, 0.21), slow);
  c = mix(c, vec3f(0.88, 0.62, 0.40), smoothstep(0.66, 0.95, quick) * 0.6);
  c = mix(c, vec3f(0.42, 0.13, 0.07), smoothstep(0.80, 1.0, 1.0 - quick) * 0.55);
  return c * (0.86 + 0.28 * fine);
}
const SANDY = vec3f(0.76, 0.50, 0.30);
// What light finds that has come a long way: the colour, and what shines by itself.
fn coarse(p: vec3f, slope: vec3f) -> array<vec3f, 2> {
  if (p.z > CLIFF + 3.7 && p.y > 0.9 && (abs(p.x) < 1.8 || p.z > CLIFF + 7.0)) { return array<vec3f, 2>(vec3f(0.05), vec3f(0.35, 0.6, 1.5) * 5.0); } // behind the door it is night, and signs are lit
  return array<vec3f, 2>(select(rock_colour(p, 0.0, 0.5), SANDY, slope.y > 0.8 && p.y < 3.0), vec3f(0));
}

// Dressed stone: level beds the wind has found, a chisel's strokes where it has not.
fn dressed(p: vec3f, face: vec3f, wide: f32) -> vec4f {
  let q = vec3f(p.x * 0.8 - p.z * 0.6, p.y + p.x * 0.012, p.x * 0.6 + p.z * 0.8);
  let broad = grain_at(p, vec3f(0.21), wide);
  let beds = hardened(grain_on(q + vec3f(0, broad.a * 0.10, 0), vec3f(0.11, 2.3, 0.11), wide), -0.05, 0.06);
  let leaves = hardened(grain_on(q + vec3f(0.4, broad.a * 0.06, 0), vec3f(0.31, 7.9, 0.31), wide), -0.02, 0.10);
  let grain = grain_at(p, vec3f(4.1), wide); let pit = hardened(grain_at(p + 3.7, vec3f(1.7), wide), 0.17, 0.27);
  var grit = vec4f(0); if (wide < 0.012) { grit = grain_at(p, vec3f(23.0), wide); }
  let weather = clamp(0.5 + broad.a * 4.0, 0.0, 1.0);
  // Strokes a finger apart, slanting one way on one patch and the other on the next.
  var strokes = vec3f(0); var stroke = 0.0;
  let seen = 1.0 - smoothstep(0.004, 0.011, wide);
  if (seen > 0.0) {
    let across = normalize(cross(vec3f(0, 1, 0), face + vec3f(0.001, 0, 0)));
    let patch_ = grain_at(p + 5.0, vec3f(0.55), wide).a; let slant = select(-0.75, 0.75, patch_ > 0.0);
    let line = across * cos(slant) + vec3f(0, 1, 0) * sin(slant);
    let at = dot(p, line) * 2.0 * PI / 0.034 + grain.a * 5.0;
    strokes = line * cos(at); stroke = sin(at) * seen * (1.0 - weather) * smoothstep(0.0, 0.06, abs(patch_));
    strokes *= seen * (1.0 - weather) * smoothstep(0.0, 0.06, abs(patch_)) * 0.32;
  }
  let slope = (beds.xyz * 0.8 + leaves.xyz * 0.55) * weather + grain.xyz * 0.5 + grit.xyz * 0.5 - pit.xyz * 1.2 * weather + strokes;
  let height = 0.5 + (beds.a * 0.22 + leaves.a * 0.18) * weather + grain.a * 0.7 + grit.a * 0.6 - (pit.a + 0.5) * 0.35 * weather + stroke * 0.10;
  return vec4f(slope, clamp(height, 0.0, 1.0));
}
fn stone(p: vec3f, wide: f32) -> vec4f {
  let broad = grain_at(p, vec3f(0.31, 0.9, 0.31), wide);
  let bend = vec3f(0, broad.a * 0.32, 0);
  // The beds as they were laid: level, a hand and a finger thick.
  let q = vec3f(p.x * 0.8 - p.z * 0.6, p.y + 0.06 * p.x, p.x * 0.6 + p.z * 0.8) + bend;
  let beds = hardened(grain_on(q, vec3f(0.17, 3.1, 0.17), wide), -0.06, 0.05);
  let leaves = hardened(grain_on(q + 3.3 + bend * 0.4, vec3f(0.41, 11.0, 0.41), wide), -0.05, 0.09);
  let grain = grain_at(p, vec3f(5.3, 7.0, 5.3), wide);
  var grit = vec4f(0); if (wide < 0.012) { grit = grain_at(p, vec3f(23.0), wide); }
  let where_ = clamp(0.5 + broad.a * 3.5, 0.0, 1.0); // smooth faces and leafy ones
  // Pits the wind has turned out.
  let pit = hardened(grain_at(p + 3.7, vec3f(2.1, 2.7, 2.1), wide), 0.17, 0.27);
  let slope = broad.xyz * 0.4 + beds.xyz * mix(0.5, 1.3, where_) + leaves.xyz * mix(0.15, 1.0, where_) + grain.xyz * 0.55 + grit.xyz * 0.6 - pit.xyz * 1.6 * where_;
  let height = 0.5 + beds.a * 0.35 + leaves.a * 0.3 * where_ + grain.a * 0.8 + grit.a * 0.7 - (pit.a + 0.5) * 0.45 * where_;
  return vec4f(slope, clamp(height, 0.0, 1.0));
}
// Pebbles on the sand, one to a cell or none, each a flattened ball the eye's ray meets: its face, how much of the pixel is
// one, and its tint; or, beside it, how much of the sun it keeps off.
struct Stone { face: vec3f, much: f32, tint: f32, dark: f32, near: f32 } // near: how much of the sky it hides from the sand beside it
fn ball(from_: vec3f, way: vec3f, r: vec3f) -> vec2f { // how near the ray comes to its middle in radii, and where it goes in
  let o = from_ / r; let d = way / r; let k = dot(d, d); let m = dot(o, d) / k;
  let off = o - d * m; let near = dot(off, off);
  return vec2f(sqrt(near), -m - sqrt(max(1.0 - near, 0.0) / k));
}
// Broken stone: where the ray enters what eleven cuts leave of a ball, and the cut it enters by. way.w: less than none if it goes past.
fn chip(from_: vec3f, way: vec3f, seed: u32) -> vec4f {
  var enter = -1e9; var leave = 1e9; var face = vec3f(0, 1, 0);
  for (var i = 0u; i < 11u; i++) {
    let a = unpack4x8snorm(scatter(vec2u(seed & 65535u, i * 77u + (seed >> 16u)))); let n = normalize(a.xyz + vec3f(0.001, 0.12, 0.0)); let h = 0.62 + 0.22 * a.w;
    let slope = dot(way, n); let t = (h - dot(from_, n)) / slope;
    if (slope < 0.0) { if (t > enter) { enter = t; face = n; } } else { leave = min(leave, t); }
  }
  return vec4f(face, select(1.0, enter, enter < leave && enter > -1e8));
}
fn pebbles(p: vec3f, way: vec3f, cell: f32, wide: f32) -> Stone {
  let home = floor(p.xz / cell); var best = Stone(vec3f(0), 0.0, 0.0, 1.0, 0.0); var first = 1e9;
  for (var n = 0; n < 9; n++) {
    let c = home + vec2f(f32(n % 3) - 1.0, f32(n / 3) - 1.0);
    let h = scatter(vec2u(vec2i(c) + 40000)); let a = unpack4x8unorm(h);
    if (a.x > 0.22) { continue; }
    let r = cell * (0.08 + 0.26 * a.w * a.w) * vec3f(1.0, 0.55 + 0.4 * a.z, 0.65 + 0.35 * a.y) * 1.25;
    let to = p - vec3f((c.x + 0.25 + 0.5 * a.y) * cell, p.y - r.y * 0.34, (c.y + 0.25 + 0.5 * a.z) * cell);
    let flat = to.xz / r.xz; best.near = max(best.near, 0.45 * (1.0 - smoothstep(0.5, 1.35, length(flat))) * (1.0 - smoothstep(0.10, 0.30, wide / r.x)));
    if (ball(to, way, r).x < 1.0) {
      let met = chip(to / r, way / r, h);
      if (met.w < 0.0 && met.w < first) { // what lies under the sand is not seen
        first = met.w; best.face = normalize(met.xyz / r); best.tint = 0.45 + 2.5 * a.x; best.much = 1.0 - smoothstep(0.25, 0.6, wide / r.x);
      }
    }
    let sun = ball(to, sunward(), r);
    if (dot(to, sunward()) < r.x) { best.dark = min(best.dark, smoothstep(0.65, 0.95, sun.x)); }
  }
  return best;
}
fn relief(p: vec3f, wide: f32, sand: f32) -> vec4f { // the slope of the grain, and its height
  if (sand < 0.02) { return stone(p, wide); }
  let broad = grain_at(p, vec3f(0.31, 0.9, 0.31), wide);
  let ripple = grain_at(p, vec3f(1.3, 4.1, 1.3), wide);
  let grain = grain_at(p, vec3f(5.3, 11.0, 5.3), wide);
  let grit = grain_at(p, vec3f(29.0), wide);
  let rock = broad.xyz * 0.5 + (ripple.xyz * vec3f(0.5, 1.1, 0.5) + grain.xyz * vec3f(0.6, 1.0, 0.6)) * clamp(0.55 + broad.a * 2.5, 0.1, 1.2) + grit.xyz * 0.7;
  // Sand: the same noise turned once more and at a size that shares no measure with the first, or its own grid shows as a weave.
  let other = grain_at(askew(p.zyx) + 3.7, vec3f(17.3), wide); let soft = ripple.xyz * 0.15 + grain.xyz * 0.22 + grit.xyz * 0.30 + other.zyx * 0.42;
  if (sand < 0.98) { return mix(stone(p, wide), vec4f(soft, clamp(0.5 + grain.a * 0.4 + grit.a, 0.0, 1.0)), sand); }
  return vec4f(mix(rock, soft, sand), clamp(0.5 + mix(broad.a * 0.8 + ripple.a + grain.a * 0.9 + grit.a * 0.6, grain.a * 0.4 + grit.a, sand), 0.0, 1.0));
}

fn matter(p: vec3f, face: vec3f, sand: f32, wear: f32, way: vec3f, far: f32, wide: f32) -> Matter {
  let broad = grain_on(p, vec3f(0.045), 0.0).a;
  var detail = relief(p, wide, sand); let cut = max(carved(p), smoothstep(0.85, 0.95, face.y) * (1.0 - smoothstep(0.35, 0.6, p.y - ground(p.x, p.z)))) * (1.0 - sand); // the temple, and the slabs of the road
  if (cut > 0.0) { detail = mix(detail, dressed(p, face, wide), cut); }
  // Up close: thin beds that stand out by their hardness, pits the wind has eaten between them, cracks, the grains themselves.
  let rock = (1.0 - sand) * (1.0 - cut); let close = 1.0 - smoothstep(0.006, 0.022, wide); let sway = grain_at(p, vec3f(0.31), wide); let lie = vec3f(p.x * 0.30 + 0.12 * sway.a, p.y + 0.35 * sway.a + 0.05 * p.x, p.z * 0.30);
  let beds = grain_on(lie, vec3f(0.5, 3.7, 0.5), wide); let hard = hardened(beds, -0.06, 0.05); let thin = grain_on(lie + 0.37, vec3f(0.8, 13.0, 0.8), wide); let pits = hardened(grain_on(lie, vec3f(5.3, 7.7, 5.3), wide), 0.05, 0.22); let eaten = smoothstep(0.0, 0.14, grain_at(p, vec3f(0.42), wide).a + 0.10 - 0.25 * (hard.a + 0.5));
  let crossed = grain_at(p + 0.10 * sway.xyz, vec3f(0.75, 0.33, 0.75), wide); let split_ = smoothstep(0.012, 0.0, abs(crossed.a + 0.05 * thin.a)) * smoothstep(0.05, 0.16, sway.a); let grit_ = grain_at(p.zxy, vec3f(29.0), wide);
  let worn_ = smoothstep(-0.10, 0.16, grain_on(p, vec3f(0.13, 0.30, 0.13), 0.0).a); // whole stretches are polished by the floods, others stand in beds
  let hollow = clamp((pits.a + 0.5) * eaten, 0.0, 1.0) * rock * close;
  let carve = (vec3f(0.1, 1.0, 0.1) * (hard.xyz * 1.25 + thin.xyz * 0.65) * (0.15 + 0.85 * worn_) - pits.xyz * 1.7 * eaten + sign(crossed.a) * crossed.xyz * split_ * 1.6) * rock * close + grit_.xyz * 0.30;
  var n = bumped(face, detail.xyz + carve, 0.9);
  var stones = Stone(face, 0.0, 0.0, 1.0, 0.0);
  if (sand > 0.3 && far < 14.0) {
    let near = (1.0 - smoothstep(9.0, 14.0, far)) * smoothstep(0.3, 0.7, sand);
    stones = pebbles(p, way, 0.21, wide * 0.7);
    if (stones.much < 0.5 && far < 6.0) { let small = pebbles(p + 7.0, way, 0.055, wide * 0.7); if (small.much > 0.0) { stones = small; } else { stones.dark *= small.dark; stones.near = max(stones.near, small.near); } }
    stones.much *= near; stones.dark = mix(1.0, stones.dark, near); stones.near *= near;
    n = normalize(mix(n, bumped(stones.face, detail.xyz, 0.6), stones.much));
  }
  // Desert varnish runs down from the ledges; sand lies in what is level.
  let streak = grain_on(vec3f(p.x * 0.8, p.y * 0.02 + broad * 0.15, p.z * 0.8), vec3f(1), 0.0).a + 0.5;
  var base = mix(rock_colour(p, broad, detail.w), vec3f(0.70, 0.33, 0.155), 0.38 * rock * close);
  base = mix(base, vec3f(0.20, 0.10, 0.075), smoothstep(0.56, 0.95, streak) * 0.6 * (1.0 - abs(face.y)) * smoothstep(3.0, 9.0, p.y));
  base = mix(base * 0.8, base * 1.12, wear);
  base *= 1.0 + rock * close * ((0.22 * hard.a + 0.30 * thin.a) * (0.2 + 0.8 * worn_) + 0.5 * grit_.a); base *= 1.0 - 0.30 * hollow - 0.30 * split_ * rock * close;
  // Lichen where the stone is hard and stands out: grey rings, and a rust-red one here and there.
  let spots = grain_at(p + 2.3, vec3f(0.55), wide).a; let rings = grain_at(p + 6.1, vec3f(3.1), wide).a + 0.35 * grain_at(p, vec3f(11.0), wide).a;
  let lichen = smoothstep(0.03, 0.09, spots) * smoothstep(0.02, 0.07, rings) * smoothstep(0.35, 0.6, wear) * (1.0 - sand);
  base = mix(base, mix(vec3f(0.46, 0.40, 0.25), vec3f(0.56, 0.28, 0.08), smoothstep(0.13, 0.16, spots)) * (0.75 + 0.5 * detail.w), lichen * 0.55);
  // Blown sand stays in the joints and on what is level.
  let drifted = (1.0 - sand) * smoothstep(0.30, 0.75, face.y + (0.45 - wear) * 1.3 + (0.5 - detail.w) * 0.5) * smoothstep(0.05, 0.4, face.y) * (1.0 - smoothstep(6.0, 14.0, p.y));
  base = mix(base, SANDY * (0.80 + 0.4 * detail.w), max(sand, drifted * 0.85));
  base = mix(base, rock_colour(p * 3.0, stones.tint - 0.7, detail.w) * (0.55 + 0.6 * stones.tint) * (0.62 + 0.5 * max(stones.face.y, 0.0)), stones.much);
  base *= 1.0 - stones.near * (1.0 - stones.much);
  // Between high walls the light comes from above: the top of a bed is bright, below it is dark, whatever the probes are too coarse to tell.
  let tilt = (n.y - face.y) * rock * (1.0 - smoothstep(0.004, 0.018, wide)); base *= clamp(1.0 + 0.95 * tilt, 0.40, 1.6);
  let wet = 1.0 - smoothstep(0.02, 0.16 + 0.22 * (1.0 - sand), p.y - WATER + broad * 0.3);
  base *= 1.0 - 0.5 * wet;
  return Matter(base, n, min(detail.w + sand, 1.0) * (1.0 - 0.6 * hollow), mix(mix(0.62, 0.85, sand), mix(0.20, 0.42, sand), wet), 0.04 * (1.0 - sand * 0.6 * (1.0 - wet)), mix(stones.dark, 1.0, stones.much), vec3f(0));
}
