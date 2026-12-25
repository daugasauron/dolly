fn hash(n: f32) -> f32 {
  return fract(sin(n * 127.1 + 11.7) * 43758.547);
}

fn hash2(p: vec2f) -> f32 {
  let q = fract(p * vec2f(0.1031, 0.1130));
  let r = q + dot(q, q.yx + 33.33);
  return fract((r.x + r.y) * r.x * 17.0);
}

fn noise(p: vec2f) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash2(i), hash2(i + vec2f(1, 0)), u.x), mix(hash2(i + vec2f(0, 1)), hash2(i + vec2f(1, 1)), u.x), u.y);
}

fn corner(i: u32) -> vec2f {
  return vec2f(f32(((0x34u >> i) & 1u)), f32(((0x1Au >> i) & 1u)));
}

@vertex fn whole(@builtin(vertex_index) v: u32) -> Whole {
  let c = corner(v);
  var o: Whole;
  o.place = vec4f(c * 2.0 - 1.0, 0.0, 1.0);
  o.uv = vec2f(c.x, 1.0 - c.y);
  return o;
}
