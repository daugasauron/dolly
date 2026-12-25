fn storeys(h: House, part: u32) -> Solid {
  let half = h.at.zw;
  let tall = h.up.y;
  let s = h.up.w;
  let y = h.up.x;
  var a = vec2f(1.0);
  var from_ = 0.0;
  var to = 0.0;
  var shift = vec2f(0.0);
  let slim = h.how.x == 1.0 || h.how.x == 2.0;
  switch part {
    case 0u: {
      a = vec2f(1.0);
      from_ = -1.2;
      to = 0.35;
    } // the lot, its pavement
    case 1u: {
      a = vec2f(0.86);
      from_ = 0.35;
      to = min(tall, 4.0 + 5.0 * hash(s));
    } // the foot
    case 2u: {
      a = select(vec2f(0.60 + 0.20 * hash(s + 1.0), 0.60 + 0.20 * hash(s + 2.0)), vec2f(0.62), slim);
      shift = (vec2f(hash(s + 3.0), hash(s + 4.0)) - 0.5) * 0.12 * select(1.0, 0.0, slim);
      from_ = 0.35;
      to = tall * select(0.80, 0.72, slim);
    }
    case 3u: {
      a = select(vec2f(0.46, 0.44), vec2f(0.46), slim);
      from_ = tall * 0.6;
      to = tall * select(0.95, 0.90, slim);
    }
    case 4u: {
      a = select(vec2f(0.20, 0.26), vec2f(0.28), slim);
      from_ = tall * 0.8;
      to = tall;
    }
    default: {
      a = vec2f(0.0);
      from_ = tall;
      to = tall + select(0.0, 6.0 + tall * 0.16, tall > 34.0);
    }
  }
  var wide = half * a;
  if (part == 5u) {
    wide = vec2f(0.35 + min(tall, 90.0) * 0.003);
  }
  if (part > 0u && (tall < 0.5 || (part > 2u && tall < 16.0) || h.how.x > 2.5)) {
    return Solid(vec3f(0.0), vec3f(0.0));
  }
  let m = h.at.xy + shift * half;
  return Solid(vec3f(m.x - wide.x, y + from_, m.y - wide.y), vec3f(m.x + wide.x, y + max(to, from_), m.y + wide.y));
}

fn wall(vertex: u32, instance: u32, view: mat4x4f) -> Wall {
  let part = vertex / 36u;
  let face = (vertex % 36u) / 6u;
  let c = corner(vertex % 6u);
  let h = houses[instance];
  let b = storeys(h, part);
  let size = b.high - b.low;
  var q = vec3f(0.0);
  var n = vec3f(0.0);
  var span = vec2f(0.0);
  switch face {
    case 0u: {
      q = vec3f(c.x, 1.0, 1.0 - c.y);
      n = vec3f(0, 1, 0);
      span = size.xz;
    }
    case 1u: {
      q = vec3f(1.0 - c.x, 0.0, 1.0 - c.y);
      n = vec3f(0, -1, 0);
      span = size.xz;
    }
    case 2u: {
      q = vec3f(1.0, c.y, 1.0 - c.x);
      n = vec3f(1, 0, 0);
      span = size.zy;
    }
    case 3u: {
      q = vec3f(0.0, c.y, c.x);
      n = vec3f(-1, 0, 0);
      span = size.zy;
    }
    case 4u: {
      q = vec3f(c.x, c.y, 1.0);
      n = vec3f(0, 0, 1);
      span = size.xy;
    }
    default: {
      q = vec3f(1.0 - c.x, c.y, 0.0);
      n = vec3f(0, 0, -1);
      span = size.xy;
    }
  }
  var o: Wall;
  o.p = b.low + size * q;
  o.n = n;
  o.house = instance;
  o.part = part;
  o.on = c * span;
  o.span = span;
  o.place = view * vec4f(o.p, 1.0);
  return o;
}

