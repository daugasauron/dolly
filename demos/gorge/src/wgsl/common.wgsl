struct Frame {
  view: mat4x4f,     // world to clip, shaken by a part of a pixel
  back: mat4x4f,     // and back
  previous: mat4x4f, // the last frame's, not shaken
  eye: vec4f,        // and the time
  sun: vec4f,        // towards it, and the frame's number
  size: vec4f,       // drawn, then shown
  jitter: vec4f,     // of this frame in pixels; the angle a triangle's side may have; the exposure's trim
  low: vec4f,        // the world's corner; a probe's cell
  probes: vec4f,     // how many each way; how much of the old light a probe keeps
  volume: vec4f,     // the field's cells each way; a cell
  shadow: array<mat4x4f, 3>,
  reach: vec4f,      // each cascade's half width; the shadow map's side
  gate: vec4f,       // nothing nearer than this plane is drawn for the eye
  state: vec4f,      // how far the world has gone over, some seconds long, to what it is with all lanterns lit; last, how new the rock is
  k: array<vec4f, 1024>, // the numbers of the world's source its field is made with (laws.rs)
}
const PI = 3.14159265;
fn scatter(p: vec2u) -> u32 {
  var v = p * vec2u(1664525u, 1013904223u) + vec2u(1013904223u);
  v.x += v.y * 1664525u; v.y += v.x * 1664525u; v ^= v >> vec2u(16u);
  v.x += v.y * 1664525u; v.y += v.x * 1664525u; v ^= v >> vec2u(16u);
  return v.x;
}
fn dice(p: vec2u, salt: u32) -> f32 { return f32(scatter(vec2u(p.x + p.y * 8192u, salt)) >> 8u) / 16777216.0; }
// Light from every side falling on a face: V is twice where it comes from and its sum. Straight lines would go below nothing
// where it all comes from one side, so the curve is bent (after Geomerics).
fn falls(v: vec4f, n: vec3f) -> f32 {
  let all = max(v.w, 1e-4); let toward = length(v.xyz) * 0.5; let much = min(toward / all, 0.98);
  let q = clamp(0.5 + 0.5 * dot(v.xyz, n) / max(toward * 2.0, 1e-5), 0.0, 1.0); let p = 1.0 + 2.0 * much; let a = (1.0 - much) / (1.0 + much);
  return all * (a + (1.0 - a) * (p + 1.0) * pow(q, p));
}
