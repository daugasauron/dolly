// Two worlds' pictures, each with how far its pixels are: the next world's where this one's gate is nearer than anything before it.
struct Told { at: vec4f, eye: vec4f, right: vec4f, up: vec4f, ahead: vec4f, size: vec4f, light: vec4f } // light: the colour behind it where no world is made yet, and 1
@group(0) @binding(0) var<uniform> told: Told;
@group(0) @binding(1) var<storage, read> here: array<u32>;
@group(0) @binding(2) var<storage, read> there: array<u32>;
@vertex fn whole(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { return vec4f(f32(i & 1u) * 4.0 - 1.0, f32(i >> 1u) * 4.0 - 1.0, 0, 1); }
fn place(pixel: vec2f) -> u32 { let size = told.size.xy; let p = vec2u(clamp(pixel, vec2f(0), size - 1.0)); return p.x + p.y * u32(size.x); }
// Where on the gate one looks: metres from its middle, and how far away that is, less than nothing where one doesn't.
fn seen(pixel: vec2f) -> vec3f {
  let q = (pixel / told.size.xy * 2.0 - 1.0) * vec2f(told.right.w, -told.up.w);
  let way = told.ahead.xyz + told.right.xyz * q.x + told.up.xyz * q.y;
  let across = vec3f(cos(told.at.w), 0.0, -sin(told.at.w)); let face = vec3f(sin(told.at.w), 0.0, cos(told.at.w));
  let slope = dot(way, face); let t = dot(told.at.xyz - told.eye.xyz, face) / slope;
  if (slope <= 0.0 || t < 0.0) { return vec3f(0, 0, -1); }
  let p = told.eye.xyz + way * t - told.at.xyz;
  return vec3f(dot(p, across), p.y, t * length(way));
}
fn open(pixel: vec2f) -> f32 {
  let p = seen(pixel);
  if (p.z < 0.0 || abs(p.x) > told.size.z || abs(p.y) > told.size.w) { return 0.0; }
  return select(1.0, 0.0, p.z > bitcast<f32>(here[place(pixel) + u32(told.size.x) * u32(told.size.y)]));
}
// Light with slow rays in it, brighter toward the middle, without an edge.
fn light(pixel: vec2f, was: vec3f) -> vec3f {
  let p = seen(pixel); let q = p.xy / told.size.zw; let time = told.eye.w;
  let ray = 0.5 + 0.25 * sin(p.x * 2.3 + p.y * 0.9 + time * 0.5) + 0.25 * sin(p.x * 5.1 + p.y * 1.7 - time * 0.8);
  let hue = told.light.rgb / max(max(told.light.r, told.light.g), told.light.b);
  let c = mix(hue, vec3f(1), 0.35 * exp(-3.0 * dot(q, q))) * (0.45 + 0.35 * exp(-2.0 * dot(q, q)) + 0.14 * ray);
  return mix(was, sqrt(c), (1.0 - smoothstep(0.65, 1.0, max(abs(q.x), abs(q.y)))) * (1.0 - smoothstep(9.0, 26.0, p.z)));
}
@fragment fn through(@builtin(position) pixel: vec4f) -> @location(0) vec4f {
  // What hides the gate has the drawn picture's coarser pixels for an edge: it is softened over two of the shown ones.
  let p = pixel.xy; var much = open(p) * 0.25;
  for (var i = 0; i < 4; i++) { let a = f32(i) * PI * 0.5 + 0.5; let o = vec2f(cos(a), sin(a)); much += open(p + o * 0.9) * 0.10 + open(p - o * 1.7) * 0.0875; }
  let i = place(p); if (told.light.w > 0.0) { let was = unpack4x8unorm(here[i]); return vec4f(mix(was.rgb, light(p, was.rgb), much), 1); }
  return mix(unpack4x8unorm(here[i]), unpack4x8unorm(there[i]), much);
}
const PI = 3.14159265;
