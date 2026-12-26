@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var depth: texture_depth_2d;
@group(0) @binding(2) var surface: texture_2d<f32>;
@group(0) @binding(3) var shadows: texture_depth_2d_array;
@group(0) @binding(4) var compare: sampler_comparison;
@group(0) @binding(5) var smoothly: sampler;
@group(0) @binding(6) var red: texture_3d<f32>;
@group(0) @binding(7) var green: texture_3d<f32>;
@group(0) @binding(8) var blue: texture_3d<f32>;
@group(0) @binding(9) var sunlit: texture_3d<f32>;
@group(0) @binding(10) var grains: texture_3d<f32>;
@group(0) @binding(11) var again: sampler;
@group(0) @binding(12) var air: texture_3d<f32>;
@group(0) @binding(13) var colour_out: texture_storage_2d<rgba16float, write>;
@group(0) @binding(14) var air_out: texture_storage_3d<rgba16float, write>;
@group(0) @binding(15) var air_before: texture_3d<f32>;
@group(0) @binding(16) var before: texture_2d<f32>; // the last frame, whole

@group(0) @binding(17) var<storage, read> looks: array<vec4f>; // of placed things: 256 of two, how many lamps, then those

@group(0) @binding(18) var hollow: texture_3d<f32>;
@group(0) @binding(19) var signs: texture_2d<f32>;
@group(0) @binding(20) var rays_out: texture_storage_2d<rgba16float, write>;
@group(0) @binding(21) var share_out: texture_storage_2d<rgba16float, write>;
@group(0) @binding(22) var aims: texture_2d<f32>; // which way a mirroring pixel's ray goes, and how rough it is there; less than nothing where there is none
// How far a place on a sign is from the edge of its letters, in the sheet's points (16 of a value's steps each), inside more than nothing.
fn lettered(at: vec2f, wide: f32) -> f32 { return (textureSampleLevel(signs, smoothly, at / vec2f(2048.0, 1152.0), 0.0).r * 255.0 - 128.0) / 16.0; }
fn sunward() -> vec3f { return frame.sun.xyz; }
fn now() -> f32 { return frame.eye.w; }
fn burning() -> f32 { return frame.state.x; }
fn morning() -> f32 { return frame.state.y; }
fn viewer() -> vec3f { return frame.eye.xyz; }
const AIR = vec3f(160, 90, 64);
const DEEP = 90.0;
fn air_depth(slice: f32) -> f32 { return DEEP * pow(slice, 2.0) + 0.15; }

