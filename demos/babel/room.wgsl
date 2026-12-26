// The room as the eye sees it: solid things, glass, what flies off, and the picture's end.
@group(0) @binding(5) var<storage, read> grid: array<u32>;
@group(0) @binding(6) var<storage, read> probe: array<vec4f>;
@group(0) @binding(7) var<storage, read> bits: array<Bit>;
@group(0) @binding(8) var shade: texture_2d<f32>;
struct Bit { at: vec3f, born: f32, speed: vec3f, size: f32, colour: vec3f, kind: f32 } // KIND: 0 a splinter, 1 a spark, 2 glass.
fn word(i: u32) -> u32 { return grid[i]; }

struct Seen {
  @invariant @builtin(position) clip: vec4f,
  @location(0) at: vec3f, @location(1) own: vec3f, @location(2) normal: vec3f, @location(3) own_normal: vec3f, @location(4) uv: vec2f,
  @location(5) @interpolate(flat) which: vec2u, // The cell, and the kind of face.
}
fn place_of(v: u32) -> vec4f {
  let c = corners[v];
  let k = cells[c.cell];
  if (k.alive == 0u) { return vec4f(0, 0, 0, -1); } // 2: it falls beside the one who looks.
  let p = poses[k.body];
  var own = c.at;
  if (things[k.thing].bends > 0.0) { own = bent(own, vec3f(0, 1, 0), k.thing).at; }
  return vec4f(p.at.xyz + turned(p.turn, own) - vec3f(0, select(0.0, world.fall.x, k.alive == 2u), 0), 1.0);
}
@vertex fn to_sun(@builtin(vertex_index) v: u32) -> @builtin(position) vec4f {
  let at = place_of(v);
  if (at.w < 0.0) { return vec4f(0, 0, -1, 1); }
  return world.sun_clip * vec4f(at.xyz, 1.0);
}
// Depth alone first, so that each point of the picture is lit once.
@vertex fn to_depth(@builtin(vertex_index) v: u32) -> @invariant @builtin(position) vec4f {
  let at = place_of(v);
  if (at.w < 0.0) { return vec4f(0, 0, -1, 1); }
  return world.clip * vec4f(at.xyz, 1.0);
}
@vertex fn to_eye(@builtin(vertex_index) v: u32) -> Seen {
  let at = place_of(v);
  let c = corners[v];
  if (at.w < 0.0) { return Seen(vec4f(0, 0, -1, 1), vec3f(0), vec3f(0), vec3f(0), vec3f(0), vec2f(0), vec2u(0)); }
  var n = unpack4x8snorm(c.normal).xyz;
  let k = cells[c.cell];
  if (things[k.thing].bends > 0.0) { n = bent(c.at, n, k.thing).normal; }
  return Seen(world.clip * vec4f(at.xyz, 1.0), at.xyz, c.at, turned(poses[cells[c.cell].body].turn, n), n, vec2f(c.u, c.v), vec2u(c.cell, c.kind));
}
fn clear_at(q: vec2f, z: f32) -> f32 { // How much of the four points about Q lies no nearer to the sun than Z.
  let c = vec2i(floor(q - 0.5)); let f = fract(q - 0.5);
  let l = vec4f(textureLoad(shade, c, 0).x, textureLoad(shade, c + vec2i(1, 0), 0).x, textureLoad(shade, c + vec2i(0, 1), 0).x, textureLoad(shade, c + vec2i(1, 1), 0).x);
  let s = select(vec4f(0), vec4f(1), l <= vec4f(z));
  return mix(mix(s.x, s.y, f.x), mix(s.z, s.w, f.x), f.y);
}
fn sunlit(at: vec3f, normal: vec3f, pixel: vec2f) -> f32 {
  if (shut(at)) { return 0.0; }
  let side = world.sun.w;
  let c = (world.sun_clip * vec4f(at + normal * 0.012, 1.0)).xyz;
  if (any(abs(c.xy) > vec2f(0.995))) { return 1.0; }
  let texel = vec2f(0.5 + 0.5 * c.x, 0.5 - 0.5 * c.y) * side;
  let spin = 6.2832 * fract(52.9829189 * fract(dot(floor(pixel), vec2f(0.06711056, 0.00583715))));
  let deep = length(vec3f(world.sun_clip[0].z, world.sun_clip[1].z, world.sun_clip[2].z));
  let long_ = length(vec3f(world.sun_clip[0].x, world.sun_clip[1].x, world.sun_clip[2].x));
  var off = 0.0; var found = 0.0;
  for (var k = 0u; k < 12u; k++) {
    let a = spin + f32(k) * 2.39996;
    let near = textureLoad(shade, vec2i(texel + vec2f(cos(a), sin(a)) * sqrt((f32(k) + 0.5) / 12.0) * 14.0), 0).x;
    if (near > max(c.z, 0.0) + 0.0008) { off += near - max(c.z, 0.0); found += 1.0; }
  }
  if (found == 0.0) { return 1.0; }
  // The sun is no point: the farther off what stands in its way, the softer the edge.
  let wide = clamp(off / found / deep * 0.0055 * side * 0.5 * long_, 1.2, 16.0);
  var light = 0.0;
  for (var k = 0u; k < 28u; k++) {
    let a = spin + f32(k) * 2.39996;
    let q = texel + vec2f(cos(a), sin(a)) * sqrt((f32(k) + 0.5) / 28.0) * wide;
    light += clear_at(q, max(c.z, 0.0) + 0.0006 + wide * 0.00012) / 28.0;
  }
  return light;
}
fn full(c: vec3i) -> f32 { if (!within(c)) { return 0.0; } return f32(min(word(at_cell(c)), 1u)); }
fn crowd(p: vec3f) -> f32 {
  let q = (p - world.grid.xyz) / world.grid.w - 0.5;
  let c = vec3i(floor(q)); let f = q - floor(q);
  return mix(mix(mix(full(c), full(c + vec3i(1, 0, 0)), f.x), mix(full(c + vec3i(0, 1, 0)), full(c + vec3i(1, 1, 0)), f.x), f.y),
             mix(mix(full(c + vec3i(0, 0, 1)), full(c + vec3i(1, 0, 1)), f.x), mix(full(c + vec3i(0, 1, 1)), full(c + vec3i(1, 1, 1)), f.x), f.y), f.z);
}
fn open_to(at: vec3f, n: vec3f) -> f32 { // How little stands near it.
  let g = world.grid.w;
  return clamp(1.0 - 0.30 * crowd(at + n * g * 1.7) - 0.22 * crowd(at + n * g * 3.0) - 0.16 * crowd(at + n * g * 5.0), 0.3, 1.0);
}
fn gloss(n: vec3f, h: vec3f, way: vec3f, l: vec3f, rough: f32) -> f32 {
  let a = rough * rough; let nh = max(dot(n, h), 0.0); let d = nh * nh * (a * a - 1.0) + 1.0;
  let nl = max(dot(n, l), 0.0); let nv = max(dot(n, way), 0.05); let k = a * 0.5;
  return a * a / (3.1416 * d * d) * nl / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k)) * 0.25;
}
@fragment fn solid_light(s: Seen, @builtin(front_facing) front: bool) -> @location(0) vec4f {
  let to_eye = world.eye.xyz - s.at; let far = length(to_eye); let way = to_eye / far;
  let cell = cells[s.which.x]; let thing = things[cell.thing]; let body = poses[cell.body];
  let detail = exp(-far * 0.30);
  var m = surface(thing, cell, s.own, normalize(s.own_normal), s.which.y, s.uv, detail);
  let flat_normal = normalize(s.normal);
  if (thing.bends > 0.0) { // Where the paint is gone, bare steel.
    let bare = smoothstep(0.35, 0.6, bent(s.own, vec3f(0, 1, 0), cell.thing).bare + 0.3 * noise(s.own * 240.0) - 0.15);
    m.colour = mix(m.colour, vec3f(0.55), bare); m.rough = mix(m.rough, 0.25, bare);
  }
  var n = normalize(turned(body.turn, m.normal));
  if (dot(n, way) < 0.0) { n = normalize(n - way * dot(n, way) * 1.05); }
  let open = open_to(s.at, flat_normal);
  let facing = dot(flat_normal, world.sun.xyz);
  var direct = vec3f(0); var spot = vec3f(0);
  let f0 = 0.04 + 0.56 * select(0.0, 1.0, thing.pattern == STEEL);
  if (facing > 0.0) {
    let lit = sunlit(s.at, flat_normal, s.clip.xy) * smoothstep(0.0, 0.04, facing);
    direct += sunlight() * max(dot(n, world.sun.xyz), 0.0) * lit;
    spot += sunlight() * lit * gloss(n, normalize(way + world.sun.xyz), way, world.sun.xyz, m.rough) * f0 * 3.1416;
  }
  for (var k = 0; k < 4; k++) { direct += lamp_on(k, s.at, n) * open; }
  let ambient = around(s.at, n) * open;
  var light = m.colour * (direct + ambient) + m.glow;
  if (m.shine > 0.0) {
    let r = reflect(-way, n);
    let f = f0 + (1.0 - f0) * pow(1.0 - max(dot(n, way), 0.0), 5.0) * (1.0 - m.rough * 0.8);
    var mirrored = around(s.at, r);
    if (m.rough < 0.4) { let t = traced(s.at + flat_normal * world.grid.w * 1.6, r, 70); mirrored = mix(t.xyz, mirrored, clamp(m.rough * 2.5 + select(0.0, 1.0, t.w > 90.0), 0.0, 1.0)); }
    light += mirrored * mix(vec3f(1), m.colour, select(0.0, 0.7, f0 > 0.3)) * f * m.shine * mix(open, 1.0, 0.4);
  }
  return vec4f((light + spot * m.shine) * dimmed(s.at + vec3f(0, select(0.0, world.fall.x, cell.alive == 2u), 0)), far);
}
// Glass adds what it mirrors and dims what is behind: w is what it lets through.
@fragment fn glass_light(s: Seen) -> @location(0) vec4f {
  let fine = length(fwidth(s.own)) * 0.8;
  let to_eye = world.eye.xyz - s.at; let way = normalize(to_eye);
  var n = normalize(s.normal);
  if (dot(n, way) < 0.0) { n = -n; }
  let c = max(dot(n, way), 0.0);
  let f = 0.04 + 0.96 * pow(1.0 - c, 5.0);
  if (s.which.y == 1u) {
    // An edge is deep green, and glints where one of its ripples throws the sun or the sky at the eye.
    let ripple = normalize(n + (vec3f(noise(s.own * 90.0), noise(s.own * 90.0 + 40.0), noise(s.own * 90.0 + 80.0)) - 0.5) * 1.5);
    let sun = sunlight() * sunlit(s.at, vec3f(0), s.clip.xy);
    let glint = pow(max(dot(reflect(-way, ripple), world.sun.xyz), 0.0), 40.0) + 0.6 * pow(max(dot(-way, normalize(world.sun.xyz + ripple * 0.5)), 0.0), 24.0);
    let deep = (around(s.at, ripple) + around(s.at, -ripple) + sun * 0.05) * vec3f(0.10, 0.27, 0.21) * (0.6 + 0.8 * hash(s.which.x));
    return vec4f(deep + sun * glint * 0.55 * vec3f(0.9, 1.0, 0.93), 0.45);
  }
  let r = reflect(-way, n);
  // Each point asks a little aside, or the grid's blocks would show.
  let i = u32(s.clip.x) * 1973u + u32(s.clip.y) * 9277u;
  let aside = vec3f(hash(i), hash(i + 1u), hash(i + 2u)) - 0.5;
  let t = traced(s.at + n * world.grid.w * 1.6 + aside * world.grid.w * 1.3, normalize(r + aside * 0.035), 150);
  var light = mix(min(t.xyz, vec3f(0.6)), around(s.at, r), 0.55) * f;
  let thing = things[cells[s.which.x].thing];
  if (thing.colour.z > thing.colour.x) { return vec4f(light + thing.colour * (around(s.at, n) + around(s.at, -n)) * 0.22, 0.72); } // The bottle.
  let h = max(dot(r, world.sun.xyz), 0.0);
  light += sunlight() * pow(h, 900.0) * 30.0 * f * sunlit(s.at, n, s.clip.xy);
  // Dust and fingers' marks on it show where the sun strikes.
  let p = select(select(s.own.xy, s.own.xz, abs(n.y) > 0.7), s.own.zy, abs(n.x) > 0.7);
  let wiped = vec2f(p.x * 0.83 + p.y * 0.56, p.y * 0.83 - p.x * 0.56) + 0.05 * noise(vec3f(p * 3.0, 9.0)); // Along the arm that wiped it.
  let smear = 0.5 * noise(vec3f(wiped * vec2f(1.6, 9.0), 1.0)) * (0.5 + 0.35 * noise(vec3f(wiped * vec2f(3.0, 37.0), 2.0)) + 0.15 * noise(vec3f(wiped * vec2f(7.0, 110.0), 5.0)));
  light += sunlight() * 0.012 * smear * sunlit(s.at, n, s.clip.xy);
  // A shard is seen: a breath of green, and the dust of the break upon it.
  let shard = select(0.0, 1.0, thing.since >= 0.0) * (0.5 + hash(s.which.x));
  light += (around(s.at, n) * 0.035 + sunlight() * 0.010 * sunlit(s.at, n, s.clip.xy)) * vec3f(0.8, 1.0, 0.93) * shard;
  // The crack itself: a rough little cliff through the pane that throws the room's light about, here bright and there not.
  let wide = max(0.0016, fine);
  let cliff = (1.0 - smoothstep(wide * 0.6, wide * 1.6, s.uv.x)) * min(1.0, 0.0016 / wide * 1.8) * (0.35 + 0.9 * smoothstep(0.3, 0.75, noise(s.own * 23.0 + f32(s.which.x % 97u))));
  let white = min(1.0, max(cliff, select(0.0, crushed(s.own - thing.struck, n, fine), thing.since >= 0.0)));
  light += (around(s.at, n) + around(s.at, -n) + around(s.at, vec3f(0, 1, 0)) + sunlight() * 0.12 * sunlit(s.at, n, s.clip.xy)) * vec3f(0.90, 1.0, 0.98) * 0.75 * white;
  return vec4f(light, (1.0 - f - 0.035 - 0.075 * shard) * (1.0 - 0.75 * white));
}

