@vertex fn water_seen(@builtin(vertex_index) v: u32) -> Flat {
  let c = corner(v) * 2.0 - 1.0;
  var o: Flat;
  o.p = vec3f(frame.eye.x + c.x * 9000.0, -7.0, frame.eye.z - c.y * 9000.0);
  o.i = 0u;
  o.on = c;
  o.place = frame.view * vec4f(o.p, 1.0);
  return o;
}

// How high the sea stands at a place: three sizes of wave.
fn waves(p: vec2f) -> f32 {
  let rough = 1.0; // Pull it, and a storm comes up.
  let time = frame.eye.w;
  return rough * (noise(p * 0.021 - time * 0.09) * 1.6 + noise(p * 0.06 + time * 0.22) + noise(p * 0.17 + time * 0.5) * 0.45);
}

@fragment fn water_lit(f: Flat) -> @location(0) vec4f {
  let away = f.p - frame.eye.xyz;
  let far = length(away);
  let d = away / far;
  let high = waves(f.p.xz);
  let slope = (high - vec2f(waves(f.p.xz + vec2f(1.5, 0.0)), waves(f.p.xz + vec2f(0.0, 1.5)))) * 0.26 / (1.0 + far * 0.0016);
  let n = normalize(vec3f(slope.x, 1.0, slope.y));
  var r = reflect(d, n);
  r.y = abs(r.y);
  // The city stands upside down in it, bent by the waves.
  let bent = vec2f(dot(slope, frame.right.xz) * 0.25, abs(dot(slope, frame.forward.xz)) * 0.55);
  let city = textureSampleLevel(mirror, smooth_, clamp(f.place.xy / frame.size.xy + bent, vec2f(0.001), vec2f(0.999)), 0.0);
  let glitter = frame.light.xyz * pow(max(dot(r, frame.sun.xyz), 0.0), 220.0) * 3.0 * frame.sun.w;
  let shine = 0.05 + 0.95 * pow(1.0 - max(dot(-d, n), 0.0), 5.0);
  let deep = mix(vec3f(0.020, 0.055, 0.070), vec3f(0.002, 0.006, 0.011), frame.light.w);
  let c = deep * (1.0 - shine) + mix(clouded(normalize(r)) + glitter, city.rgb, city.a) * max(shine, 0.22 * city.a) + glow_at(f.p.xz * 0.97).rgb * 0.03;
  return vec4f(mix(c, sky(vec3f(d.x, 0.0, d.z)), 1.0 - exp(-far * 0.0003)), 1.0);
}
