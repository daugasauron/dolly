// An office in evening light. What stands in it is known twice: as triangles for the eye and the sun, and as places on its surfaces,
// which are lit and written into a coarse grid each picture. Rays through that grid tell probes in the air what light comes from
// where, so that all that breaks changes the light of the whole room.
struct Dent { at: vec4f, push: vec4f, thing: vec4f } // Where and how wide; which way, how deep and since when; whose, plus one.
struct Lamp { at: vec4f, colour: vec4f }
struct World {
  clip: mat4x4f, sun_clip: mat4x4f,
  eye: vec4f,    // w: the time in seconds
  right: vec4f,  // w: half the picture's width at a metre's distance
  up: vec4f,     // w: half its height
  back: vec4f,   // w: how many probes in how many are asked again in each picture
  sun: vec4f,    // w: the shadow map's side
  view: vec4f,   // width, height, seconds passed, the picture's number
  grid: vec4f,   // its corner, a cell's side
  size: vec4f,   // its cells along x, y, z; the places on surfaces
  probe: vec4f,  // the probes' corner and distance
  probes: vec4f, // how many along x, y, z; rays each
  dust: vec4f,   // new puffs; how fast the probes learn; haze's steps; haze
  step: vec4f,   // the step shown; between; steps a second; how fast the dust goes
  lamp: array<Lamp, 4>,
  puff: array<vec4f, 32>, // where, and how much
  dent: array<Dent, 64>,
  wet: vec4f, // where on the floor, and since when
  fall: vec4f, // how far what fell along has fallen since; dust in the shaft; nothing; how late it is
  hole: vec4f, // in the ceiling: x, z, how wide; w: 1 where the sky is over it
}
struct Corner { at: vec3f, cell: u32, normal: u32, kind: u32, u: f32, v: f32 } // KIND: 0 its own face, 1 a broken one.
struct Cell { body: u32, thing: u32, alive: u32, seed: u32 }
struct Thing { colour: vec3f, shine: f32, struck: vec3f, since: f32, pattern: u32, axis: u32, bends: f32, spare: f32 }
struct Pose { at: vec4f, turn: vec4f }
struct Place { at: vec3f, cell: u32, normal: u32, area: f32, u: f32, v: f32 }
@group(0) @binding(0) var<storage, read> world: World;
@group(0) @binding(1) var<storage, read> corners: array<Corner>;
@group(0) @binding(2) var<storage, read> cells: array<Cell>;
@group(0) @binding(3) var<storage, read> things: array<Thing>;
@group(0) @binding(4) var<storage, read> poses: array<Pose>;