fn world(at: vec2f, z: f32) -> vec3f {
  let p = frame.back * vec4f(at / frame.size.xy * vec2f(2, -2) + vec2f(-1, 1), z, 1);
  return p.xyz / p.w;
}
fn around(p: vec3f, n: vec3f) -> vec3f {
  let at = (p - frame.low.xyz) / (frame.probes.xyz * frame.low.w);
  let r = textureSampleLevel(red, smoothly, at, 0.0); let g = textureSampleLevel(green, smoothly, at, 0.0); let b = textureSampleLevel(blue, smoothly, at, 0.0);
  if (all(n == vec3f(0))) { return max(vec3f(r.w, g.w, b.w), vec3f(0)); }
  return vec3f(falls(r, n), falls(g, n), falls(b, n));
}
// The same from five places along the face: the grid's light is patchy until each place in it has had many turns, and the
// fewer it has had, the wider this looks.
fn spread(p: vec3f, face: vec3f, n: vec3f) -> vec3f {
  let wide = frame.low.w * clamp((1.0 - frame.probes.w) * 12.0, 0.35, 1.5);
  let a = normalize(cross(face, select(vec3f(0, 1, 0), vec3f(1, 0, 0), abs(face.y) > 0.7))) * wide; let b = cross(face, a);
  return (around(p, n) + around(p + a, n) + around(p - a, n) + around(p + b, n) + around(p - b, n)) * 0.2;
}
const SOFT = 0.045; // how much wider a shadow's edge is for each metre from what throws it
fn sunshine(p: vec3f, n: vec3f, spin: f32, taps: i32) -> f32 {
  for (var c = 0; c < 3; c++) {
    let texel = frame.reach[c] * 2.0 / frame.reach.w;
    let q = (frame.shadow[c] * vec4f(p + n * (texel * 1.6 + f32(c) * 0.03), 1)).xyz;
    if (any(abs(q.xy) > vec2f(0.97)) || q.z <= 0.0) { continue; }
    let at = q.xy * vec2f(0.5, -0.5) + 0.5;
    var sum = 0.0; let across = frame.reach[c] * 2.0;
    var wide = max(1.3 / frame.reach.w, 0.035 / across); var plane = vec2f(0);
    if (taps > 1) {
      // Soft by how far off what stands in the light is: a few looks for it, along the face's own plane.
      let m = frame.shadow[c]; let toward = max(dot(n, frame.sun.xyz), 0.12) * 240.0;
      plane = clamp(-vec2f(dot(vec3f(m[0].x, m[1].x, m[2].x), n), -dot(vec3f(m[0].y, m[1].y, m[2].y), n)) * frame.reach[c] * across / toward, vec2f(-0.6), vec2f(0.6)); // depth by a step across the map
      var off = 0.0; var found = 0.0; let look = 0.42 / across;
      for (var i = 0; i < 7; i++) {
        let r = sqrt((f32(i) + 0.5) / 7.0) * look; let a = f32(i) * 2.399963 + spin * 2.0 * PI; let d = vec2f(cos(a), sin(a)) * r;
        let there = textureLoad(shadows, vec2u(clamp(at + d, vec2f(0), vec2f(0.9999)) * frame.reach.w), c, 0) - q.z - dot(plane, d) - texel * 0.004;
        if (there > 0.0) { off += there * 240.0; found += 1.0; }
      }
      if (found > 0.0) { wide = max(wide, min(off / found * SOFT, 0.42) / across); }
    }
    for (var i = 0; i < taps; i++) {
      let r = sqrt((f32(i) + 0.5) / f32(taps)) * wide; let a = f32(i) * 2.399963 + spin * 2.0 * PI;
      let d = vec2f(cos(a), sin(a)) * r; sum += textureSampleCompareLevel(shadows, compare, at + d, c, q.z + texel * 0.004 + dot(plane, d));
    }
    return sum / f32(taps);
  }
  return textureSampleLevel(sunlit, smoothly, (p + n * frame.low.w * 0.5 - frame.low.xyz) / (frame.probes.xyz * frame.low.w), 0.0).r;
}

// The air between: light the dust in it sends to the eye, by slices along the view.
@compute @workgroup_size(4, 4, 4) fn breathe(@builtin(global_invocation_id) id: vec3u) {
  if (any(vec3f(id) >= AIR)) { return; }
  let turn = u32(frame.sun.w);
  let jitter = fract(dice(id.xy, id.z) + f32(turn % 64u) * 0.618034);
  let far = air_depth((f32(id.z) + jitter) / AIR.z);
  let at = (vec2f(id.xy) + 0.5) / AIR.xy;
  let way = normalize(world(at * frame.size.xy, 0.5) - frame.eye.xyz);
  let p = frame.eye.xyz + way * far;
  let sun = sunshine(p, vec3f(0), jitter, 1);
  let toward = dot(way, frame.sun.xyz);
  let g = 0.62; let phase = 0.25 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * toward, 1.5) + 0.12;
  let drift = textureSampleLevel(grains, again, p * 0.021 + vec3f(frame.eye.w * 0.006, 0, frame.eye.w * 0.01), 0.0).a * 0.6 + textureSampleLevel(grains, again, p * 0.09 - vec3f(0, frame.eye.w * 0.012, 0), 0.0).a * 0.4;
  let dust = haze(p, drift);
  let got = (shining() * sun * phase + around(p, vec3f(0)) * 0.9) * HAZE * dust;
  // The same place a frame ago.
  let q = frame.previous * vec4f(frame.eye.xyz + way * air_depth((f32(id.z) + 0.5) / AIR.z), 1);
  let was = vec3f(q.xy / q.w * vec2f(0.5, -0.5) + 0.5, (f32(id.z) + 0.5) / AIR.z);
  var keep = 0.92;
  if (q.w <= 0.0 || any(was.xy < vec2f(0)) || any(was.xy > vec2f(1)) || turn < 2u) { keep = 0.0; }
  textureStore(air_out, id, mix(vec4f(got, dust), textureSampleLevel(air_before, smoothly, was, 0.0), keep));
}

