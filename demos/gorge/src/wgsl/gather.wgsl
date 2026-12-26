// The air's slices added up from the eye outwards.
@group(0) @binding(0) var slices: texture_3d<f32>;
@group(0) @binding(1) var sum_out: texture_storage_3d<rgba16float, write>;
@compute @workgroup_size(8, 8) fn gather(@builtin(global_invocation_id) id: vec3u) {
  let n = textureDimensions(slices);
  if (any(id.xy >= n.xy)) { return; }
  var light = vec3f(0); var clear = 1.0;
  for (var z = 0u; z < n.z; z++) {
    let here = textureLoad(slices, vec3u(id.xy, z), 0);
    let long = 90.0 * (pow(f32(z + 1u) / f32(n.z), 2.0) - pow(f32(z) / f32(n.z), 2.0));
    let part = exp(-here.a * long);
    light += clear * here.rgb * (1.0 - part) / max(here.a, 1e-5);
    clear *= part;
    textureStore(sum_out, vec3u(id.xy, z), vec4f(light, clear));
  }
}
