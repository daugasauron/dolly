@vertex fn ground_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Flat {
  // The land's top and its four walls down to the water.
  let c = corner(v % 6u);
  let face = v / 6u;
  let land = frame.lands[i];
  let s = 1.0;
  var p = vec3f((c.x * 2.0 - 1.0) * s, 0.0, (1.0 - c.y * 2.0) * s);
  switch face {
    case 1u: {
      p = vec3f(s, -7.0 * (1.0 - c.y), (1.0 - c.x * 2.0) * s);
    }
    case 2u: {
      p = vec3f(-s, -7.0 * (1.0 - c.y), (c.x * 2.0 - 1.0) * s);
    }
    case 3u: {
      p = vec3f((c.x * 2.0 - 1.0) * s, -7.0 * (1.0 - c.y), s);
    }
    case 4u: {
      p = vec3f((1.0 - c.x * 2.0) * s, -7.0 * (1.0 - c.y), -s);
    }
    default: {
    }
  }
  p = vec3f(land.x + p.x * land.z, p.y, land.y + p.z * land.w);
  var o: Flat;
  o.p = p;
  o.i = face;
  o.on = c;
  o.place = frame.view * vec4f(p, 1.0);
  return o;
}

// What light lies on level ground: the sky's, the sun's, the city's own.
fn on_ground(p: vec3f) -> vec3f {
  let night = frame.light.w;
  let around = glow_at(p.xz);
  let open = 1.0 - clamp(around.a, 0.0, 1.0) * 0.5;
  let sun = frame.light.xyz * frame.sun.w * frame.sun.y * sunlit(p, vec3f(0, 1, 0));
  return sky(vec3f(0, 1, 0)) * open * mix(0.9, 1.6, night) + sun + around.rgb * 4.2;
}

@fragment fn ground_lit(f: Flat) -> @location(0) vec4f {
  if (f.i > 0u) { // the quay's wall, in courses of stone
    let course = 0.6 + 0.4 * step(0.06, fract(f.p.y * 0.5));
    let lamps = vec3f(1.0, 0.65, 0.3) * exp(-abs(f.p.y + 0.6) * 3.0) * step(0.82, fract((f.p.x + f.p.z) / 9.0)) * frame.light.w;
    return vec4f(air(vec3f(0.16, 0.15, 0.14) * course * (sky(vec3f(0, 0.4, 0)) + glow_at(f.p.xz).rgb * 1.5) + lamps, f.p), 1.0);
  }
  let own = vec3f(0.060, 0.062, 0.068) * (0.8 + 0.4 * noise(f.p.xz * 0.35));
  return vec4f(air(own * on_ground(f.p), f.p), 1.0);
}

@vertex fn road_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Flat {
  let r = roads[i];
  let c = corner(v);
  let way = r.a.zw - r.a.xy;
  let long = length(way);
  let along = way / max(long, 0.001);
  let p = r.a.xy + along * long * c.x + vec2f(-along.y, along.x) * (c.y * 2.0 - 1.0) * r.b.x;
  var o: Flat;
  o.p = vec3f(p.x, 0.10 + r.b.w, p.y);
  o.on = vec2f(c.x * long, (c.y * 2.0 - 1.0) * r.b.x);
  o.i = i;
  o.place = frame.view * vec4f(o.p, 1.0);
  return o;
}

// White lines between the lanes, and stripes to cross at.
fn paint(f: Flat, r: Road) -> f32 {
  let half = r.b.x;
  let lanes = max(r.b.y, 1.0);
  let lane = half * 2.0 / lanes;
  let middle = abs(f.on.y);
  let end = min(f.on.x, length(r.a.zw - r.a.xy) - f.on.x);
  let fine = max(fwidth(f.on.y), 0.02);
  let to_line = abs(fract((f.on.y + half) / lane + 0.5) - 0.5) * lane;
  let dashes = (1.0 - smoothstep(0.16, 0.16 + fine, to_line)) * step(0.5, fract(f.on.x / 9.0)) * step(1.5, half - middle);
  let double_ = (1.0 - smoothstep(0.2, 0.2 + fine, abs(middle - 0.4))) * step(3.5, lanes);
  let stripes = step(end, 5.0) * step(1.2, end) * step(0.5, fract(f.on.y / 1.8)) * step(2.5, lanes);
  return clamp(max(dashes + double_, stripes), 0.0, 1.0) * min(1.0, 0.35 / fine);
}

// A lamp every so often at both sides, and its pool of light.
fn street_lamps(f: Flat, r: Road) -> vec3f {
  let every = 22.0;
  let from_lamp = vec2f((fract(f.on.x / every) - 0.5) * every, r.b.x - abs(f.on.y));
  return vec3f(1.0, 0.62, 0.28) * exp(-dot(from_lamp, from_lamp) * 0.018) * 3.4 * frame.light.w;
}

// A row of cars in each lane: white lights toward one, red ones from one.
fn cars(f: Flat, r: Road) -> vec3f {
  let speed = 13.0;
  let apart = 17.0;
  let many = 0.35;
  let lane = r.b.x * 2.0 / max(r.b.y, 1.0);
  let way = select(-1.0, 1.0, f.on.y > 0.0);
  let row = floor(abs(f.on.y) / lane);
  let road = f32(f.i) * 7.0 + row + way;
  let along = f.on.x * way - frame.eye.w * speed * (1.0 + 0.4 * hash(road)) + hash(road * 3.0) * 300.0;
  let there = step(1.0 - many, hash2(vec2f(floor(along / apart), road)));
  let on = fract(along / apart) * apart;
  let beside = abs(f.on.y) - (row + 0.5) * lane;
  let soft = max(fwidth(f.on.y), 0.25);
  let narrow = exp(-beside * beside / (0.5 + soft * soft));
  let leaves = dot(f.p.xz - frame.eye.xz, r.a.zw - r.a.xy) * way > 0.0;
  let lamps = select(vec3f(2.0, 1.84, 1.5), vec3f(1.4, 0.07, 0.03), leaves) * exp(-(on - 4.0) * (on - 4.0) * 0.5);
  let beam = vec3f(0.09, 0.085, 0.07) * smoothstep(3.0, 5.0, on) * exp(-max(on - 5.0, 0.0) * 0.35);
  return there * narrow * (lamps + beam) * (0.10 + 0.9 * frame.light.w);
}

@fragment fn road_lit(f: Flat) -> @location(0) vec4f {
  let r = roads[f.i];
  let asphalt = vec3f(0.050, 0.052, 0.058) * (0.85 + 0.3 * noise(f.p.xz * 0.9));
  let own = mix(asphalt, vec3f(0.42, 0.41, 0.36), paint(f, r));
  let c = own * (on_ground(f.p) + street_lamps(f, r)) + cars(f, r) + vec3f(1.0, 0.66, 0.22) * done_wave(f.p.xz) * 0.55;
  return vec4f(air(c, f.p), 1.0);
}
