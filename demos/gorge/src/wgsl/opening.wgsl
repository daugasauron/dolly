// What one sees while the card's driver compiles the rest: walls one behind another in the light of the world's DAWN.
@vertex fn whole(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { return vec4f(f32(i & 1u) * 4.0 - 1.0, f32(i >> 1u) * 4.0 - 1.0, 0, 1); }
@fragment fn opening(@builtin(position) at: vec4f) -> @location(0) vec4f {
  let q = (at.xy - SHOWN * 0.5) / min(SHOWN.x, SHOWN.y);
  var c = DAWN * (1.5 - 0.9 * smoothstep(-0.5, 0.25, q.y) + 1.6 * exp(-9.0 * dot(q + vec2f(0.0, 0.12), q + vec2f(0.0, 0.12))));
  for (var i = 0; i < 7; i++) {
    let near = f32(i) / 6.0; let y = q.y * (2.2 - near) * 2.4; let s = f32(i) * 7.3;
    let half = 0.10 + 0.62 * near * near + 0.10 * noise(vec3f(s, y * 1.1, 0.5)) + 0.03 * noise(vec3f(s, y * 4.0, 3.5)) + 0.010 * noise(vec3f(s, y * 13.0, 5.5)) + 0.22 * max(-q.y, 0.0) * near;
    let foot = 0.13 + 0.30 * near * near + 0.02 * noise(vec3f(q.x * 5.0, s, 0.5)); let away = abs(q.x - 0.12 * sin(s) * (1.0 - near));
    let r = 0.12 + 0.2 * near; let edge = length(max(vec2f(away - half, q.y - foot) + r, vec2f(0))) - r;
    c = mix(c, DAWN * mix(0.55, 0.012, pow(near, 0.6)) * (1.0 + 0.8 * exp(-edge * 14.0)), smoothstep(-0.001, 0.001, edge));
  }
  let light = c * 1.6;
  return vec4f(pow(light / (1.0 + light), vec3f(1.0 / 2.2)), 1);
}
