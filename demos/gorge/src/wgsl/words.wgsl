// Words over the picture: letters from a table of distances to their edges, strokes with round ends, and flat grounds. What is dark behind all of them
// comes first, or one letter's ground would lie on another's ink.
struct Told { size: vec2f, much: f32, wide: f32, count: u32 }
struct Mark { ends: vec4f, letter: f32, strong: f32, white: f32, high: f32 } // LETTER: which one, its foot at ENDS.xy and its em HIGH; -1 a stroke, -2 a ground
@group(0) @binding(0) var<uniform> told: Told;
@group(0) @binding(1) var<storage, read> marks: array<Mark>;
@group(0) @binding(2) var letters: texture_2d<f32>;
@group(0) @binding(3) var smoothly: sampler;
struct Ink { @builtin(position) at: vec4f, @location(0) here: vec2f, @location(1) @interpolate(flat) n: u32, @location(2) @interpolate(flat) ground: u32 }
@vertex fn stroke(@builtin(vertex_index) i: u32, @builtin(instance_index) n: u32) -> Ink {
  let m = marks[n % told.count]; let k = vec2f(f32(i == 1u || i == 2u || i == 4u), f32(i == 2u || i == 4u || i == 5u));
  var low = min(m.ends.xy, m.ends.zw) - (told.wide * 5.0 + 4.0); var high = max(m.ends.xy, m.ends.zw) + told.wide * 5.0 + 4.0;
  if (m.letter >= 0.0) { low = m.ends.xy - vec2f(8, 50) * m.high / 48.0; high = low + vec2f(40, 68) * m.high / 48.0; }
  let p = mix(low, high, k);
  return Ink(vec4f(p / told.size * vec2f(2, -2) + vec2f(-1, 1), 0, 1), p, n % told.count, u32(n < told.count));
}
@fragment fn ink(in: Ink) -> @location(0) vec4f {
  let m = marks[in.n]; let much = told.much * m.strong; var line = 0.0; var dark = 0.0;
  if (m.letter == -2.0) {
    let out = max(max(m.ends.xy - in.here, in.here - m.ends.zw), vec2f(0)); dark = select(0.0, 1.0, out.x + out.y <= 0.0);
  } else if (m.letter == -1.0) {
    let l = m.ends.zw - m.ends.xy; let q = in.here - m.ends.xy;
    let d = length(q - l * clamp(dot(q, l) / max(dot(l, l), 1e-4), 0.0, 1.0)) - told.wide;
    line = clamp(0.5 - d, 0.0, 1.0); dark = 0.72 * pow(1.0 - smoothstep(-told.wide, told.wide * 4.0 + 4.0, d), 1.5);
  } else {
    let texel = m.high / 48.0; let cell = vec2f(m.letter % 16.0, floor(m.letter / 16.0)) * vec2f(40, 68);
    let t = clamp((in.here - m.ends.xy) / texel + vec2f(8, 50), vec2f(0.5), vec2f(39.5, 67.5));
    let d = (textureSampleLevel(letters, smoothly, (cell + t) / vec2f(640, 408), 0.0).r * 255.0 - 128.0) / 16.0; // texels inside
    line = clamp(0.5 + (d + 0.25) * texel, 0.0, 1.0); dark = 0.8 * smoothstep(-6.5, 0.5, d);
  }
  return select(vec4f(mix(vec3f(1.0, 0.80, 0.24), vec3f(0.94, 0.92, 0.86), m.white), 1.0) * line, vec4f(0, 0, 0, dark), in.ground == 1u) * much;
}
