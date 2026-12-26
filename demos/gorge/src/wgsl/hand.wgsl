// The picture and how far each pixel's rock is, for another program that shows it: colours, then metres along the pixel's ray.
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var picture: texture_2d<f32>;
@group(0) @binding(2) var depth: texture_depth_2d;
@group(0) @binding(3) var<storage, read_write> handed: array<u32>;
@compute @workgroup_size(8, 8) fn hand(@builtin(global_invocation_id) id: vec3u) {
  let size = vec2u(frame.size.zw);
  if (any(id.xy >= size)) { return; }
  let at = id.x + id.y * size.x;
  handed[at] = pack4x8unorm(vec4f(textureLoad(picture, id.xy, 0).rgb, 1.0));
  let uv = (vec2f(id.xy) + 0.5) / frame.size.zw;
  let z = textureLoad(depth, vec2u(uv * frame.size.xy), 0);
  let p = frame.back * vec4f(uv * vec2f(2, -2) + vec2f(-1, 1), max(z, 1e-7), 1);
  handed[at + size.x * size.y] = bitcast<u32>(select(1e9, length(p.xyz / p.w - frame.eye.xyz), z > 0.0));
}
