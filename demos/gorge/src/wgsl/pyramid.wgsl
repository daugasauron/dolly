@group(0) @binding(0) var depth: texture_depth_2d;
@group(0) @binding(1) var finer: texture_2d<f32>;
@group(0) @binding(2) var coarser: texture_storage_2d<r32float, write>;
@compute @workgroup_size(8, 8) fn first(@builtin(global_invocation_id) id: vec3u) {
  let size = textureDimensions(coarser); let from_size = textureDimensions(depth);
  if (any(id.xy >= size)) { return; }
  let a = id.xy * from_size / size; let b = min(((id.xy + 1u) * from_size + size - 1u) / size, from_size);
  var far = 1.0;
  for (var y = a.y; y < b.y; y++) { for (var x = a.x; x < b.x; x++) { far = min(far, textureLoad(depth, vec2u(x, y), 0)); } }
  textureStore(coarser, id.xy, vec4f(far));
}
@compute @workgroup_size(8, 8) fn next(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(coarser))) { return; }
  let p = id.xy * 2u; let edge = textureDimensions(finer) - 1u;
  textureStore(coarser, id.xy, vec4f(min(min(textureLoad(finer, min(p, edge), 0).r, textureLoad(finer, min(p + vec2u(1, 0), edge), 0).r),
    min(textureLoad(finer, min(p + vec2u(0, 1), edge), 0).r, textureLoad(finer, min(p + vec2u(1, 1), edge), 0).r))));
}
