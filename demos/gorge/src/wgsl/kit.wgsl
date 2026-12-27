// What a world is written with: noise that is worked out, blocks, and what a surface is.
// A table that is read at a running place is of vec4f: one of vec3f is misread on an NVIDIA card in Chrome, y and z one number too late.
fn hash3(p: vec3i) -> u32 {
  var h = (bitcast<u32>(p.x) * 0x8da6b343u) ^ (bitcast<u32>(p.y) * 0xd8163841u) ^ (bitcast<u32>(p.z) * 0xcb1ab31fu);
  h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
  return h ^ (h >> 13u);
}
fn slope3(h: u32, p: vec3f) -> f32 {
  let a = select(p.y, p.x, (h & 8u) == 0u);
  let b = select(select(p.z, p.x, (h & 13u) == 12u), p.y, (h & 12u) == 0u);
  return select(-a, a, (h & 1u) == 0u) + select(-b, b, (h & 2u) == 0u);
}
fn stirred(h: vec4u) -> vec4u { let g = (h ^ (h >> vec4u(15u))) * 0x2c1b3c6du; return g ^ (g >> vec4u(13u)); }
// N, in a way no compiler can tell: a loop so counted is not written out N times, which takes a driver seconds.
fn turns(n: i32, p: vec3f) -> i32 { return n + i32(p.y > 1e9); }
// Gradient noise, about -1 to 1.
fn noise(at: vec3f) -> f32 {
  let f = floor(at); let i = vec3i(f); let p = at - f;
  let u = p * p * p * (p * (p * 6.0 - 15.0) + 10.0);
  // hash3 of the eight corners, with what they share worked out once.
  let x = vec2u(bitcast<u32>(i.x), bitcast<u32>(i.x + 1)) * 0x8da6b343u; let y = vec2u(bitcast<u32>(i.y), bitcast<u32>(i.y + 1)) * 0xd8163841u; let z = vec2u(bitcast<u32>(i.z), bitcast<u32>(i.z + 1)) * 0xcb1ab31fu;
  let near = stirred(x.xyxy ^ y.xxyy ^ z.xxxx); let far = stirred(x.xyxy ^ y.xxyy ^ z.yyyy);
  let q = p - 1.0;
  let a = mix(slope3(near.x, p), slope3(near.y, vec3f(q.x, p.yz)), u.x);
  let b = mix(slope3(near.z, vec3f(p.x, q.y, p.z)), slope3(near.w, vec3f(q.xy, p.z)), u.x);
  let c = mix(slope3(far.x, vec3f(p.xy, q.z)), slope3(far.y, vec3f(q.x, p.y, q.z)), u.x);
  let d = mix(slope3(far.z, vec3f(p.x, q.yz)), slope3(far.w, q), u.x);
  return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}
// The noise at the first N places, in one loop: every noise() by itself is written out in full where it stands, and a driver
// takes a tenth of a second over each.
fn noises(at: array<vec3f, 8>, n: i32) -> array<f32, 8> {
  var places = array<vec4f, 8>(vec4f(at[0], 0), vec4f(at[1], 0), vec4f(at[2], 0), vec4f(at[3], 0), vec4f(at[4], 0), vec4f(at[5], 0), vec4f(at[6], 0), vec4f(at[7], 0)); var all: array<f32, 8>;
  for (var i = 0; i < turns(n, at[0]); i++) { all[i] = noise(places[i].xyz); }
  return all;
}
fn soft_min(a: f32, b: f32, k: f32) -> f32 { let h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
fn block(p: vec3f, c: vec3f, h: vec3f) -> f32 { let q = abs(p - c) - h; return length(max(q, vec3f(0))) + min(max(q.x, max(q.y, q.z)), 0.0); }

fn part(h: u32, n: u32) -> f32 { let v = h * 0x9e3779b1u; return f32(((v << (n * 7u % 32u)) | (v >> ((32u - n * 7u % 32u) % 32u))) & 1023u) / 1023.0; }

// The colour of the sun where it falls on what matter() was last asked for; a world with coloured glass sets it.
var<private> stain: vec3f = vec3f(1);
// What is seen of a surface up close: its colour, its face, how deep in its own hollows, how rough, how much of a mirror
// (0.04 is stone, wet or dry), how much sun its own small things leave it, and what it shines with by itself.
struct Matter { base: vec3f, face: vec3f, height: f32, rough: f32, mirror: f32, sun: f32, glow: vec3f }
// A soft step made a hard one: what weather does to a bed. The slope grows by as much as the height is squeezed.
fn hardened(g: vec4f, low: f32, high: f32) -> vec4f {
  let t = clamp((g.a - low) / (high - low), 0.0, 1.0);
  return vec4f(g.xyz * 6.0 * t * (1.0 - t) * 0.12 / (high - low), t * t * (3.0 - 2.0 * t) - 0.5);
}
// Turned, so that the noise's own grid lies along no wall.
fn askew(p: vec3f) -> vec3f { return vec3f(p.x * 0.80 - p.z * 0.60 + p.y * 0.13, p.y * 0.96 + p.x * 0.21 - p.z * 0.17, p.x * 0.60 + p.z * 0.80 - p.y * 0.19); }
fn grain_at(p: vec3f, scale: vec3f, wide: f32) -> vec4f { return grain_on(askew(p), scale, wide); }
fn bumped(face: vec3f, slope: vec3f, much: f32) -> vec3f { return normalize(face - (slope - face * dot(slope, face)) * much); }
// What lies on a floor, one thing in each cell of CELL metres at most: where Q is from its middle, turned as it lies, and its number.
struct Laid { o: vec2f, turn: vec2f, id: u32 }
fn laid(q: vec2f, cell: f32, salt: i32) -> Laid {
  let c = floor(q / cell); let id = hash3(vec3i(i32(c.x), salt, i32(c.y))); let a = 6.2832 * part(id, 1u); let turn = vec2f(cos(a), sin(a));
  let o = q - (c + 0.32 + 0.36 * vec2f(part(id, 2u), part(id, 3u))) * cell; return Laid(vec2f(dot(o, turn), o.y * turn.x - o.x * turn.y), turn, id);
}
fn lying(v: vec2f, turn: vec2f) -> vec3f { return vec3f(v.x * turn.x - v.y * turn.y, 0.0, v.x * turn.y + v.y * turn.x); } // back into the world
