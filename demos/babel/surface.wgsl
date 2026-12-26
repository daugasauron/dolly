// What things are made of, and the light that falls on them; before light.wgsl and room.wgsl, which say what word(i) of the grid is.
const PLAIN = 0u; const WALL = 1u; const CARPET = 2u; const OAK = 3u; const DARK_PLASTIC = 4u; const MONITOR = 5u; const PAINTED = 6u; const GLASS = 7u;
const TILE = 8u; const SLAT = 9u; const MUG = 10u; const KEYS = 11u; const FABRIC = 12u; const HAND = 13u; const STEEL = 14u; const ASH = 15u; const GRIP = 16u;
const PANEL = 17u; const SHIRT = 18u; const STUD = 19u; const RED = 20u; const LEAF = 21u; const SHEET = 22u; const BOOK = 23u; const LACQUER = 24u; const BRICKS = 33u; const CONCRETE = 34u;
const CABLE = 29u; const DOTS = 30u; const DESK = 31u; const PLATE = 32u; const DRAWING = 25u; const BOARD = 26u; const CLOCK = 27u; const POSTER = 28u;
struct Surface { colour: vec3f, glow: vec3f, rough: f32, shine: f32, normal: vec3f }
fn lamp_on(k: i32, at: vec3f, n: vec3f) -> vec3f { // A small panel that looks down; w of its place how wide it is.
  let l = world.lamp[k];
  if (l.colour.w <= 0.0) { return vec3f(0); }
  let d = l.at.xyz - at;
  let far = dot(d, d) + l.at.w * l.at.w;
  let way = d / sqrt(far);
  return l.colour.xyz * max(dot(way, n), 0.0) * max(way.y, 0.0) / far;
}
// Letters from afar: short strokes in rows.
fn written(p: vec2f, line: f32) -> f32 {
  let row = floor(p.y / line);
  let q = vec2f(p.x / (line * 0.52), fract(p.y / line));
  let word_ = hash(u32(i32(floor(q.x / 5.0 + hash(u32(i32(row) + 999)) * 3.0)) + 4000) * 17u + u32(i32(row) + 999) * 7919u);
  let c = u32(i32(floor(q.x)) + 5000) * 73u + u32(i32(row) + 999) * 911u;
  let f = vec2f(fract(q.x), q.y);
  if (word_ < 0.22 || f.x > 0.80 || f.y < 0.22 || f.y > 0.80) { return 0.0; }
  let stroke = vec2u(u32(f.x * 3.7), u32((f.y - 0.22) * 8.0));
  return step(0.42, hash(c * 5u + stroke.x + stroke.y * 3u));
}
// A figure, three by five points: F across and down it, from 0 to 1.
fn figure(d: u32, f: vec2f) -> f32 {
  const shapes = array<u32, 12>(31599u, 18724u, 29671u, 31207u, 18925u, 31183u, 31695u, 18727u, 31727u, 31215u, 448u, 8192u);
  if (any(f < vec2f(0)) || any(f >= vec2f(1))) { return 0.0; }
  return f32((shapes[d] >> (u32(f.y * 5.0) * 3u + u32(f.x * 3.0))) & 1u);
}
fn monitor(uv: vec2f, thing: Thing, detail: f32) -> vec3f {
  let t = world.eye.w;
  let gone = world.step.x / world.step.z - thing.since; // Seconds since it was struck.
  var c = vec3f(0.80, 0.83, 0.87);
  let p = uv * vec2f(160.0, 90.0);
  if (detail > 0.0) {
    if (p.y < 5.0) { c = vec3f(0.05, 0.22, 0.14); c += 0.6 * written(p - vec2f(3.0, 1.2), 2.6) * step(3.0, p.x) * step(p.x, 60.0); }
    else if (p.y < 11.0) { c = vec3f(0.72, 0.75, 0.76); let k = fract(p.x / 7.0); if (k > 0.25 && k < 0.7 && p.y > 6.6 && p.y < 9.4) { c = mix(c, vec3f(0.10, 0.35, 0.30) * (0.5 + hash(u32(p.x / 7.0))), 0.75); } }
    else if (p.x > 104.0 && p.y > 20.0 && p.y < 66.0 && p.x < 154.0) {
      // A chart that has only ever gone one way.
      let q = (p - vec2f(108.0, 24.0)) / vec2f(42.0, 38.0);
      c = vec3f(0.93, 0.94, 0.95);
      let bar = floor(q.x * 9.0); let high = 0.86 - 0.085 * bar + 0.05 * hash(u32(bar) + 5u);
      if (q.x > 0.0 && q.x < 1.0 && q.y < 1.0 && 1.0 - q.y < high && fract(q.x * 9.0) > 0.25) { c = mix(vec3f(0.12, 0.42, 0.36), vec3f(0.78, 0.16, 0.10), bar / 9.0); }
    } else {
      let cell = vec2f(floor(p.x / 16.0), floor((p.y - 11.0) / 4.0));
      let f = vec2f(fract(p.x / 16.0), fract((p.y - 11.0) / 4.0));
      if (f.x < 0.02 || f.y < 0.06) { c *= 0.80; }
      if (cell.y < 1.0 || cell.x < 1.0) { c *= vec3f(0.86, 0.90, 0.88); }
      let id = u32(cell.x) + u32(cell.y) * 31u;
      if (cell.x < 1.0) { c = mix(c, vec3f(0.08), 0.8 * written(vec2f(p.x - 1.0, p.y - 11.0), 4.0) * step(p.x, 13.0)); }
      else if (hash(id) > 0.18) {
        // Right-aligned, a comma before the last three; what is lost is red, with a stroke before it.
        let place = (15.0 - f.x * 16.0) / 1.9; let n = u32(max(place, 0.0));
        let digits = 3u + u32(hash(id + 9u) * 4.0); let lost = hash(id + 77u) > 0.62;
        var g = vec2f(1.0 - fract(place) * 1.32, (f.y - 0.22) / 0.60);
        if (place >= 0.0 && (n < digits || (n == digits && lost))) {
          let d = select(u32(hash(id * 13u + n + u32(step(0.996, hash(id + u32(t * 2.0) * 57u)) * t)) * 9.99), 10u, n == digits);
          c = mix(c, select(vec3f(0.06), vec3f(0.72, 0.03, 0.02), lost), 0.92 * figure(d, g));
        }
      }
      if (cell.x == 4.0 && cell.y == 11.0) { c = mix(c, vec3f(0.12, 0.50, 0.35), step(0.94, max(abs(f.x - 0.5), abs(f.y - 0.5)) * 2.0)); }
    }
  }
  var much = 1.0;
  if (thing.since >= 0.0 && gone >= 0.0) {
    // Struck: ink runs from the place, lines stand across, it flickers, and is dark.
    let from_ = distance(uv * vec2f(1.0, 0.56), thing.struck.xy * vec2f(1.0, 0.56));
    let ragged = from_ + 0.09 * noise(vec3f(uv * 9.0, 1.0)) + 0.03 * noise(vec3f(uv * 40.0, 2.0));
    let ink = 0.05 + 0.30 * (1.0 - exp(-gone * 2.2));
    let line = hash(u32(uv.x * 260.0) * 7u + u32(gone * 11.0));
    if (line > 0.90) { c = mix(c, vec3f(hash(u32(uv.x * 260.0)), hash(u32(uv.x * 260.0) + 9u), hash(u32(uv.x * 260.0) + 19u)) * 1.6, 0.9); }
    if (hash(u32(uv.y * 60.0) + u32(gone * 17.0) * 911u) > 0.93) { c = c.brg * 0.5; }
    c *= smoothstep(ink - 0.02, ink + 0.02, ragged);
    c += vec3f(0.35, 0.15, 0.9) * exp(-pow((ragged - ink) * 45.0, 2.0)) * 0.5;
    much = select(0.0, 1.0, gone < 0.35 || hash(u32(gone * 23.0)) > 0.35 + gone * 0.45) * step(gone, 1.5);
  }
  return pow(c, vec3f(2.2)) * 2.6 * much;
}
fn stroke_to(p: vec2f, a: vec2f, b: vec2f) -> f32 { let d = b - a; return distance(p, a + d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0)); }
// Wax crayon by somebody of five: the sun, the house, one large and one small, holding hands.
fn drawing(uv: vec2f, paper: vec3f) -> vec3f {
  let p = vec2f(uv.x * 10.0, uv.y * 14.5) + (vec2f(noise(vec3f(uv * 9.0, 4.0)), noise(vec3f(uv * 9.0, 8.0))) - 0.5) * 0.45;
  let wax = 0.45 + 0.55 * step(0.36, noise(vec3f(p * 6.0, 1.0)));
  var c = paper;
  let grass = 11.6 + 0.25 * sin(p.x * 9.0); if (p.y > grass && p.y < 13.6) { c = mix(c, vec3f(0.12, 0.46, 0.08), wax * step(0.3, fract(p.x * 1.7 + p.y * 0.6))); }
  let sun = distance(p, vec2f(1.3, 1.7)); let ray = abs(fract(atan2(p.y - 1.7, p.x - 1.3) * 1.75) - 0.5);
  if (sun < 1.1 || (sun > 1.4 && sun < 2.4 && ray < 0.14)) { c = mix(c, vec3f(0.98, 0.70, 0.03), wax); }
  let wall = max(abs(p.x - 7.2) - 1.7, abs(p.y - 9.7) - 1.8); if (wall < 0.0) { c = mix(c, vec3f(0.80, 0.12, 0.07), wax * step(0.35, fract(p.x * 1.9 - p.y * 0.5))); }
  if (abs(wall) < 0.10) { c = vec3f(0.35, 0.05, 0.03); }
  if (p.y > 5.6 && p.y < 7.9 && abs(p.x - 7.2) < (p.y - 5.6) * 0.95) { c = mix(c, vec3f(0.10, 0.18, 0.60), wax); }
  if (abs(p.x - 7.2) < 0.45 && p.y > 9.9 && p.y < 11.5) { c = vec3f(0.30, 0.17, 0.05); }
  var ink = 9.0;
  for (var k = 0; k < 2; k++) {
    let x = 1.7 + 2.1 * f32(k); let h = 5.0 - 2.1 * f32(k); let foot = 11.7; let r = 0.17 * h;
    ink = min(ink, abs(distance(p, vec2f(x, foot - h + r)) - r)); ink = min(ink, stroke_to(p, vec2f(x, foot - h + 2.0 * r), vec2f(x, foot - h * 0.36)));
    ink = min(ink, stroke_to(p, vec2f(x, foot - h * 0.36), vec2f(x - 0.12 * h, foot))); ink = min(ink, stroke_to(p, vec2f(x, foot - h * 0.36), vec2f(x + 0.12 * h, foot)));
    ink = min(ink, stroke_to(p, vec2f(x, foot - h * 0.56), vec2f(x + (0.5 - f32(k)) * 1.9, 9.9))); ink = min(ink, stroke_to(p, vec2f(x, foot - h * 0.56), vec2f(x - (0.5 - f32(k)) * 1.5, 9.1 - 0.6 * f32(k))));
  }
  if (ink < 0.11) { c = mix(c, vec3f(0.06, 0.05, 0.09), wax); }
  let q = (p - vec2f(4.6, 3.2)) * vec2f(1.0, -1.0); let heart = pow(dot(q, q) - 0.55, 3.0) - q.x * q.x * q.y * q.y * q.y * 1.6; if (heart < 0.0) { c = mix(c, vec3f(0.85, 0.05, 0.16), wax); }
  return c;
}
// A hurried hand: how far P is from the pen's line, in rows LINE high.
fn scrawl(p: vec2f, line: f32) -> f32 {
  let row = floor(p.y / line); let x = p.x / line; let y = fract(p.y / line); let id = u32(i32(row) + 700);
  let word_ = floor(x / 2.6 + 3.0 * hash(id)); let along = fract(x / 2.6 + 3.0 * hash(id)) * 2.6;
  if (along > 1.5 + 0.9 * hash(id * 31u + u32(i32(word_) + 900))) { return 9.0; }
  let tall = 0.13 + 0.20 * step(0.62, noise(vec3f(x * 1.9, row, 3.0))); let t = x * 15.0 + 2.5 * noise(vec3f(x * 3.0, row, 7.0));
  let slope = tall * 15.0 * cos(t); return abs(y - 0.55 + tall * sin(t)) / sqrt(1.0 + slope * slope) * line;
}
// A plan for Monday, in three pens.
fn planned(uv: vec2f, plain: vec3f) -> vec3f {
  let p = vec2f(uv.x * 28.0, uv.y * 20.0); var c = plain;
  let q = p + (vec2f(noise(vec3f(p * 0.8, 1.0)), noise(vec3f(p * 0.8, 5.0))) - 0.5) * 0.35;
  var blue = 9.0; var red = 9.0;
  for (var k = 0; k < 4; k++) { let at = vec2f(4.0 + 5.6 * f32(k), 8.0 + 2.2 * f32(k % 2)); blue = min(blue, abs(max(abs(q.x - at.x) - 1.9, abs(q.y - at.y) - 1.2)));
    if (k < 3) { let to = vec2f(4.0 + 5.6 * f32(k + 1) - 1.9, 8.0 + 2.2 * f32((k + 1) % 2)); let from_ = at + vec2f(1.9, 0.0); blue = min(blue, stroke_to(q, from_, to)); blue = min(blue, stroke_to(q, to, to + vec2f(-0.6, -0.45))); blue = min(blue, stroke_to(q, to, to + vec2f(-0.6, 0.35))); }
    if (all(abs(q - at) < vec2f(1.6, 0.9))) { c = mix(c, vec3f(0.03, 0.03, 0.05), 0.85 * smoothstep(0.06, 0.03, scrawl(q - at + vec2f(8.0 + 9.0 * f32(k), 0.8), 0.8))); } }
  red = min(red, abs(distance(q * vec2f(0.75, 1.0), vec2f(20.8 * 0.75, 10.2)) - 2.1)); red = min(red, stroke_to(q, vec2f(3.0, 4.2), vec2f(12.0, 4.0)));
  let curve = 17.6 - 2.6 * exp((q.x - 11.0) * 0.32) * step(q.x, 11.2); if (q.x > 3.0 && q.x < 11.0) { red = min(red, abs(q.y - curve) * 0.8); }
  blue = min(blue, stroke_to(q, vec2f(3.0, 13.4), vec2f(3.0, 18.0))); blue = min(blue, stroke_to(q, vec2f(3.0, 18.0), vec2f(12.0, 18.0)));
  if (q.x > 3.0 && q.x < 12.0 && q.y > 1.9 && q.y < 3.8) { c = mix(c, vec3f(0.05, 0.05, 0.08), 0.9 * smoothstep(0.14, 0.08, scrawl(q - vec2f(0.0, 1.9), 1.9))); }
  if (q.x > 15.0 && q.x < 25.0 && q.y > 13.5 && q.y < 18.0) { c = mix(c, vec3f(0.02, 0.22, 0.10), 0.9 * smoothstep(0.07, 0.035, scrawl(q, 0.9))); }
  c = mix(c, vec3f(0.03, 0.10, 0.45), smoothstep(0.14, 0.08, blue)); return mix(c, vec3f(0.70, 0.04, 0.03), smoothstep(0.15, 0.09, red));
}
// It goes, until it is struck.
fn clock_face(uv: vec2f, thing: Thing, plain: vec3f) -> vec3f {
  let p = (uv - 0.5) * vec2f(2.0, -2.0); let r = length(p); let shown = world.step.x / world.step.z;
  let second = floor(select(shown, min(shown, thing.since), thing.since >= 0.0)); let a = atan2(p.x, p.y) / 6.28319 + 1.0;
  var c = plain; let hour = fract(a * 12.0 + 0.5) - 0.5; let minute = fract(a * 60.0 + 0.5) - 0.5;
  if (r > 0.80 && r < 0.93 && abs(hour) * r < 0.10) { c = vec3f(0.03); } else if (r > 0.88 && r < 0.93 && abs(minute) * r < 0.14) { c = vec3f(0.08); }
  let m = (7.0 + second / 60.0) / 60.0 * 6.28319; let h = (6.0 + 7.0 / 60.0) / 12.0 * 6.28319; let s = second / 60.0 * 6.28319;
  if (stroke_to(p, vec2f(0), vec2f(sin(h), cos(h)) * 0.50) < 0.045 || stroke_to(p, vec2f(0), vec2f(sin(m), cos(m)) * 0.76) < 0.032) { c = vec3f(0.02); }
  if (stroke_to(p, vec2f(sin(s), cos(s)) * -0.18, vec2f(sin(s), cos(s)) * 0.82) < 0.013 || r < 0.05) { c = vec3f(0.65, 0.03, 0.02); }
  return c;
}
fn poster(uv: vec2f, ink: vec3f) -> vec3f { // Hills one behind the other, a round sun, and words nobody reads.
  let p = uv * vec2f(5.0, 7.0); let seed = ink.x * 40.0; var c = mix(vec3f(0.86, 0.80, 0.66), ink, 0.18);
  if (distance(p, vec2f(2.5 + 1.2 * sin(seed), 2.3)) < 0.95) { c = mix(ink, vec3f(0.9, 0.35, 0.12), 0.35); }
  for (var k = 0; k < 4; k++) { let f = f32(k); let top = 2.7 + 0.75 * f + 0.9 * noise(vec3f(p.x * (0.7 + 0.25 * f), f * 3.0 + seed, 0.0)) - 0.4; if (p.y > top) { c = mix(vec3f(0.75, 0.66, 0.52), ink * 0.35, 0.25 + 0.25 * f); } }
  if (p.y > 6.0) { c = vec3f(0.86, 0.80, 0.66); if (p.x > 0.6 && p.x < 4.4 && p.y > 6.15 && p.y < 6.65) { c = mix(c, vec3f(0.08), 0.85 * written(p - vec2f(0.6, 6.15), 0.5)); } }
  return c;
}
// The wall's screen shows the bytes that came, a word a dot, kept behind the cells.
fn dots(uv: vec2f, detail: f32, thing: Thing) -> vec3f {
  let q = clamp(uv, vec2f(0), vec2f(0.9999)) * vec2f(320.0, 180.0); let i = u32(q.y) * 320u + u32(q.x); let four = cells[40000u + i / 4u];
  let c = unpack4x8unorm(select(select(four.seed, four.alive, (i & 3u) == 2u), select(four.thing, four.body, (i & 3u) == 0u), (i & 3u) < 2u)).xyz;
  let f = abs(fract(q) - 0.5);
  let last = u32(thing.colour.x); let ran = f32(i) - thing.colour.x; // Nothing comes: what is new stays bright up to the last dot, what is left of the picture before is dim.
  let beam = thing.spare * step(-3.0, ran) * step(ran, 0.5) * (0.55 + 0.45 * sin(world.eye.w * 9.0));
  return (c * c * 2.6 * mix(1.0, 0.16, thing.spare * select(0.0, 1.0, i > last)) + vec3f(6.0, 5.0, 3.6) * beam) * mix(1.0, 1.35 * smoothstep(0.52, 0.34, max(f.x, f.y)), clamp(detail * 2.0 - 1.1, 0.0, 1.0));
}
fn byte_dot(i: u32) -> f32 { // Behind the cells and the wall's picture.
  let four = cells[54400u + i / 16u]; let k = (i / 4u) & 3u;
  return unpack4x8unorm(select(select(four.seed, four.alive, k == 2u), select(four.thing, four.body, k == 0u), k < 2u))[i & 3u];
}
fn desk_dot(x: i32, y: i32) -> f32 { if (x < 0 || y < 0 || x > 479 || y > 269) { return 0.0; } return byte_dot(u32(y * 480 + x)); }
fn plate_dot(m: i32, x: i32, y: i32) -> f32 { if (x < 0 || y < 0 || x > 127 || y > 31) { return 0.0; } return byte_dot(u32(129600 + m * 4096 + y * 128 + x)); }
fn plate(m: i32, uv: vec2f) -> vec3f {
  let q = uv * vec2f(128.0, 32.0) - 0.5; let c = vec2i(floor(q)); let f = fract(q);
  return vec3f(0.018, 0.012, 0.005) + vec3f(1.0, 0.60, 0.10) * 2.4 * mix(mix(plate_dot(m, c.x, c.y), plate_dot(m, c.x + 1, c.y), f.x), mix(plate_dot(m, c.x, c.y + 1), plate_dot(m, c.x + 1, c.y + 1), f.x), f.y);
}
fn desk(uv: vec2f, detail: f32) -> vec3f { // Amber letters.
  let q = uv * vec2f(480.0, 270.0) - 0.5; let c = vec2i(floor(q)); let f = fract(q);
  let much = mix(mix(desk_dot(c.x, c.y), desk_dot(c.x + 1, c.y), f.x), mix(desk_dot(c.x, c.y + 1), desk_dot(c.x + 1, c.y + 1), f.x), f.y);
  return vec3f(0.020, 0.014, 0.006) + vec3f(1.0, 0.60, 0.10) * much * 2.0;
}
fn crushed(q: vec3f, n: vec3f, fine: f32) -> f32 { // Where a pane was struck, Q from that place: powder white, and hair cracks that run out of it.
  let p = select(select(q.xy, q.xz, abs(n.y) > 0.7), q.zy, abs(n.x) > 0.7); let r = length(p);
  if (r > 0.42) { return 0.0; }
  let turn = (atan2(p.y, p.x) / 6.28319 + 0.5) * 23.0 + 0.35 * noise(vec3f(p * 26.0, 3.0));
  let ray = u32(floor(turn)) % 23u; let far = 0.05 + 0.36 * hash(ray * 71u + 5u) * hash(ray * 13u + 1u);
  let aside = abs(fract(turn) - 0.3 - 0.4 * hash(ray)) * 6.28319 / 23.0 * r;
  let wide = max(0.0007, fine);
  let hair = (1.0 - smoothstep(wide * 0.5, wide * 1.5, aside)) * (1.0 - smoothstep(far * 0.7, far, r)) * 0.0007 / wide * 2.0;
  let powder = exp(-r * r * 900.0) + 0.55 * smoothstep(0.45, 0.8, noise(vec3f(p * 170.0, 7.0))) * exp(-r * r * 130.0);
  return min(1.0, powder + hair);
}
fn surface(thing: Thing, cell: Cell, p: vec3f, n: vec3f, kind: u32, uv: vec2f, detail: f32) -> Surface {
  var s = Surface(thing.colour, vec3f(0), 0.6, thing.shine, n);
  let fine = detail > 0.0;
  let broken = kind == 1u;
  switch (thing.pattern) {
    case WALL: {
      if (kind == 2u) { let torn = smoothstep(0.46, 0.54, noise(p * vec3f(17.0, 23.0, 17.0))); s.colour = mix(vec3f(0.84, 0.83, 0.80) * (0.8 + 0.25 * noise(p * 130.0)), vec3f(0.50, 0.41, 0.30) * (0.8 + 0.3 * noise(p * 70.0)), torn); s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (noise(p * 60.0) - 0.5) * 0.6); }
      else if (broken) { s.colour = vec3f(0.80, 0.79, 0.75) * (0.78 + 0.3 * noise(p * 160.0)); s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (noise(p * 90.0) - 0.5) * 0.9); }
      else if (uv.x > 0.5) { s.colour = vec3f(0.42, 0.36, 0.29) * (0.85 + 0.2 * noise(p * 60.0)); s.shine = 0.0; }
      else if (fine) { let q = vec3f(p.x + 0.61 * p.y - 0.37 * p.z, p.y - 0.53 * p.z + 0.29 * p.x, p.z + 0.47 * p.y - 0.33 * p.x) * 110.0; /* Askew, or its lattice and the picture's make rings. */ s.normal = normalize(n + (vec3f(noise(q), noise(q + 40.0), noise(q + 80.0)) - 0.5) * 0.20 * detail * detail); s.colour *= 0.96 + 0.06 * noise(p * 2.3); }
    }
    case BRICKS: { // Painted plaster, and where that is off, or the wall broken, courses in mortar.
      if (kind == 0u && uv.x < 0.5) { if (fine) { let q = vec3f(p.x + 0.61 * p.y - 0.37 * p.z, p.y - 0.53 * p.z + 0.29 * p.x, p.z + 0.47 * p.y - 0.33 * p.x) * 110.0; s.normal = normalize(n + (vec3f(noise(q), noise(q + 40.0), noise(q + 80.0)) - 0.5) * 0.24 * detail * detail); s.colour *= 0.95 + 0.08 * noise(p * 2.3); } }
      else {
        let u = select(p.z, p.x, thing.axis == 2u); let row = floor(p.y / 0.08); let x = u / 0.24 - 0.5 * f32(i32(row) & 1);
        let id = u32(i32(floor(x)) + 900) * 71u + u32(i32(row) + 900) * 913u; let f = vec2f(abs(fract(x) - 0.5) * 0.24, abs(fract(p.y / 0.08) - 0.5) * 0.08);
        let rag = 0.004 * noise(p * 60.0); let joint = f32(max(f.x - 0.1145, f.y - 0.0345) + rag > 0.0) * select(0.45, 1.0, kind != 1u);
        s.colour = mix(vec3f(0.40, 0.155, 0.085), vec3f(0.52, 0.25, 0.14), hash(id)) * (0.62 + 0.5 * noise(p * 70.0) + 0.2 * hash(id + 5u));
        let white = select(0.0, smoothstep(0.52, 0.62, noise(p * 19.0 + 7.0)), kind == 2u && uv.x < 0.5);
        s.colour = mix(mix(s.colour, vec3f(0.55, 0.52, 0.47) * (0.75 + 0.4 * noise(p * 130.0)), joint), vec3f(0.74, 0.72, 0.68), white);
        s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (vec3f(noise(p * 60.0), noise(p * 60.0 + 9.0), noise(p * 60.0 + 18.0)) - 0.5) * 0.7 * max(detail, 0.3));
      }
    }
    case CONCRETE: { // Cast in boards; where it is broken, stones in it, and the ends of its steel.
      if (broken) {
        let stone = noise(p * 44.0); let big = smoothstep(0.60, 0.68, noise(p * 21.0 + 3.0)); s.colour = mix(vec3f(0.34, 0.33, 0.31) * (0.6 + 0.6 * noise(p * 120.0)), mix(vec3f(0.24, 0.22, 0.21), vec3f(0.52, 0.47, 0.41), hash(u32(i32(floor(stone * 9.0)) + 40))), big);
        let along = select(p.x, p.z, abs(n.x) > abs(n.z)); let bar = vec2f(fract(along / 0.16) - 0.5, fract((p.y - 3.15) / 0.11) - 0.5) * vec2f(0.16, 0.11);
        if (abs(n.y) < 0.5 && thing.axis == 1u && p.y > 3.0) { s.colour = mix(s.colour, vec3f(0.30, 0.12, 0.05), 1.0 - smoothstep(0.007, 0.010, length(bar))); }
        s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (vec3f(stone, noise(p * 60.0), noise(p * 60.0 + 9.0)) - 0.5) * 1.1);
      } else if (p.y > 3.0) { let plank = floor(p.z / 0.14); s.colour *= 0.80 + 0.22 * hash(u32(i32(plank) + 700)) + 0.22 * noise(p * vec3f(5.0, 5.0, 60.0)); s.colour *= 1.0 - 0.35 * step(0.95, abs(fract(p.z / 0.14) - 0.5) * 2.0); s.rough = 1.0; s.shine = 0.0; }
      else if (fine) { s.colour *= 0.94 + 0.10 * noise(p * 5.0); }
    }
    case CARPET: {
      if (broken || n.y < 0.5) { let g = noise(p * 38.0); s.colour = vec3f(0.33, 0.32, 0.30) * (0.55 + 0.4 * g + 0.5 * step(0.72, noise(p * 95.0))); s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (vec3f(g, noise(p * 60.0), noise(p * 60.0 + 9.0)) - 0.5) * 0.9); return s; }
      let tile = floor(p.xz * 2.0); let f = fract(p.xz * 2.0);
      let across_ = (i32(tile.x) + i32(tile.y)) % 2 == 0;
      let id = u32(i32(tile.x) + 500) * 71u + u32(i32(tile.y) + 500) * 913u;
      s.colour *= 0.86 + 0.28 * hash(id);
      if (fine) {
        let q = select(p.xz, p.zx, across_);
        let loop_ = noise(vec3f(q.x * 260.0, 0.0, q.y * 90.0));
        s.colour *= mix(1.0, 0.45 + 1.1 * loop_, detail);
        s.colour = mix(s.colour, vec3f(0.42, 0.30, 0.10), 0.5 * step(0.93, noise(vec3f(q.x * 60.0, 3.0, q.y * 9.0))) * detail);
        s.normal = normalize(n + vec3f(loop_ - 0.5, 0.0, noise(vec3f(q.y * 210.0, 7.0, q.x * 80.0)) - 0.5) * 0.8 * detail);
      }
      s.colour *= 1.0 - 0.45 * step(0.985, max(abs(f.x - 0.5), abs(f.y - 0.5)) * 2.0); s.rough = 1.0; s.shine = 0.0;
      let since = (world.step.x + world.step.y) / world.step.z - world.wet.z;
      if (world.wet.z >= 0.0 && since > 0.3) { // The water runs out over it.
        let edge = distance(p.xz, world.wet.xy) * (0.72 + 0.56 * noise(vec3f(p.x * 4.0, 1.0, p.z * 4.0)));
        let reach = 1.15 * (1.0 - exp(-(since - 0.3) * 0.45));
        let soaked = smoothstep(reach, reach - 0.10, edge); let pool = smoothstep(reach * 0.72, reach * 0.72 - 0.04, edge);
        s.colour *= 1.0 - 0.62 * soaked; s.rough = mix(1.0, 0.06, pool); s.shine = pool;
        s.normal = normalize(mix(s.normal, n + vec3f(noise(p * 14.0 + since) - 0.5, 0.0, noise(p * 14.0 - since) - 0.5) * 0.07 * exp(-since * 0.25), pool));
      }
    }
    case OAK: {
      let a = vec3f(select(p.x, p.y, thing.axis == 1u), select(p.y, p.z, thing.axis == 1u), select(p.z, p.x, thing.axis == 1u));
      if (broken) {
        // Splintered: pale fibres along the grain.
        let fibre = noise(vec3f(a.x * 9.0, a.y * 420.0, a.z * 420.0)); let coarse = noise(vec3f(a.x * 4.0, a.y * 120.0, a.z * 120.0));
        s.colour = mix(vec3f(0.42, 0.26, 0.13), vec3f(0.86, 0.68, 0.44), 0.3 + 0.5 * fibre + 0.35 * (coarse - 0.5)); s.rough = 1.0; s.shine = 0.0;
        s.normal = normalize(n + (vec3f(0.3, fibre, coarse) - 0.4) * 1.1);
      } else {
        let bend = noise(vec3f(a.x * 1.3, a.z * 5.0, 2.0)) * 0.05;
        let ring = fract((a.z + bend + 0.02 * noise(vec3f(a.x * 5.0, a.z * 40.0, 0.0))) * 26.0);
        let pore = noise(vec3f(a.x * 26.0, a.y * 500.0, a.z * 520.0));
        s.colour *= 0.74 + 0.34 * smoothstep(0.0, 0.9, ring) - 0.20 * smoothstep(0.62, 0.85, pore) * detail + 0.08 * noise(vec3f(a.x * 2.0, 0.0, a.z * 9.0));
        s.rough = 0.38 + 0.2 * pore;
      }
    }
    case LACQUER: {
      if (broken) { let fibre = noise(p * vec3f(60.0, 320.0, 320.0)); s.colour = mix(vec3f(0.40, 0.23, 0.11), vec3f(0.80, 0.58, 0.34), fibre); s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (vec3f(0.4, fibre, 0.4) - 0.4) * 0.9); }
      else { s.rough = 0.06; }
    }
    case DRAWING: { if (n.z > 0.5 && !broken) { s.colour = drawing(uv, s.colour); } s.rough = 0.9; }
    case BOARD: { s.rough = 0.05; if (broken) { s.colour = vec3f(0.45, 0.62, 0.55); } else if (n.x < -0.5) { s.colour = planned(uv, s.colour); } }
    case CLOCK: { s.rough = 0.4; if (n.x < -0.5 && !broken) { s.colour = clock_face(uv, thing, s.colour); } }
    case POSTER: { if (n.z > 0.5 && !broken) { s.colour = poster(uv, s.colour); } s.rough = 0.9; s.shine = 0.0; }
    case MONITOR: { s.colour = vec3f(0.012); s.rough = 0.22; if (n.z > 0.5 && !broken) { s.glow = monitor(uv, thing, detail); } if (broken) { s.colour = vec3f(0.25, 0.3, 0.3); } }
    case DOTS: { s.colour = vec3f(0.012); s.rough = 0.18; if (n.z > 0.5 && !broken) { s.glow = dots(uv, detail, thing) * select(1.0, exp(-0.35 * max(0.0, (world.step.x + world.step.y) / world.step.z - thing.since)), thing.since >= 0.0); } if (broken) { s.colour = vec3f(0.25, 0.3, 0.3); } }
    case PLATE: { s.colour = vec3f(0.012); s.rough = 0.25; if (n.z > 0.5 && !broken) { s.glow = plate(i32(thing.colour.x), uv); } }
    case DESK: { s.colour = vec3f(0.012); s.rough = 0.22; if (n.z > 0.5 && !broken) {
        if (thing.since < 0.0) { s.glow = desk(uv, detail); }
        else { let white = min(1.0, 2.5 * crushed(p - thing.struck, n, 0.0022)); s.colour = mix(s.colour, vec3f(0.62, 0.66, 0.66), white); s.rough = mix(s.rough, 0.9, white); } // Dead, and cracked from where it was struck.
      } if (broken) { s.colour = vec3f(0.25, 0.3, 0.3); } }
    case CABLE: { // What goes through it: light, as fast as the bytes.
      s.rough = 0.5; let pulse = fract(uv.x * 2.2 - thing.spare); s.glow = vec3f(1.0, 0.62, 0.12) * (0.05 + 3.2 * smoothstep(0.55, 1.0, pulse)) * thing.shine * smoothstep(0.2, 0.7, abs(n.x)); s.shine = 0.6;
      let beat = 0.55 + 0.45 * sin(world.eye.w * 5.0);
      if (f32(cell.body) == thing.struck.x) { s.glow = mix(vec3f(0.5), vec3f(1.0, 0.62, 0.12) * 7.0, thing.shine) * beat; } // What waits there wants to go on.
      if (f32(cell.body) == thing.struck.y) { s.glow = vec3f(0.16, 0.30, 0.42) * 2.0 * beat; }
    }
    case DARK_PLASTIC: { s.rough = 0.45; if (fine) { s.normal = normalize(n + (vec3f(noise(p * 700.0), noise(p * 700.0 + 40.0), noise(p * 700.0 + 80.0)) - 0.5) * 0.25 * detail); } if (broken) { s.colour = s.colour * 1.8 + 0.02; s.rough = 0.8; } }
    case PAINTED: { s.rough = 0.42; if (fine) { s.normal = normalize(n + (vec3f(noise(p * 420.0), noise(p * 420.0 + 40.0), noise(p * 420.0 + 80.0)) - 0.5) * 0.10 * detail); } }
    case TILE: {
      if (broken) { s.colour = vec3f(0.62, 0.60, 0.54) * (0.7 + 0.5 * noise(p * 120.0)); }
      else if (fine) { let hole = step(0.70, noise(p * vec3f(95.0, 1.0, 95.0))) * step(0.5, noise(p * vec3f(37.0, 1.0, 37.0))); s.colour *= 1.0 - 0.65 * hole * detail; }
      s.rough = 1.0; s.shine = 0.0;
    }
    case SLAT: { s.rough = 0.35; }
    case MUG: { s.rough = 0.12; if (broken) { s.colour = vec3f(0.82, 0.80, 0.74); s.rough = 0.9; s.shine = 0.0; } else if (uv.x > 0.5) { s.colour = vec3f(0.10, 0.045, 0.02); s.rough = 0.05; } }
    case KEYS: { s.rough = 0.55; if (n.y > 0.5 && fine) { let k = abs(uv - 0.5); s.colour = mix(s.colour, vec3f(0.75), 0.8 * written(uv * vec2f(3.0, 3.2) - vec2f(0.5, 0.5), 2.2) * step(k.x, 0.30) * step(k.y, 0.32)); } }
    case FABRIC: { if (fine) { let w = sin(p.x * 1400.0) * sin((p.y + p.z) * 1400.0); s.colour *= 0.85 + 0.25 * w * detail + 0.2 * noise(p * 260.0); s.normal = normalize(n + (vec3f(noise(p * 330.0), noise(p * 330.0 + 40.0), noise(p * 330.0 + 80.0)) - 0.5) * 0.5 * detail); } s.rough = 1.0; s.shine = 0.0; }
    case SHIRT: { let fold = noise(p * vec3f(26.0, 26.0, 60.0)); s.colour *= 0.80 + 0.35 * fold; s.colour = mix(s.colour, vec3f(0.12, 0.17, 0.30), 0.55 * smoothstep(0.30, 0.38, abs(fract(atan2(p.x, p.z) / 6.28319 * 24.0) - 0.5))); s.rough = 1.0; s.shine = 0.0; s.normal = normalize(n + (vec3f(fold, noise(p * 40.0), noise(p * 38.0 + 9.0)) - 0.5) * 0.55); }
    case HAND: { let v = noise(p * 60.0); s.colour *= 0.86 + 0.22 * v; s.colour.y *= 0.94 + 0.12 * noise(p * 23.0); s.rough = 0.55; if (fine) { s.normal = normalize(n + (vec3f(noise(p * 480.0), noise(p * 480.0 + 40.0), noise(p * 480.0 + 80.0)) - 0.5) * 0.28); } }
    case STEEL: { s.rough = 0.24 + 0.25 * noise(p * vec3f(90.0, 90.0, 700.0)); if (fine) { s.colour *= 0.8 + 0.3 * noise(p * 45.0); } }
    case ASH: { let g = noise(vec3f(p.x * 170.0, p.y * 170.0, p.z * 5.0)); s.colour *= 0.76 + 0.36 * g; s.rough = 0.28; }
    case GRIP: { let turn = fract(uv.y * 14.0 + uv.x); s.colour *= 0.55 + 0.7 * smoothstep(0.0, 0.25, turn) * smoothstep(1.0, 0.85, turn); s.rough = 0.75; }
    case PANEL: { s.glow = thing.colour * thing.shine; s.colour = vec3f(0.8); s.shine = 0.0; }
    case STUD: { let g = noise(vec3f(p.y * 3.0, p.x * 200.0, p.z * 200.0)); s.colour *= 0.75 + 0.4 * g; s.rough = 0.9; s.shine = 0.0; }
    case LEAF: { let v = abs(uv.x - 0.5); s.colour *= 0.7 + 0.6 * noise(p * 50.0) + 0.5 * step(v, 0.04); s.rough = 0.35; }
    case SHEET: { if (fine) { s.colour *= 1.0 - 0.75 * written(vec2f(uv.x, uv.y) * vec2f(60.0, 85.0) - vec2f(6.0, 8.0), 2.4) * step(0.1, uv.x) * step(uv.x, 0.88) * step(0.1, uv.y) * step(uv.y, 0.8); } s.rough = 0.9; s.shine = 0.0; }
    default: { if (broken) { s.colour *= 1.2; s.rough = 0.9; } }
  }
  return s;
}
fn at_cell(c: vec3i) -> u32 { let n = vec3i(world.size.xyz); return u32((c.y * n.z + c.z) * n.x + c.x) * 7u; }
fn within(c: vec3i) -> bool { return all(c >= vec3i(0)) && all(c < vec3i(world.size.xyz)); }
fn packed(c: vec3f) -> u32 { // Three times nine bits and a common scale.
  let most = clamp(max(max(c.x, c.y), c.z), 1e-4, 200.0);
  let e = ceil(log2(most)) + 0.0;
  let m = vec3u(clamp(c / exp2(e), vec3f(0), vec3f(1)) * 511.0);
  return m.x | (m.y << 9u) | (m.z << 18u) | (u32(e + 14.0) << 27u);
}
fn unpacked(p: u32) -> vec3f { return vec3f(f32(p & 511u), f32((p >> 9u) & 511u), f32((p >> 18u) & 511u)) / 511.0 * exp2(f32(p >> 27u) - 14.0); }
fn around(p: vec3f, n: vec3f) -> vec3f { // Light on a surface from all sides, by the probes about it.
  let q = (p + n * 0.12 - world.probe.xyz) / world.probe.w;
  let most = vec3i(world.probes.xyz) - 2;
  let c = clamp(vec3i(floor(q)), vec3i(0), most);
  let f = clamp(q - vec3f(c), vec3f(0), vec3f(1));
  var sum = vec3f(0); var weight = 0.0001;
  for (var k = 0; k < 8; k++) {
    let o = vec3i(k & 1, (k >> 1) & 1, k >> 2);
    let w3 = mix(1.0 - f, f, vec3f(o));
    let at = c + o;
    let i = u32((at.y * (most.z + 2) + at.z) * (most.x + 2) + at.x) * 3u;
    if (probe[i].w < 0.0 && probe[i].x < -9.0) { continue; }
    let w = w3.x * w3.y * w3.z;
    sum += w * max(vec3f(probe[i].x + dot(probe[i].yzw, n) * 0.6667, probe[i + 1u].x + dot(probe[i + 1u].yzw, n) * 0.6667, probe[i + 2u].x + dot(probe[i + 2u].yzw, n) * 0.6667), vec3f(0));
    weight += w;
  }
  return sum / weight;
}
fn in_sun(at: vec3f) -> f32 {
  if (shut(at)) { return 0.0; }
  let c = (world.sun_clip * vec4f(at, 1.0)).xyz;
  if (any(abs(c.xy) > vec2f(0.995))) { return 1.0; }
  var light = 0.0;
  for (var k = 0; k < 4; k++) {
    let t = vec2i((vec2f(0.5 + 0.5 * c.x, 0.5 - 0.5 * c.y) + (vec2f(f32(k & 1), f32(k >> 1)) - 0.5) * 0.0045) * world.sun.w);
    light += select(0.0, 0.25, textureLoad(shade, t, 0).x <= max(c.z, 0.0) + 0.002);
  }
  return light;
}
fn traced(from_: vec3f, way: vec3f, steps: i32) -> vec4f { // What comes along WAY; w: how far, in metres.
  let q = (from_ - world.grid.xyz) / world.grid.w;
  var c = vec3i(floor(q));
  let s = select(vec3i(-1), vec3i(1), way > vec3f(0));
  let each = abs(1.0 / select(way, vec3f(1e-6), abs(way) < vec3f(1e-6)));
  var next = (select(q - floor(q), 1.0 - (q - floor(q)), way > vec3f(0))) * each;
  var t = 0.0; var side = 0;
  for (var k = 0; k < steps; k++) {
    if (next.x < next.y && next.x < next.z) { c.x += s.x; t = next.x; next.x += each.x; side = 0; }
    else if (next.y < next.z) { c.y += s.y; t = next.y; next.y += each.y; side = 1; }
    else { c.z += s.z; t = next.z; next.z += each.z; side = 2; }
    if (!within(c)) { return vec4f(select(vec3f(0.012), outside(way), c.y >= 0 && (c.y < i32(world.size.y) || world.hole.w > 0.5)), t * world.grid.w); } // Out through a wall.
    let i = at_cell(c);
    if (word(i) == 0u) { continue; }
    // The sides that look at the ray, each by how much it does.
    var sum = vec3f(0); var weight = 0.0;
    for (var a = 0; a < 3; a++) {
      let v = word(i + 1u + u32(a) * 2u + select(0u, 1u, way[a] < 0.0));
      if (v != 0u) { let w = abs(way[a]) + select(0.0, 0.5, a == side); sum += unpacked(v) * w; weight += w; }
    }
    if (weight == 0.0) { continue; } // Only its back: a thin thing seen from behind lets the ray go on.
    return vec4f(sum / weight, t * world.grid.w);
  }
  return vec4f(0, 0, 0, 99.0);
}