@vertex fn wall_seen(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Wall {
  return wall(v, i, frame.view);
}

@vertex fn wall_mirrored(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Wall {
  return wall(v, i, frame.mirrored);
}

@vertex fn wall_shades(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> @builtin(position) vec4f {
  return wall(v, i, frame.sun_view).place;
}

// What a wall is built of. Each street has three of these clays.
fn stone(h: House) -> vec3f {
  if (h.how.x == SHADER) {
    return vec3f(0.035, 0.065, 0.085);
  }
  if (h.how.x == PROGRAM) {
    return vec3f(0.42, 0.31, 0.12);
  }
  let clay = u32(h.up.z * 8.0) + u32(hash(h.up.w + 7.0) * 2.999) * 3u;
  return mix(clays[clay % 8u] * (0.80 + 0.42 * hash(h.up.w + 8.0)), vec3f(0.07, 0.10, 0.13), glassy(h));
}

// How much of a house is glass: the highest are all of it.
fn glassy(h: House) -> f32 {
  if (h.how.x != 0.0) {
    return 0.6;
  }
  return smoothstep(0.42, 0.60, h.up.y / max(frame.chosen.y, 40.0)) * step(0.25, hash(h.up.w + 12.0));
}

// The light behind the windows: warm in houses of C, blue in those of shaders.
fn lamp(h: House) -> vec3f {
  if (h.how.x == SHADER) {
    return vec3f(0.38, 0.80, 1.0);
  }
  if (h.how.x == PROGRAM) {
    return vec3f(1.0, 0.74, 0.24);
  }
  return mix(vec3f(1.0, 0.62, 0.26), vec3f(1.0, 0.80, 0.52), hash(h.up.w + 10.0));
}

// How far a point of a wall is from the wall's edge.
fn to_edge(w: Wall) -> f32 {
  return min(min(w.on.x, w.span.x - w.on.x), min(w.on.y, w.span.y - w.on.y));
}

fn pavement(w: Wall, h: House) -> Look {
  let own = vec3f(0.115, 0.12, 0.13) * (0.8 + 0.4 * noise(w.p.xz * 0.7));
  if (w.n.y < 0.5 || h.up.y > 0.5) {
    return Look(own, vec3f(0.0), 0.0);
  }
  // An empty lot: only its edge is drawn, in light.
  let wide = max(fwidth(to_edge(w)) * 0.8, 0.22);
  let ink = select(vec3f(0.10, 0.28, 0.40), vec3f(0.55, 0.37, 0.11), h.how.y == WAITS);
  let line = 1.0 - smoothstep(wide, wide * 2.0, to_edge(w));
  return Look(own * 0.55, ink * line * (0.05 + 0.50 * frame.light.w) * min(1.0, 0.45 / wide), 0.0);
}

// Where nothing is to be built there are trees in rows, and lamps between them.
fn garden(w: Wall) -> Look {
  let night = frame.light.w;
  let cell = floor(w.p.xz / 5.2);
  let from_trunk = fract(w.p.xz / 5.2) - 0.5 + (vec2f(hash2(cell), hash2(cell + 7.0)) - 0.5) * 0.45;
  let tree = step(0.38, hash2(cell + 3.0)) * step(3.0, to_edge(w));
  let crown = 1.0 - smoothstep(0.30, 0.42, length(from_trunk));
  let shaded = 1.0 - smoothstep(0.40, 0.62, length(from_trunk + frame.sun.xz * 0.22));
  let grass = vec3f(0.050, 0.085, 0.030) * (0.7 + 0.6 * noise(w.p.xz * 0.5));
  let path = step(to_edge(w), 2.6) * step(1.2, to_edge(w));
  let leaves = vec3f(0.028, 0.075, 0.024) * (0.9 + dot(from_trunk, frame.sun.xz) * 2.0) * (0.7 + 0.7 * noise(w.p.xz * 2.7));
  var own = mix(mix(grass, vec3f(0.20, 0.17, 0.12), path), leaves, crown * tree);
  own *= 1.0 - 0.5 * tree * shaded * (1.0 - crown);
  let from_lamp = fract(w.p.xz / 13.0) - 0.5;
  let far = dot(from_lamp, from_lamp);
  return Look(own, vec3f(1.0, 0.72, 0.38) * (exp(-far * 260.0) * 1.6 + own * exp(-far * 26.0) * 5.0) * night, 0.0);
}

// Floors and windows. A house's windows are lit as its function is called.
// Far away several are drawn as one, so that they never flicker.
fn windows(w: Wall, h: House) -> Look {
  let high = w.p.y - h.up.x;
  let size = select(vec2f(1.5, 1.9), vec2f(1.05, 1.5), h.how.x == SHADER);
  let fine = max(fwidth(w.on.x) / size.x, fwidth(w.p.y) / size.y);
  let coarse = exp2(floor(max(log2(max(fine, 0.0001) * 2.6), 0.0)));
  let place = vec2f(w.on.x, high) / size / coarse;
  let q = fract(place);
  let glass = mix(0.45, 0.95, glassy(h));
  let gap = mix(vec2f(0.20, 0.26), vec2f(0.10, 0.09), glass);
  let blur = clamp(vec2f(fine / coarse), vec2f(0.02), vec2f(0.5));
  let across = smoothstep(gap - blur, gap + blur, q) * smoothstep(gap - blur, gap + blur, 1.0 - q);
  let pane = across.x * across.y;
  let side = abs(w.n.x) * 3.0 + w.n.z + 5.0;
  let who = hash2(floor(place) + vec2f(h.up.w * 37.0 + side * 17.0, h.up.w * 11.0 + coarse * 5.0));
  let share = 0.25 + 0.45 * h.how.z;
  let lit = smoothstep(0.98 - share, 1.02 - share, who) * (0.35 + 0.9 * hash(who * 91.0));
  let wall_ = stone(h) * (0.85 + 0.15 * step(0.5, fract(high / size.y)));
  let on = (0.10 + 0.90 * frame.light.w) * (0.7 + 0.8 * h.how.z);
  return Look(mix(wall_, vec3f(0.035, 0.045, 0.055), pane), lamp(h) * pane * lit * on * 1.25, pane * glass);
}

// Shops along the street, a red one now and then.
fn shops(w: Wall, h: House) -> vec3f {
  let high = w.p.y - h.up.x;
  let sign = step(0.8, hash(floor(w.on.x / 5.0) + h.up.w));
  let strip = smoothstep(0.7, 1.0, high) * (1.0 - smoothstep(2.0, 2.6, high));
  return mix(lamp(h), vec3f(1.0, 0.35, 0.30), sign) * strip * (0.15 + 1.35 * frame.light.w);
}

// The corners of a shader's house are lines of light.
fn corners(w: Wall, h: House) -> vec3f {
  let rim = min(w.on.x, w.span.x - w.on.x);
  let thick = max(fwidth(w.on.x), 0.16);
  let line = (1.0 - smoothstep(thick, thick * 2.0, rim)) * min(1.0, 0.3 / thick);
  return lamp(h) * line * (0.12 + 0.55 * frame.light.w + h.how.z * 0.8);
}

fn roof(w: Wall, h: House) -> Look {
  let kind = hash(h.up.w + 14.0);
  var deck = select(vec3f(0.13, 0.135, 0.14), vec3f(0.27, 0.11, 0.07), kind > 0.55);
  if (kind > 0.76) {
    deck = vec3f(0.06, 0.12, 0.03); // a garden up there
  }
  deck *= 0.7 + 0.5 * noise(w.p.xz * 1.3 + h.up.w);
  let machine = step(0.45, hash2(floor(w.on / 2.6) + h.up.w * 13.0)) * step(0.8, to_edge(w));
  deck = mix(deck, vec3f(0.24, 0.25, 0.26), machine * 0.5);
  let own = mix(stone(h) * 1.1, deck, smoothstep(0.3, 0.45, to_edge(w)));
  if (w.part != 4u || h.how.x == 0.0) {
    return Look(own, vec3f(0.0), 0.0);
  }
  return Look(own, lamp(h) * (0.25 + 0.5 * frame.light.w + 0.8 * h.how.z), 0.0);
}

// A mast with its red light, for whoever flies.
fn mast(w: Wall, h: House) -> Look {
  let blink = 2.0 + 4.0 * step(0.5, fract(frame.eye.w * 0.5 + h.up.w));
  return Look(vec3f(0.07), vec3f(1.0, 0.06, 0.03) * step(0.96, w.on.y / max(w.span.y, 0.1)) * blink * frame.light.w, 0.0);
}

// While it is compiled: raw below, and its last floors a frame in the workers' lamps.
fn scaffold(w: Wall, h: House) -> Look {
  let below = h.up.x + h.up.y - w.p.y;
  let beam = max(smoothstep(0.86, 0.95, fract(w.on.x / 3.0)), smoothstep(0.80, 0.92, fract((w.p.y - h.up.x) / 1.9)));
  let own = mix(vec3f(0.10, 0.095, 0.09), vec3f(0.30, 0.25, 0.18), beam);
  let work = exp(-below * 0.09) * (0.22 + 1.6 * beam) + 0.10 * beam;
  return Look(own, vec3f(1.0, 0.66, 0.26) * work * (0.8 + 0.2 * sin(frame.eye.w * 9.0 + h.up.w * 40.0)), 0.0);
}

// It does not compile.
fn burning(w: Wall, h: House) -> Look {
  let time = frame.eye.w;
  let flicker = 0.7 + 0.3 * sin(time * 13.0 + w.p.y * 0.7) * sin(time * 7.3 + w.p.x);
  let licks = noise(vec2f(w.on.x * 0.5, (w.p.y - h.up.x) * 0.35 - time * 3.0));
  return Look(stone(h) * 0.3, vec3f(1.0, 0.16, 0.03) * flicker * (0.25 + 1.6 * licks), 0.0);
}

fn look_of(w: Wall, h: House) -> Look {
  if (w.part == 0u) {
    if (h.how.y == GARDEN && w.n.y > 0.5) {
      return garden(w);
    }
    return pavement(w, h);
  }
  if (h.how.y == BUILT_NOW) {
    return scaffold(w, h);
  }
  if (h.how.y == BURNS) {
    return burning(w, h);
  }
  if (w.part == 5u) {
    return mast(w, h);
  }
  if (w.n.y > 0.5) {
    return roof(w, h);
  }
  var look = windows(w, h);
  if (w.part == 1u && w.p.y - h.up.x < 3.0) {
    look.shines += shops(w, h);
  }
  if (h.how.x != 0.0) {
    look.shines += corners(w, h);
  }
  if (h.how.y == WAITS) {
    look.shines *= 0.12;
  }
  return look;
}

// The sky's light, the sun's or the moon's, and what comes up from the streets.
fn daylight(w: Wall, h: House, seen: bool) -> vec3f {
  let high = max(w.p.y - h.up.x, 0.0);
  let night = frame.light.w;
  var direct = max(dot(w.n, frame.sun.xyz), 0.0) * frame.sun.w;
  if (seen && direct > 0.0 && w.part < 5u) {
    direct *= sunlit(w.p, w.n);
  }
  let street = glow_at(w.p.xz + w.n.xz * 6.0);
  let open = 1.0 - clamp(street.a, 0.0, 1.0) * 0.72 * exp(-high * 0.045);
  let around = sky(normalize(w.n + vec3f(0.0, 0.35, 0.0))) * (0.55 + 0.45 * w.n.y) * open * mix(0.9, 1.5, night);
  let warm = mix(vec3f(0.86, 0.66, 0.50), vec3f(1.0), night);
  return around * warm + frame.light.xyz * direct + street.rgb * exp(-high * 0.055) * select(2.6, 1.2, w.n.y > 0.5);
}

// Panes mirror the sky, and the sun in it.
fn mirrored(w: Wall, h: House) -> vec3f {
  let d = normalize(w.p - frame.eye.xyz);
  let r = reflect(d, w.n);
  let flat_on = 0.10 + 0.34 * glassy(h) * (1.0 - frame.light.w);
  let edge_on = 0.96 * pow(1.0 - max(dot(-d, w.n), 0.0), 5.0);
  let glare = pow(max(dot(r, frame.sun.xyz), 0.0), 60.0) * 5.0 * frame.sun.w;
  return (clouded(normalize(vec3f(r.x, abs(r.y) + 0.02, r.z))) + frame.light.xyz * glare) * (flat_on + edge_on);
}

// The house one is in has bright edges.
fn marked(w: Wall) -> vec3f {
  if (u32(frame.chosen.x) != w.house + 1u || w.part == 0u) {
    return vec3f(0.0);
  }
  let thick = max(fwidth(w.on.x + w.on.y), 0.25);
  return vec3f(1.0, 0.72, 0.22) * (0.10 + 1.6 * (1.0 - smoothstep(thick, thick * 2.0, to_edge(w))));
}

// All of a wall's light together.
fn wall_light(w: Wall, seen: bool) -> vec3f {
  let h = houses[w.house];
  let look = look_of(w, h);
  var c = look.own * daylight(w, h, seen) + look.shines;
  if (look.smooth_ > 0.01) {
    c += mirrored(w, h) * look.smooth_;
  }
  if (w.part > 0u) {
    c += vec3f(1.0, 0.66, 0.22) * done_wave(w.p.xz) * (0.2 + look.smooth_);
  }
  return (c + marked(w)) * h.how.w;
}

@fragment fn wall_lit(w: Wall) -> @location(0) vec4f {
  return vec4f(air(wall_light(w, true), w.p), 1.0);
}

@fragment fn wall_lit_mirrored(w: Wall) -> @location(0) vec4f {
  if (w.p.y < 0.0) {
    discard;
  }
  return vec4f(wall_light(w, false), 1.0);
}
