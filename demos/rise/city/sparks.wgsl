@vertex fn line_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Glow {
  let l = lines[i];
  let piece = v / 6u;
  let c = corner(v % 6u);
  let t0 = f32(piece) / 16.0;
  let t1 = f32(piece + 1u) / 16.0;
  let p0 = mix(l.a.xyz, l.b.xyz, t0) + vec3f(0.0, 4.0 * t0 * (1.0 - t0) * l.b.w, 0.0);
  let p1 = mix(l.a.xyz, l.b.xyz, t1) + vec3f(0.0, 4.0 * t1 * (1.0 - t1) * l.b.w, 0.0);
  let s0 = frame.view * vec4f(p0, 1.0);
  let s1 = frame.view * vec4f(p1, 1.0);
  var o: Glow;
  if (s0.w < 1.0 || s1.w < 1.0) {
    o.place = vec4f(0.0, 0.0, -1.0, 1.0);
    return o;
  }
  let shape = vec2f(frame.size.x / frame.size.y, 1.0);
  let way = normalize((s1.xy / s1.w - s0.xy / s0.w) * shape + vec2f(1e-6, 0.0));
  let across = vec2f(-way.y, way.x) / shape;
  let s = select(s0, s1, c.x > 0.5);
  let true_wide = l.a.w * frame.forward.w / s.w;
  let wide = max(true_wide, 1.5 / frame.size.y);
  o.place = vec4f(s.xy + across * (c.y * 2.0 - 1.0) * wide * 2.0 * s.w, s.zw);
  let t = select(t0, t1, c.x > 0.5);
  var much = min(1.0, true_wide / wide + 0.25);
  if (l.ink.w >= 0.0) {
    much *= exp(-abs(t - l.ink.w) * select(5.0, 26.0, t > l.ink.w)) + 0.05;
  }
  much *= smoothstep(l.a.w * 30.0, l.a.w * 130.0, s.w); // One that passes by the eye would fill the picture.
  o.on = vec2f(t, c.y * 2.0 - 1.0);
  o.ink = vec4f(l.ink.rgb * much, 0.0);
  o.more = vec2f(0.0);
  return o;
}

@fragment fn line_lit(g: Glow) -> @location(0) vec4f {
  return vec4f(g.ink.rgb * exp(-g.on.y * g.on.y * 5.0), 0.0);
}

@vertex fn spark_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Glow {
  let s = sparks[i];
  let c = corner(v) * 2.0 - 1.0;
  let tongue = select(0.0, 1.0, s.at.w > 1.5 && s.ink.w == 0.0);
  var o: Glow;
  o.place = frame.view * vec4f(s.at.xyz + (frame.right.xyz * c.x + frame.up.xyz * (c.y * (1.0 + tongue) + tongue * 0.7)) * s.at.w, 1.0);
  o.on = c;
  o.ink = s.ink;
  o.more = vec2f(f32(i), tongue);
  return o;
}

@fragment fn spark_lit(g: Glow) -> @location(0) vec4f {
  let far = dot(g.on, g.on);
  if (far > 1.0) {
    discard;
  }
  let soft = (1.0 - far) * (1.0 - far);
  if (g.ink.w > 0.0) {
    // Smoke: it hides what is behind.
    let much = soft * g.ink.w * (0.4 + 0.9 * noise(g.on * 2.0 + g.more.x));
    return vec4f(g.ink.rgb * much, much);
  }
  if (g.more.y > 0.5) {
    // A tongue of fire: thin above, torn by the air that rises.
    let up = g.on.y * 0.5 + 0.5;
    let time = frame.eye.w;
    let seed = g.more.x * 1.37;
    let torn = noise(vec2f(g.on.x * 2.2 + seed, g.on.y * 1.8 - time * 3.1 + seed)) * 0.65 + noise(vec2f(g.on.x * 5.1 - seed, g.on.y * 3.6 - time * 5.3)) * 0.35;
    let across = g.on.x / (1.05 - 0.85 * up);
    let body = clamp((1.0 - across * across) * (1.0 - pow(abs(up - 0.3) * 1.35, 2.0)) - torn * (0.35 + 1.1 * up), 0.0, 1.0);
    return vec4f(g.ink.rgb * vec3f(1.0, 0.45 + 1.1 * body, 0.2 + 2.2 * body * body) * body * 1.5, 0.0);
  }
  return vec4f(g.ink.rgb * soft * (0.6 + 0.4 * exp(-far * 12.0)), 0.0);
}
