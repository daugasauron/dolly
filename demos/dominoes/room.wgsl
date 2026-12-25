// The room at evening. One unit is a stone's height; light is in shares of what a white sheet gives back.
//# world
struct World {
  clip: mat4x4f, sun_clip: mat4x4f,
  eye: vec4f,    // w the time
  right: vec4f,  // w half the picture's width at a unit's distance
  up: vec4f,     // w half its height
  back: vec4f,   // w whether the shadows have fewer samples
  sun: vec4f,    // towards it; w the shadow map's side
  sunlight: vec4f, // w how dark the evening has become
  sky: vec4f,    // through the windows; w the exposure
  view: vec4f,   // width, height, the lines the words begin at, their height
  focus: vec4f,  // the distance that is sharp, how much the rest blurs, taps, the phone's thumb
  room: vec4f,   // half its width, half its depth, its height; w the page's width
  flames: array<vec4f, 12>, // w how bright
  spot: vec4f,   // a ring on the floor: place, radius, how bright
}
struct Piece { at: vec3f, form: u32, q: vec4f, half: vec3f, made_of: u32, colour: u32, back: u32, seed: u32, glow: f32 }
@group(0) @binding(0) var<storage, read> world: World;
fn hash(n: u32) -> f32 {
  var x = n * 747796405u + 2891336453u;
  x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u;
  return f32((x >> 22u) ^ x) / 4294967295.0;
}
// Light as it is kept until the four samples of a pixel are one: so a lamp beside the dark has a smooth edge.
fn kept(c: vec3f) -> vec3f { return c / (1.0 + max(c.x, max(c.y, c.z))); }
fn freed(c: vec3f) -> vec3f { return c / max(1.0 - max(c.x, max(c.y, c.z)), 0.03); }
fn turned(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
//# shapes
@group(0) @binding(1) var<storage, read> pieces: array<Piece>;
const FACES = array<vec4u, 6>(vec4u(1, 3, 7, 5), vec4u(0, 4, 6, 2), vec4u(2, 6, 7, 3), vec4u(0, 1, 5, 4), vec4u(4, 5, 7, 6), vec4u(0, 2, 3, 1));
const QUAD = array<u32, 6>(0, 1, 2, 0, 2, 3);
fn corner(half: vec3f, c: u32) -> vec3f { return half * (vec3f(f32(c & 1u), f32((c >> 1u) & 1u), f32(c >> 2u)) * 2.0 - 1.0); }
struct Spot { at: vec3f, normal: vec3f, own: vec3f }
fn box_spot(v: u32, i: u32) -> Spot {
  let p = pieces[i];
  let face = v / 6u;
  let own = corner(p.half, FACES[face][QUAD[v % 6u]]);
  var n = vec3f(0);
  n[face / 2u] = select(1.0, -1.0, (face % 4u == 1u) || (face % 4u == 3u));
  if (p.form != 0u) { return Spot(vec3f(0, -1000, 0), n, own); }
  return Spot(p.at + turned(p.q, own), n, own);
}
// What is turned on a lathe: a ball, a candle, a bell. T runs down its outline.
fn outline(form: u32, half: vec3f, t: f32) -> vec2f {
  if (form == 1u) { return vec2f(sin(t * 3.14159265), cos(t * 3.14159265)) * half.x; }
  if (form == 2u) {
    let k = t * 4.0;
    let bend = 0.06;
    if (k < 1.0) { return vec2f((half.x - bend) * k, half.y - 0.05 * (1.0 - k) - 0.02 * sin(k * 9.0)); }
    if (k < 2.0) { let a = (k - 1.0) * 1.5707963; return vec2f(half.x - bend + bend * sin(a), half.y - bend + bend * cos(a)); }
    return vec2f(half.x, half.y - bend - (2.0 * half.y - bend) * (k - 2.0) / 2.0);
  }
  let r = 0.50 * sqrt(clamp(t / 0.16, 0.0, 1.0)) * (1.0 - 0.12 * exp(-pow((t - 0.16) / 0.10, 2.0))) + 0.07 * t + 0.43 * pow(t, 4.5);
  return vec2f(half.x * 1.08 * r, half.y * (1.0 - 2.0 * t));
}
const AROUND = 40u;
const ALONG = 28u;
fn lathe_spot(v: u32, i: u32) -> Spot {
  let p = pieces[i];
  let cell = v / 6u;
  let k = array<vec2u, 6>(vec2u(0, 0), vec2u(0, 1), vec2u(1, 1), vec2u(0, 0), vec2u(1, 1), vec2u(1, 0))[v % 6u];
  let a = f32(cell % AROUND + k.x) / f32(AROUND) * 6.2831853;
  let t = f32(cell / AROUND + k.y) / f32(ALONG);
  let o = outline(p.form, p.half, t);
  let d = outline(p.form, p.half, min(t + 0.004, 1.0)) - outline(p.form, p.half, max(t - 0.004, 0.0));
  let n = normalize(vec2f(-d.y, d.x) + vec2f(0.0, 1e-6));
  let way = vec3f(cos(a), 0, sin(a));
  let own = way * o.x + vec3f(0, o.y, 0);
  return Spot(p.at + turned(p.q, own), way * n.x + vec3f(0, n.y, 0), own);
}
//# maps
@vertex fn box_sun(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return world.sun_clip * vec4f(box_spot(v, i).at, 1.0); }
@vertex fn lathe_sun(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return world.sun_clip * vec4f(lathe_spot(v, i).at, 1.0); }
fn from_above(at: vec3f) -> vec4f { return vec4f(at.x / world.room.x, -at.z / world.room.y, clamp(at.y / 16.0, 0.0, 1.0), 1.0); }
@vertex fn box_above(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return from_above(box_spot(v, i).at); }
@vertex fn lathe_above(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return from_above(lathe_spot(v, i).at); }
//# whole
struct Whole { @builtin(position) at: vec4f, @location(0) uv: vec2f }
@vertex fn whole(@builtin(vertex_index) v: u32) -> Whole {
  let p = vec2f(f32(v & 1u) * 4.0 - 1.0, f32(v >> 1u) * 4.0 - 1.0);
  return Whole(vec4f(p, 0.0, 1.0), vec2f(0.5 + 0.5 * p.x, 0.5 - 0.5 * p.y));
}
//# heights
@group(0) @binding(1) var above: texture_2d<f32>;
@fragment fn first(w: Whole) -> @location(0) vec4f {
  let c = vec2i(w.at.xy) * 2;
  return vec4f((textureLoad(above, c, 0).x + textureLoad(above, c + vec2i(1, 0), 0).x + textureLoad(above, c + vec2i(0, 1), 0).x + textureLoad(above, c + vec2i(1, 1), 0).x) * 4.0);
}
//# less
@group(0) @binding(1) var source: texture_2d<f32>;
@group(0) @binding(2) var smoothly: sampler;
@fragment fn less(w: Whole) -> @location(0) vec4f {
  let d = 1.0 / vec2f(textureDimensions(source));
  var sum = textureSampleLevel(source, smoothly, w.uv, 0.0) * 0.25;
  for (var k = 0; k < 4; k++) {
    let o = vec2f(f32(k & 1) * 2.0 - 1.0, f32(k >> 1) * 2.0 - 1.0);
    sum += textureSampleLevel(source, smoothly, w.uv + o * d * 1.1, 0.0) * 0.125;
    sum += textureSampleLevel(source, smoothly, w.uv + vec2f(o.x + o.y, o.y - o.x) * d, 0.0) * 0.0625;
  }
  return sum;
}
// The picture at half its size: lamps are kept from flickering, and the distance is the nearest one's.
@fragment fn halved(w: Whole) -> @location(0) vec4f {
  let d = 0.5 / vec2f(textureDimensions(source));
  var sum = vec3f(0);
  var all = 0.0;
  var far = 1e9;
  for (var k = 0; k < 4; k++) {
    let s = textureSampleLevel(source, smoothly, w.uv + vec2f(f32(k & 1) * 2.0 - 1.0, f32(k >> 1) * 2.0 - 1.0) * d, 0.0);
    sum += s.xyz;
    all += 1.0;
    far = min(far, s.w);
  }
  return vec4f(freed(sum / all), far);
}
//# room
const PANE = vec4f(11.0, 6.0, 52.0, 0.45); // half its width, from, to, a bar's half breadth
fn noise(p: vec2f) -> f32 {
  let c = vec2i(floor(p));
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  let q = vec2u(c + 65536);
  let a = hash((q.x * 73856093u) ^ (q.y * 83492791u));
  let b = hash(((q.x + 1u) * 73856093u) ^ (q.y * 83492791u));
  let d = hash((q.x * 73856093u) ^ ((q.y + 1u) * 83492791u));
  let e = hash(((q.x + 1u) * 73856093u) ^ ((q.y + 1u) * 83492791u));
  return mix(mix(a, b, s.x), mix(d, e, s.x), s.y);
}
fn bar(x: f32, half: f32, soft: f32) -> f32 { return smoothstep(-soft, soft, half - abs(x)) * min(1.0, half / max(soft, 1e-4)); }
// How much of a window is open at this place of its wall, seen as unsharp as SOFT.
fn pane(p: vec2f, soft: f32) -> f32 {
  let s = max(soft, 0.02);
  let x = p.x - (clamp(round(p.x / 35.0), -2.0, 2.0) * 35.0);
  let inside = smoothstep(-s, s, PANE.x - abs(x)) * smoothstep(-s, s, p.y - PANE.y) * smoothstep(-s, s, PANE.z - p.y);
  let across = (p.y - PANE.y) / (PANE.z - PANE.y) * 4.0;
  let row = (across - round(across)) * (PANE.z - PANE.y) / 4.0;
  return inside * (1.0 - bar(x, PANE.w, s)) * (1.0 - bar(row, PANE.w, s));
}
fn windowed(at: vec3f) -> f32 { // the sun at this place, were nothing in the room
  if (world.sun.z > -0.01) { return 0.0; }
  let t = (-world.room.y - at.z) / world.sun.z;
  let p = at + world.sun.xyz * t;
  return pane(p.xy, 0.02 + t * 0.011);
}
fn outside(d: vec3f, sharp: f32) -> vec3f {
  let toward = max(dot(d, world.sun.xyz), 0.0);
  let low = exp(-max(d.y, 0.0) * 3.5);
  let flat_ = pow(max(dot(normalize(vec3f(d.x, 0.0, d.z)), normalize(vec3f(world.sun.x, 0.0, world.sun.z))), 0.0), 5.0);
  let burn = vec3f(1.0, 0.42, 0.13) * (0.25 + 0.75 * flat_) * (1.0 - 0.75 * smoothstep(0.75, 1.0, world.sunlight.w));
  var c = mix(world.sky.xyz * vec3f(0.55, 0.85, 1.25) * 1.3, burn * 2.6, exp(-max(d.y, 0.0) * 5.0));
  c += world.sunlight.xyz * (0.05 * pow(toward, 8.0) + 0.35 * pow(toward, 120.0) + sharp * 12.0 * smoothstep(0.9992, 0.9996, toward));
  let hill = 0.05 + 0.035 * sin(d.x * 5.0 + 1.0) + 0.02 * sin(d.x * 13.0) + 0.012 * noise(vec2f(d.x * 60.0, 3.0));
  c = mix(c, world.sky.xyz * 0.12 + world.sunlight.xyz * 0.012, smoothstep(0.004, -0.004, d.y - hill));
  return c;
}
// Light from the windows' sky and from the room itself, on a surface that sees all of it.
fn ambient(at: vec3f, n: vec3f) -> vec3f {
  var sky = 0.0;
  for (var k = 0; k < 5; k++) {
    let to = vec3f(f32(k - 2) * 35.0, 26.0, -world.room.y) - at;
    let d2 = dot(to, to) + 120.0;
    let l = to / sqrt(d2);
    sky += max(0.25 + 0.75 * dot(n, l), 0.0) * max(-l.z, 0.05) / d2;
  }
  let lit = world.sunlight.xyz * (0.040 + 0.030 * max(-n.y, 0.0));          // from the floor's bright places, by the walls
  return world.sky.xyz * (sky * 480.0 + 0.05 + 0.04 * n.y) + lit;
}
fn floor_colour(p: vec2f, far: f32) -> vec4f { // w: how rough
  const Plank = vec2f(27.0, 2.7);
  let row = floor(p.y / Plank.y);
  let x = p.x + hash(u32(row + 500.0)) * Plank.x;
  let col = floor(x / Plank.x);
  let id = u32(row + 500.0) * 97u + u32(col + 50.0);
  let tone = hash(id);
  let own = vec2f(fract(x / Plank.x) * Plank.x, fract(p.y / Plank.y) * Plank.y);
  let edge = min(min(own.x, Plank.x - own.x), min(own.y, Plank.y - own.y));
  let bend = noise(vec2f(p.x * 0.12, f32(id % 97u)));
  let grain = noise(vec2f(p.x * 0.5 + tone * 90.0, (p.y + bend * 0.9) * 5.0)) * 0.6 + noise(vec2f(p.x * 1.3 + tone * 40.0, (p.y + bend * 0.9) * 19.0)) * 0.4;
  let fine = exp(-far * 0.02);
  var c = mix(vec3f(0.30, 0.150, 0.062), vec3f(0.50, 0.285, 0.130), 0.25 + 0.45 * tone + 0.40 * (grain - 0.5) * (0.35 + 0.65 * fine));
  let width = 0.022 + far * 0.0006;
  c *= 1.0 - 0.75 * (1.0 - smoothstep(0.0, width * 1.6, edge)) * min(1.0, 0.04 / width);
  return vec4f(c, 0.05 + 0.05 * grain);
}
// What one sees from O along D of the room alone, as unsharp as SOFT (its tangent).
fn room_seen(o: vec3f, d: vec3f, soft: f32) -> vec4f {
  let w = max(abs(d), vec3f(1e-5)) * sign(d + vec3f(1e-9));
  let wall = vec3f(world.room.x, world.room.z, world.room.y);
  let t3 = vec3f((sign(w.x) * wall.x - o.x) / w.x, (select(0.0, wall.y, w.y > 0.0) - o.y) / w.y, (sign(w.z) * wall.z - o.z) / w.z);
  let t = max(min(t3.x, min(t3.y, t3.z)), 0.0);
  let p = o + d * t;
  let blur = max(soft * t, t * 0.0012);
  if (t == t3.y) {
    if (d.y > 0.0) { return vec4f(vec3f(0.62, 0.57, 0.50) * ambient(p, vec3f(0, -1, 0)), t); }
    return vec4f(vec3f(0.38, 0.21, 0.095) * (ambient(p, vec3f(0, 1, 0)) + world.sunlight.xyz * windowed(p) * max(world.sun.y, 0.0)), t);
  }
  var n = vec3f(0, 0, -sign(d.z));
  if (t == t3.x) { n = vec3f(-sign(d.x), 0, 0); }
  let light = ambient(p, n) + world.sunlight.xyz * windowed(p) * max(dot(n, world.sun.xyz), 0.0);
  let along = select(p.x, p.z, t == t3.x);
  var c = vec3f(0.115, 0.175, 0.150);                                          // the walls: a deep green, panelled below
  let white = vec3f(0.60, 0.56, 0.48);
  let panel = abs(fract(along / 14.0) - 0.5) * 14.0;
  let framed = max(bar(panel - 6.0, 0.16, blur), max(bar(p.y - 5.2, 0.16, blur), bar(p.y - 15.4, 0.16, blur))) * smoothstep(6.3, 6.0, panel) * smoothstep(16.0, 15.7, p.y) * smoothstep(4.8, 5.1, p.y);
  c = mix(c, c * 1.9, framed);
  c = mix(c, white, max(smoothstep(-blur, blur, 2.6 - p.y), bar(p.y - 18.2, 0.55, blur)));
  if (n.z > 0.5 && t != t3.x) {
    let x = p.x - clamp(round(p.x / 35.0), -2.0, 2.0) * 35.0;
    let frame = smoothstep(-blur, blur, PANE.x + 1.8 - abs(x)) * smoothstep(-blur, blur, p.y - PANE.y + 2.0) * smoothstep(-blur, blur, PANE.z + 1.8 - p.y);
    c = mix(c, white, frame);
    let open = pane(p.xy, blur);
    return vec4f(mix(c * light, outside(d, step(soft, 0.001)), open), mix(t, 160.0, step(0.5, open)));
  }
  return vec4f(c * light, t);
}
//# scene
@group(0) @binding(2) var shade: texture_2d<f32>;
@group(0) @binding(3) var above: texture_2d<f32>;
@group(0) @binding(4) var heights0: texture_2d<f32>;
@group(0) @binding(5) var heights1: texture_2d<f32>;
@group(0) @binding(6) var heights2: texture_2d<f32>;
@group(0) @binding(7) var heights3: texture_2d<f32>;
@group(0) @binding(8) var mirror: texture_2d<f32>;
@group(0) @binding(9) var smoothly: sampler;
@group(0) @binding(10) var<storage, read> sheet: array<u32>;
const MIRRORED: bool = false;
//# mirrored
@group(0) @binding(2) var shade: texture_2d<f32>;
@group(0) @binding(3) var above: texture_2d<f32>;
@group(0) @binding(4) var heights0: texture_2d<f32>;
@group(0) @binding(5) var heights1: texture_2d<f32>;
@group(0) @binding(6) var heights2: texture_2d<f32>;
@group(0) @binding(7) var heights3: texture_2d<f32>;
@group(0) @binding(8) var mirror: texture_2d<f32>;
@group(0) @binding(9) var smoothly: sampler;
@group(0) @binding(10) var<storage, read> sheet: array<u32>;
const MIRRORED: bool = true;
//# light
fn grain_of(pixel: vec2f) -> f32 { return fract(52.9829189 * fract(dot(floor(pixel), vec2f(0.06711056, 0.00583715)))); }
fn sunlit(at: vec3f, normal: vec3f, pixel: vec2f) -> f32 {
  let open = windowed(at);
  if (open < 0.004) { return 0.0; }
  let side = world.sun.w;
  let c = (world.sun_clip * vec4f(at + normal * 0.045, 1.0)).xyz;
  if (any(abs(c.xy) > vec2f(0.995))) { return open; }
  let texel = vec2f(0.5 + 0.5 * c.x, 0.5 - 0.5 * c.y) * side;
  let deep = length(vec3f(world.sun_clip[0].z, world.sun_clip[1].z, world.sun_clip[2].z));  // depth a unit
  let fine = side * 0.5 * length(vec3f(world.sun_clip[0].x, world.sun_clip[1].x, world.sun_clip[2].x));
  let spin = 6.2832 * grain_of(pixel);
  var off = 0.0;
  var found = 0.0;
  let taps = select(select(8u, 4u, world.back.w > 0.5), 4u, MIRRORED);
  for (var k = 0u; k < taps; k++) {
    let a = spin + f32(k) * 2.39996;
    let near = textureLoad(shade, vec2i(texel + vec2f(cos(a), sin(a)) * sqrt((f32(k) + 0.5) / f32(taps)) * fine * 0.10), 0).x;
    if (near > c.z + 0.02 * deep) { off += near - c.z; found += 1.0; }
  }
  if (found == 0.0) { return open; }
  let wide = clamp(off / found / deep * 0.022 * fine, 0.8, fine * 0.4);
  let slack = (0.012 + 0.35 * wide / fine) * deep;
  let many = select(select(16u, 7u, world.back.w > 0.5), 5u, MIRRORED);
  var light = 0.0;
  for (var k = 0u; k < many; k++) {
    let a = spin + f32(k) * 2.39996;
    let q = texel + vec2f(cos(a), sin(a)) * sqrt((f32(k) + 0.5) / f32(many)) * wide;
    light += select(0.0, 1.0 / f32(many), textureLoad(shade, vec2i(q), 0).x <= c.z + slack);
  }
  return light * open;
}
fn on_map(at: vec2f) -> vec2f { return vec2f(0.5 + 0.5 * at.x / world.room.x, 0.5 + 0.5 * at.y / world.room.y); }
// How much of the room a place sees, by how high things stand round it, near and farther.
fn openness(at: vec3f, n: vec3f) -> f32 {
  var open = 1.0;
  open *= 1.0 - 0.45 * clamp((textureSampleLevel(heights0, smoothly, on_map(at.xz + n.xz * 0.14), 0.0).x - at.y) / 0.45, 0.0, 1.0);
  open *= 1.0 - 0.45 * clamp((textureSampleLevel(heights1, smoothly, on_map(at.xz + n.xz * 0.30), 0.0).x - at.y) / 0.70, 0.0, 1.0);
  open *= 1.0 - 0.40 * clamp((textureSampleLevel(heights2, smoothly, on_map(at.xz + n.xz * 0.6), 0.0).x - at.y) / 1.1, 0.0, 1.0);
  open *= 1.0 - 0.35 * clamp((textureSampleLevel(heights3, smoothly, on_map(at.xz + n.xz * 1.2), 0.0).x - at.y) / 2.0, 0.0, 1.0);
  return open;
}
// A flame is low: what stands between is found on the map of heights.
fn flame_seen(at: vec3f, flame: vec3f, pixel: vec2f) -> f32 {
  let way = flame - at;
  let start = grain_of(pixel + 11.0);
  var light = 1.0;
  for (var k = 0; k < 22; k++) {
    let t = (f32(k) + start) / 22.0;
    let s = t * t * 0.4 + t * 0.6;
    let q = at + way * s * 0.96;
    let size = vec2f(textureDimensions(above));
    let h = textureLoad(above, vec2i(clamp(on_map(q.xz), vec2f(0), vec2f(0.9999)) * size), 0).x * 16.0;
    light = min(light, 1.0 - smoothstep(0.0, 0.05 + 0.16 * s, h - q.y - 0.03));
  }
  return light;
}
fn highlight(n: vec3f, v: vec3f, l: vec3f, rough: f32) -> f32 {
  let h = normalize(v + l);
  let a2 = rough * rough * rough * rough;
  let d = max(dot(n, h), 0.0);
  let k = d * d * (a2 - 1.0) + 1.0;
  let nl = max(dot(n, l), 0.0);
  return nl * a2 / (3.14159 * k * k) / (4.0 * max(dot(l, h) * dot(l, h), 0.1) * (rough + 0.5));
}
struct Stuff { colour: vec3f, rough: f32, metal: f32, glow: vec3f }
fn seen(at: vec3f, n: vec3f, flat_n: vec3f, s: Stuff, pixel: vec2f) -> vec3f {
  let v = normalize(world.eye.xyz * vec3f(1, select(1.0, -1.0, MIRRORED), 1) - at);
  let facing = smoothstep(-0.02, 0.05, dot(flat_n, world.sun.xyz));
  var sun = 0.0;
  if (facing > 0.0 && world.sunlight.x > 0.001) { sun = sunlit(at, flat_n, pixel) * facing; }
  let open = openness(at, flat_n);
  let dull = s.colour * (1.0 - s.metal);
  let shine = mix(vec3f(0.045), s.colour, s.metal);
  let nv = max(dot(n, v), 0.0);
  let edge = shine + (max(vec3f(1.0 - s.rough), shine) - shine) * pow(1.0 - nv, 5.0);
  var light = dull * (world.sunlight.xyz * sun * max(dot(n, world.sun.xyz), 0.0) + ambient(at, n) * open);
  light += edge * world.sunlight.xyz * sun * highlight(n, v, world.sun.xyz, max(s.rough, 0.08)) * 0.6;
  let r = reflect(-v, n);
  light += edge * room_seen(at, r, s.rough * 0.9).xyz * (0.25 + 0.75 * open);
  for (var i = 0; i < 12; i++) {
    let f = world.flames[i];
    let to = f.xyz - at;
    let d2 = dot(to, to);
    if (f.w <= 0.0 || d2 > 1600.0) { continue; }
    let l = to / sqrt(d2);
    let power = vec3f(1.0, 0.52, 0.17) * f.w / (d2 + 0.5) * smoothstep(1600.0, 700.0, d2);
    if (max(power.x * max(dot(n, l), 0.0), power.x * 0.1) < 0.002) { continue; }
    var clear = 1.0;
    if (!MIRRORED) { clear = flame_seen(at + flat_n * 0.05, f.xyz, pixel); }
    light += power * clear * (dull * max(dot(n, l), 0.0) + edge * highlight(n, v, l, max(s.rough, 0.12)) * 0.6);
  }
  return light + s.glow;
}
//# things
struct Seen {
  @builtin(position) clip: vec4f,
  @location(0) at: vec3f,
  @location(1) own: vec3f,
  @location(2) normal: vec3f,
  @location(3) @interpolate(flat) piece: u32,
}
fn placed(s: Spot, i: u32) -> Seen {
  let at = select(s.at, vec3f(s.at.x, -s.at.y, s.at.z), MIRRORED);
  return Seen(world.clip * vec4f(at, 1.0), s.at, s.own, s.normal, i);
}
@vertex fn box_eye(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Seen { return placed(box_spot(v, i), i); }
@vertex fn lathe_eye(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Seen { return placed(lathe_spot(v, i), i); }
fn colour_of(c: u32) -> vec3f { let v = unpack4x8unorm(c).xyz; return v * v; }
// Letters: 96 of them, 32 by 64 bytes of how much is covered; then the screens, a letter a word.
const LETTERS = 49152u;
const ACROSS = 36.0;
const DOWN = 10.0;
fn covers(c: u32, x: i32, y: i32) -> f32 {
  if (x < 0 || y < 0 || x > 31 || y > 63) { return 0.0; }
  let at = c * 2048u + u32(y) * 32u + u32(x);
  return f32((sheet[at / 4u] >> (8u * (at % 4u))) & 255u) / 255.0;
}
fn letter(c: u32, uv: vec2f, wide: f32) -> f32 { // UV of its cell, WIDE of the cell's width a pixel sees
  let r = max(wide * 32.0, 1.0);
  var sum = 0.0;
  for (var k = 0; k < 9; k++) {
    let q = uv * vec2f(32, 64) - 0.5 + (vec2f(f32(k % 3), f32(k / 3)) - 1.0) * r / 3.0;
    let f = fract(q);
    let i = vec2i(floor(q));
    sum += mix(mix(covers(c, i.x, i.y), covers(c, i.x + 1, i.y), f.x), mix(covers(c, i.x, i.y + 1), covers(c, i.x + 1, i.y + 1), f.x), f.y);
  }
  return sum / 9.0;
}
fn stuff(p: Piece, own: vec3f, n: vec3f, far: f32) -> Stuff {
  let pixel = far * world.up.w * 2.0 / world.view.y;
  var c = colour_of(p.colour);
  switch p.made_of {
    case 0u: { // lacquer; the side that lies up when it has fallen has a colour of its own
      if (n.x < -0.7) { c = colour_of(p.back); }
      return Stuff(c, 0.16, 0.0, vec3f(0));
    }
    case 1u: {
      let long = select(select(own.zxy, own.yxz, p.half.y >= p.half.x && p.half.y >= p.half.z), own.xyz, p.half.x >= p.half.y && p.half.x >= p.half.z);
      let k = f32(p.seed % 1009u);
      let g = noise(vec2f(long.x * 0.7 + k, (long.y + long.z * 1.7) * 6.0 + k)) * 0.6 + noise(vec2f(long.x * 1.7 + k, (long.y + long.z * 1.7) * 23.0)) * 0.4;
      return Stuff(c * (0.72 + 0.56 * g), 0.34, 0.0, vec3f(0));
    }
    case 2u: { return Stuff(c, 0.17, 1.0, vec3f(0)); }
    case 3u: { // a book: its pages show at three sides
      if (abs(own.x) < p.half.x * 0.80 && (n.y > 0.5 || n.y < -0.5 || n.z > 0.5)) { return Stuff(vec3f(0.72, 0.64, 0.48) * (0.8 + 0.2 * step(0.5, fract(own.x * 40.0))), 0.8, 0.0, vec3f(0)); }
      let gold = (bar(abs(own.y) - p.half.y * 0.78, 0.018, 0.006) + bar(own.y - p.half.y * 0.5, 0.05, 0.006)) * step(abs(n.y), 0.5) * step(abs(own.z), p.half.z * 0.9);
      return Stuff(mix(c, vec3f(0.80, 0.55, 0.20), clamp(gold, 0.0, 1.0)), mix(0.45, 0.25, gold), gold * 0.8, vec3f(0));
    }
    case 5u: { return Stuff(c, 0.30, 0.85, vec3f(0)); }
    case 6u: { return Stuff(c, 0.40, 0.0, vec3f(1.0, 0.40, 0.10) * p.glow * exp(-(p.half.y - own.y) * 1.5)); }
    case 9u: { // a screen
      if (n.z < 0.7) { return Stuff(vec3f(0.03), 0.4, 0.0, vec3f(0)); }
      let q = vec2f(0.5 + 0.5 * own.x / p.half.x, 0.5 - 0.5 * own.y / p.half.y) * vec2f(ACROSS + 2.0, DOWN + 1.0) - vec2f(1.0, 0.5);
      let cell = floor(q);
      if (any(cell < vec2f(0)) || cell.x >= ACROSS || cell.y >= DOWN) { return Stuff(c, 0.12, 0.0, vec3f(0.004)); }
      let v = sheet[LETTERS + p.seed * u32(ACROSS * DOWN) + u32(cell.y * ACROSS + cell.x)];
      let shows = letter(v & 127u, q - cell, pixel * (ACROSS + 2.0) / (2.0 * p.half.x));
      return Stuff(c, 0.12, 0.0, vec3f(0.004) + select(vec3f(0.62, 0.62, 0.58), vec3f(1.0, 0.62, 0.10), v > 127u) * shows * 1.5);
    }
    case 10u: { // a key: its letter reads along the row once it lies
      if (n.x > -0.7 || p.seed == 0u) { return Stuff(c, 0.18, 0.0, vec3f(0)); }
      let q = vec2f((own.y - (p.half.y - 0.40)) / 0.52, own.z / 0.98) + 0.5;
      return Stuff(mix(c, vec3f(0.015, 0.02, 0.03), letter(p.seed - 1u, q, pixel / 0.52)), 0.18, 0.0, vec3f(0));
    }
    case 8u: { // a match
      if (own.y > p.half.y - 0.24) { return Stuff(vec3f(0.06, 0.02, 0.015), 0.8, 0.0, vec3f(0)); }
      return Stuff(c, 0.6, 0.0, vec3f(0));
    }
    default: { return Stuff(c, 0.6, 0.0, vec3f(0)); }
  }
}
fn far_of(at: vec3f) -> f32 { return dot(world.eye.xyz - at, world.back.xyz); }
@fragment fn box_light(s: Seen) -> @location(0) vec4f {
  let p = pieces[s.piece];
  let b = min(0.045, min(p.half.x, min(p.half.y, p.half.z)) * 0.6);
  let near = vec3f(1) - smoothstep(vec3f(0), vec3f(b), p.half - abs(s.own));
  let n = normalize(s.normal + (vec3f(1) - abs(s.normal)) * sign(s.own) * near * near * 0.85);
  let flat_n = turned(p.q, s.normal);
  let light = seen(s.at, turned(p.q, n), flat_n, stuff(p, s.own, s.normal, far_of(s.at)), s.clip.xy);
  return vec4f(select(kept(light), light, MIRRORED), select(far_of(s.at), s.at.y, MIRRORED));
}
@fragment fn lathe_light(s: Seen) -> @location(0) vec4f {
  let p = pieces[s.piece];
  var n = normalize(turned(p.q, s.normal));
  if (dot(n, world.eye.xyz * vec3f(1, select(1.0, -1.0, MIRRORED), 1) - s.at) < 0.0 && p.form == 3u) { n = -n; }
  let light = seen(s.at, n, n, stuff(p, s.own, s.normal, far_of(s.at)), s.clip.xy);
  return vec4f(select(kept(light), light, MIRRORED), select(far_of(s.at), s.at.y, MIRRORED));
}
//# ground
struct Floor { @builtin(position) clip: vec4f, @location(0) at: vec3f }
@vertex fn floor_eye(@builtin(vertex_index) v: u32) -> Floor {
  let c = array<vec2f, 6>(vec2f(-1, -1), vec2f(-1, 1), vec2f(1, 1), vec2f(-1, -1), vec2f(1, 1), vec2f(1, -1))[v];
  let at = vec3f(c.x * world.room.x, 0.0, c.y * world.room.y);
  return Floor(world.clip * vec4f(at, 1.0), at);
}
@fragment fn floor_light(f: Floor) -> @location(0) vec4f {
  let to = world.eye.xyz - f.at;
  let far = length(to);
  let v = to / far;
  let wood = floor_colour(f.at.xz, far);
  let up = vec3f(0, 1, 0);
  var s = Stuff(wood.xyz, 1.0, 0.0, vec3f(0));
  var light = seen(f.at, up, up, s, f.clip.xy);
  // Polished: what stands on it is in it, the higher the less sharp.
  let edge = 0.05 + 0.95 * pow(1.0 - v.y, 5.0);
  let uv = f.clip.xy / world.view.xy;
  let here = textureSampleLevel(mirror, smoothly, uv, 0.0);
  let spin = 6.2832 * grain_of(f.clip.xy + 5.0);
  let reach = vec2f(world.view.y / world.view.x, 1.0) * (0.0016 + 0.030 * clamp(here.w, 0.1, 5.0) / far);
  var sum = vec4f(0);
  for (var k = 0; k < 6; k++) {
    let a = spin + f32(k) * 1.0472;
    let q = textureSampleLevel(mirror, smoothly, uv + vec2f(cos(a), sin(a) * 1.6) * reach * sqrt((f32(k) + 0.5) / 6.0), 0.0);
    sum += vec4f(q.xyz, 1.0) * step(0.0001, q.w);
  }
  sum /= 6.0;
  let empty = room_seen(f.at, reflect(-v, normalize(vec3f((wood.w - 0.075) * 0.35, 1, 0))), 0.035).xyz * (0.4 + 0.6 * openness(f.at, up));
  light += edge * 1.5 * (sum.xyz + empty * (1.0 - sum.w));
  if (world.spot.w > 0.0) {
    let r = length(f.at.xz - world.spot.xy);
    light += vec3f(1.0, 0.66, 0.12) * world.spot.w * exp(-pow((r - world.spot.z) / 0.07, 2.0));
  }
  return vec4f(kept(light), far_of(f.at));
}
//# walls
@fragment fn wall_light(w: Whole) -> @location(0) vec4f {
  let c = vec2f(w.uv.x * 2.0 - 1.0, 1.0 - w.uv.y * 2.0);
  let d = normalize(world.right.xyz * c.x * world.right.w + world.up.xyz * c.y * world.up.w - world.back.xyz);
  let s = room_seen(world.eye.xyz, d, 0.0);
  return vec4f(kept(s.xyz), s.w);
}
//# flame
struct Flame { @builtin(position) clip: vec4f, @location(0) uv: vec2f, @location(1) @interpolate(flat) bright: f32, @location(2) @interpolate(flat) which: f32 }
@vertex fn flame_eye(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Flame {
  let c = array<vec2f, 6>(vec2f(-1, 0), vec2f(1, 0), vec2f(1, 1), vec2f(-1, 0), vec2f(1, 1), vec2f(-1, 1))[v];
  let f = world.flames[i];
  let sway = 0.10 * (noise(vec2f(world.eye.w * 2.3, f32(i) * 9.0)) - 0.5) * c.y;
  let at = f.xyz + world.right.xyz * (c.x * 0.22 + sway) + vec3f(0, c.y * 1.0 - 0.22, 0) + world.back.xyz * 0.12;
  return Flame(select(vec4f(0, 0, 2, 1), world.clip * vec4f(at, 1.0), f.w > 0.0), c, f.w, f32(i));
}
@fragment fn flame_light(f: Flame) -> @location(0) vec4f {
  let t = f.uv.y;
  let wide = 0.62 * pow(max(t, 0.0), 0.45) * pow(max(1.0 - t, 0.0), 0.75) * 1.7 * (0.92 + 0.16 * noise(vec2f(t * 4.0 - world.eye.w * 7.0, f.which)));
  let in = smoothstep(1.0, 0.25, abs(f.uv.x) / max(wide, 0.001));
  let c = mix(vec3f(0.35, 0.45, 1.6), vec3f(9.0, 4.6, 1.3), smoothstep(0.04, 0.24, t)) * mix(0.55, 1.0, smoothstep(0.1, 0.5, t));
  return vec4f(kept(c) * in * min(f.bright, 1.0), 0.0);
}
//# last
@group(0) @binding(1) var full: texture_2d<f32>;
@group(0) @binding(2) var half: texture_2d<f32>;
@group(0) @binding(3) var bloom1: texture_2d<f32>;
@group(0) @binding(4) var bloom2: texture_2d<f32>;
@group(0) @binding(5) var bloom3: texture_2d<f32>;
@group(0) @binding(6) var bloom4: texture_2d<f32>;
@group(0) @binding(7) var smoothly: sampler;
@group(0) @binding(8) var<storage, read> ink: array<u32>;
fn unsharp(far: f32) -> f32 { return min(world.focus.y * abs(1.0 - world.focus.x / max(far, 0.1)), 0.016) * world.view.y; }
@fragment fn show(w: Whole) -> @location(0) vec4f {
  let there = textureSampleLevel(full, smoothly, w.uv, 0.0);
  let here = vec4f(freed(there.xyz), there.w);
  let own = unsharp(here.w);
  let one = 1.0 / world.view.xy;
  let spin = 6.2832 * fract(52.9829189 * fract(dot(floor(w.at.xy), vec2f(0.06711056, 0.00583715))));
  // The lens: what is not at the front's distance spreads, and what is behind doesn't spread over what is sharp.
  var sum = here.xyz;
  var all = 1.0;
  let taps = i32(world.focus.z);
  let widest = 0.016 * world.view.y;
  for (var k = 0; k < taps; k++) {
    let r = sqrt((f32(k) + 0.5) / f32(taps)) * widest;
    let a = spin + f32(k) * 2.39996;
    let s = textureSampleLevel(half, smoothly, w.uv + vec2f(cos(a), sin(a)) * r * one, 0.0);
    var size = unsharp(s.w);
    if (s.w > here.w) { size = min(size, own * 2.0); }
    let m = smoothstep(r - 0.5, r + 1.5, size) * smoothstep(1.0, 2.5, size) / max(size * size * 0.02, 1.0);
    sum += s.xyz * m;
    all += m;
  }
  var light = sum / all;
  light = mix(here.xyz, light, smoothstep(0.8, 2.4, max(own, (all - 1.0) * 2.0)));
  light += (textureSampleLevel(bloom1, smoothly, w.uv, 0.0).xyz * 0.30 + textureSampleLevel(bloom2, smoothly, w.uv, 0.0).xyz * 0.30 + textureSampleLevel(bloom3, smoothly, w.uv, 0.0).xyz * 0.25 + textureSampleLevel(bloom4, smoothly, w.uv, 0.0).xyz * 0.25 - light * 0.9) * 0.10;
  // Dust in the sun, through each window.
  let c = vec2f(w.uv.x * 2.0 - 1.0, 1.0 - w.uv.y * 2.0);
  let way = world.right.xyz * c.x * world.right.w + world.up.xyz * c.y * world.up.w - world.back.xyz;
  let long = min(here.w, 140.0) / 10.0;
  var dust = 0.0;
  let start = spin / 6.2832;
  for (var k = 0; k < 10; k++) { dust += windowed(world.eye.xyz + way * (f32(k) + start) * long); }
  let toward = max(dot(normalize(way), world.sun.xyz), 0.0);
  light += world.sunlight.xyz * dust * long * (0.00005 + 0.0007 * pow(toward, 4.0));
  light *= world.sky.w * (1.0 - 0.55 * dot(c, c) * 0.35);
  light = clamp(light * (2.51 * light + 0.03) / (light * (2.43 * light + 0.59) + 0.14), vec3f(0), vec3f(1));
  var out = pow(light, vec3f(1.0 / 2.2)) + (hash(u32(w.at.y) * 8192u + u32(w.at.x) + u32(world.eye.w * 60.0) * 7919u) - 0.5) * 0.022;
  let line = i32(w.at.y) - i32(world.view.z);
  if (line >= 0 && line < i32(world.view.w)) {
    let v = ink[u32(line) * u32(world.room.w) + u32(w.at.x)];
    out = mix(out, unpack4x8unorm(v).xyz, f32(v >> 24u) / 255.0);
  }
  return vec4f(out, 1.0);
}
