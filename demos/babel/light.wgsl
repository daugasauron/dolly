// The light: surfaces into the grid, rays from the probes, and the dust.
@group(0) @binding(5) var<storage, read_write> grid: array<atomic<u32>>; // For each cell whether there is anything, then what its six sides shine.
@group(0) @binding(6) var<storage, read_write> probe: array<vec4f>;      // Three a probe: red, green, blue; the mean, and which way it comes from.
@group(0) @binding(7) var<storage, read> places: array<Place>;
@group(0) @binding(8) var<storage, read_write> dust: array<vec2f>;
@group(0) @binding(9) var shade: texture_2d<f32>;

fn word(i: u32) -> u32 { return atomicLoad(&grid[i]); }
@compute @workgroup_size(256) fn empty(@builtin(global_invocation_id) id: vec3u, @builtin(num_workgroups) n: vec3u) {
  let i = id.x + id.y * n.x * 256u;
  if (i < arrayLength(&grid)) { atomicStore(&grid[i], 0u); }
}
@compute @workgroup_size(64) fn fill(@builtin(global_invocation_id) id: vec3u) {
  if (id.x >= u32(world.size.w)) { return; }
  let s = places[id.x];
  let c = cells[s.cell];
  if (c.alive == 0u) { return; }
  let p = poses[c.body];
  let at = p.at.xyz + turned(p.turn, s.at);
  let own = unpack4x8snorm(s.normal).xyz;
  let n = normalize(turned(p.turn, own));
  let where_ = vec3i(floor((at - n * world.grid.w * 0.25 - world.grid.xyz) / world.grid.w));
  if (!within(where_)) { return; }
  let thing = things[c.thing];
  if (thing.pattern == GLASS) { return; }
  let m = surface(thing, c, s.at, own, 0u, vec2f(s.u, s.v), 0.05);
  let facing = max(dot(n, world.sun.xyz), 0.0);
  var light = around(at, n);
  if (facing > 0.0) { light += sunlight() * facing * in_sun(at + n * 0.03); }
  for (var k = 0; k < 4; k++) { light += lamp_on(k, at, n); }
  let shines = packed(m.colour * light + select(m.glow, vec3f(0), thing.pattern == PANEL)); // The panels' light is counted as lamps.
  let i = at_cell(where_);
  atomicStore(&grid[i], 1u);
  let a = abs(n);
  if (a.x > 0.4) { atomicStore(&grid[i + 1u + select(0u, 1u, n.x > 0.0)], shines); }
  if (a.y > 0.4) { atomicStore(&grid[i + 3u + select(0u, 1u, n.y > 0.0)], shines); }
  if (a.z > 0.4) { atomicStore(&grid[i + 5u + select(0u, 1u, n.z > 0.0)], shines); }
}
@compute @workgroup_size(16) fn ask(@builtin(global_invocation_id) id: vec3u) {
  let n = vec3u(world.probes.xyz);
  let every = u32(world.back.w);
  let i = id.x * every + u32(world.view.w) % every;
  if (i >= n.x * n.y * n.z) { return; }
  let c = vec3u(i % n.x, i / (n.x * n.z), (i / n.x) % n.z);
  let at = world.probe.xyz + vec3f(c) * world.probe.w;
  let own = vec3i(floor((at - world.grid.xyz) / world.grid.w));
  if (!within(own) || atomicLoad(&grid[at_cell(own)]) != 0u) { probe[i * 3u] = vec4f(-10.0, 0, 0, -1.0); return; }
  let rays = u32(world.probes.w);
  var r = vec4f(0); var g = vec4f(0); var b = vec4f(0);
  let turn = hash(u32(world.view.w) * 7919u + i) * 6.2832;
  let shift = hash(u32(world.view.w) * 104729u + i * 31u);
  for (var k = 0u; k < rays; k++) {
    let y = 1.0 - 2.0 * (f32(k) + shift) / f32(rays);
    let a = turn + f32(k) * 2.39996323;
    let way = vec3f(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a));
    let l = min(traced(at, way, 260).xyz, vec3f(8.0));
    r += vec4f(l.x, l.x * way * 3.0); g += vec4f(l.y, l.y * way * 3.0); b += vec4f(l.z, l.z * way * 3.0);
  }
  let k = 1.0 / f32(rays);
  var share = select(world.dust.y, 0.35, world.view.w < 60.0);
  if (probe[i * 3u].x < -9.0 || world.view.w < 1.0) { share = 1.0; }
  probe[i * 3u] = mix(probe[i * 3u], r * k, share);
  probe[i * 3u + 1u] = mix(probe[i * 3u + 1u], g * k, share);
  probe[i * 3u + 2u] = mix(probe[i * 3u + 2u], b * k, share);
}

// The dust spreads, settles, and stops at what is solid. x this picture's, y the last one's.
fn dust_size() -> vec3i { return vec3i(world.size.xyz) / 2; }
fn dusty(c: vec3i, which: u32) -> f32 {
  let n = dust_size(); let q = clamp(c, vec3i(0), n - 1);
  return dust[u32((q.y * n.z + q.z) * n.x + q.x)][which];
}
@compute @workgroup_size(4, 4, 4) fn drift(@builtin(global_invocation_id) id: vec3u) {
  let n = dust_size(); let c = vec3i(id);
  if (any(c >= n)) { return; }
  let i = u32((c.y * n.z + c.z) * n.x + c.x);
  let was = dust[i].y;
  let h = min(world.view.z, 0.05);
  var flow = 0.0;
  const ways = array<vec3i, 6>(vec3i(1, 0, 0), vec3i(-1, 0, 0), vec3i(0, 1, 0), vec3i(0, -1, 0), vec3i(0, 0, 1), vec3i(0, 0, -1));
  for (var k = 0; k < 6; k++) { flow += dusty(c + ways[k], 1u) - was; }
  var much = was + flow * min(h * 2.6, 0.14) + (dusty(c + vec3i(0, 1, 0), 1u) - was) * min(h * 0.55, 0.3);
  let at = world.grid.xyz + (vec3f(c) + 0.5) * world.grid.w * 2.0;
  for (var k = 0; k < i32(world.dust.x); k++) {
    let p = world.puff[k];
    let d = distance(at, p.xyz) / 0.22;
    much += p.w * exp(-d * d) * (0.4 + 1.2 * noise(at * 9.0 + f32(k)));
  }
  dust[i].x = much * exp(-h * world.step.w);
}
@compute @workgroup_size(256) fn keep(@builtin(global_invocation_id) id: vec3u) { if (id.x < arrayLength(&dust)) { dust[id.x].y = dust[id.x].x; } }