fn grain_on(p: vec3f, scale: vec3f, wide: f32) -> vec4f {
  return textureSampleLevel(grains, again, p * scale, log2(max(max(scale.x, scale.y) * wide * 45.0, 1.0)) * 0.8) - 0.5;
}
// What the water shows: a step along the ray at a time through the picture's depth, lit as it was a frame ago; the probes' light where the picture has nothing.
// How much of a ray from P is free of those who stand about: each an upright pill. SOFT is how wide the ray grows by the metre.
fn free(p: vec3f, way: vec3f, soft: f32) -> f32 {
  var open = 1.0; let flat = max(dot(way.xz, way.xz), 1e-5);
  for (var i = 549u; i < 573u; i++) {
    let one = looks[i]; if (one.w <= 0.0) { break; }
    let to = one.xz - p.xz; if (dot(to, to) > 900.0) { break; }
    let t = max(dot(to, way.xz) / flat, 0.0); let high = (p.y + way.y * t - one.y) / one.w; let k = one.w / 1.8;
    let wide = k * mix(0.13, 0.25, smoothstep(0.25, 0.45, high)) * (1.0 - smoothstep(0.80, 0.90, high) * 0.62); let blur = 0.02 + soft * t * sqrt(flat);
    open *= 1.0 - (1.0 - smoothstep(-blur, blur, length(way.xz * t - to) - wide)) * (1.0 - smoothstep(-0.5 * blur, 0.5 * blur, (high - 0.99) * one.w));
  }
  return open;
}
// Where the eye itself has walked, in what gives way: a sole and a heel, pressed in.
fn trodden(on: Matter, p: vec3f) -> Matter {
  var m = on;
  for (var i = 573u; i < 701u; i++) {
    let one = looks[i]; if (one.w <= 0.0) { break; }
    let d = p.xz - one.xy; if (dot(d, d) > 0.07) { continue; }
    let u = vec2f(d.x * cos(one.z) - d.y * sin(one.z), d.x * sin(one.z) + d.y * cos(one.z));
    let e = min(length((u - vec2f(0.0, 0.055)) / vec2f(0.054, 0.105)), length((u + vec2f(0.0, 0.095)) / vec2f(0.043, 0.055))) - 1.0 + 0.25 * (m.height - 0.5);
    let in_ = 1.0 - smoothstep(-0.15, 0.10, e); let wall = smoothstep(-0.45, -0.05, e) * (1.0 - smoothstep(0.0, 0.25, e)); let rim = smoothstep(0.05, 0.25, e) * (1.0 - smoothstep(0.3, 0.8, e));
    let out = normalize(d + vec2f(1e-4, 0.0)); m.face = normalize(m.face + vec3f(out.x, 0.0, out.y) * (0.55 * rim - 1.1 * wall));
    m.base *= 1.0 - 0.38 * in_; m.sun *= 1.0 - 0.55 * in_ * (0.4 + 0.6 * wall); m.height *= 1.0 - 0.7 * in_;
  }
  return m;
}
// The dark under the feet.
fn stood(p: vec3f) -> f32 {
  var open = 1.0;
  for (var i = 549u; i < 573u; i++) {
    let one = looks[i]; if (one.w <= 0.0) { break; }
    let to = (one.xz - p.xz) / one.w; let d = dot(to, to); if (d < 0.5 && abs(p.y - one.y) < 0.3) { open *= 1.0 - 0.80 * exp(-d * 90.0) - 0.15 * exp(-d * 12.0); }
  }
  return open;
}
// And how far off, or less than nothing where the picture shows nothing of it.
fn mirrored(p: vec3f, way: vec3f, spin: f32) -> vec4f {
  var far = 0.25; var last = 0.0;
  for (var i = 0; i < 40; i++) {
    let reach = far * (1.0 + 0.16 * spin);
    let q = p + way * reach;
    let c = frame.view * vec4f(q, 1);
    if (c.w <= 0.0) { break; }
    let uv = c.xy / c.w * vec2f(0.5, -0.5) + 0.5;
    if (any(uv < vec2f(0)) || any(uv > vec2f(1))) { break; }
    let there = textureLoad(depth, vec2u(uv * frame.size.xy), 0);
    let z = c.z / c.w;
    if (there > z && 0.05 / there > 0.05 / z - (reach - last) * 1.6 - 0.3) {
      var low = last; var high = reach;
      for (var k = 0; k < 5; k++) {
        let mid = (low + high) * 0.5; let m = frame.view * vec4f(p + way * mid, 1);
        if (textureLoad(depth, vec2u((m.xy / m.w * vec2f(0.5, -0.5) + 0.5) * frame.size.xy), 0) > m.z / m.w) { high = mid; } else { low = mid; }
      }
      let hit = p + way * high;
      let was = frame.previous * vec4f(hit, 1); let at = was.xy / was.w * vec2f(0.5, -0.5) + 0.5;
      let edge = min(min(at.x, 1.0 - at.x), min(at.y, 1.0 - at.y));
      return vec4f(mix(around(hit, -way) * 0.5, textureSampleLevel(before, smoothly, at, 0.0).rgb, smoothstep(0.0, 0.08, edge)), high);
    }
    last = reach; far *= 1.17;
  }
  if (way.y > 0.75) { return vec4f(sky(way, frame.sun.xyz), -1.0); }
  return vec4f(around(p + way * 6.0, -way) * 0.5, -1.0);
}
// The world by its own field, and what only the picture knows: those who walk there, and the light of what was drawn before.

