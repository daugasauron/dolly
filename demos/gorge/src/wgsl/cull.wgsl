struct Cluster { origin: vec3f, cell: f32, low: vec3f, vertex: u32, high: vec3f, quad: u32, axis: u32, counts: u32, level: u32, chunk: u32 }
struct View { matrix: mat4x4f, kind: u32, none: u32, most: u32, clusters: u32, near: vec4f, rings: vec4f } // rings: how far round NEAR each level is made; kind 0: what was seen last frame; 1: what else is now; 2: a shadow
struct Work { indices: atomic<u32>, instances: u32, first: u32, base: i32, instance: u32, groups: atomic<u32>, y: u32, z: u32, needs: array<atomic<u32>, 16> }

@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<uniform> view: View;
@group(0) @binding(2) var<storage, read> clusters: array<Cluster>;
@group(0) @binding(3) var<storage, read_write> work: Work;
@group(0) @binding(4) var<storage, read_write> list: array<vec2u>;
@group(0) @binding(5) var<storage, read_write> seen: array<u32>;
@group(0) @binding(6) var pyramid: texture_2d<f32>;
@group(0) @binding(7) var<storage, read> quads: array<u32>;
@group(0) @binding(8) var<storage, read_write> indices: array<u32>;
@group(0) @binding(9) var<storage, read> made: array<u32, 8>;
// Where there is more to draw than room for it, all of it grows coarser until there is: by how much for the eye and the sun, and the most indices either asked for.
@group(0) @binding(10) var<storage, read_write> strain: array<f32, 4>;

fn away(chunk: vec3f, side: f32) -> f32 {
  let low = frame.low.xyz + chunk * side;
  return length(max(max(low - frame.eye.xyz, frame.eye.xyz - low - side), vec3f(0)));
}
fn made_to(level: u32, chunk: vec3f, side: f32) -> bool { // whether that level is made in this chunk of the one above it
  let low = frame.low.xyz + chunk * side;
  return length(max(max(low - view.near.xyz, view.near.xyz - low - side), vec3f(0))) < view.rings[level];
}
// The level a place is drawn at: the coarsest whose cells are small enough from here.
fn chosen(c: Cluster, strained: f32) -> bool {
  let angle = frame.jitter.z * strained;
  let chunk = vec3u(c.chunk & 255u, (c.chunk >> 8u) & 255u, c.chunk >> 16u);
  let side = c.cell * 64.0;
  let whole = vec3f(chunk >> vec3u(1u));
  let fine = c.level == 0u || !made_to(c.level - 1u, vec3f(chunk), side) || c.cell <= angle * away(vec3f(chunk), side);
  return (c.level == 3u || made_to(c.level, whole, side * 2.0)) && fine && !(c.level < 3u && c.cell * 2.0 <= angle * away(whole, side * 2.0));
}

