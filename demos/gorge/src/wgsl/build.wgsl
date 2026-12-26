// The world made on the card: chunks near a surface, their blocks near one, and each block's mesh by surface nets.
struct Cluster { origin: vec3f, cell: f32, low: vec3f, vertex: u32, high: vec3f, quad: u32, axis: u32, counts: u32, level: u32, chunk: u32 }
struct Job { cell: f32, level: u32, chunks: vec3u, first: u32, volume: vec3u, voxel: f32, most: vec4u, probe: f32, corners: u32, row: u32, near: vec4f, to: f32, every: u32, @align(16) @size(16384) k: array<vec4f, 1024> } // corners, row: 1331 and 4, told at run time so that no compiler writes the whole field out for every turn of a loop; most: blocks, clusters, vertices, quads
struct Made { chunks: atomic<u32>, blocks: atomic<u32>, clusters: atomic<u32>, vertices: atomic<u32>, quads: atomic<u32>, triangles: atomic<u32>, rows: atomic<u32>, b: u32 } // rows: choose_blocks' workgroups, eight for a chunk

@group(0) @binding(0) var<uniform> job: Job;
@group(0) @binding(1) var<storage, read_write> made: Made;
@group(0) @binding(2) var<storage, read_write> chunk_list: array<u32>;
@group(0) @binding(3) var<storage, read_write> block_list: array<vec2u>;
@group(0) @binding(4) var<storage, read_write> clusters: array<Cluster>;
@group(0) @binding(5) var<storage, read_write> vertices: array<vec2u>;
@group(0) @binding(6) var<storage, read_write> quads: array<u32>;
@group(0) @binding(7) var<storage, read_write> volume: array<u32>; // four cells a word, 256 a row
@group(0) @binding(8) var<storage, read_write> open: array<u32>;


@compute @workgroup_size(1) fn clear() { atomicStore(&made.chunks, 0u); atomicStore(&made.blocks, 0u); atomicStore(&made.rows, 0u); }
@compute @workgroup_size(64) fn choose_chunks(@builtin(global_invocation_id) id: vec3u) {
  let n = job.chunks;
  if (id.x >= n.x * n.y * n.z) { return; }
  let c = vec3u(id.x % n.x, id.x / n.x % n.y, id.x / (n.x * n.y));
  let side = job.cell * 64.0;
  // What is nearest is made first: those so far, by the coarser chunk they are part of, from where one stood (near) as this level was begun.
  let low = LOW + vec3f(c >> vec3u(1u)) * side * 2.0; let away = length(max(max(low - job.near.xyz, job.near.xyz - low - side * 2.0), vec3f(0)));
  if (away < job.near.w || away >= job.to) { return; }
  // Every one of them, or the half that lies like a board's white or black fields.
  if (job.every > 0u && ((c.x + c.y + c.z) & 1u) != job.every - 1u) { return; }
  if (abs(field(LOW + (vec3f(c) + 0.5) * side)) > side * 0.8666 * STEEP) { return; }
  atomicAdd(&made.rows, 8u); chunk_list[atomicAdd(&made.chunks, 1u)] = c.x | (c.y << 8u) | (c.z << 16u);
}
@compute @workgroup_size(64) fn choose_blocks(@builtin(global_invocation_id) id: vec3u, @builtin(workgroup_id) group: vec3u) {
  let n = group.x / 8u + group.y * 4096u;
  if (n >= atomicLoad(&made.chunks)) { return; }
  let c = vec3u(chunk_list[n] & 255u, (chunk_list[n] >> 8u) & 255u, chunk_list[n] >> 16u);
  let i = id.x % 512u; let b = vec3u(i & 7u, (i >> 3u) & 7u, i >> 6u);
  let side = job.cell * 8.0;
  if (abs(field(LOW + (vec3f(c * 8u + b) + 0.5) * side)) > side * 0.8666 * STEEP + job.cell * 2.0) { return; }
  let slot = atomicAdd(&made.blocks, 1u);
  if (slot < job.most.x) { block_list[slot] = vec2u(chunk_list[n], i); }
}

