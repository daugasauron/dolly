struct Cluster { origin: vec3f, cell: f32, low: vec3f, vertex: u32, high: vec3f, quad: u32, axis: u32, counts: u32, level: u32, chunk: u32 }
struct View { matrix: mat4x4f, kind: u32, finest: u32, most: u32, clusters: u32 }
@group(0) @binding(0) var<uniform> view: View;
@group(0) @binding(1) var<storage, read> clusters: array<Cluster>;
@group(0) @binding(2) var<storage, read> list: array<vec2u>;
@group(0) @binding(3) var<storage, read> vertices: array<vec2u>;

struct Out { @builtin(position) at: vec4f, @location(0) normal: vec3f, @location(1) look: vec2f }
fn placed(i: u32) -> vec3f {
  let c = clusters[list[i >> 8u].x];
  let p = vertices[c.vertex + (i & 255u)].x;
  return c.origin + (vec3f(f32(p & 2047u) / 2047.0, f32((p >> 11u) & 2047u) / 2047.0, f32(p >> 22u) / 1023.0) * 11.0 - 1.0) * c.cell;
}
@vertex fn solid(@builtin(vertex_index) i: u32) -> Out {
  let look = unpack4x8unorm(vertices[clusters[list[i >> 8u].x].vertex + (i & 255u)].y);
  let o = look.xy * 2.0 - 1.0;
  var n = vec3f(o.x, 1.0 - abs(o.x) - abs(o.y), o.y);
  if (n.y < 0.0) { let was = n; n.x = (1.0 - abs(was.z)) * select(-1.0, 1.0, was.x >= 0.0); n.z = (1.0 - abs(was.x)) * select(-1.0, 1.0, was.z >= 0.0); }
  return Out(view.matrix * vec4f(placed(i), 1), n, look.zw);
}
@fragment fn surface(in: Out) -> @location(0) vec4f {
  let v = normalize(in.normal);
  var n = v / (abs(v.x) + abs(v.y) + abs(v.z));
  var o = n.xz;
  if (n.y < 0.0) { o = (1.0 - abs(n.zx)) * select(vec2f(-1), vec2f(1), n.xz >= vec2f(0)); }
  return vec4f(o * 0.5 + 0.5, in.look.x, max(in.look.y, 0.02)); // none at all is a plant's
}
@vertex fn shade_only(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { return view.matrix * vec4f(placed(i), 1); }
