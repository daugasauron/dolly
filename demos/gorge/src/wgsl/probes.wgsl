@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var hollow: texture_3d<f32>;
@group(0) @binding(2) var smoothly: sampler;
@group(0) @binding(3) var<storage, read> open: array<u32>; // the probes in the air; the first word is how many
@group(0) @binding(4) var<storage, read_write> light: array<vec2u>; // six words a probe: four numbers for red, green, blue
@group(0) @binding(5) var red: texture_3d<f32>;
@group(0) @binding(6) var green: texture_3d<f32>;
@group(0) @binding(7) var blue: texture_3d<f32>;
@group(0) @binding(8) var sunlit: texture_3d<f32>;
@group(0) @binding(9) var red_out: texture_storage_3d<rgba16float, write>;
@group(0) @binding(10) var green_out: texture_storage_3d<rgba16float, write>;
@group(0) @binding(11) var blue_out: texture_storage_3d<rgba16float, write>;
@group(0) @binding(12) var sunlit_out: texture_storage_3d<rgba16float, write>;

fn distance_at(p: vec3f) -> f32 { return textureSampleLevel(hollow, smoothly, (p - frame.low.xyz) / (frame.volume.xyz * frame.volume.w), 0.0).r * frame.volume.w * 4.0; }
fn slope_at(q: vec3f) -> vec3f {
  let e = frame.volume.w * 0.75;
  return normalize(vec3f(distance_at(q + vec3f(e, 0, 0)) - distance_at(q - vec3f(e, 0, 0)), distance_at(q + vec3f(0, e, 0)) - distance_at(q - vec3f(0, e, 0)), distance_at(q + vec3f(0, 0, e)) - distance_at(q - vec3f(0, 0, e))) + 1e-5);
}
fn turned(i: u32, all: u32, spin: vec2f) -> vec3f {
  let y = 1.0 - 2.0 * (f32(i) + spin.x) / f32(all); let r = sqrt(max(1.0 - y * y, 0.0)); let a = f32(i) * 2.399963 + spin.y * 2.0 * PI;
  return vec3f(r * cos(a), y, r * sin(a));
}
fn above(p: vec3f) -> bool { return p.y > frame.low.y + frame.volume.y * frame.volume.w; }
fn beside(p: vec3f) -> bool { return any(p.xz < frame.low.xz) || any(p.xz > frame.low.xz + frame.volume.xz * frame.volume.w); } // where the world ends is rock

// How much of the sun each probe's cell sees: rays at it over the cell.
@compute @workgroup_size(4, 4, 4) fn sunlight(@builtin(global_invocation_id) id: vec3u) {
  let n = vec3u(frame.probes.xyz);
  // A sixteenth a frame; a quarter in the first ones where the light is slow to come, as in render.rs.
  let each = select(16u, 4u, frame.sun.w < 4.0 && frame.jitter.w < 8192.0); let slice = id.z * each + u32(frame.sun.w) % each;
  if (any(id.xy >= n.xy) || slice >= n.z) { return; }
  let middle = frame.low.xyz + (vec3f(vec3u(id.xy, slice)) + 0.5) * frame.low.w;
  var sum = 0.0;
  for (var i = 0u; i < 4u; i++) {
    let corner = (vec3f(f32(i & 1u), f32(i >> 1u), f32((i ^ (i >> 1u)) & 1u)) - 0.5) * frame.low.w * 0.5;
    var p = middle + corner; var far = 0.0; var clear = 1.0;
    for (var s = 0; s < 80; s++) {
      let d = distance_at(p + frame.sun.xyz * far);
      clear = min(clear, 0.5 + d * 24.0 / (far + 2.0));
      if (beside(p + frame.sun.xyz * far)) { clear = 0.0; }
      if (clear <= 0.0 || above(p + frame.sun.xyz * far)) { break; }
      far += max(d * 0.8, 0.12);
    }
    sum += clamp(clear, 0.0, 1.0);
  }
  textureStore(sunlit_out, vec3u(id.xy, slice), vec4f(sum * 0.25));
}

