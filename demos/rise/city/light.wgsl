fn on_map(p: vec2f) -> vec2f {
  return clamp((p - frame.over.xy) / (frame.over.z * 2.4) + 0.5, vec2f(0.0), vec2f(1.0));
}

fn sunlit(p: vec3f, n: vec3f) -> f32 {
  let q = frame.sun_view * vec4f(p + n * 0.9, 1.0);
  let uv = q.xy * vec2f(0.5, -0.5) + 0.5;
  if (any(uv < vec2f(0.001)) || any(uv > vec2f(0.999))) {
    return 1.0;
  }
  var sum = 0.0;
  let step_ = 1.0 / 2048.0;
  for (var i = 0; i < 4; i++) {
    let o = vec2f(f32(i & 1) - 0.5, f32(i >> 1u) - 0.5) * step_ * 1.3;
    sum += textureSampleCompareLevel(shade, compares, uv + o, q.z - 0.0005);
  }
  return sum * 0.25;
}

fn glow_at(p: vec2f) -> vec4f {
  return textureSampleLevel(ground_light, smooth_, on_map(p), 0.0);
}

@vertex fn pool_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Pool {
  let h = houses[i];
  let c = corner(v) * 2.0 - 1.0;
  let night = frame.light.w;
  let state = h.how.y;
  let p = (h.at.xy + c * (h.at.zw + 12.0) - frame.over.xy) / (frame.over.z * 1.2);
  var ink = vec3f(1.0, 0.60, 0.28) * 0.055 * select(0.0, 1.0, state >= 3.0 && h.up.y > 0.5);
  if (h.how.x == 1.0) {
    ink = vec3f(0.25, 0.60, 0.80) * (0.030 * min(h.up.y * 0.05, 1.0) + 0.50 * h.how.z);
  }
  if (h.how.x == 2.0 && state == 3.0) {
    ink = vec3f(1.0, 0.70, 0.25) * 0.5;
  }
  if (state == 2.0) {
    ink = vec3f(1.0, 0.66, 0.28) * 0.75;
  }
  if (state == 4.0) {
    ink = vec3f(1.0, 0.16, 0.03) * 2.6;
  }
  var o: Pool;
  o.place = vec4f(p.x, -p.y, 0.0, 1.0);
  o.on = c;
  o.ink = vec4f(ink * (0.06 + 0.94 * night) * h.how.w, 0.30 * clamp(h.up.y / 30.0, 0.0, 1.0));
  return o;
}

@fragment fn pool_lit(p: Pool) -> @location(0) vec4f {
  let e = 1.0 - smoothstep(0.35, 1.0, max(abs(p.on.x), abs(p.on.y)));
  return p.ink * e;
}

// The build is done: light runs from the plaza outwards, once.
fn done_wave(p: vec2f) -> f32 {
  let t = frame.over.w;
  if (t > 9.0) {
    return 0.0;
  }
  let ring = length(p) - t * frame.size.z * 0.16;
  let wide = frame.size.z * 0.035;
  return exp(-ring * ring / (wide * wide)) + 0.22 * step(ring, 0.0) * exp(ring / (frame.size.z * 0.12));
}
