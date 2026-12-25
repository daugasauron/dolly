fn sky(d: vec3f) -> vec3f {
  let night = frame.light.w;
  let up = max(d.y, 0.0);
  let toward = max(dot(normalize(vec3f(d.x, 0.04, d.z)), normalize(vec3f(frame.sun.x, 0.0, frame.sun.z))), 0.0);
  let dark = mix(vec3f(0.010, 0.017, 0.036), vec3f(0.0015, 0.003, 0.010), smoothstep(0.0, 0.5, up)) + vec3f(0.034, 0.017, 0.010) * exp(-up * 14.0) * (0.35 + 0.65 * toward);
  let bright = mix(vec3f(0.20, 0.33, 0.52), vec3f(0.035, 0.11, 0.34), smoothstep(-0.02, 0.40, up)) + vec3f(0.95, 0.46, 0.16) * exp(-up * 8.0) * (0.10 + 0.9 * pow(toward, 4.0));
  let dusk = night * (1.0 - night) * 4.0;
  return mix(bright, dark, smoothstep(0.0, 0.75, night)) + (vec3f(0.62, 0.21, 0.10) * exp(-up * 7.0) * (0.16 + 0.9 * pow(toward, 2.0)) + vec3f(0.10, 0.045, 0.12) * exp(-up * 2.2)) * dusk;
}

// The sky with its clouds, lit from the sun's side.
fn clouded(d: vec3f) -> vec3f {
  let cover = 0.5;
  let clear = sky(d);
  let day = 1.0 - smoothstep(0.35, 0.9, frame.light.w);
  if (d.y < 0.015 || day <= 0.0) {
    return clear;
  }
  let p = d.xz / (d.y + 0.16) * 1.15 + vec2f(frame.eye.w * 0.004, 3.7);
  let to_sun = normalize(frame.sun.xz) * 0.22;
  let shape = noise(p * vec2f(0.9, 1.5)) * 0.50 + noise(p * vec2f(2.3, 3.4) + 5.0) * 0.27 + noise(p * 6.1 + 11.0) * 0.15 + noise(p * 13.7) * 0.08;
  let shape2 = noise((p + to_sun) * vec2f(0.9, 1.5)) * 0.50 + noise((p + to_sun) * vec2f(2.3, 3.4) + 5.0) * 0.27 + 0.115;
  let there = smoothstep(1.0 - cover, 1.24 - cover, shape) * smoothstep(0.015, 0.14, d.y) * day;
  let lit = clamp(0.55 + (shape - shape2) * 3.2, 0.0, 1.0);
  let toward = pow(max(dot(d, frame.sun.xyz), 0.0), 6.0);
  let ink = mix(vec3f(0.22, 0.27, 0.40), frame.light.xyz * vec3f(1.05, 1.0, 1.05), lit) + frame.light.xyz * toward * 0.7;
  return mix(clear, ink, there * 0.88);
}

fn disc(d: vec3f) -> vec3f {
  let near = dot(d, frame.sun.xyz);
  let night = frame.light.w;
  var c = frame.light.xyz * (smoothstep(0.99975, 0.99990, near) * mix(14.0, 3.0, night) + pow(max(near, 0.0), 700.0) * 0.5);
  if (night > 0.3 && d.y > 0.02) {
    let p = d.xz / (d.y + 0.35) * 190.0;
    let cell = floor(p);
    let h = hash2(cell);
    c += vec3f(0.8, 0.9, 1.0) * step(0.985, h) * exp(-dot(fract(p) - 0.5, fract(p) - 0.5) * 26.0) * (night - 0.3) * 1.1 * fract(h * 913.0);
  }
  return c;
}

// The air between: thick at the water, lit by the sky at its rim and by the city from below.
fn air(c: vec3f, p: vec3f) -> vec3f {
  let away = p - frame.eye.xyz;
  let far = length(away);
  let d = away / max(far, 0.001);
  let low = exp(-max(p.y, 0.0) * 0.012);
  let much = 1.0 - exp(-far * mix(0.00005, 0.00012, frame.light.w) * (0.25 + low));
  let g = textureSampleLevel(ground_light, smooth_, on_map(p.xz), 0.0).rgb;
  return mix(c, sky(vec3f(d.x, max(d.y, 0.0), d.z)), much) + g * low * (1.0 - exp(-far * 0.0009)) * 0.22 * frame.light.w;
}

@vertex fn sky_seen(@builtin(vertex_index) v: u32) -> Flat {
  let c = corner(v) * 2.0 - 1.0;
  var o: Flat;
  o.place = vec4f(c, 0.0, 1.0);
  o.on = c;
  o.i = 0u;
  o.p = frame.forward.xyz * frame.forward.w + frame.right.xyz * (c.x - frame.right.w) * frame.size.x / frame.size.y + frame.up.xyz * (c.y - frame.up.w);
  return o;
}

@fragment fn sky_lit(f: Flat) -> @location(0) vec4f {
  let d = normalize(f.p);
  return vec4f(clouded(d) + disc(d), 1.0);
}