const SIDE = 11; // corners each way, from -1 to 9
var<workgroup> value: array<f32, 1331>;
var<workgroup> number: array<atomic<u32>, 1331>;
var<workgroup> normals: array<u32, 256>;
var<workgroup> vertex_count: atomic<u32>;
var<workgroup> quad_count: atomic<u32>;
var<workgroup> least: array<atomic<u32>, 3>;
var<workgroup> most: array<atomic<u32>, 3>;
var<workgroup> way: array<atomic<i32>, 3>;
var<workgroup> opens: atomic<i32>;
var<workgroup> base: vec4u; // first vertex, first quad, how many of each
var<workgroup> parts: u32;
const NONE = 0xffffffffu;

fn corner(p: vec3i) -> i32 { return ((p.z + 1) * SIDE + p.y + 1) * SIDE + p.x + 1; }
fn cell_of(i: u32) -> vec3i { return vec3i(i32(i % 11u), i32(i / 11u % 11u), i32(i / 121u)) - 1; }
fn unfold(o: vec2f) -> vec3f {
  var n = vec3f(o.x, 1.0 - abs(o.x) - abs(o.y), o.y);
  if (n.y < 0.0) { n = vec3f((1.0 - abs(o.y)) * select(-1.0, 1.0, o.x >= 0.0), n.y, (1.0 - abs(o.x)) * select(-1.0, 1.0, o.y >= 0.0)); }
  return normalize(n);
}
// The surface's point in a cell and its slope there: the middle of where it crosses the cell's edges.
fn surface_point(c: vec3i) -> array<vec3f, 2> {
  var v: array<f32, 8>;
  for (var n = 0; n < 8; n++) { v[n] = value[corner(c + vec3i(n & 1, (n >> 1u) & 1, n >> 2u))]; }
  var sum = vec3f(0); var count = 0.0;
  for (var n = 0; n < 8; n++) { for (var axis = 0; axis < 3; axis++) {
    let m = n | (1 << u32(axis));
    if (m == n || (v[n] < 0.0) == (v[m] < 0.0)) { continue; }
    var q = vec3f(f32(n & 1), f32((n >> 1u) & 1), f32(n >> 2u)); q[axis] = v[n] / (v[n] - v[m]);
    sum += q; count += 1.0;
  } }
  let p = sum / max(count, 1.0);
  let x = mix(vec4f(v[0], v[2], v[4], v[6]), vec4f(v[1], v[3], v[5], v[7]), p.x);
  let gx = vec4f(v[1] - v[0], v[3] - v[2], v[5] - v[4], v[7] - v[6]);
  let gy = mix(x.xz, x.yw, p.y);
  let slope = vec3f(mix(mix(gx.x, gx.y, p.y), mix(gx.z, gx.w, p.y), p.z), mix(x.y - x.x, x.w - x.z, p.z), gy.y - gy.x);
  return array<vec3f, 2>(p, normalize(slope + 1e-7));
}
fn looks(p: vec3f, n: vec3f) -> u32 {
  let flat = n / (abs(n.x) + abs(n.y) + abs(n.z));
  var o = flat.xz;
  if (n.y < 0.0) { o = (1.0 - abs(flat.zx)) * select(vec2f(-1), vec2f(1), flat.xz >= vec2f(0)); }
  const REACH = 0.22; // how far the rock stands out of what is round it: edges wear, hollows gather dust
  return pack4x8unorm(vec4f(o * 0.5 + 0.5, kind(p, n), clamp(field(p + n * REACH) / REACH, 0.0, 1.0)));
}