var<private> turned: f32 = 1.0; // -1 on the car that comes the other way
@compute @workgroup_size(8, 8) fn shade(@builtin(global_invocation_id) id: vec3u) {
  if (any(vec2f(id.xy) >= frame.size.xy)) { return; }
  let at = vec2f(id.xy) + 0.5;
  let z = textureLoad(depth, id.xy, 0);
  let turn = u32(frame.sun.w);
  let spin = fract(52.9829189 * fract(dot(at + 5.588238 * f32(turn % 64u), vec2f(0.06711056, 0.00583715))));
  let way = normalize(world(at, 0.5) - frame.eye.xyz);
  var colour = sky(way, frame.sun.xyz) + shining() * select(60.0, 0.0, FISH) * smoothstep(0.99994, 0.99998, dot(way, frame.sun.xyz));
  var twice = 0.0; /* how much of the pixel is a mirror that brings the air of its whole way along */ var far = DEEP; var rays = vec4f(0, 0, 0, -1); var share = vec4f(0);
  if (z > 0.0) {
    let p = world(at, z);
    far = length(p - frame.eye.xyz);
    var look = textureLoad(surface, id.xy, 0);
    let plant = look.w < 0.002; let thing = !plant && look.w < 0.01; let along = look.z; if (plant || thing) { look = vec4f(look.xy, 0.0, 0.5); }
    let o = look.xy * 2.0 - 1.0;
    var n = vec3f(o.x, 1.0 - abs(o.x) - abs(o.y), o.y);
    if (n.y < 0.0) { n = vec3f((1.0 - abs(o.y)) * select(-1.0, 1.0, o.x >= 0.0), n.y, (1.0 - abs(o.x)) * select(-1.0, 1.0, o.y >= 0.0)); }
    n = normalize(n);
    let face = n;
    var m: Matter; stain = vec3f(1);
    if (plant) { m = Matter(mix(vec3f(0.07, 0.10, 0.025), vec3f(0.40, 0.42, 0.13), along) * mix(vec3f(1), vec3f(1.5, 1.05, 0.7), fract(p.x * 3.0 + p.z * 2.0) * 0.5), n, 0.5, 0.7, 0.04, 1.0, vec3f(0));
      if (SNOW) { // a bough: snow on it, or needles, the young ones at the twigs' tips paler
        if (along > 0.55) { m = Matter(vec3f(0.80, 0.85, 0.92) * (0.62 + 0.40 * (along - 0.55) / 0.45), n, 0.6, 0.75, 0.04, 1.0, vec3f(0)); }
        else if (along > 0.44) { m = Matter(mix(vec3f(0.10, 0.075, 0.045), vec3f(0.36, 0.29, 0.18), (along - 0.44) / 0.12), n, 0.7, 0.7, 0.04, 1.0, vec3f(0)); } // straw that stands out of the snow
        else { m = Matter(mix(vec3f(0.010, 0.024, 0.018), vec3f(0.060, 0.115, 0.070), along / 0.45) * mix(vec3f(1), vec3f(1.35, 1.05, 0.75), fract(p.x * 0.31 + p.z * 0.17)), n, 0.25 + along, 0.62, 0.04, 1.0, vec3f(0)); } }
      if (FISH) { let hue = 0.5 + 0.5 * sin(floor(p.x * 0.9) * 2.1 + floor(p.z * 0.7) * 1.3); m.base = mix(mix(vec3f(0.30, 0.10, 0.34), vec3f(0.42, 0.34, 0.06), smoothstep(0.35, 0.45, hue)), vec3f(0.50, 0.12, 0.10), smoothstep(0.72, 0.8, hue)) * (0.35 + 0.9 * along) + vec3f(0.25) * smoothstep(0.85, 1.0, along); } }
    else if (thing) {
      let one = u32(along * 255.0 + 0.5) * 2u; let c = looks[one]; let how = looks[one + 1u];
      m = Matter(c.rgb, n, 1.0, max(how.x, 0.05), max(how.y, 0.04), 1.0, c.rgb * c.a);
      if (TRACED && one == 454u) { let off = p.x - looks[702][select(1u, 0u, p.z > 80.0)]; let n = round(off / 19.0); m.glow = in_train(vec2f(off - n * 19.0, p.y - 11.35), i32(n)); }
      if (one == 464u && far < 12.0) { // skin: red where the blood is near, pores, a soft edge that light gets through
        let wide = far * frame.jitter.z; let blotch = grain_on(p, vec3f(5.0), wide).a; let pores = grain_on(p, vec3f(97.0), wide); let edge = 1.0 - clamp(-dot(n, way), 0.0, 1.0);
        m.base = m.base * mix(vec3f(0.93, 0.80, 0.74), vec3f(1.08, 0.98, 0.92), clamp(blotch + 0.5, 0.0, 1.0)) * (1.0 + 0.25 * pores.a) + vec3f(0.10, 0.018, 0.008) * edge * edge; m.face = bumped(n, pores.xyz, 0.10); m.rough = 0.46 + 0.2 * pores.a; }
      if (one >= 504u) { // a rising lantern: paper with a flame low inside, thin in the middle and dark where one sees along it
        let through = pow(clamp(-dot(n, way), 0.0, 1.0), 1.5); m.glow *= mix(0.14, 1.7, through) * (1.0 - 0.75 * clamp(n.y, -0.6, 1.0)); m.glow += vec3f(0.5, 0.42, 0.12) * through * through * c.a; }
    } else { m = matter(p, face, look.z, look.w, way, far, far * frame.jitter.z); }
    if (PRINTS.x < PRINTS.y && !thing && !plant && far < 30.0 && face.y > 0.6 && look.z >= PRINTS.x && look.z <= PRINTS.y) { m = trodden(m, p); }
    if (TRACED && thing && m.rough > 0.78 && far < 9.0) { // cloth: folds, and its weave from near
      let folds = grain_on(p, vec3f(2.1, 0.7, 2.1), far * frame.jitter.z); let weave = grain_on(p, vec3f(41.0), far * frame.jitter.z); let bend = folds.xyz * 0.30 + weave.xyz * 0.16; m.face = normalize(m.face - (bend - m.face * dot(bend, m.face))); m.base *= 0.86 + 0.5 * weave.a + 0.35 * folds.a;
    }
    var q_car = p - looks[512].yzw; var on_car = TRACED && thing && all(abs(q_car - vec3f(0, 0.8, 0)) < vec3f(0.95, 0.85, 2.35));
    if (TRACED && thing && !on_car) { q_car = (p - looks[701].xyz) * vec3f(-1, 1, -1); on_car = all(abs(q_car - vec3f(0, 0.8, 0)) < vec3f(0.95, 0.85, 2.35)); turned = -1.0; } // the other stands the other way round
    if (on_car) { m = of_car(m, p, q_car, way, u32(along * 255.0 + 0.5), far * frame.jitter.z); }
    n = m.face; let metal = select(0.0, smoothstep(0.2, 0.7, m.mirror), thing); let base = m.base * (1.0 - metal); let tint = mix(vec3f(1), m.base, metal);
    var lamps = vec3f(0); var glints = vec3f(0);
    var bare = 1.0; var under = 1.0; if (face.y > 0.8 && !thing) { under = stood(p); if (RAIN) { bare = free(p, reflect(way, normalize(vec3f(n.x * 0.35, 1.0, n.z * 0.35))), 0.05); } }
    for (var i = 0u; i < u32(looks[512].x); i++) { let l = looks[513u + i * 2u]; let to = l.xyz - p; let far2 = dot(to, to); if (far2 > l.w * l.w * 1.1) {
      let long = sqrt(far2); let toward = to / long; let kept = looks[514u + i * 2u]; if (kept.a < 0.0 && (on_car || (p.z - l.z) * (kept.a * 2.0 + 3.0) > 0.9)) { continue; } let falls_by = length(to.xz) / max(to.y, 0.01); // a lantern's own foot is in the shadow of its plate
      let light = kept.rgb / far2 * select(1.0, smoothstep(0.04, 0.38, falls_by), kept.a > 0.5 && to.y > 0.0) * select(1.0, smoothstep(0.80, 0.97, select(-toward.z, toward.z, kept.a > 2.5) - 0.10 * abs(toward.y + 0.04)), kept.a > 1.5); /* or it is a beam along the street */ let falls = dot(n, toward);
      lamps += light * (0.12 + 0.88 * max(falls, 0.0));
      // One who stands before a light has a thin edge of it.
      if (thing) { glints += 8.0 * light * pow(1.0 - clamp(dot(n, -way), 0.0, 1.0), 3.0) * pow(max(dot(toward, way), 0.0), 3.0); }
      // What a wet or polished thing shows of it: a streak towards the eye. A lamp is a ball, not a point, which widens it, and still water is never quite still.
      let mid = normalize(toward - way); let across = max(dot(toward, mid), 0.05); let sharp = select(max(m.rough * m.rough, 0.03), 0.03 + 0.3 * m.rough * m.rough, RAIN && face.y > 0.8); let wide = min(sharp + 0.5 * l.w / long, 1.0);
      let peak = pow(max(dot(n, mid), 0.0), 2.0) * (wide * wide - 1.0) + 1.0;
      glints += 14.0 * light * max(falls, 0.0) * sharp * sharp / (peak * peak) * 0.25 / (across * across) * (m.mirror + (1.0 - m.mirror) * pow(1.0 - across, 5.0));
    } }
    // What the near surroundings hide: the horizon to both sides of two lines through the pixel.
    var open = 0.0;
    let view = -way;
    let reach = min(1.1 * frame.size.y / max(far, 0.3), frame.size.y * 0.2);
    for (var i = 0; i < 2; i++) {
      let a = (f32(i) + spin) * PI * 0.5; let line = vec2f(cos(a), sin(a));
      for (var side = -1.0; side < 2.0; side += 2.0) {
        var most = 0.0;
        for (var s = 0; s < 4; s++) {
          let t = (f32(s) + fract(spin * 7.0 + 0.3)) / 4.0;
          let q = at + line * side * (t * t * reach + 1.5);
          if (any(q < vec2f(0)) || any(q >= frame.size.xy)) { break; }
          let there = textureLoad(depth, vec2u(q), 0);
          if (there <= 0.0) { continue; }
          let to = world(floor(q) + 0.5, there) - p; let long = length(to);
          most = max(most, dot(to / long, face) * clamp(1.6 - long / 1.3, 0.0, 1.0));
        }
        open += 1.0 - most * most;
      }
    }
    open = open / 4.0 * mix(0.72, 1.0, smoothstep(0.2, 0.6, m.height));
    let hidden = vec3f(open) / (vec3f(open) + (1.0 - open) * (1.0 - base * 0.75)); // light goes on bouncing in a pale hollow
    var lit = max(dot(n, frame.sun.xyz), 0.0) * smoothstep(-0.05, 0.12, dot(face, frame.sun.xyz));
    if (plant) { lit = select(0.35 + 0.4 * along, select(0.22 + 0.45 * lit, 0.10 + 0.88 * lit, along > 0.55), SNOW); } // light goes through a blade
    var sun = 0.0;
    if (lit > 0.0) { sun = sunshine(p, face, spin, 8) * m.sun; }
    let fill = spread(p + face * frame.low.w * 0.55, face, n);
    let half_way = normalize(view + frame.sun.xyz);
    let nh = max(dot(n, half_way), 0.0); let a2 = pow(m.rough, 4.0); let d = nh * nh * (a2 - 1.0) + 1.0;
    let shine = a2 / (PI * d * d) * 0.25 * (m.mirror + (1.0 - m.mirror) * pow(1.0 - max(dot(view, half_way), 0.0), 5.0));
    let edge = m.mirror + (1.0 - m.mirror) * pow(1.0 - max(dot(view, n), 0.0), 5.0) * (1.0 - m.rough * 0.8);
    var seen = vec3f(0);
    if (m.rough < select(GLOSSY, max(GLOSSY, 0.3), thing)) { // one ray, turned by the roughness; the frames before it make it many
      let a = spin * 2.0 * PI; let r = m.rough * m.rough * sqrt(fract(spin * 13.0) / (1.02 - fract(spin * 13.0)));
      let bent = normalize(n + vec3f(cos(a), 0.0, sin(a)) * min(r, 0.7) * 0.6);
      var back = reflect(way, bent); let low_ = dot(back, face); if (low_ < 0.02) { back = normalize(back + face * (0.04 - 2.0 * low_)); }
      rays = vec4f(back, m.rough * m.rough); share = vec4f(mix(open, 1.0, 0.5) * edge * bare * under * tint, m.rough);
    } else { seen = around(p + face * frame.low.w * 0.55, reflect(way, n)) * open * 0.7; }
    colour = base * (shining() * stain * lit * sun + fill * hidden * under + lamps * open * under) + (shining() * stain * lit * sun * shine * PI + (glints * open + seen * edge) * bare * under) * tint + m.glow * bare * under;
  }
  // Standing water: a mirror at one height, over what lies under it.
  let fall = (WATER - frame.eye.y) / way.y;
  if (way.y < 0.0 && fall > 0.0 && fall < far) {
    let p = frame.eye.xyz + way * fall;
    let deep = far - fall;
    let wide = fall * frame.jitter.z * 2.0 / max(-way.y, 0.05);
    let calm = exp(-wide * 6.0);
    let ripple = (textureSampleLevel(grains, again, vec3f(p.x * 0.33, frame.eye.w * 0.035, p.z * 0.33), 0.0).xz - 0.5) * 0.020 + (textureSampleLevel(grains, again, vec3f(p.x * 1.4, frame.eye.w * 0.11, p.z * 1.4), 0.0).xz - 0.5) * 0.012 * calm;
    let n = normalize(vec3f(ripple.x, 1.0, ripple.y));
    let back = reflect(way, n);
    let gleam = 0.02 + 0.98 * pow(1.0 - max(dot(-way, n), 0.0), 5.0);
    colour = mix(colour, vec3f(0.10, 0.075, 0.045) * around(p + vec3f(0, 0.3, 0), vec3f(0, 1, 0)), 1.0 - exp(-deep * 2.2)) * (1.0 - gleam) * 0.8; rays = vec4f(back, 0.0); share = vec4f(vec3f(gleam), 0.0);
    far = fall; if (GLANCES) { twice = gleam; }
  }
  // Through the air.
  let slice = sqrt(clamp((far - 0.15) / DEEP, 0.0, 1.0));
  let mist = textureSampleLevel(air, smoothly, vec3f(at / frame.size.xy, slice), 0.0);
  textureStore(colour_out, id.xy, vec4f(colour * mist.a + mist.rgb * (1.0 - twice), 1));
  textureStore(rays_out, id.xy, rays); textureStore(share_out, id.xy, vec4f(share.rgb * select(mist.a, 1.0, twice > 0.0), share.a));
}