@compute @workgroup_size(64) fn trace(@builtin(global_invocation_id) id: vec3u) {
  let batch = u32(frame.jitter.w);
  let turn = u32(frame.sun.w);
  if (open[0] == 0u) { return; }
  let which = open[1u + ((turn * batch + id.x) % open[0]) * 2039u % open[0]];
  let n = vec3u(frame.probes.xyz);
  let cell = vec3u(which % n.x, (which / n.x) % n.y, which / (n.x * n.y));
  let salt = scatter(vec2u(which, turn));
  let spin = vec2f(f32(salt & 65535u), f32(salt >> 16u)) / 65536.0;
  var p = frame.low.xyz + (vec3f(cell) + 0.5) * frame.low.w;
  for (var i = 0; i < 3; i++) { // a probe in the rock looks from its face
    let d = distance_at(p);
    if (d < 0.2) { p += slope_at(p) * (0.25 - d); }
  }
  const RAYS = 24u; burnt = frame.state.x; dawned = frame.state.y;
  var r = vec4f(0); var g = vec4f(0); var b = vec4f(0);
  let size = frame.volume.xyz * frame.volume.w;
  for (var i = 0u; i < RAYS; i++) {
    let way = turned(i, RAYS, spin);
    var far = 0.0; var hit = false; var lost = false; var q = p;
    for (var s = 0; s < 40; s++) {
      q = p + way * far;
      if (above(q)) { break; }
      if (beside(q)) { lost = true; break; }
      let d = distance_at(q);
      if (d < 0.05 && s > 0) { hit = true; break; }
      far += max(d * 0.9, 0.09);
      if (far > 70.0) { break; }
    }
    var got = vec3f(0);
    if (hit) {
      let slope = slope_at(q);
      let at = (q + slope * frame.low.w * 0.6 - frame.low.xyz) / (frame.probes.xyz * frame.low.w);
      let sun = textureSampleLevel(sunlit, smoothly, at, 0.0).r * max(dot(slope, frame.sun.xyz), 0.0);
      let around = vec3f(falls(textureSampleLevel(red, smoothly, at, 0.0), slope), falls(textureSampleLevel(green, smoothly, at, 0.0), slope), falls(textureSampleLevel(blue, smoothly, at, 0.0), slope));
      let m = coarse(q, slope);
      got = m[0] * (shining() * sun + around) + m[1];
    } else if (!lost) { got = sky(way, frame.sun.xyz); }
    // Light from every side as four numbers: what falls on a face is their product with its normal.
    let basis = vec4f(way * 2.0, 1.0) / f32(RAYS);
    r += basis * got.r; g += basis * got.g; b += basis * got.b;
  }
  let keep = select(frame.probes.w, 0.0, turn * batch + id.x < open[0]);
  let at = which * 6u;
  for (var i = 0u; i < 3u; i++) {
    let now = array<vec4f, 3>(r, g, b)[i];
    let old = vec4f(unpack2x16float(light[at + i * 2u].x), unpack2x16float(light[at + i * 2u].y));
    let new_light = mix(now, old, keep);
    light[at + i * 2u] = vec2u(pack2x16float(new_light.xy), pack2x16float(new_light.zw));
  }
}
@compute @workgroup_size(64) fn show(@builtin(global_invocation_id) id: vec3u) {
  let batch = u32(frame.jitter.w);
  if (open[0] == 0u) { return; }
  let which = open[1u + ((u32(frame.sun.w) * batch + id.x) % open[0]) * 2039u % open[0]];
  let n = vec3u(frame.probes.xyz);
  let cell = vec3u(which % n.x, (which / n.x) % n.y, which / (n.x * n.y));
  let at = which * 6u;
  textureStore(red_out, cell, vec4f(unpack2x16float(light[at].x), unpack2x16float(light[at].y)));
  textureStore(green_out, cell, vec4f(unpack2x16float(light[at + 2u].x), unpack2x16float(light[at + 2u].y)));
  textureStore(blue_out, cell, vec4f(unpack2x16float(light[at + 4u].x), unpack2x16float(light[at + 4u].y)));
  // The first of all lend theirs to every one about them that has none yet: else a new world is black where the sun is not.
  if (u32(frame.sun.w) * batch + id.x >= 8192u) { return; }
  for (var i = 0u; i < 125u; i++) {
    let near = vec3i(cell) + vec3i(vec3u(i % 5u, i / 5u % 5u, i / 25u)) - 2; if (any(near < vec3i(0)) || any(near >= vec3i(n))) { continue; }
    let own = (u32(near.x) + n.x * (u32(near.y) + n.y * u32(near.z))) * 6u; if (any((light[own] | light[own + 1u]) != vec2u(0))) { continue; }
    textureStore(red_out, near, vec4f(unpack2x16float(light[at].x), unpack2x16float(light[at].y)));
    textureStore(green_out, near, vec4f(unpack2x16float(light[at + 2u].x), unpack2x16float(light[at + 2u].y)));
    textureStore(blue_out, near, vec4f(unpack2x16float(light[at + 4u].x), unpack2x16float(light[at + 4u].y)));
  }
}