fn hash(n: u32) -> f32 {
  var x = n * 747796405u + 2891336453u;
  x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u;
  return f32((x >> 22u) ^ x) / 4294967295.0;
}
fn turned(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
fn noise(p: vec3f) -> f32 {
  let c = vec3i(floor(p));
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  var sum = 0.0;
  for (var k = 0; k < 8; k++) {
    let o = vec3i(k & 1, (k >> 1) & 1, k >> 2);
    let q = vec3u(c + o + 4096);
    let w = mix(1.0 - s, s, vec3f(o));
    sum += w.x * w.y * w.z * hash((q.x * 73856093u) ^ (q.y * 19349663u) ^ (q.z * 83492791u));
  }
  return sum;
}
fn sunlight() -> vec3f { return mix(vec3f(17.0, 9.6, 4.3), vec3f(13.0, 4.9, 1.3), world.fall.w); }
// Evening over a town: the sun stands low behind it, some windows are lit.
fn outside(way: vec3f) -> vec3f {
  let toward = max(dot(way, world.sun.xyz), 0.0);
  let y = max(way.y, 0.0);
  var sky = mix(vec3f(1.9, 1.05, 0.55), vec3f(0.42, 0.55, 0.86), smoothstep(0.0, 0.5, y));
  sky += vec3f(2.6, 1.1, 0.35) * pow(toward, 6.0) * 0.6 + vec3f(9.0, 4.6, 1.8) * pow(toward, 60.0);
  let around = atan2(way.z, way.x);
  let streak = noise(vec3f(around * 5.0, way.y * 26.0, 3.0)) * noise(vec3f(around * 13.0, way.y * 60.0, 9.0));
  sky += vec3f(1.5, 0.62, 0.38) * streak * smoothstep(0.55, 0.05, y) * 0.8;
  let rise = way.y / max(length(way.xz), 0.001);
  for (var row = 0; row < 3; row++) {
    let r = f32(row);
    let wide = 0.085 - 0.02 * r;
    let block = floor(around / wide + r * 0.37);
    let id = u32(i32(block) + 5000 + row * 811);
    let high = (0.03 + 0.17 * hash(id) * hash(id + 7u)) * (1.35 - 0.42 * r) - 0.05 * r;
    if (rise < high) {
      let inside = vec2f(fract(around / wide + r * 0.37), rise / 0.0085);
      let pane = vec2u(u32(inside.x * 9.0), u32(i32(floor(inside.y)) + 200));
      let lit = hash(id * 31u + pane.x * 7u + pane.y * 131u);
      let glass = step(0.25, fract(inside.x * 9.0)) * step(0.35, fract(inside.y)) * step(0.05, inside.x) * step(inside.x, 0.95);
      sky = mix(vec3f(0.10, 0.085, 0.10), vec3f(0.62, 0.40, 0.27), 0.62 - 0.26 * r) * (0.8 + 0.3 * hash(id + 3u));
      sky += glass * select(vec3f(0.05, 0.05, 0.07), vec3f(1.5, 0.95, 0.42) * (0.4 + lit * 0.4), lit > 0.72);
    }
  }
  return sky * mix(vec3f(1), vec3f(0.62, 0.48, 0.55), world.fall.w);
}
// How far P lies below the floor or above the slab, and the dark that begins there.
fn deep(p: vec3f) -> f32 { return max(max(-0.2 - p.y, p.y - 3.3), 0.0); }
fn shut(p: vec3f) -> bool { return p.x > -4.35 && (p.y < -0.2 || p.y > 2.9); } // Between two storeys there is no window.
fn dimmed(p: vec3f) -> f32 { return select(max(exp(-0.42 * deep(p)), 0.03), 0.0, past(p)); }
fn past(p: vec3f) -> bool { // Seen from between two storeys, but by the edge of the floor and not through it.
  let e = world.eye.xyz; let level = select(-0.1, 3.15, e.y > 1.5);
  if ((e.y - level) * (level - 1.5) <= 0.0 || (p.y - level) * (e.y - level) >= 0.0) { return false; }
  let q = e.xz + (p.xz - e.xz) * (level - e.y) / (p.y - e.y);
  return abs(q.x) > 4.25 || q.y < -5.85 || q.y > 3.25;
}
fn shaft(from_: vec3f, way: vec3f) -> vec3f { // From below, the room one fell out of still shines through its floor.
  let t = (6.6 - from_.y) / way.y; let q = (from_.xz + way.xz * t - world.hole.xy) / max(world.hole.z, 0.01);
  return vec3f(0.012, 0.010, 0.009) + select(0.0, 1.0, world.hole.z > 0.0 && t > 0.0) * vec3f(0.55, 0.27, 0.10) * smoothstep(1.25, 0.7, length(q) + 0.5 * noise(vec3f(q * 2.3, 1.0)));
}

// Sheet metal as the blows have bent it: how far P is moved, and what that does to N. x of the last: how near the middle of a blow.
struct Bent { at: vec3f, normal: vec3f, bare: f32 }
fn bent(p: vec3f, n: vec3f, thing: u32) -> Bent {
  var b = Bent(p, n, 0.0);
  let now = (world.step.x + world.step.y) / world.step.z;
  for (var k = 0; k < 64; k++) {
    let d = world.dent[k];
    if (d.thing.x == 0.0) { break; }
    if (u32(d.thing.x) != thing + 1u || now < d.push.w) { continue; }
    let q = (p - d.at.xyz) / d.at.w; let r = dot(q, q);
    if (r > 6.0) { continue; }
    let f = exp(-1.8 * r); let c = exp(-14.0 * r);
    b.at += d.push.xyz * (f * 0.75 + c * 0.25);
    b.normal += dot(d.push.xyz, n) * (f * 0.75 * 3.6 + c * 0.25 * 28.0) * q / d.at.w;
    b.bare = max(b.bare, exp(-60.0 * r));
  }
  b.normal = normalize(b.normal);
  return b;
}
