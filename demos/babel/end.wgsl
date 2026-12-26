@group(0) @binding(1) var<storage, read> beam: array<vec4f>;
@group(0) @binding(2) var seen: texture_2d<f32>;
struct Whole { @builtin(position) at: vec4f, @location(0) @interpolate(flat) gain: f32 }
@vertex fn whole(@builtin(vertex_index) v: u32) -> Whole {
  // The eye opens where it is dark: half of what is missing.
  var sum = 0.0;
  for (var i = 0u; i < 256u; i++) {
    let p = vec2i((vec2f(f32(i % 16u), f32(i / 16u)) + 0.5) / 16.0 * world.view.xy);
    sum += log2(clamp(dot(textureLoad(seen, p, 0).xyz, vec3f(0.25, 0.6, 0.15)), 0.004, 4.0));
  }
  return Whole(vec4f(f32(v & 1u) * 4.0 - 1.0, f32(v >> 1u) * 4.0 - 1.0, 0.0, 1.0), clamp(pow(0.30 / exp2(sum / 256.0), 0.42), 0.85, 2.6));
}
@fragment fn show(whole_: Whole) -> @location(0) vec4f {
  let at = whole_.at;
  let size = vec2i((vec2u(world.view.xy) + 1u) / 2u);
  let here = textureLoad(seen, vec2i(at.xy), 0);
  let q = at.xy * 0.5 - 0.5; let c = vec2i(floor(q));
  var sum = vec4f(0); var dark = 0.0; var weight = 0.0; var spill = vec3f(0); var spilt = 0.0;
  for (var y = -1; y < 3; y++) { for (var x = -1; x < 3; x++) {
    let n = clamp(c + vec2i(x, y), vec2i(0), size - 1);
    let far = textureLoad(seen, min(n * 2, vec2i(world.view.xy) - 1), 0).w;
    let d = q - vec2f(n);
    let g = exp(-dot(d, d) * 0.5); let w = g / (0.02 + abs(far - here.w) / here.w);
    sum += beam[n.y * size.x + n.x] * w; let near = beam[size.x * size.y + n.y * size.x + n.x]; dark += near.x * w;
    weight += w; spill += near.yzw * g; spilt += g;
  } }
  let air = sum / weight;
  var light = here.xyz * (dark / weight) * air.w + air.xyz;
  light += spill / spilt * 0.14; // What is very bright spills a little.
  light *= world.dust.w * whole_.gain;
  let e = at.xy / world.view.xy - 0.5;
  light *= 1.0 - 0.55 * dot(e, e);
  light = clamp(light * (2.51 * light + 0.03) / (light * (2.43 * light + 0.59) + 0.14), vec3f(0), vec3f(1));
  return vec4f(pow(light, vec3f(1.0 / 2.2)) + (hash(u32(at.y) * 8192u + u32(at.x) + u32(world.view.w) * 977u) - 0.5) * 0.012, 1.0);
}
struct Mark { place: vec4f, colour: vec4f }
@group(0) @binding(3) var<storage, read> marks: array<Mark>;
@group(0) @binding(4) var<storage, read> ink: array<u32>;
struct Inked { @builtin(position) at: vec4f, @location(0) @interpolate(flat) colour: vec4f, @location(1) @interpolate(flat) place: vec4f }
@vertex fn mark(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Inked {
  const ends = array<vec2f, 6>(vec2f(0, 0), vec2f(0, 1), vec2f(1, 1), vec2f(0, 0), vec2f(1, 1), vec2f(1, 0));
  let p = (marks[i].place.xy + marks[i].place.zw * ends[v]) / world.view.xy;
  return Inked(vec4f(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0), marks[i].colour, marks[i].place);
}
@fragment fn inked(m: Inked) -> @location(0) vec4f {
  if (m.colour.w == 0.0) { return vec4f(m.colour.xyz, 1.0); }
  let p = vec2u(m.at.xy - m.place.xy);
  let byte = u32(m.colour.w) - 1u + p.y * u32(m.place.z) + p.x;
  let covered = f32((ink[byte / 4u] >> (8u * (byte % 4u))) & 255u) / 255.0;
  return vec4f(mix(vec3f(0.055, 0.05, 0.045), m.colour.xyz, covered), 1.0);
}