@compute @workgroup_size(128) fn mesh(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) me: u32) {
  let n = job.first + group.x;
  let real = n < min(atomicLoad(&made.blocks), job.most.x);
  let item = block_list[min(n, job.most.x - 1u)];
  let chunk = vec3u(item.x & 255u, (item.x >> 8u) & 255u, item.x >> 16u); let b = vec3u(item.y & 7u, (item.y >> 3u) & 7u, item.y >> 6u);
  let origin = LOW + vec3f((chunk * 8u + b) * 8u) * job.cell;
  if (real) { for (var i = me; i < job.corners; i += 128u) { value[i] = field(origin + vec3f(cell_of(i)) * job.cell); } }
  if (me == 0u) { parts = select(0u, 1u, real); }
  workgroupBarrier();
  let ends = select(vec3i(8), vec3i(9), b == vec3u(7)); // a cell more at a chunk's far side hides a seam between levels
  // One cluster, or two halves where the block holds more than a byte can number.
  var pass_ = 0u;
  loop {
    let all = workgroupUniformLoad(&parts);
    if (pass_ >= all) { break; }
    let from_z = select(0, 4, all == 3u && pass_ == 2u); let to_z = select(ends.z, 4, all == 3u && pass_ == 1u);
    for (var i = me; i < 1331u; i += 128u) { atomicStore(&number[i], NONE); }
    if (me == 0u) {
      atomicStore(&vertex_count, 0u); atomicStore(&quad_count, 0u); atomicStore(&opens, 1000);
      for (var a = 0; a < 3; a++) { atomicStore(&least[a], 4095u); atomicStore(&most[a], 0u); atomicStore(&way[a], 0); }
    }
    workgroupBarrier();
    for (var i = me; i < 1331u; i += 128u) {
      let c = cell_of(i);
      if (any(c < vec3i(0, 0, from_z)) || any(c >= vec3i(ends.xy, to_z))) { continue; }
      for (var axis = 0; axis < 3; axis++) {
        var next = c; next[axis] += 1;
        if ((value[corner(c)] < 0.0) == (value[corner(next)] < 0.0)) { continue; }
        atomicAdd(&quad_count, 1u);
        for (var k = 0; k < 4; k++) { var q = c; q[(axis + 1) % 3] -= k & 1; q[(axis + 2) % 3] -= k >> 1u; atomicStore(&number[corner(q)], 0u); }
      }
    }
    workgroupBarrier();
    for (var i = me; i < 1331u; i += 128u) { if (atomicLoad(&number[i]) == 0u) { atomicStore(&number[i], atomicAdd(&vertex_count, 1u)); } }
    workgroupBarrier();
    if (me == 0u) {
      let v = atomicLoad(&vertex_count); let q = atomicLoad(&quad_count);
      base = vec4u(0);
      if (v > 255u && all == 1u) { parts = 3u; }
      else if (q > 0u) {
        base = vec4u(atomicAdd(&made.vertices, min(v, 255u)), atomicAdd(&made.quads, q), min(v, 255u), q);
        if (base.x + base.z > job.most.z || base.y + base.w > job.most.w) { base = vec4u(0); }
      }
    }
    let mine = workgroupUniformLoad(&base);
    if (mine.w > 0u) {
      for (var i = me; i < 1331u; i += 128u) {
        let v = atomicLoad(&number[i]);
        if (v >= 255u) { continue; }
        let c = cell_of(i); let s = surface_point(c);
        let at = clamp(vec3u(round((vec3f(c) + s[0] + 1.0) / 11.0 * vec3f(2047, 2047, 1023))), vec3u(0), vec3u(2047, 2047, 1023));
        let look = looks(origin + (vec3f(c) + s[0]) * job.cell, s[1]);
        vertices[mine.x + v] = vec2u(at.x | (at.y << 11u) | (at.z << 22u), look);
        normals[v] = look;
        let whole = vec3i(s[1] * 1000.0);
        for (var a = 0; a < 3; a++) { atomicMin(&least[a], at[a]); atomicMax(&most[a], at[a]); atomicAdd(&way[a], whole[a]); }
      }
      for (var i = me; i < 1331u; i += 128u) {
        let c = cell_of(i);
        if (any(c < vec3i(0, 0, from_z)) || any(c >= vec3i(ends.xy, to_z))) { continue; }
        for (var axis = 0; axis < 3; axis++) {
          var next = c; next[axis] += 1;
          let inside = value[corner(c)] < 0.0;
          if (inside == (value[corner(next)] < 0.0)) { continue; }
          var ring: array<u32, 4>;
          for (var k = 0; k < 4; k++) {
            let turn = array<vec2i, 4>(vec2i(1, 1), vec2i(0, 1), vec2i(0, 0), vec2i(1, 0))[k];
            var q = c; q[(axis + 1) % 3] -= turn.x; q[(axis + 2) % 3] -= turn.y; ring[k] = min(atomicLoad(&number[corner(q)]), 254u);
          }
          quads[mine.y + atomicSub(&quad_count, 1u) - 1u] = select(ring[0] | (ring[1] << 8u) | (ring[2] << 16u) | (ring[3] << 24u), ring[0] | (ring[3] << 8u) | (ring[2] << 16u) | (ring[1] << 24u), inside);
        }
      }
      workgroupBarrier();
      let axis = normalize(vec3f(f32(atomicLoad(&way[0])), f32(atomicLoad(&way[1])), f32(atomicLoad(&way[2]))) + 1e-3);
      for (var i = me; i < mine.z; i += 128u) { atomicMin(&opens, i32(dot(unfold(unpack4x8unorm(normals[i]).xy * 2.0 - 1.0), axis) * 1000.0)); }
      workgroupBarrier();
      if (me == 0u) {
        let slot = atomicAdd(&made.clusters, 1u);
        atomicAdd(&made.triangles, mine.w * 2u);
        let narrow = f32(atomicLoad(&opens)) / 1000.0 - 0.12;
        let sine = select(sqrt(max(1.0 - narrow * narrow, 0.0)), 1.0, narrow <= 0.1);
        let scale = job.cell * 11.0 / vec3f(2047, 2047, 1023);
        let low = origin - job.cell + vec3f(vec3u(atomicLoad(&least[0]), atomicLoad(&least[1]), atomicLoad(&least[2]))) * scale;
        let high = origin - job.cell + vec3f(vec3u(atomicLoad(&most[0]), atomicLoad(&most[1]), atomicLoad(&most[2]))) * scale;
        if (slot < job.most.y) { clusters[slot] = Cluster(origin, job.cell, low, mine.x, high, mine.y, pack4x8snorm(vec4f(axis, sine)), (mine.w << 16u) | mine.z, job.level, item.x); }
      }
    }
    workgroupBarrier();
    pass_ += 1u;
  }
}

