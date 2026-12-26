@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var picture: texture_2d<f32>;
@group(0) @binding(2) var smoothly: sampler;
@group(0) @binding(3) var glow: texture_2d<f32>;
@group(0) @binding(4) var<storage, read> exposure: array<f32>;
@group(0) @binding(5) var smaller: texture_storage_2d<rgba16float, write>;
@group(0) @binding(6) var<storage, read_write> meter: array<f32>;

// A glow: the picture halved again and again, then added back up.
@compute @workgroup_size(8, 8) fn halve(@builtin(global_invocation_id) id: vec3u) {
  let size = textureDimensions(smaller); if (any(id.xy >= size)) { return; }
  let uv = (vec2f(id.xy) + 0.5) / vec2f(size); let t = 0.5 / vec2f(size);
  let c = textureSampleLevel(picture, smoothly, uv + t * vec2f(-1, -1), 0.0) + textureSampleLevel(picture, smoothly, uv + t * vec2f(1, -1), 0.0) + textureSampleLevel(picture, smoothly, uv + t * vec2f(-1, 1), 0.0) + textureSampleLevel(picture, smoothly, uv + t, 0.0);
  textureStore(smaller, id.xy, min(c * 0.25, vec4f(200)));
}
@compute @workgroup_size(8, 8) fn widen(@builtin(global_invocation_id) id: vec3u) {
  let size = textureDimensions(smaller); if (any(id.xy >= size)) { return; }
  let uv = (vec2f(id.xy) + 0.5) / vec2f(size); let t = 1.0 / vec2f(textureDimensions(glow));
  var c = textureSampleLevel(glow, smoothly, uv, 0.0) * 4.0;
  for (var i = 0; i < 4; i++) { c += textureSampleLevel(glow, smoothly, uv + t * vec2f(f32(i & 1) * 2.0 - 1.0, f32(i >> 1) * 2.0 - 1.0), 0.0); }
  textureStore(smaller, id.xy, mix(textureSampleLevel(picture, smoothly, uv, 0.0), c / 8.0, 0.6));
}
@compute @workgroup_size(1) fn measure() {
  let size = textureDimensions(picture); var sum = 0.0; var all = 0.0;
  for (var y = 0u; y < size.y; y++) { for (var x = 0u; x < size.x; x++) {
    let off = (vec2f(vec2u(x, y)) + 0.5) / vec2f(size) - 0.5; let w = 1.0 - dot(off, off) * 1.4;
    sum += log2(dot(textureLoad(picture, vec2u(x, y), 0).rgb, vec3f(0.21, 0.72, 0.07)) + 0.01) * w; all += w;
  } }
  let want = clamp(KEY * (1.0 + 1.3 * pow(frame.state.y, 4.0)) / exp2(sum / all), 0.05, 12.0);
  meter[0] = select(mix(meter[0], want, 0.04), want, frame.sun.w < 30.0 || meter[0] <= 0.0);
}

@vertex fn screen(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { return vec4f(f32(i & 1u) * 4.0 - 1.0, f32(i >> 1u) * 4.0 - 1.0, 0, 1); }
// Hill's fit of the film curve ACES draws.
fn film(c: vec3f) -> vec3f {
  let v = mat3x3f(0.59719, 0.07600, 0.02840, 0.35458, 0.90834, 0.13383, 0.04823, 0.01566, 0.83777) * c;
  let t = (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081);
  return clamp(mat3x3f(1.60475, -0.10208, -0.00327, -0.53108, 1.10813, -0.07276, -0.07367, -0.00605, 1.07602) * t, vec3f(0), vec3f(1));
}
@fragment fn show(@builtin(position) at: vec4f) -> @location(0) vec4f {
  let p = vec2i(at.xy); let edge = vec2i(frame.size.zw) - 1;
  let c = textureLoad(picture, min(p, edge), 0).rgb;
  let ring = textureLoad(picture, clamp(p + vec2i(1, 0), vec2i(0), edge), 0).rgb + textureLoad(picture, clamp(p - vec2i(1, 0), vec2i(0), edge), 0).rgb + textureLoad(picture, clamp(p + vec2i(0, 1), vec2i(0), edge), 0).rgb + textureLoad(picture, clamp(p - vec2i(0, 1), vec2i(0), edge), 0).rgb;
  let crisp = clamp(c + (c - ring * 0.25) * 0.35, c * 0.6, c * 1.5);
  let uv = at.xy / frame.size.zw;
  let around = textureSampleLevel(glow, smoothly, uv, 0.0).rgb;
  // An eye opens to the dark part of what it sees and closes to the bright one.
  let here = dot(around, vec3f(0.21, 0.72, 0.07)) * exposure[0] * 1.8;
  var light = mix(crisp, around, BLOOM) * exposure[0] * 1.8 * clamp(pow(0.30 / max(here, 0.01), 0.32), 0.62, LIFT);
  light = max(mix(vec3f(dot(light, vec3f(0.21, 0.72, 0.07))), light, RICH), vec3f(0));
  light *= 1.0 - 0.35 * dot(uv - 0.5, uv - 0.5);
  let tone = pow(film(light), vec3f(1.0 / 2.2));
  return vec4f(tone + (dice(vec2u(at.xy), u32(frame.sun.w)) - 0.5) / 200.0, 1);
}
