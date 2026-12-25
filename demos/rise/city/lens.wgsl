fn tent(t: texture_2d<f32>, uv: vec2f, by: f32) -> vec4f {
  let p = by / vec2f(textureDimensions(t));
  var c = textureSampleLevel(t, soft_, uv, 0.0) * 4.0;
  c += (textureSampleLevel(t, soft_, uv + vec2f(p.x, 0), 0.0) + textureSampleLevel(t, soft_, uv - vec2f(p.x, 0), 0.0) + textureSampleLevel(t, soft_, uv + vec2f(0, p.y), 0.0) + textureSampleLevel(t, soft_, uv - vec2f(0, p.y), 0.0)) * 2.0;
  c += textureSampleLevel(t, soft_, uv + p, 0.0) + textureSampleLevel(t, soft_, uv - p, 0.0) + textureSampleLevel(t, soft_, uv + vec2f(p.x, -p.y), 0.0) + textureSampleLevel(t, soft_, uv + vec2f(-p.x, p.y), 0.0);
  return c / 16.0;
}

@fragment fn halve(w: Whole) -> @location(0) vec4f {
  return min(tent(from_, w.uv, 1.0), vec4f(30.0));
}

@fragment fn spread(w: Whole) -> @location(0) vec4f {
  return tent(from_, w.uv, 1.3);
}

// As a film takes it: darker at the corners, soft where it is bright.
fn developed(c: vec3f, uv: vec2f) -> vec3f {
  let exposure = 1.35;
  let corners_ = 0.55;
  let seen = max(c, vec3f(0.0)) * exposure * (1.0 - corners_ * dot(uv - 0.5, uv - 0.5));
  return clamp(seen * (2.51 * seen + 0.03) / (seen * (2.43 * seen + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
}

@compute @workgroup_size(8, 8) fn finish(@builtin(global_invocation_id) id: vec3u) {
  let size = vec2u(after.xy);
  if (id.x >= size.x || id.y >= size.y) {
    return;
  }
  let uv = (vec2f(id.xy) + 0.5) / after.xy;
  let bloom = tent(second, uv, 1.0).rgb;
  var c = textureSampleLevel(from_, soft_, uv, 0.0).rgb * 0.93 + bloom * 0.075;
  c = developed(c, uv);
  let grain = fract(sin(dot(vec2f(id.xy) + after.z, vec2f(12.9898, 78.233))) * 43758.547) - 0.5;
  pixels[id.y * size.x + id.x] = pack4x8unorm(vec4f(pow(c, vec3f(0.4545)) + grain / 255.0, 1.0));
}