struct Placed { @builtin(position) clip: vec4f, @location(0) at: vec3f, @location(1) normal: vec3f, @location(2) @interpolate(flat) which: u32 }
@vertex fn everywhere(@builtin(vertex_index) v: u32) -> Placed {
  let c = vec2f(f32(v & 1u) * 4.0 - 1.0, f32(v >> 1u) * 4.0 - 1.0);
  return Placed(vec4f(c, 0.0, 1.0), world.right.xyz * c.x * world.right.w + world.up.xyz * c.y * world.up.w - world.back.xyz, vec3f(0), 0u);
}
@fragment fn sky_light(p: Placed) -> @location(0) vec4f { 
  let way = normalize(p.at); let e = world.eye.xyz; // Where it leaves the storey: through a wall, there is the town.
  let gone = (select(vec2f(-4.2, -5.8), vec2f(6.0, 3.2), way.xz > vec2f(0)) - e.xz) / way.xz; let t = min(gone.x, gone.y); let y = e.y + way.y * t;
  return vec4f(select(shaft(world.eye.xyz, way), outside(way), y > -0.05 && (y < 3.1 || world.hole.w > 0.5) && world.eye.y > -0.5 && !past(world.eye.xyz + way * t)), 60.0);
}
// Bits fly by a formula of the time alone, so that they come back when it runs backwards.
@vertex fn bit(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Placed {
  let b = bits[i];
  let t = (world.step.x + world.step.y) / world.step.z - b.born;
  let none = Placed(vec4f(0, 0, -1, 1), vec3f(0), vec3f(0), 0u);
  if (b.size <= 0.0 || t < 0.0 || (b.kind == 1.0 && t > 0.25 + 0.6 * hash(i))) { return none; }
  const down = 4.905;
  let floor_ = b.size * 0.4 + 0.004;
  let h = max(b.at.y - floor_, 0.0);
  var lands = (b.speed.y + sqrt(b.speed.y * b.speed.y + 4.0 * down * h)) / (2.0 * down);
  let rests = b.at + b.speed * lands; if (rests.x < -4.24 || rests.x > 6.0 || rests.z < -5.8 || rests.z > 3.2) { lands = 60.0; } // Out through a wall, down to the street.
  let hop = 0.28 * sqrt(max(b.speed.y * b.speed.y + 4.0 * down * h, 0.0)) ; let hops = hop / down;
  var at = b.at + b.speed * min(t, lands); at.y = b.at.y + b.speed.y * min(t, lands) - down * min(t, lands) * min(t, lands);
  var speed = b.speed - vec3f(0, 2.0 * down * t, 0);
  if (t > lands) { let u = min(t - lands, hops); at += vec3f(b.speed.x, 0, b.speed.z) * 0.35 * u; at.y = floor_ + hop * u - down * u * u; speed = vec3f(b.speed.x * 0.35, hop - 2.0 * down * u, b.speed.z * 0.35); }
  if (b.kind == 1.0) {
    let side = normalize(cross(speed, world.eye.xyz - at)) * b.size;
    let tail = at - speed * 0.014;
    let ends = array<vec3f, 3>(at + side, at - side, tail);
    return Placed(world.clip * vec4f(ends[v], 1.0), ends[v], vec3f(t, 0, 0), i);
  }
  let a = hash(i) * 6.28 + min(t, lands + hops) * (hash(i * 5u) - 0.5) * 40.0;
  let n = normalize(vec3f(cos(a), select(sin(a * 1.7), 3.0, t > lands + hops) , sin(a)));
  let x = normalize(cross(n, vec3f(0.3, 0.1, 0.9)));
  let turn = f32(v) * 2.0944 + hash(i * 3u);
  let long_ = b.size * (0.5 + hash(i * 9u + v));
  let p = at + (x * cos(turn) + cross(n, x) * sin(turn)) * long_;
  return Placed(world.clip * vec4f(p, 1.0), p, n, i);
}
@fragment fn bit_light(p: Placed) -> @location(0) vec4f {
  let b = bits[p.which]; let far = distance(p.at, world.eye.xyz);
  if (b.kind == 1.0) { return vec4f(mix(vec3f(30.0, 22.0, 12.0), vec3f(12.0, 3.0, 0.5), min(p.normal.x * 2.0, 1.0)), far); }
  let n = select(-p.normal, p.normal, dot(p.normal, world.eye.xyz - p.at) > 0.0);
  let sun = sunlit(p.at, n, p.clip.xy);
  var light = b.colour * (around(p.at, n) + sunlight() * max(dot(n, world.sun.xyz), 0.0) * sun);
  if (b.kind == 2.0) { let r = reflect(normalize(p.at - world.eye.xyz), n); light = light * 0.5 + around(p.at, r) * 0.25 + sunlight() * 6.0 * sun * pow(max(dot(r, world.sun.xyz), 0.0), 40.0); }
  return vec4f(light * dimmed(p.at), far);
}