@compute @workgroup_size(1) fn clear() {
  atomicStore(&work.indices, 0u); work.instances = 1u; work.first = 0u; work.base = 0; work.instance = 0u;
  atomicStore(&work.groups, 0u); work.y = 1u; work.z = 1u;
  for (var k = 0u; k < 16u; k++) { atomicStore(&work.needs[k], 0u); }
}
fn visible(c: Cluster) -> bool {
  let middle = (c.low + c.high) * 0.5; let radius = length(c.high - c.low) * 0.5;
  let cone = unpack4x8snorm(c.axis);
  var shown = true;
  if (view.kind == 2u) { shown = dot(-frame.sun.xyz, cone.xyz) <= cone.w; }
  else { let from_eye = middle - frame.eye.xyz; shown = dot(from_eye, cone.xyz) < cone.w * length(from_eye) + radius && dot(middle, frame.gate.xyz) + radius * 0.5 > frame.gate.w; }
  if (shown) {
    var low = vec3f(1e9); var high = vec3f(-1e9); var behind = false; var out = vec4u(0);
    for (var i = 0u; i < 8u; i++) {
      let p = view.matrix * vec4f(select(c.low, c.high, vec3<bool>((i & 1u) != 0u, (i & 2u) != 0u, (i & 4u) != 0u)), 1);
      out += vec4u(vec4<bool>((p.x < -p.w), (p.x > p.w), (p.y < -p.w), (p.y > p.w)));
      if (p.w <= 0.0) { behind = true; continue; }
      low = min(low, p.xyz / p.w); high = max(high, p.xyz / p.w);
    }
    shown = !any(out == vec4u(8));
    if (shown && !behind && view.kind == 1u) {
      let size = vec2f(textureDimensions(pyramid));
      let a = clamp(vec2f(low.x, -high.y) * 0.5 + 0.5, vec2f(0), vec2f(1)); let b = clamp(vec2f(high.x, -low.y) * 0.5 + 0.5, vec2f(0), vec2f(1));
      let wide = (b - a) * size;
      let mip = clamp(i32(ceil(log2(max(max(wide.x, wide.y), 1.0)))), 0, i32(textureNumLevels(pyramid)) - 1);
      let edge = vec2i(textureDimensions(pyramid, mip)) - 1;
      let p = min(vec2i(a * size) >> vec2u(u32(mip)), edge); let q = min(vec2i(b * size) >> vec2u(u32(mip)), edge);
      let far = min(min(textureLoad(pyramid, p, mip).r, textureLoad(pyramid, vec2i(q.x, p.y), mip).r), min(textureLoad(pyramid, vec2i(p.x, q.y), mip).r, textureLoad(pyramid, q, mip).r));
      shown = high.z >= far;
    }
  }
  return shown;
}
// Before the second pass chooses: what it would ask for at each of eight ever coarser choices, and the finest of them there is room for. So a quick turn, after which little is known to be hidden, is drawn coarse and never with holes.
fn coarser(k: u32) -> f32 { return max(strain[0], 1.0) * pow(1.3, f32(k)); }
@compute @workgroup_size(64) fn weigh(@builtin(global_invocation_id) id: vec3u) {
  let n = id.x + id.y * 4096u;
  if (n >= min(made[2], view.clusters)) { return; }
  if (seen[n] == 1u) { return; }
  let c = clusters[n];
  var any_of = 0u;
  for (var k = 0u; k < 8u; k++) { any_of |= u32(chosen(c, coarser(k))) << k; }
  if (any_of == 0u) { return; }
  if (!visible(c)) { return; }
  for (var k = 0u; k < 8u; k++) { if ((any_of & (1u << k)) != 0u) { atomicAdd(&work.needs[k], (c.counts >> 16u) * 6u); atomicAdd(&work.needs[k + 8u], 1u); } }
}
@compute @workgroup_size(1) fn settle() {
  var k = 0u;
  while (k < 7u && (atomicLoad(&work.needs[k]) > view.most || atomicLoad(&work.needs[k + 8u]) >= 65535u)) { k++; }
  strain[0] = coarser(k);
}
@compute @workgroup_size(64) fn cull(@builtin(global_invocation_id) id: vec3u) {
  let n = id.x + id.y * 4096u;
  if (n >= min(made[2], view.clusters)) { return; }
  if (view.kind == 0u && seen[n] == 0u) { return; }
  let c = clusters[n];
  let was = seen[n];
  if (!chosen(c, max(strain[view.kind >> 1u], 1.0))) { if (view.kind == 1u) { seen[n] = 0u; } return; }
  let shown = visible(c);
  if (view.kind == 1u) { seen[n] = u32(shown); }
  if (!shown || (view.kind == 1u && was == 1u)) { return; }
  let count = (c.counts >> 16u) * 6u;
  let start = atomicAdd(&work.indices, count);
  var slot = 65535u; // as many groups as one dispatch may have
  if (start + count <= view.most) { slot = atomicAdd(&work.groups, 1u); }
  if (slot < 65535u) { list[slot] = vec2u(n, start); return; }
  // No room. What was seen last frame is left to the second pass, which has all the room again; what that has no room for waits a frame, in which what is drawn hides more.
  if (view.kind != 2u) { seen[n] = 0u; }
  for (var i = start; i < min(start + count, view.most); i++) { indices[i] = 0u; }
}
@compute @workgroup_size(1) fn finish() {
  let who = view.kind >> 1u;
  let asked = max(max(f32(atomicLoad(&work.indices)) / f32(view.most), f32(atomicLoad(&work.groups)) / 65535.0), select(0.0, strain[2], view.kind == 1u));
  strain[2] = asked;
  if (view.kind != 0u) { strain[who] = clamp(max(strain[who], 1.0) * select(select(1.0, 0.985, asked < 0.6), max(1.12, sqrt(asked) * 1.05), asked > 0.97), 1.0, 16.0); }
  atomicMin(&work.indices, view.most);
  atomicMin(&work.groups, 65535u);
}
@compute @workgroup_size(64) fn expand(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) me: u32) {
  let item = list[group.x];
  let c = clusters[item.x];
  let count = c.counts >> 16u;
  for (var i = me; i < count; i += 64u) {
    let q = quads[c.quad + i]; let base = group.x << 8u; let at = item.y + i * 6u;
    let a = base | (q & 255u); let b = base | ((q >> 8u) & 255u); let d = base | ((q >> 16u) & 255u); let e = base | (q >> 24u);
    indices[at] = a; indices[at + 1u] = b; indices[at + 2u] = d; indices[at + 3u] = a; indices[at + 4u] = d; indices[at + 5u] = e;
  }
}