// The rays of what shines, one to a cell of pixels.
@compute @workgroup_size(8, 8) fn reflect_(@builtin(global_invocation_id) id: vec3u) {
  let cells = vec2u(frame.size.xy) / u32(CELL); if (any(id.xy >= cells)) { return; }
  let turn = u32(frame.sun.w); let pixel = id.xy * u32(CELL) + vec2u(cell_turn(turn)); let aim = textureLoad(aims, pixel, 0);
  if (aim.w < 0.0) { textureStore(rays_out, id.xy, vec4f(0, 0, 0, -9)); return; }
  let at = vec2f(pixel) + 0.5; let spin = fract(52.9829189 * fract(dot(at + 5.588238 * f32(turn % 64u), vec2f(0.06711056, 0.00583715))));
  let z = textureLoad(depth, pixel, 0); var p = world(at, max(z, 1e-6)); let look = textureLoad(surface, pixel, 0).xy * 2.0 - 1.0;
  var face = vec3f(look.x, 1.0 - abs(look.x) - abs(look.y), look.y); if (face.y < 0.0) { face = vec3f((1.0 - abs(look.y)) * select(-1.0, 1.0, look.x >= 0.0), face.y, (1.0 - abs(look.x)) * select(-1.0, 1.0, look.y >= 0.0)); }
  face = normalize(face);
  let way = normalize(world(at, 0.5) - frame.eye.xyz); let fall = (WATER - frame.eye.y) / way.y;
  if (way.y < 0.0 && fall > 0.0 && (z <= 0.0 || fall < length(p - frame.eye.xyz))) { p = frame.eye.xyz + way * fall; } else { p += face * 0.02; }
  let to = normalize(aim.xyz);
  // What the picture has, and behind that what a ray through the world meets; that is asked at this one place, for the compiler copies it out at each.
  let shown = mirrored(p, to, spin); var got = shown;
  if (TRACED || (GLANCES && shown.w <= 0.0)) {
    let real = struck(p, to, select(aim.w, 0.0, GLANCES), dot(to, face)); let far = select(real.w, 1e6, real.w < 0.0);
    if (GLANCES) { // still water: what the picture has is seen through its air already, what it hasn't gets it here
      let long = min(length(p - frame.eye.xyz) + abs(real.w), DEEP); let mist = textureSampleLevel(air, smoothly, vec3f(at / frame.size.xy, sqrt(clamp((long - 0.15) / DEEP, 0.0, 1.0))), 0.0); got = vec4f(real.rgb * mist.a + mist.rgb, real.w);
    } else if (!(shown.w > 0.0 && (shown.w < far * 0.93 - 0.25 || abs(shown.w - far) < 0.03 * far + 0.05))) { got = real; }
  }
  textureStore(rays_out, id.xy, min(got, vec4f(40.0, 40.0, 40.0, 1000.0)));
}
