// Between the eye and what it sees: sunlight in the dust, and the dark where things stand close, both at half the picture's size.
@group(0) @binding(1) var<storage, read> dust: array<vec2f>;
@group(0) @binding(2) var<storage, read_write> beam: array<vec4f>;
@group(0) @binding(3) var seen: texture_2d<f32>;
@group(0) @binding(4) var shade: texture_2d<f32>;
fn half() -> vec2u { return (vec2u(world.view.xy) + 1u) / 2u; }
fn sight(c: vec2f) -> vec3f { return world.right.xyz * c.x * world.right.w + world.up.xyz * c.y * world.up.w - world.back.xyz; }
fn far_at(p: vec2i) -> f32 { return textureLoad(seen, clamp(p, vec2i(0), vec2i(world.view.xy) - 1), 0).w; }
fn got(p: vec2f) -> vec3f { return min(textureLoad(seen, clamp(vec2i(p), vec2i(0), vec2i(world.view.xy) - 1), 0).xyz, vec3f(40.0)); }
fn there(p: vec2i) -> vec3f { let q = clamp(p, vec2i(0), vec2i(world.view.xy) - 1); return normalize(sight((vec2f(q) + 0.5) / world.view.xy * vec2f(2, -2) + vec2f(-1, 1))) * far_at(q); }
fn thick(at: vec3f) -> f32 {
  let n = vec3i(world.size.xyz) / 2;
  let q = (at - world.grid.xyz) / (world.grid.w * 2.0) - 0.5;
  let c = clamp(vec3i(floor(q)), vec3i(0), n - 2);
  let f = clamp(q - vec3f(c), vec3f(0), vec3f(1));
  let i = (c.y * n.z + c.z) * n.x + c.x; let z = n.x; let y = n.x * n.z;
  return mix(mix(mix(dust[i].x, dust[i + 1].x, f.x), mix(dust[i + z].x, dust[i + z + 1].x, f.x), f.z),
             mix(mix(dust[i + y].x, dust[i + y + 1].x, f.x), mix(dust[i + y + z].x, dust[i + y + z + 1].x, f.x), f.z), f.y);
}
@compute @workgroup_size(8, 8) fn march(@builtin(global_invocation_id) id: vec3u) {
  let size = half();
  if (any(id.xy >= size)) { return; }
  let c = (vec2f(id.xy) + 0.5) / vec2f(size) * vec2f(2, -2) + vec2f(-1, 1);
  let way = normalize(sight(c));
  let here = vec2i(id.xy) * 2;
  let far = min(far_at(here), 11.0);
  let grainy = fract(52.9829189 * fract(dot(vec2f(id.xy), vec2f(0.06711056, 0.00583715))));
  let start = fract(grainy + world.view.w * 0.618);
  var light = vec3f(0); var through = 1.0;
  let steps = world.dust.z; let long_ = far / steps;
  let ahead = max(dot(way, world.sun.xyz), 0.0);
  let toward = 0.25 + 1.6 * pow(ahead, 4.0);
  for (var k = 0.0; k < steps; k += 1.0) {
    let at = world.eye.xyz + way * ((k + start) * long_);
    let below = select(0.0, 1.0, deep(at) > 0.0); let much = 0.012 + thick(at) * 1.6 * mix(1.0, 0.25, below) + world.fall.y * below;
    let s = (world.sun_clip * vec4f(at, 1.0)).xyz;
    var clear = 0.0;
    if (all(abs(s.xy) < vec2f(0.995))) { clear = select(0.0, 1.0, textureLoad(shade, vec2i(vec2f(0.5 + 0.5 * s.x, 0.5 - 0.5 * s.y) * world.sun.w), 0).x <= max(s.z, 0.0) + 0.001); }
    let kept = exp(-much * long_);
    light += through * (1.0 - kept) * (sunlight() * 0.55 * clear * select(1.0, 0.0, shut(at)) * toward + vec3f(0.30, 0.27, 0.26) * mix(1.0, 0.40, below)) * dimmed(at);
    through *= kept;
  }
  // How much stands about this place, by the picture's own distances.
  let p = there(here);
  let a = there(here + vec2i(2, 0)) - p; let b = p - there(here - vec2i(2, 0));
  let d = there(here + vec2i(0, 2)) - p; let e = p - there(here - vec2i(0, 2));
  let n = normalize(cross(select(d, e, dot(e, e) < dot(d, d)), select(a, b, dot(b, b) < dot(a, a))));
  var dark = 0.0;
  let reach = 0.16;
  let points = reach / max(length(p), 0.2) / world.up.w * world.view.y * 0.5;
  for (var k = 0u; k < 12u; k++) {
    let turn = 6.2832 * grainy + f32(k) * 2.39996;
    let q = there(here + vec2i(vec2f(cos(turn), sin(turn)) * points * sqrt((f32(k) + 0.5) / 12.0))) - p;
    let l = length(q);
    dark += max(dot(q, n) / max(l, 0.001) - 0.12, 0.0) * smoothstep(reach * 1.6, reach * 0.4, l);
  }
  var spill = vec3f(0); var spilt = 0.0;
  for (var k = 0u; k < 20u; k++) {
    let turn = 6.2832 * grainy + f32(k) * 2.39996; let r = (f32(k) + 0.5) / 20.0;
    let w = exp(-3.0 * r); spill += max(got(vec2f(here) + vec2f(cos(turn), sin(turn)) * r * r * world.view.y * 0.06) - 1.6, vec3f(0)) * w; spilt += w;
  }
  let i = id.y * size.x + id.x;
  beam[i] = vec4f(light, through);
  beam[size.x * size.y + i] = vec4f(clamp(1.0 - dark / 12.0 * 2.0, 0.0, 1.0), spill / spilt);
}