// The field by itself, coarse, for light to travel through and feet to stand on; and the probes that are not deep in the rock.
@compute @workgroup_size(4, 4, 4) fn fill(@builtin(global_invocation_id) id: vec3u) {
  if (any(id * vec3u(4, 1, 1) >= job.volume)) { return; }
  var four: vec4f;
  for (var i = 0u; i < job.row; i++) { four[i] = field(LOW + (vec3f(vec3u(id.x * 4u + i, id.yz)) + 0.5) * job.voxel) / (job.voxel * 4.0); }
  volume[(id.z * job.volume.y + id.y) * 64u + id.x] = pack4x8snorm(four);
}
@compute @workgroup_size(64) fn find_open(@builtin(global_invocation_id) id: vec3u) {
  let n = vec3u(ceil((HIGH - LOW) / job.probe - 1e-3)); let which = id.x + id.y * 65536u;
  if (which >= n.x * n.y * n.z) { return; }
  let p = LOW + (vec3f(vec3u(which % n.x, which / n.x % n.y, which / (n.x * n.y))) + 0.5) * job.probe;
  if (p.y > 38.0 || field(p) < -job.probe * 1.3) { return; }
  open[1u + atomicAdd(&made.chunks, 1u)] = which; // chunks counts them here
}
@compute @workgroup_size(1) fn count_open() { open[0] = atomicLoad(&made.chunks); }
