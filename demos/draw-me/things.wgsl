// How the things of things.h are drawn, written by hand: the colour of one point, from the scene S the program put together.
// The graphics card runs this file as it is. Where there is none, processors.sed turns it into C++, so it keeps to what both
// languages share: no pointers, no swizzles, and a function stands above whoever calls it.
// A thing's x, y and z are its place and its size; w says that it is there.
// DAY and WARM are the daylight and the warm light at the point; ABOUT is 1 where what was asked for is seen: nothing covers it.
// A card's compiler writes a function out wherever it is called:
// so the light, the sky and the fire each have one place.
// "//= sea": what follows draws the sea, up to the next such line; the window shows it when sea( is touched.
struct Scene {
  top: vec4f, low: vec4f, auroraIs: vec4f, seaIs: vec4f, flowersAre: vec4f,
  sun: vec4f, moon: vec4f, galaxy: vec4f,
  fires: array<vec4f, 3>, houses: array<vec4f, 3>, boats: array<vec4f, 3>,
  others: array<vec4f, 3>, // w: which thing it is
  trunks: array<vec4f, 8>,
  animals: array<vec4f, 15>, // five of each: its place; its colour, spots; legs, how long, neck, heavy; ears, horns, tail, nose; wings, hump, coat, eyes
  time: f32, number: f32, place: f32, horizon: f32, middle: f32, wide: f32, dark: f32, stars: f32,
  clouds: f32, aurora: f32, hills: f32, trees: f32, flowers: f32, mist: f32, rain: f32, snow: f32,
  drops: f32, hasSea: f32, sea: f32, fireCount: f32, houseCount: f32, boatCount: f32, otherCount: f32, sand: f32, animalCount: f32, rose: f32, stand: f32, about: f32, // where feet stand; what was asked for: a kind of thing, 0 is none
}
//= .
const HILL = 0.0;
const BEACH = 1.0;
const BOAT = 2.0;
const CLIFF = 3.0;
const AIR = 4.0;
const FOREST = 5.0;
const WINDOW = 6.0;
const VALLEY = 7.0;
const WATER = 8.0;
const LAKE = 9.0;
const RIVER = 10.0;
const MOUNTAIN = 11.0;
const ROOF = 12.0;
const SPACE = 13.0;
// What was asked for.
const ANIMAL = 1.0;
const FIRE = 2.0;
const HOUSE = 3.0;
const SAIL = 4.0;
const OTHER = 5.0;
// The others.
const CASTLE = 1.0;
const LIGHTHOUSE = 2.0;
const BRIDGE = 3.0;
const TRAIN = 4.0;
const BALLOON = 5.0;
const WHALE = 6.0;

fn between(a: f32, b: f32, k: f32) -> f32 { return a + (b - a) * clamp(k, 0.0, 1.0); }
fn mixed(a: vec3f, b: vec3f, k: f32) -> vec3f { return a + (b - a) * clamp(k, 0.0, 1.0); }
fn ramp(a: f32, b: f32, v: f32) -> f32 { let k = clamp((v - a) / (b - a), 0.0, 1.0); return k * k * (3.0 - 2.0 * k); }
fn part(v: f32) -> f32 { return v - floor(v); }
fn dice(i: i32, j: i32) -> f32 {
  var h = u32(i) * 374761393u + u32(j) * 668265263u;
  h = (h ^ (h >> 13u)) * 1274126177u;
  return f32((h ^ (h >> 16u)) & 0xffffu) / 65536.0;
}
fn noise(x: f32, y: f32) -> f32 {
  let i = i32(floor(x)); let j = i32(floor(y));
  var u = x - floor(x); var v = y - floor(y);
  u = u * u * (3.0 - 2.0 * u); v = v * v * (3.0 - 2.0 * v);
  let a = dice(i, j); let b = dice(i + 1, j); let c = dice(i, j + 1); let d = dice(i + 1, j + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
fn cloudy(x: f32, y: f32, parts: i32) -> f32 {
  var all = 0.0; var share = 0.5; var u = x; var v = y;
  for (var k = 0; k < parts; k++) { all += share * noise(u, v); share *= 0.5; u = u * 2.03 + 17.0; v = v * 2.03 + 9.0; }
  return all;
}
// What makes this picture's place its own: the same for the same wish.
fn own(k: i32, low: f32, high: f32) -> f32 { return low + (high - low) * dice(i32(S.number), k); }
fn daylight() -> vec3f { return (mixed(rgb(S.top), rgb(S.low), 0.6) * 0.9 + vec3f(0.10, 0.11, 0.14)) * (1.0 + 0.5 * ramp(0.6, 0.85, S.dark)); } // eyes get used to a night
fn standing(y: f32) -> f32 { return S.horizon + (0.95 - S.horizon) * (0.08 + 0.80 * y); }
fn flicker(i: i32) -> f32 { return 0.85 + 0.3 * noise(S.time * 6.0, f32(i) * 9.0); }
fn firesize(size: f32) -> f32 { return 0.35 + 0.75 * size; }

//= fire house
// The warm light of the fires and of lit windows at a point, times what a thing there gives back.
fn warmth(x: f32, y: f32) -> vec3f {
  var all = vec3f(0.0, 0.0, 0.0);
  for (var i = 0; i < i32(S.fireCount); i++) {
    let s = firesize(S.fires[i].z);
    let dx = (x - S.fires[i].x) / s; let dy = (y - S.fires[i].y - 0.15 * s) * 1.7 / s;
    all += vec3f(1.0, 0.46, 0.13) * (1.5 * flicker(i) / (1.0 + 3.2 * (dx * dx + dy * dy)));
  }
  if (S.dark > 0.3) {
    for (var i = 0; i < i32(S.houseCount); i++) {
      let dx = x - S.houses[i].x; let dy = (y - S.horizon + 0.1) * 2.0;
      all += vec3f(0.9, 0.6, 0.25) * (0.35 / (1.0 + 14.0 * (dx * dx + dy * dy)));
    }
  }
  return all;
}

//= sky
fn heaven(x: f32, y: f32, mirror: bool) -> vec3f {
  let up = clamp((y - S.horizon) / (1.05 - S.horizon), 0.0, 1.0);
  var c = mixed(rgb(S.low), rgb(S.top), pow(up, 0.6));
  if (!mirror && S.place != SPACE) { // far, thin clouds lie over every horizon, and the Milky Way over a clear night
    let layer = ramp(0.42, 0.75, cloudy(x * 0.9 + S.time * 0.01 + own(31, 0.0, 90.0), up * 13.0 + own(32, 0.0, 90.0), 5)) * ramp(0.02, 0.12, up) * ramp(0.75, 0.15, up);
    c = mixed(c, mixed(rgb(S.low) * 1.25, rgb(S.top), 0.75 * up), layer * (0.55 - 0.25 * S.dark));
    c += rgb(S.low) * (0.20 * exp(-up * 9.0));
    if (S.stars > 0.0 && S.moon.w == 0.0) {
      let across = x * 0.55 - (y - 0.35) * own(33, 0.7, 1.1) * select(-1.0, 1.0, own(34, 0.0, 1.0) > 0.5); let river = exp(-across * across * 14.0) * (0.35 + 0.65 * S.stars) * ramp(0.0, 0.35, up);
      let dust = cloudy(x * 2.6 + 40.0, y * 2.6 + 9.0, 6); c += mixed(vec3f(0.16, 0.18, 0.34), vec3f(0.42, 0.34, 0.40), dust * 1.4 - 0.3) * (river * ramp(0.25, 0.75, dust) * 0.9); c += vec3f(0.6, 0.62, 0.7) * (river * 0.6 * ramp(0.80, 0.95, noise(x * 90.0, y * 90.0)));
    }
  }
  //= sun
  if (S.sun.w > 0.0) {
    let r = 0.07 + 0.20 * S.sun.z; let d = length(vec2f(x - S.sun.x, y - standing(S.sun.y))); let deep = S.dark > 0.25;
    c += select(vec3f(1.0, 0.90, 0.62), vec3f(1.0, 0.55, 0.18), deep) * (0.55 * exp(-d * d / (r * r * 9.0)) + 0.18 * exp(-d * 1.3));
    if (!mirror) { c = mixed(c, select(vec3f(2.2, 2.0, 1.6), vec3f(1.5, 1.05, 0.50), deep), ramp(r, r - 0.02, d)); }
  }
  //= galaxy
  if (S.galaxy.w > 0.0) {
    let gy = select(standing(S.galaxy.y), S.galaxy.y * 1.4 - 0.7, S.place == SPACE);
    let dx = x - S.galaxy.x; let dy = (y - gy) * 1.7; let tx = dx * 0.92 + dy * 0.38; let ty = dy * 0.92 - dx * 0.38;
    let d = length(vec2f(tx, ty)) / (0.45 + 0.9 * S.galaxy.z);
    if (d < 1.6) {
      let arm = 0.5 + 0.5 * cos(2.0 * atan2(ty, tx) - 7.0 * log(d + 0.06) + S.time * 0.5); let dust = cloudy(tx * 7.0 + 30.0, ty * 7.0 + 30.0, 4);
      c += mixed(vec3f(0.95, 0.45, 0.80), vec3f(0.35, 0.55, 1.0), d * 1.3) * ((arm * arm * dust * 2.4 + 0.12) * exp(-2.6 * d * d)) + vec3f(1.0, 0.88, 0.65) * exp(-22.0 * d * d);
    }
  }
  //= stars
  if (S.stars > 0.0 && !mirror) {
    for (var k = 0; k < 2; k++) {
      let gx = x * (9.0 + 8.0 * f32(k)) + f32(k) * 31.0; let gy = y * (9.0 + 8.0 * f32(k)); let i = i32(floor(gx)); let j = i32(floor(gy));
      if (dice(i + 500 * k, j) > 0.18 + 0.6 * S.stars) { continue; }
      let d = length(vec2f(part(gx) - 0.2 - 0.6 * dice(j, i), part(gy) - 0.2 - 0.6 * dice(i, j + 77))); let size = 0.05 + 0.10 * dice(i + 9, j);
      c += vec3f(0.95, 0.96, 1.0) * (ramp(size + 0.05, 0.0, d) * (0.75 + 0.25 * sin(S.time * (1.0 + 3.0 * dice(i, j + 5)) + 6.0 * dice(j, i + 2))) * (0.35 + 0.65 * S.dark));
    }
  }
  //= aurora
  if (S.aurora > 0.0) {
    for (var k = 0; k < 3; k++) {
      let foot = S.horizon + 0.22 + 0.24 * f32(k) + 0.16 * sin(x * (1.3 + 0.5 * f32(k)) + S.time * 0.25 + f32(k) * 2.0) + 0.10 * noise(x * 3.0 + S.time * 0.2, f32(k) * 7.0); let over = y - foot;
      if (over < -0.04) { continue; }
      let rays = 0.35 + 0.65 * noise(x * 16.0 + 3.0 * sin(S.time * 0.3 + f32(k)), S.time * 0.4 + f32(k) * 5.0);
      c += mixed(rgb(S.auroraIs) * 1.2, vec3f(0.65, 0.25, 0.85), over * 2.2) * (rays * ramp(-0.04, 0.03, over) * exp(-over * 3.4) * (0.35 + 0.75 * S.aurora));
    }
  }
  //= moon
  if (S.moon.w > 0.0) {
    let r = 0.06 + 0.16 * S.moon.z; let dx = x - S.moon.x; let dy = y - standing(S.moon.y); let d = length(vec2f(dx, dy));
    c += vec3f(0.55, 0.62, 0.80) * (0.50 * exp(-d * d / (r * r * 7.0)) + 0.12 * exp(-d * 1.6));
    if (!mirror && d < r) { let spots = cloudy(dx / r * 2.2 + 5.0, dy / r * 2.2 + 3.0, 5); c = mixed(c, vec3f(1.0, 0.98, 0.90) * (0.72 + 0.45 * ramp(0.30, 0.62, spots)), ramp(r, r - 0.015, d) * (0.45 + 0.65 * S.dark)); }
  }
  //= clouds
  if (S.clouds > 0.0 || S.rain > 0.3) {
    let amount = max(S.clouds, S.rain * 0.8); let far = 1.0 / (0.25 + up * 1.6); let u = x * 1.1 * far + S.time * 0.06 + own(21, 0.0, 90.0); let v = y * 2.6 * far + 40.0;
    let toMoon = length(vec2f(x - S.moon.x, y - standing(S.moon.y))); let open = select(0.0, 0.85 * exp(-9.0 * toMoon * toMoon), S.moon.w > 0.0);
    let much = ramp(0.74 - 0.48 * amount, 0.90 - 0.38 * amount, cloudy(u, v, select(6, 2, mirror))) * (1.0 - open); let rim = cloudy(u + 0.05, v + 0.12, 3);
    var lit = mixed(rgb(S.low), vec3f(1.0, 1.0, 1.0), select(0.55, 0.12, S.dark > 0.5));
    if (S.moon.w > 0.0) { lit += vec3f(0.22, 0.25, 0.32) * exp(-0.8 * toMoon); }
    if (S.sun.w > 0.0) { lit += vec3f(0.35, 0.18, 0.05) * exp(-0.8 * length(vec2f(x - S.sun.x, y - standing(S.sun.y)))); }
    c = mixed(c, mixed(lit, mixed(rgb(S.top), rgb(S.low), 0.35) * 0.75, ramp(0.35, 0.75, rim)), much * 0.92);
  }
  return c;
}

//= hills
fn ridge(x: f32, k: i32) -> f32 {
  let n = cloudy(x * (0.8 + 0.7 * f32(k)) + 11.0 * f32(k) + own(19, 0.0, 90.0), 7.0 * f32(k), 6);
  return S.horizon - 0.02 + S.hills * (0.95 - S.horizon) * (0.95 - 0.27 * f32(k)) * (0.25 + 0.75 * n);
}
//= .
fn land(x: f32, depth: f32) -> vec3f { // the ground's own colour, DEPTH 0 far to 1 near
  if (S.snow > 0.0) { return mixed(vec3f(0.72, 0.80, 0.92), vec3f(0.93, 0.95, 1.0), noise(x * 4.0, depth * 9.0)); }
  if (S.sand > 0.0) { return mixed(vec3f(0.98, 0.62, 0.27), vec3f(1.12, 0.82, 0.44), 0.7 * noise(x * 3.0, depth * 9.0) + 0.3 * sin(depth * 160.0 + 6.0 * noise(x * 4.0, depth * 12.0)) * 0.5 + 0.15); }
  if (S.place == BEACH) { return mixed(vec3f(0.80, 0.66, 0.45), vec3f(0.92, 0.80, 0.58), noise(x * 9.0, depth * 30.0)); }
  return mixed(vec3f(0.16, 0.34, 0.17), vec3f(0.32, 0.52, 0.20), 0.6 * noise(x * 5.0, depth * 14.0) + 0.4 * noise(x * 40.0, depth * 90.0));
}
// How far the land behind the sea reaches down from the horizon: what grows or is built there stands on it.
fn shore(x: f32) -> f32 {
  if (S.hasSea == 0.0) { return 0.0; }
  var down = select(0.0, 0.075 + 0.05 * noise(x * 2.5 + own(29, 0.0, 90.0), 3.0) + 0.012 * noise(x * 14.0, 5.0), S.trees > 0.0);
  for (var i = 0; i < i32(S.houseCount); i++) {
    let off = (x - S.houses[i].x) / (1.15 * (0.22 + 0.55 * S.houses[i].z)); let round = 1.0 - off * off;
    if (round > 0.0) { down = max(down, 0.17 * sqrt(round) + 0.015 * noise(x * 14.0, 5.0)); }
  }
  return down;
}

//= trees
// A fir, its foot at 0,0 and 1 high: whether it covers the point.
fn fir(x: f32, y: f32) -> bool {
  if (y < 0.0 || y > 1.0) { return false; }
  let bough = part(y * 6.0 + 2.0 * abs(x)); let wide = (1.02 - y) * (0.16 + 0.13 * (1.0 - bough)) * (0.85 + 0.3 * noise(x * 40.0, y * 40.0));
  return abs(x) < 0.02 || (y > 0.10 && abs(x) < wide);
}
fn grove(x: f32, y: f32, foot: f32, size: f32) -> vec4f { // the trees at a point: their colour and 1, or 0
  for (var row = 0; row < 2; row++) { // near ones first
    let tall = size * select(1.0, 0.7, row == 1); let gap = tall * between(1.1, 0.36, S.trees); let shift = 13.7 * f32(row) + own(20, 0.0, 40.0); let at = x / gap + shift; let first = floor(at);
    let base = foot - 0.05 * f32(1 - row); if (y < base || y > base + tall * 1.15) { continue; }
    for (var k = 0; k < 2; k++) {
      let i = i32(first) + select(0, select(-1, 1, at - first > 0.5), k == 1); if (dice(i, row + 3) > 0.45 + 0.5 * S.trees) { continue; }
      let h = tall * (0.65 + 0.45 * dice(i, row)); let cx = (f32(i) + 0.5 + 0.5 * (dice(i, row + 8) - 0.5) - shift) * gap; let ly = (y - base) / h; let lx = (x - cx - 0.012 * sin(S.time + f32(i)) * ly) / h;
      if (!fir(lx, ly)) { continue; }
      var bark = vec3f(0.08, 0.24, 0.13) * (0.75 + 0.6 * noise(lx * 50.0, ly * 50.0)); if (S.snow > 0.0) { bark = mixed(vec3f(0.10, 0.22, 0.20), vec3f(0.85, 0.90, 0.98), ramp(0.30, 0.75, 1.0 - part(ly * 6.0 + 2.0 * abs(lx))) * 0.8); }
      let warm = WARM; return vec4f(mixed(bark * (DAY * 1.2) + bark * warm * 2.2 + warm * 0.10, rgb(S.low) * 0.8, select(0.10, 0.32, row == 1)), 1.0);
    }
  }
  return vec4f(0.0, 0.0, 0.0, 0.0);
}

//= sea
fn swell(x: f32, y: f32) -> vec4f { // rows of waves, the near ones larger: of the nearest whose crest stands over the point, its row, crest, face and foam
  let under = S.horizon - y; let H = S.sea;
  for (var k = 21; k >= 0; k--) {
    let d = f32(k + 1) / 22.0; let size = pow(d, 1.5) * 0.8; let far = 1.0 / (0.10 + size); let roll = x * far * 0.50 + f32(k) * 1.9 + S.time * select(0.38, 0.55, k % 2 == 1) * (0.6 + 0.6 * H);
    let swing = 0.5 + 0.5 * cos(2.0 * roll + 1.2 * sin(roll * 0.74 + S.time * 0.2)); let crest = swing * (0.4 + 0.6 * swing) * (0.35 + 0.9 * noise(x * far * 0.55 + f32(k) * 7.3, S.time * 0.15)); let small = noise(x * far * 4.0 + S.time, f32(k) * 5.0) - 0.5;
    let below = under - pow(d, 1.7) * (1.05 + S.horizon) + size * (0.02 + 0.36 * H) * crest + size * 0.05 * small;
    if (below >= 0.0) { return vec4f(f32(k), crest, below, small); }
  }
  return vec4f(-1.0, 0.0, 0.0, 0.0);
}
fn water(x: f32, y: f32, wave: vec4f, mirrored: vec3f) -> vec3f {
  let under = S.horizon - y; let deep = rgb(S.seaIs) * (DAY * 1.05); var c = mixed(deep, rgb(S.low), 0.45);
  if (wave.x >= 0.0) {
    let d = (wave.x + 1.0) / 22.0; let size = pow(d, 1.5) * 0.8; let far = 1.0 / (0.10 + size); let face = 1.0 - clamp(wave.z / (0.05 + 0.30 * size), 0.0, 1.0);
    let ripple = noise(x * far * 11.0 - S.time * 0.7, wave.z * 60.0 + wave.x * 3.0) - 0.5; let lit = mixed(mirrored, rgb(S.low), 0.25);
    c = mixed(deep * (0.55 + 0.45 * (1.0 - d)), lit * 0.8 + deep * 0.35, 0.18 + 0.55 * face * (0.35 + 0.65 * wave.y) + 0.16 * ripple);
    let foam = ramp(0.50, 0.90, wave.y + 0.25 * wave.w) * ramp(0.35, 0.75, S.sea + 0.25 * wave.w) * ramp(0.05 + 0.10 * size, 0.0, wave.z - 0.05 * size * noise(x * far * 9.0, S.time * 2.0));
    c = mixed(c, (DAY + vec3f(0.35, 0.38, 0.42)) * 1.05, foam * 0.9);
    let glint = 0.20 + 0.95 * ramp(0.50, 0.80, noise(x * far * 5.0 + wave.x, under * 46.0 - S.time * 2.2));
    if (S.moon.w > 0.0) { let off = (x - S.moon.x) / (0.06 + 0.10 * S.moon.z + 0.30 * d); c += vec3f(0.85, 0.90, 1.0) * (exp(-off * off) * glint); }
    if (S.sun.w > 0.0) { let off = (x - S.sun.x) / (0.06 + 0.10 * S.sun.z + 0.30 * d); c += vec3f(1.0, 0.62, 0.25) * (exp(-off * off) * glint); }
  }
  if (S.aurora > 0.0) { c += rgb(S.auroraIs) * (0.18 * S.aurora * (0.5 + noise(x * 3.0, under * 30.0 + S.time))); }
  return c + rgb(S.seaIs) * WARM * 0.9 + WARM * (0.35 * ramp(0.45, 0.75, noise(x * 9.0, under * 50.0 - S.time * 3.0)));
}

//= house
fn home(x: f32, y: f32) -> vec4f {
  for (var i = 0; i < i32(S.houseCount); i++) {
    let s = 0.22 + 0.55 * S.houses[i].z; let lx = (x - S.houses[i].x) / s; let ly = (y - (S.horizon - 0.10)) / s; let day = DAY;
    if (ly < 0.0 || abs(lx) > 0.85) { continue; }
    let roof = ly > 0.62 && ly < 1.15 && abs(lx) < 0.80 * (1.15 - ly) / 0.53; let wall = ly <= 0.62 && abs(lx) < 0.62; let pipe = lx > 0.28 && lx < 0.42 && ly > 0.7 && ly < 1.22;
    if (!roof && !wall && !pipe) { continue; }
    if (roof || pipe) { let tile = 0.88 + 0.16 * ramp(0.1, 0.3, part(ly * 22.0)); return vec4f(select(vec3f(0.42, 0.16, 0.12) * tile, vec3f(0.92, 0.95, 1.0), S.snow > 0.0 && roof) * (day * 1.1) + WARM * 0.12, 1.0); }
    var c = vec3f(0.55, 0.40, 0.28) * (day * (0.85 + 0.15 * ramp(0.4, 0.5, part(ly * 9.0)))) + WARM * 0.15; let wx = abs(abs(lx) - 0.34); let wy = abs(ly - 0.34);
    if (wx < 0.13 && wy < 0.13 && wx > 0.012 && wy > 0.012) { c = select(rgb(S.top) * 0.7, vec3f(1.0, 0.78, 0.36) * (0.92 + 0.08 * noise(S.time * 3.0, f32(i))), S.dark > 0.3); }
    if (abs(lx) < 0.10 && ly < 0.40) { c = c * 0.55; }
    return vec4f(c, 1.0);
  }
  return vec4f(0.0, 0.0, 0.0, 0.0);
}
//= castle
fn sized(it: vec4f) -> f32 { // a tall one stays under the picture's upper edge
  let s = 0.30 + 0.55 * it.z; let tall = select(select(0.0, 1.55, it.w == LIGHTHOUSE), 1.75, it.w == CASTLE); return select(s, min(s, (1.06 - S.horizon) / max(tall, 1.0)), tall > 0.0);
}
fn none() -> vec4f { return vec4f(0.0, 0.0, 0.0, 0.0); }
fn teeth(x: f32) -> f32 { return select(0.0, 0.045, part(x * 9.0) < 0.55); }
fn stronghold(x: f32, y: f32, light: bool, i: i32) -> vec4f { // on its rock: a wall with a gate, two towers, and the keep behind; X and Y in its own size
  let rock = 0.24 * (1.0 - x * x * 0.55) + 0.05 * (noise(x * 5.0 + f32(i) * 9.0, 2.0) - 0.5); let day = DAY;
  let side = abs(x) - 0.60; let round = abs(side); let slim = x - 0.13;
  let wall = abs(x) < 0.60 && y < 0.52 + teeth(x); let tower = round < 0.13 && y < 0.80 + teeth(x + 0.03); let keep = abs(x + 0.06) < 0.24 && y < 0.96 + teeth(x); let turret = abs(slim) < 0.075 && y < 1.22;
  let hat = (round < 0.17 * (1.16 - y) / 0.34 && y > 0.82) || (abs(slim) < 0.11 * (1.52 - y) / 0.32 && y > 1.20);
  let wave = 0.015 * sin(x * 40.0 - S.time * 5.0); let flag = x > 0.13 && x < 0.30 && y > 1.60 + wave && y < 1.69 + wave; let pole = abs(slim) < 0.006 && y > 1.45 && y < 1.70;
  if (flag) { return vec4f(vec3f(0.80, 0.16, 0.12) * day, 1.0); }
  if (pole) { return vec4f(vec3f(0.25, 0.20, 0.16) * day, 1.0); }
  let afloat = S.hasSea > 0.0 && S.trees == 0.0 && S.place != RIVER; // else it stands on the shore
  // In the sea the water cuts the rock off: the waves wash up it and leave it wet, with foam at the edge.
  let wash = select(-0.02, 0.035 + (0.015 + 0.05 * S.sea) * (sin(x * 9.0 + S.time * 0.9) * 0.5 + noise(x * 13.0 - S.time * 0.5, S.time * 0.6) - 0.5), afloat);
  if (y < wash) { return vec4f(0.0, 0.0, 0.0, 0.0); }
  if (afloat && y < rock && y < wash + 0.022) { return vec4f((day + vec3f(0.30, 0.33, 0.37)) * 0.95, 1.0); }
  if (y < rock && abs(x) < 1.30) {
    let grass = ramp(0.10, 0.02, rock - y); let stone = vec3f(0.30, 0.27, 0.25) * ((0.55 + 0.8 * cloudy(x * 6.0, y * 5.0, 5)) * select(1.0, 0.55 + 0.45 * ramp(0.03, 0.09, y - wash), afloat));
    return vec4f(mixed(stone, land(x * 2.0, y), grass) * (day * (0.85 + 0.25 * x * select(-1.0, 1.0, S.sun.x > S.others[i].x))) + WARM * 0.12, 1.0);
  }
  if (hat) { let shade = select(0.75, 1.10, select(slim, side, y < 1.17) > 0.0); return vec4f(select(vec3f(0.30, 0.17, 0.20), vec3f(0.92, 0.95, 1.0), S.snow > 0.0) * (day * shade) + WARM * 0.08, 1.0); }
  if (!wall && !tower && !keep && !turret) { return vec4f(0.0, 0.0, 0.0, 0.0); }
  let row = floor(y * 24.0); let brick = 0.90 + 0.10 * dice(i32(floor(x * 14.0 + 0.5 * (row - 2.0 * floor(row * 0.5)))), i32(row)) - 0.10 * ramp(0.12, 0.0, part(y * 24.0));
  let curved = select(select(0.80, 0.86 + 1.4 * slim, turret && y > 0.50), 0.92 + 1.1 * side, tower); var c = vec3f(0.56, 0.52, 0.50) * (day * (brick * curved)) + WARM * 0.12;
  let gate = abs(x) < 0.10 && y < 0.36 - 3.0 * x * x; let slits = !gate && ((round < 0.022 && abs(y - 0.62) < 0.05) || (abs(slim) < 0.016 && abs(y - 1.08) < 0.045) || (abs(abs(x + 0.06) - 0.12) < 0.022 && abs(y - 0.76) < 0.05) || (abs(abs(x) - 0.32) < 0.018 && abs(y - 0.41) < 0.04));
  if (gate) { c = vec3f(0.17, 0.11, 0.08) * day + select(vec3f(0.0, 0.0, 0.0), vec3f(0.55, 0.30, 0.10), light) * ramp(0.36, 0.10, y); }
  if (slits) { c = select(vec3f(0.10, 0.10, 0.13) * day, vec3f(1.0, 0.78, 0.36), light); }
  return vec4f(c, 1.0);
}
//= lighthouse
const LAMP = 1.30; // how high its lamp stands
fn beacon(x: f32, y: f32) -> vec4f { // a striped tower on a rock, its lamp lit from dusk to dawn
  let day = DAY; let wide = 0.13 - 0.045 * y / 1.2; let edge = x / wide; let afloat = S.hasSea > 0.0 && S.trees == 0.0 && S.place != RIVER;
  let wash = select(-0.02, 0.03 + (0.015 + 0.05 * S.sea) * (sin(x * 11.0 + S.time * 0.9) * 0.5 + noise(x * 15.0, S.time * 0.6) - 0.5), afloat); let rock = 0.20 * (1.0 - x * x * 2.2) + 0.06 * (noise(x * 7.0, 4.0) - 0.5);
  if (y < wash) { return none(); }
  if (y < rock) { return vec4f(select(vec3f(0.30, 0.27, 0.26) * (0.55 + 0.8 * cloudy(x * 7.0, y * 6.0, 5)) * day, (day + vec3f(0.30, 0.33, 0.37)) * 0.95, afloat && y < wash + 0.022), 1.0); }
  if (abs(edge) < 1.0 && y < 1.18) { let red = part(y * 2.6 + 0.1) > 0.5; let door = abs(x) < 0.03 && y < 0.30; return vec4f(select(select(vec3f(0.92, 0.90, 0.86), vec3f(0.75, 0.14, 0.12), red), vec3f(0.18, 0.12, 0.10), door) * (day * (0.95 - 0.35 * edge * edge + 0.2 * edge)) + WARM * 0.1, 1.0); }
  if (abs(x) < 0.12 && y >= 1.18 && y < 1.21) { return vec4f(vec3f(0.20, 0.20, 0.23) * day, 1.0); }
  if (abs(x) < 0.07 && y >= 1.21 && y < 1.38) { return vec4f(select(vec3f(0.55, 0.62, 0.68) * day, vec3f(1.6, 1.35, 0.80), S.dark > 0.3) * select(1.0, 0.45, abs(abs(x) - 0.035) < 0.006), 1.0); }
  if (y >= 1.38 && y < 1.50 && abs(x) < 0.10 * (1.50 - y) / 0.12) { return vec4f(vec3f(0.60, 0.12, 0.10) * day, 1.0); }
  return none();
}
fn beams(x: f32, y: f32) -> vec3f { // its light goes round: wide when it comes towards whoever looks, thin when it goes past
  var all = vec3f(0.0, 0.0, 0.0); if (S.dark < 0.3) { return all; }
  for (var i = 0; i < i32(S.otherCount); i++) {
    let it = S.others[i]; if (it.w != LIGHTHOUSE) { continue; }
    let s = sized(it); let dx = x - it.x; let dy = y - (S.horizon - 0.10 + LAMP * s); let turn = S.time * 0.7 + f32(i); let reach = cos(turn); let far = abs(dx); let d = length(vec2f(dx, dy));
    let along = ramp(0.0, 0.15, dx * reach) * abs(reach); let thick = 0.015 + 0.10 * far; all += vec3f(1.0, 0.88, 0.60) * (along * exp(-dy * dy / (thick * thick)) * 0.50 * exp(-far * 0.7) + 0.35 * exp(-d * d * 60.0) + 0.25 * max(0.0, sin(turn)) * exp(-d * d * 9.0));
  }
  return all;
}
//= bridge
fn span(x: f32, y: f32) -> vec4f { // three arches of stone, the middle one the widest
  let day = DAY; let deck = 0.46 - 0.10 * x * x; if (abs(x) > 1.35 || y > deck + 0.09 || y < -0.10) { return none(); }
  let middle = abs(x) < 0.45; let ax = select(abs(x) - 0.88, x, middle) / select(0.34, 0.38, middle); let open = y < select(0.24, 0.32, middle) * sqrt(max(0.0, 1.0 - ax * ax)) + 0.02 && abs(ax) < 1.0; if (open) { return none(); }
  let ring = y < (select(0.24, 0.32, middle) + 0.07) * sqrt(max(0.0, 1.0 - ax * ax * 0.72)) + 0.02; let rail = y > deck + 0.03 && y < deck + 0.07 && part(x * 16.0) > 0.45; if (y > deck + 0.03 && y < deck + 0.07 && !rail) { return none(); }
  let row = floor(y * 22.0); let brick = 0.88 + 0.16 * dice(i32(floor(x * 11.0 + 0.5 * (row - 2.0 * floor(row * 0.5)))), i32(row)) - 0.10 * ramp(0.14, 0.0, part(y * 22.0));
  return vec4f(vec3f(0.52, 0.47, 0.42) * (day * (brick * select(1.0, 1.18, ring) * (0.75 + 0.5 * ramp(-0.1, 0.4, y)))) + WARM * 0.12, 1.0);
}
//= train
fn railway(x: f32, y: f32, i: i32) -> vec4f { // it runs along the whole picture: an engine, five carriages and its steam; X here goes from the middle of the picture
  let day = DAY; let light = S.dark > 0.3; let track = 3.2 / (0.30 + 0.55 * S.others[i].z) * 0.5 + 2.4; let at = part(S.time * 0.05 + own(38, 0.32, 0.48)) * 2.0 * track - track; let lx = at - x; // the engine's nose at 0, the train behind it
  if (y < 0.03 && y > -0.05) { return vec4f(select(vec3f(0.30, 0.25, 0.22), vec3f(0.50, 0.50, 0.54), y > 0.012) * (day * (0.8 + 0.3 * noise(x * 60.0, y * 60.0))), 1.0); }
  for (var k = 0; k < 9; k++) { // steam, left behind and rising
    let life = part(S.time * 0.45 + f32(k) / 9.0); let px = 0.15 + life * 1.3; let py = 0.42 + life * 0.42; let r = 0.03 + 0.12 * life; let d = length(vec2f(lx - px, y - py)) + 0.05 * (noise(lx * 14.0, y * 14.0 - S.time) - 0.5);
    if (d < r && dice(k, 3) > life * 0.7) { return vec4f(mixed(day * 0.95 + vec3f(0.12, 0.13, 0.15), rgb(S.low), 0.25 + 0.5 * life), 1.0); }
  }
  if (lx < 0.0 || lx > 2.35 || y < 0.03 || y > 0.42) { return none(); }
  if (lx < 0.48) {
    let wheel = length(vec2f(part(lx / 0.12) - 0.5, (y - 0.08) / 0.12)); if (wheel < 0.42) { return vec4f(select(vec3f(0.55, 0.14, 0.10), vec3f(0.08, 0.08, 0.09), wheel > 0.30) * day, 1.0); }
    let boiler = lx > 0.02 && lx < 0.32 && y > 0.11 && y < 0.25; let cab = lx >= 0.30 && lx < 0.46 && y > 0.10 && y < 0.35; let pipe = lx > 0.07 && lx < 0.13 && y < 0.36 && y >= 0.24; let glass = lx > 0.34 && lx < 0.42 && y > 0.22 && y < 0.31;
    if (lx < 0.03 && abs(y - 0.20) < 0.02 && light) { return vec4f(1.6, 1.4, 0.9, 1.0); }
    if (glass) { return vec4f(select(vec3f(0.35, 0.42, 0.50) * day, vec3f(1.0, 0.76, 0.36), light), 1.0); }
    if (boiler || cab || pipe) { return vec4f(vec3f(0.13, 0.22, 0.17) * (day * (0.9 + 1.2 * ramp(0.11, 0.22, y))), 1.0); }
    return none();
  }
  let car = part((lx - 0.48) / 0.374); if (car < 0.05) { return none(); }
  if (y < 0.09) { let wheel = min(abs(car - 0.25), abs(car - 0.80)); if (wheel < 0.10) { return vec4f(vec3f(0.09, 0.09, 0.10) * day, 1.0); } return none(); }
  if (y > 0.32) { return none(); }
  let window = part((car - 0.05) * 5.0 / 0.95); if (y > 0.19 && y < 0.27 && window > 0.25 && window < 0.78) { return vec4f(select(vec3f(0.35, 0.42, 0.50) * day, vec3f(1.0, 0.78, 0.40), light), 1.0); }
  return vec4f(select(vec3f(0.55, 0.13, 0.12), vec3f(0.85, 0.75, 0.52), y > 0.285 || abs(y - 0.165) < 0.008) * (day * 1.05) + WARM * 0.1, 1.0);
}
//= balloon
fn aloft(x: f32, y: f32, i: i32) -> vec4f { // striped, its basket under it; it rises and sinks a little
  let day = DAY; let r = length(vec2f(x, y)); let neck = 0.42 * (0.62 + y) / 0.40;
  let hull = (y > -0.20 && r < 0.42) || (y <= -0.20 && y > -0.52 && abs(x) < min(neck, 0.37)); if (hull) {
    let half = select(max(neck, 0.05), sqrt(max(0.42 * 0.42 - y * y, 0.0004)), y > -0.20); let turn = atan2(x / half, sqrt(max(0.0, 1.0 - x * x / (half * half)))) * 2.6 + 9.0; let band = i32(floor(turn)); let k = own(39 + i, 0.0, 1.0);
    let one = mixed(vec3f(0.86, 0.16, 0.12), vec3f(0.12, 0.35, 0.70), ramp(0.45, 0.55, k)); let round = 1.0 - 0.45 * r * r / 0.18 + 0.35 * (x * select(-1.0, 1.0, S.sun.x > S.others[i].x) + y); let glow = select(0.0, 0.8 * exp(-(y + 0.5) * (y + 0.5) * 7.0), S.dark > 0.3);
    return vec4f(select(one, vec3f(0.97, 0.82, 0.42), band % 2 == 0) * (day * round * 1.1 + vec3f(1.0, 0.62, 0.28) * glow), 1.0);
  }
  if (abs(x) < 0.075 && y > -0.76 && y < -0.65) { return vec4f(vec3f(0.48, 0.32, 0.17) * (day * (0.8 + 0.3 * ramp(0.3, 0.6, part(y * 40.0)))), 1.0); }
  if (y <= -0.52 && y >= -0.65 && abs(abs(x) - 0.066) < 0.006) { return vec4f(vec3f(0.25, 0.20, 0.16) * day, 1.0); }
  if (S.dark > 0.3 && abs(x) < 0.018 && y <= -0.53 && y > -0.62) { return vec4f(1.5, 0.95, 0.40, 1.0); }
  return none();
}
//= whale
fn giant(x: f32, y: f32, i: i32) -> vec4f { // it comes up, blows, and goes down with its tail in the air
  let day = DAY; let turn = part(S.time * 0.07 + 0.25 + own(42 + i, 0.0, 0.3)); let up = ramp(0.0, 0.2, turn) * ramp(0.62, 0.45, turn); let tail = ramp(0.55, 0.68, turn) * ramp(0.95, 0.80, turn);
  let wash = 0.02 * sin(x * 9.0 + S.time) * (0.5 + S.sea); if (y < wash - 0.02) { return none(); } let skin = vec3f(0.17, 0.22, 0.29) * (0.8 + 0.4 * noise(x * 20.0, y * 30.0));
  let front = (x + 0.35) / 0.42; let rear = (x + 0.35) / 1.15; let shape = select(1.0 - rear * rear * (1.6 - 0.6 * rear), 1.0 - front * front, x < -0.35); let fin = 0.10 * ramp(0.20, 0.38, x) * ramp(0.42, 0.37, x);
  let back = up * (0.46 * sqrt(max(0.0, shape)) + fin) - 0.10; let mouth = abs(y - 0.07 * up - 0.10 * (x + 0.70)) < 0.008 && x < -0.38;
  if (y < wash + 0.02 && abs(x) < 0.85 * max(up, 0.5 * tail) && (y < back + 0.03 || tail > 0.0) && noise(x * 12.0, S.time * 0.8) > 0.35) { return vec4f((day + vec3f(0.30, 0.33, 0.37)) * 0.95, 1.0); }
  if (y < back) { return vec4f(skin * (day * ((0.7 + 1.6 * y) * select(1.0, 0.5, mouth))) + rgb(S.low) * 0.10 * ramp(0.0, 0.3, y), 1.0); }
  let blow = ramp(0.20, 0.25, turn) * ramp(0.42, 0.34, turn); let bx = x + 0.45; let by = y - 0.33; if (blow > 0.0 && by > 0.0 && by < 0.50 * blow && abs(abs(bx) - 0.30 * by) < 0.02 + 0.14 * by * noise(bx * 30.0, by * 20.0 - S.time * 6.0)) { return vec4f(day * 0.95 + vec3f(0.12, 0.14, 0.17), 1.0); }
  let h = 0.55 * tail; let tx = abs(x - 0.35); if (tail > 0.0 && ((y < h && tx < 0.05 + 0.05 * (1.0 - y / max(h, 0.01))) || (y > h - 0.10 && y < h + 0.12 && abs(y - h - 0.32 * tx + 0.45 * tx * tx) < 0.06 * (1.0 - tx / 0.40) && tx < 0.40))) { return vec4f(skin * (day * 1.1), 1.0); }
  return none();
}
//= .
fn another(x: f32, y: f32) -> vec4f {
  for (var i = 0; i < i32(S.otherCount); i++) {
    let it = S.others[i]; let s = sized(it); let foot = select(select(0.10, 0.18, it.w == WHALE), 0.06, it.w == TRAIN);
    let lx = select(x - it.x, x, it.w == TRAIN) / s; let ly = (y - select(S.horizon - foot, standing(it.y) + 0.03 * sin(S.time * 0.5 + f32(i)), it.w == BALLOON)) / s; if ((abs(lx) > 1.4 && it.w != TRAIN) || (ly < -0.1 && it.w != BALLOON) || ly > 1.8) { continue; }
    var c = vec4f(0.0, 0.0, 0.0, 0.0);
    if (it.w == CASTLE) { c = stronghold(lx, ly, S.dark > 0.3, i); }
    else if (it.w == LIGHTHOUSE) { c = beacon(lx, ly); }
    else if (it.w == BRIDGE) { c = span(lx, ly); }
    else if (it.w == TRAIN) { c = railway(lx, ly, i); }
    else if (it.w == BALLOON) { c = aloft(lx, ly, i); }
    else if (it.w == WHALE) { c = giant(lx, ly, i); }
    if (c.w > 0.0) { return c; }
  }
  return vec4f(0.0, 0.0, 0.0, 0.0);
}
//= animal
fn egg(x: f32, y: f32, cx: f32, cy: f32, rx: f32, ry: f32) -> bool { let u = (x - cx) / rx; let v = (y - cy) / ry; return u * u + v * v < 1.0; }
fn limb(x: f32, y: f32, ax: f32, ay: f32, bx: f32, by: f32, ra: f32, rb: f32) -> bool { // from A to B, RA thick at A and RB at B
  let dx = bx - ax; let dy = by - ay; let k = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy + 0.0001), 0.0, 1.0); return length(vec2f(x - ax - dx * k, y - ay - dy * k)) < ra + (rb - ra) * k;
}
fn wing(x: f32, y: f32, beat: f32, large: f32) -> bool { // from its shoulder at 0,0 up and back, with a scalloped edge
  let far = 0.42 * large; let u = -x / far; let tip = 0.95 * far * (0.35 + 0.65 * beat); if (u < -0.12 || u > 1.05) { return false; }
  let top = tip * (1.0 - pow(abs(u - 0.45) / 0.62, 2.0)); let low = -0.05 * far + tip * 0.75 * u * u + 0.10 * far * abs(sin(u * 9.5)); return y < top && y > low - 0.02;
}
fn beast(x: f32, y: f32, i: i32) -> vec4f { // put together from what is said of it; it looks to the right, its feet at 0
  let hue = rgb(S.animals[5 * i + 1]); let spotted = S.animals[5 * i + 1].w; let build = S.animals[5 * i + 2]; let head = S.animals[5 * i + 3]; let more = S.animals[5 * i + 4]; let t = S.time + f32(i) * 2.0; let day = mixed(DAY, vec3f(1.0, 0.98, 0.94) * max(DAY.x, max(DAY.y, DAY.z)), 0.65);
  let tone = 0.90 + 0.12 * noise(x * 24.0, y * 24.0) + 0.10 * noise(x * 70.0 + y * 20.0, y * 28.0); let coat = hue * (day * tone) + rgb(S.low) * 0.07 + WARM * hue; let dark = coat * 0.62; let pale = mixed(hue, vec3f(1.0, 0.95, 0.88), 0.55) * day; let eye = vec4f(0.03, 0.03, 0.05, 1.0); let bone = vec4f(vec3f(0.88, 0.82, 0.68) * day, 1.0);
  if (build.x == 0.0 && S.hasSea > 0.0) { // a fish leaps out of the water and falls back
    let turn = part(t * 0.16 + 0.12); let up = 0.62 * sin(turn * 6.2832) - 0.12; let wash = 0.02 * sin(x * 9.0 + S.time); if (y < wash) { return none(); }
    let slope = 0.85 * cos(turn * 6.2832); let ox = x - (turn - 0.25) * 1.1; let oy = y - up; let c = 1.0 / sqrt(1.0 + slope * slope); let fx = (ox + oy * slope) * c; let fy = (oy - ox * slope) * c + 0.25 * fx * fx;
    if (turn < 0.52 && abs(ox) < 0.8) {
      if (egg(fx, fy, 0.24, 0.035, 0.022, 0.022)) { return eye; }
      if (egg(fx, fy, 0.0, 0.0, 0.36, 0.145)) { return vec4f(mixed(coat, pale, ramp(0.0, -0.09, fy)), 1.0); }
      if ((fx < -0.28 && fx > -0.55 && abs(fy) < (-0.24 - fx) * 0.75 && abs(fy) > (-0.42 - fx) * 0.9) || (fy > 0.08 && fy < 0.25 - 0.9 * abs(fx + 0.04) && abs(fx) < 0.2) || limb(fx, fy, 0.08, -0.06, -0.04, -0.19, 0.045, 0.01)) { return vec4f(dark, 1.0); }
    }
    if (y < wash + 0.03 && abs(x - select(-0.28, 0.27, turn > 0.25)) < 0.16 && noise(x * 30.0, t * 5.0) > 0.35) { return vec4f((day + vec3f(0.30, 0.33, 0.37)) * 0.95, 1.0); }
    return none();
  }
  if (build.x == 0.0) { // a snake winds along the ground, its head raised
    let wave = 0.055 + 0.05 * sin(x * 11.0 - t * 1.6); let thick = 0.050 * ramp(-0.85, -0.25, x);
    if (egg(x, y, 0.66, 0.285, 0.016, 0.018)) { return eye; }
    if (head.y > 0.0 && limb(x, y, 0.64, 0.31, 0.74, 0.55, 0.018, 0.003)) { return bone; }
    if (egg(x, y, 0.63, 0.27, 0.10, 0.055) || limb(x, y, 0.42, 0.06, 0.58, 0.26, 0.05, 0.04) || (x > -0.85 && x < 0.44 && abs(y - wave) < thick)) { return vec4f(mixed(coat, pale, 0.6 * ramp(0.4, 0.6, part(x * 9.0))), 1.0); }
    if (limb(x, y, 0.72, 0.265, 0.80 + 0.02 * sin(t * 9.0), 0.25, 0.006, 0.004)) { return vec4f(0.75, 0.10, 0.12, 1.0); }
    return none();
  }
  if (build.x > 4.0) { // an insect: with wings it is in the air
    let flies = more.x > 0.0; let by = select(0.24, 0.62 + 0.05 * sin(t * 1.7), flies); let beat = 0.82 + 0.18 * sin(t * select(9.0, 5.0, more.x > 1.0)); let bee = head.w == 5.0; let hy = y - by;
    if (egg(x, hy, 0.29, 0.05, 0.022, 0.026)) { return vec4f(0.92, 0.92, 0.90, 1.0); }
    if (egg(x, hy, 0.24, 0.02, 0.085, 0.08)) { return vec4f(dark, 1.0); }
    if ((bee && limb(x, hy, -0.24, 0.0, -0.36, -0.03, 0.022, 0.003))) { return vec4f(dark * 0.5, 1.0); }
    if (egg(x, hy, -0.03, 0.0, select(0.25, 0.20, more.x > 1.0), select(0.14, 0.050, more.x > 1.0))) { return vec4f(select(coat, dark * select(1.0, 0.3, bee), part(x * 9.0) > 0.55 && more.x < 2.0), 1.0); }
    if (flies) {
      let size = select(0.6, 1.0, more.x > 1.0); let wx = (x + 0.02) / size; let wy = (hy - 0.03) / (size * beat);
      if (egg(wx, wy, -0.20, 0.26, 0.24, 0.27) || egg(wx, wy, 0.15, 0.40, 0.25, 0.39)) { let rim = !(egg(wx, wy, -0.20, 0.26, 0.20, 0.22) || egg(wx, wy, 0.15, 0.40, 0.21, 0.34)); let dot = egg(wx, wy, -0.24, 0.30, 0.06, 0.06) || egg(wx, wy, 0.18, 0.54, 0.07, 0.09); return vec4f(select(select(mixed(hue, vec3f(1.0, 1.0, 1.0), 0.15) * (day * 1.15), dark * 0.6, rim), pale, dot), 1.0); }
    }
    for (var k = 0; k < i32(build.x * 0.5); k++) { let at = -0.16 + 0.32 * f32(k) / max(1.0, build.x * 0.5 - 1.0); let out = at * 2.4; if (limb(x, hy, at, -0.03, out, select(0.06, -0.10, flies), 0.012, 0.010) || limb(x, hy, out, select(0.06, -0.10, flies), out * 1.35, select(-0.24, -0.19, flies), 0.010, 0.007)) { return vec4f(dark * 0.8, 1.0); } }
    if (limb(x, hy, 0.27, 0.08, 0.40, 0.21, 0.008, 0.006) || limb(x, hy, 0.24, 0.08, 0.32, 0.24, 0.008, 0.006)) { return vec4f(dark * 0.8, 1.0); }
    return none();
  }
  let two = build.x == 2.0; let leg = build.y; let ry = select(0.150, 0.215, build.w > 0.0); let rx = select(0.40, 0.27, two); let cy = leg + ry * 0.85; let breath = 0.004 * sin(t * 1.6);
  let nx = rx * 0.80; let ny = cy + ry * 0.35; let hx = nx + select(0.20, 0.10, two) + select(0.02, 0.07, two) * build.z; let hy = ny + select(0.05, 0.17, two) + select(0.44, 0.33, two) * build.z + 0.012 * sin(t * 0.8); let r = select(0.095, 0.115, more.w > 0.0 || build.w > 0.0);
  // The head and what is on it.
  let owl = two && more.w > 0.0 && build.z == 0.0; let look = r * select(0.20, 0.34, more.w > 0.0); if (!owl && egg(x, y, hx + r * 0.42, hy + r * 0.25, look, look)) { return select(eye, vec4f(1.0, 0.86, 0.35, 1.0), more.w > 0.0 && !egg(x, y, hx + r * 0.46, hy + r * 0.25, look * 0.5, look * 0.5)); }
  if (owl) { // large eyes in a round face that looks at us
    let fx = abs(x - hx + 0.03); let fy = y - hy; if (egg(fx, fy, 0.055, 0.01, 0.022, 0.024)) { return eye; } if (egg(fx, fy, 0.055, 0.01, 0.048, 0.050)) { return vec4f(1.0, 0.80, 0.25, 1.0); }
    if (fx < 0.022 && fy < -0.02 && fy > -0.085 + fx * 2.0) { return vec4f(vec3f(0.95, 0.62, 0.16) * day, 1.0); } if (egg(fx, fy, 0.055, 0.01, 0.075, 0.080)) { return vec4f(pale * 0.8, 1.0); }
    if (egg(fx, fy, 0.0, 0.0, 0.150, 0.130) || (fy > 0.05 && fy < 0.19 && fx > 0.05 && fx < 0.15 && fy < 0.05 + (fx - 0.02) * 1.3)) { return vec4f(coat, 1.0); }
  }
  if (head.w == 4.0 && x > hx + r * 0.5 && x < hx + r + 0.13 && abs(abs(y - hy + r * 0.38) - (x - hx - r * 0.5) * 0.28) < 0.004) { return vec4f(pale, 1.0); }
  if (head.y == 1.0 && (limb(x, y, hx - 0.01, hy + r * 0.8, hx - 0.06, hy + r + 0.13, 0.020, 0.012) || limb(x, y, hx - 0.06, hy + r + 0.13, hx - 0.02, hy + r + 0.20, 0.012, 0.004))) { return bone; }
  if (head.y == 3.0 && limb(x, y, hx + r * 0.35, hy + r * 0.8, hx + r * 0.35 + 0.13, hy + r + 0.26, 0.020, 0.003)) { return bone; }
  if (head.y == 2.0) { for (var k = 0; k < 2; k++) { let ax = hx - 0.02 - 0.05 * f32(k); let ay = hy + r * 0.8; if (limb(x, y, ax, ay, ax - 0.10, ay + 0.18, 0.012, 0.009) || limb(x, y, ax - 0.10, ay + 0.18, ax + 0.01, ay + 0.33, 0.009, 0.005) || limb(x, y, ax - 0.06, ay + 0.11, ax + 0.06, ay + 0.19, 0.008, 0.004) || limb(x, y, ax - 0.08, ay + 0.20, ax - 0.17, ay + 0.30, 0.008, 0.004)) { return bone; } } }
  if (head.x == 3.0 && (limb(x, y, hx - 0.03, hy + r * 0.7, hx - 0.09, hy + r + 0.24, 0.030, 0.022) || limb(x, y, hx + 0.02, hy + r * 0.7, hx + 0.01, hy + r + 0.25, 0.030, 0.022))) { return vec4f(coat, 1.0); }
  if (head.x == 2.0 && head.w != 2.0 && (egg(x, y, hx - 0.055, hy + r * 0.95, 0.050, 0.052) || egg(x, y, hx + 0.045, hy + r * 0.95, 0.044, 0.048))) { return vec4f(dark, 1.0); }
  if (head.x == 2.0 && head.w == 2.0 && egg(x, y, hx - r * 0.75, hy - 0.01, 0.10 + 0.012 * sin(t * 1.3), 0.14)) { return vec4f(dark, 1.0); }
  if (head.x == 1.0 && y > hy + r * 0.4 && (abs(x - hx + 0.055) < (hy + r + 0.10 - y) * 0.38 || abs(x - hx - 0.02) < (hy + r + 0.09 - y) * 0.36) && y < hy + r + 0.10) { return vec4f(dark, 1.0); }
  let snout = select(select(select(0.10, 0.03, two), 0.18, head.w == 3.0), 0.0, head.w == 4.0); if (egg(x, y, hx, hy, r * 1.05, r * 0.95) || (head.w != 1.0 && !owl && limb(x, y, hx, hy - r * 0.15, hx + r + snout * 0.75, hy - r * 0.38, r * 0.72, r * 0.42))) { return vec4f(coat * 1.05, 1.0); }
  if (!owl && (head.w == 1.0 || (two && head.w == 0.0)) && x > hx + r * 0.7 && abs(y - hy + 0.012 + 0.10 * (x - hx - r)) < (hx + r + 0.14 - x) * 0.27) { return vec4f(vec3f(0.95, 0.62, 0.16) * day, 1.0); }
  if (head.w == 2.0) { let sway = 0.03 * sin(t * 0.9); if (limb(x, y, hx + r * 0.7, hy - 0.02, hx + r + 0.13, hy - 0.20, 0.050, 0.036) || limb(x, y, hx + r + 0.13, hy - 0.20, hx + r + 0.11 + sway, max(0.06, hy - 0.46), 0.036, 0.022) || limb(x, y, hx + r + 0.11 + sway, max(0.06, hy - 0.46), hx + r + 0.18 + sway, max(0.09, hy - 0.45), 0.022, 0.018)) { return vec4f(coat, 1.0); } }
  // A mane hangs from the neck, or stands round a head on a short one.
  if (more.z == 1.0 && (limb(x, y, nx - 0.07, ny + 0.03, hx - 0.07, hy + 0.05, 0.075 + 0.02 * noise(x * 40.0, y * 40.0), 0.06) || (build.z == 0.0 && egg(x, y, hx - 0.03, hy - 0.02, r * (1.55 + 0.25 * noise(x * 30.0, y * 30.0)), r * 1.65)))) { return vec4f(dark * 0.8, 1.0); }
  // The wing on this side lies over the body: a bird keeps it folded, whatever has four legs beats it.
  if (more.x > 0.0 && (!two || S.animals[5 * i].y > 0.0) && wing(x - 0.12, y - cy - ry * 0.45, 0.55 + 0.45 * sin(t * 1.8), select(1.0, 1.75, more.x > 1.0))) { return vec4f(mixed(dark, pale, 0.25 + 0.25 * ramp(0.35, 0.65, part(x * 9.0 - y * 3.0))), 1.0); }
  if (two && S.animals[5 * i].y == 0.0 && egg(x + 0.45 * (y - cy), y, -0.06, cy + 0.01, 0.20, ry * 0.62)) { return vec4f(dark * (0.9 + 0.25 * part(x * 14.0)), 1.0); }
  if (limb(x, y, nx - 0.03, ny - 0.04, hx - 0.02, hy, select(0.115, 0.085, two), select(0.075, 0.055, two))) { return vec4f(coat, 1.0); }
  if (more.y > 0.0 && egg(x, y, -0.04, cy + ry * 0.85, 0.17, 0.17)) { return vec4f(coat * 0.95, 1.0); }
  let puff = select(0.0, 0.035 * abs(sin(atan2(y - cy, x) * 9.0)), more.z == 3.0);
  if (egg(x, y - breath, 0.0, cy, rx + puff, ry + puff) || (!two && (egg(x, y - breath, rx * 0.50, cy - 0.022, rx * 0.50 + puff, ry * 1.08 + puff) || egg(x, y - breath, -rx * 0.55, cy - 0.006, rx * 0.46 + puff, ry * 0.98 + puff) || limb(x, y - breath, -rx * 0.5, cy + ry * 0.45, rx * 0.5, cy + ry * 0.45, ry * 0.52 + puff, ry * 0.58 + puff)))) { let mark = spotted > 0.0 && noise(x * 17.0 + 3.0, y * 17.0) > 0.60; return vec4f(select(mixed(coat, pale, 0.55 * ramp(-0.2, -0.9, (y - cy) / ry)) * (0.88 + 0.25 * ramp(-0.8, 0.8, (y - cy) / ry)), dark, mark), 1.0); }
  if (more.z == 2.0 && y > cy && y < cy + ry * sqrt(max(0.0, 1.0 - x * x / (rx * rx))) + 0.07 * (1.0 - abs(part(x * 11.0) - 0.5) * 2.0) && abs(x) < rx) { return vec4f(dark, 1.0); }
  // Tail and legs, the far ones darker.
  let tx = -rx * 0.92; let ty = cy + ry * 0.25; let swing = 0.05 * sin(t * 1.5);
  if (two && head.z > 0.0 && limb(x, y, tx + 0.06, ty, tx - 0.10 - 0.10 * head.z, ty - 0.06 - 0.04 * head.z, 0.06, 0.035)) { return vec4f(dark, 1.0); }
  if (!two && head.z == 1.0 && egg(x, y, tx - 0.035, ty + 0.01 + swing * 0.2, 0.065, 0.060)) { return vec4f(mixed(coat, pale, 0.3), 1.0); }
  if (!two && head.z == 2.0 && (limb(x, y, tx, ty, tx - 0.17, ty - 0.10 + swing, 0.045, 0.026) || limb(x, y, tx - 0.17, ty - 0.10 + swing, tx - 0.36, ty - 0.08 + 2.4 * swing, 0.026, 0.010))) { return vec4f(coat, 1.0); }
  if (!two && head.z == 3.0 && (limb(x, y, tx, ty - 0.02, tx - 0.18, ty + 0.05 + swing, 0.035, 0.085) || limb(x, y, tx - 0.18, ty + 0.05 + swing, tx - 0.33, ty + 0.13 + swing, 0.085, 0.022))) { return vec4f(mixed(coat, pale, 0.8 * ramp(tx - 0.24, tx - 0.32, x)), 1.0); }
  let stout = select(select(0.036, 0.058, build.w > 0.0), 0.014, two);
  if (S.animals[5 * i].y > 0.0) { // in the air its legs are folded back against the body
    for (var k = 0; k < 4; k++) { let near = k % 2 == 0; let front = k > 1; let at = select(select(-rx * 0.62, rx * 0.50, front), -0.10, two) + select(0.06, 0.0, near); let low = cy - ry * select(1.0, 0.8, two);
      if (limb(x, y, at, cy - ry * 0.4, at + select(0.06, 0.0, two), low - 0.03, stout * 2.0, stout * 1.1) || limb(x, y, at + select(0.06, 0.0, two), low - 0.03, at - 0.15, low - 0.02, stout * 1.05, stout * 0.7)) { return vec4f(select(dark * 0.8, coat * 0.92, near), 1.0); } }
    return none();
  }
  if (!two) { for (var k = 0; k < 4; k++) { // the front knee stands a little forward, the hock of a hind leg back
    let near = k % 2 == 0; let front = k > 1; let at = select(-rx * 0.70, rx * 0.60, front) + select(0.11, 0.0, near); let high = cy - ry * 0.35; let mid = leg * select(0.52, 0.48, front); let bend = select(-0.055, 0.018, front) * select(1.0, 0.4, build.w > 0.0);
    if (limb(x, y, at + select(0.02, 0.0, front), high, at + bend, mid, stout * select(2.3, 1.9, front), stout * 1.05) || limb(x, y, at + bend, mid, at, stout * 0.8, stout * 1.05, stout * 0.82) || limb(x, y, at, stout * 0.7, at + 0.03, stout * 0.7, stout * 0.7, stout * 0.7)) { return vec4f(select(dark * 0.8, coat * 0.92, near), 1.0); }
  } }
  for (var k = 0; k < 2 && two; k++) {
    let near = k % 2 == 0; let at = select(select(-rx * 0.66, rx * 0.62, k > 1), -0.02, two) + select(0.10, 0.0, near); let step = 0.0; let foot = select(at, at + 0.02, two);
    if (limb(x, y, at, cy - ry * 0.4, foot + step, stout * 0.8, stout * 1.35, stout) || (two && y < 0.03 && y > 0.0 && x > foot - 0.03 && x < foot + 0.09)) { return vec4f(select(select(dark * 0.8, coat * 0.92, near), vec3f(0.80, 0.52, 0.18) * day, two), 1.0); }
  }
  return none();
}
//= .
fn shaded(x: f32, y: f32) -> f32 { // under each animal, and where one is not known yet
  var light = 1.0;
  for (var i = 0; i < i32(S.animalCount); i++) {
    let it = S.animals[5 * i]; let s = it.w; let waits = S.animals[5 * i + 1].w < 0.0; if (!waits && S.animals[5 * i + 2].x == 0.0 && S.hasSea > 0.0) { continue; }
    let u = (x - it.x) / (s * (0.60 + select(0.0, 0.10 * sin(S.time * 2.6), waits))); let v = (y - S.stand) / (s * 0.060); light = min(light, 1.0 - select(0.45, 0.60, waits) * ramp(1.0, 0.35, u * u + v * v));
  }
  return light;
}
fn risen() -> f32 { let left = clamp(1.0 - (S.time - S.rose) / 0.9, 0.0, 1.0); return select(1.0, 1.0 - left * left, S.rose > 0.0); } // out of its shadow, from the moment ROSE
fn herd(x: f32, y: f32) -> vec4f {
  for (var i = 0; i < i32(S.animalCount); i++) {
    let it = S.animals[5 * i]; let s = it.w; let wet = S.animals[5 * i + 2].x == 0.0 && S.hasSea > 0.0; let flip = select(1.0, -1.0, it.x > 0.15); let lx = (x - it.x) * flip / s; var ly = (y - select(S.stand, S.horizon - 0.13, wet)) / (s * max(0.02, risen()));
    ly -= max(0.0, min(it.y * 1.1, 0.88 - S.stand - 1.35 * s) + 0.04 * sin(S.time * 0.9)) * select(0.0, risen(), it.y > 0.0) / s; // with wings, as high as the picture allows
    if (abs(lx) > 1.3 || ly < -0.05 || ly > 1.7) { continue; } if (S.animals[5 * i + 1].w >= 0.0) { let c = beast(lx, ly, i); if (c.w > 0.0) { return c; } }
  }
  if (S.hasSea > 0.0 && S.place != BEACH) { // in the water whatever has legs stands on a bank of sand
    for (var i = 0; i < i32(S.animalCount); i++) {
      let it = S.animals[5 * i]; if (S.animals[5 * i + 2].x == 0.0 || it.y > 0.0) { continue; } let u = (x - it.x) / (it.w * 0.95); let v = (y - S.stand + 0.02) / (it.w * 0.11);
      if (u * u + v * v < 0.92 + 0.10 * noise(u * 9.0 + S.time * 0.5, v * 2.0)) { return vec4f(vec3f(0.80, 0.66, 0.45) * ((0.85 + 0.3 * noise(u * 50.0, v * 12.0)) * shaded(x, y)) * (DAY + WARM), 0.5); }
    }
  }
  return none();
}
//= boat
fn sail(x: f32, y: f32) -> vec4f {
  for (var i = 0; i < i32(S.boatCount); i++) {
    let s = 0.25 + 0.65 * S.boats[i].z; let foot = S.horizon - 0.05 - 0.16 * s + 0.03 * sin(S.time * 1.1 + f32(i)) * (0.4 + S.sea); let a = 0.07 * sin(S.time * 0.9 + f32(i)) * (0.3 + S.sea);
    let dx = (x - S.boats[i].x) / s; let dy = (y - foot) / s; let lx = dx + dy * a; let ly = dy - dx * a; let day = DAY;
    if (ly > -0.02 && ly < 0.16 && abs(lx) < 0.32 + 0.75 * ly) { return vec4f(select(vec3f(0.50, 0.20, 0.11), vec3f(0.85, 0.80, 0.72), ly > 0.125) * (day * (1.0 + 0.2 * ramp(0.0, 0.3, part(ly * 30.0)))) + WARM * 0.2, 1.0); }
    if (ly >= 0.16 && ly < 1.05 && abs(lx) < 0.012) { return vec4f(vec3f(0.35, 0.24, 0.16) * day, 1.0); }
    if (ly > 0.24 && ly < 1.0 && ((lx > 0.03 && lx < (1.0 - ly) * 0.62) || (lx < -0.03 && -lx < (0.92 - ly) * 0.40))) {
      return vec4f(vec3f(1.0, 0.97, 0.90) * (day * (0.85 + 0.25 * select(0.4, 1.0 - lx, lx > 0.0))) + rgb(S.low) * 0.12 + select(vec3f(0.0, 0.0, 0.0), vec3f(0.16, 0.18, 0.22), S.moon.w > 0.0), 1.0);
    }
  }
  return vec4f(0.0, 0.0, 0.0, 0.0);
}

//= fire
fn burn(x: f32, y: f32, behind: vec3f) -> vec3f {
  var c = behind;
  if (S.hasSea > 0.0 && S.place != BEACH) { // on water it has a bank of sand to stand on
    for (var i = 0; i < i32(S.fireCount); i++) {
      let s = firesize(S.fires[i].z); let lx = (x - S.fires[i].x) / s; let ly = (y - S.fires[i].y + 0.10 * s) / s;
      if (ly < 0.13 - 0.16 * lx * lx + 0.03 * noise(lx * 6.0, 2.0) && ly > -0.10 + 0.05 * lx * lx + 0.02 * noise(lx * 9.0 + S.time, 5.0)) { c = vec3f(0.80, 0.66, 0.45) * (0.85 + 0.3 * noise(lx * 50.0, ly * 90.0)) * (DAY + WARM); }
    }
  }
  for (var i = 0; i < i32(S.fireCount); i++) {
    let s = firesize(S.fires[i].z); let lx = (x - S.fires[i].x) / s; let ly = (y - S.fires[i].y) / s; if (abs(lx) > 0.9 || ly < -0.15 || ly > 1.9) { continue; }
    if (ly > -0.09 && ly < 0.09 && abs(lx) < 0.36 && (abs(ly - lx * 0.18) < 0.035 || abs(ly + lx * 0.18) < 0.035)) { c = vec3f(0.20, 0.10, 0.05) + vec3f(0.9, 0.25, 0.05) * (0.7 * ramp(0.35, 0.75, noise(lx * 14.0, S.time * 2.0))); }
    let up = ly + 0.04; let sway = (cloudy(lx * 3.0, up * 2.2 - S.time * 1.9, 4) - 0.47) * (0.15 + 0.75 * up); let edge = 0.27 * sqrt(clamp(up * 9.0, 0.0, 1.0)) * (1.0 - up / (1.05 * flicker(i))) - abs(lx + sway);
    if (up > 0.0 && edge > -0.02) { let hot = clamp(edge / 0.17, 0.0, 1.0) * (1.1 - 0.6 * up); c = mixed(c, mixed(vec3f(0.95, 0.22, 0.04), mixed(vec3f(1.0, 0.62, 0.12), vec3f(1.0, 0.95, 0.65), hot * 1.5 - 0.6), hot * 1.8), ramp(-0.02, 0.05, edge)); }
    for (var k = 0; k < 7; k++) {
      let life = part(S.time * (0.22 + 0.1 * dice(k, i)) + dice(k, i + 4)); let sx = (dice(k, i + 7) - 0.5) * 0.5 + 0.15 * sin(S.time * 2.0 + f32(k) * 2.0) * life;
      c += vec3f(1.0, 0.55, 0.15) * ((1.0 - life) * ramp(0.024, 0.012, length(vec2f(lx - sx, ly - 0.35 - 1.4 * life))));
    }
  }
  return c;
}

//= .
fn bloom(k: f32) -> vec3f { return mixed(mixed(rgb(S.flowersAre), rgb(S.flowersAre) * vec3f(0.62, 0.45, 0.75), ramp(0.55, 0.9, k)), vec3f(1.0, 0.93, 0.80), ramp(0.35, 0.05, k) * 0.7); }
fn ground(x: f32, y: f32) -> vec3f {
  let depth = (S.horizon - y) / (1.001 + S.horizon); let wide = 1.0 / (0.25 + depth); let near = land(x, depth); let u = x * wide; let v = wide * 2.6;
  let rolls = cloudy(u * 0.9 + own(35, 0.0, 90.0), v * 1.6, 5); let slope = rolls - cloudy(u * 0.9 + own(35, 0.0, 90.0) + 0.10, v * 1.6 - 0.06, 5); var soil = land(u, depth * wide * 2.0);
  if (S.place == AIR && S.snow == 0.0 && S.sand == 0.0) { // fields, each its own green or gold, with hedges between them
    let far = 0.55 / (0.10 + depth); let fu = x * far * 1.7 + far * 0.7 + 0.25 * noise(x * far, far); let fv = far * 2.3 - x * 0.5; let i = i32(floor(fu)); let j = i32(floor(fv)); let field = dice(i, j); let hedge = min(min(part(fu), 1.0 - part(fu)), min(part(fv), 1.0 - part(fv)));
    soil = mixed(soil, mixed(vec3f(0.20, 0.38, 0.16), vec3f(0.66, 0.60, 0.28), field * field) * (0.85 + 0.3 * noise(fu * 30.0, fv * 4.0)), 0.8); soil = soil * (0.65 + 0.35 * ramp(0.0, 0.05, hedge));
  }
  if (S.flowers > 0.0) { soil = mixed(soil, bloom(noise(u * 1.3, v * 2.0)) * (0.75 + 0.5 * noise(x * 60.0, y * 130.0)), S.flowers * ramp(0.62, 0.40, noise(u * 9.0, depth * wide * 60.0) - 0.25 * noise(u * 1.1 + 5.0, v)) * ramp(0.02, 0.10, depth) * 0.85); }
  var c = soil * (DAY * ((0.95 + 0.25 * depth) * (0.72 + 0.5 * rolls + 2.2 * slope))) + near * WARM * 1.5;
  if (S.moon.w > 0.0) { c += near * vec3f(0.10, 0.12, 0.17); }
  if (S.sun.w > 0.0) { c += near * vec3f(0.22, 0.14, 0.04); }
  return mixed(c, rgb(S.low) * 0.85, 0.55 * exp(-depth * 9.0) * (1.0 - 0.5 * S.dark) + 0.10 * exp(-depth * 3.0));
}
fn scene(px: f32, py: f32) -> vec3f { // X from -1.6 to 1.6, Y from -1 to 1
  var x = px; var y = py;
  if (S.place == BOAT) { let a = 0.05 * sin(S.time * 0.7) * (0.4 + S.sea); x = px + py * a; y = py - px * a + 0.03 * sin(S.time * 0.9) * (0.3 + S.sea); }
  WARM = warmth(x, y); var c = vec3f(0.0, 0.0, 0.0); var thing = vec4f(0.0, 0.0, 0.0, 0.0);
  ABOUT = 0.0;
  if (S.animalCount > 0.0) { thing = herd(x, y); ABOUT = select(0.0, 1.0, S.about == ANIMAL && thing.w == 1.0); }
  if (thing.w < 1.0 && S.about == HOUSE) { let it = home(x, y); if (it.w > 0.0) { thing = it; ABOUT = 1.0; } }
  if (thing.w < 1.0 && S.about == OTHER) { let it = another(x, y); if (it.w > 0.0) { thing = it; ABOUT = 1.0; } }
  if (thing.w == 0.0 && S.boatCount > 0.0) { thing = sail(x, y); ABOUT = select(0.0, 1.0, S.about == SAIL && thing.w > 0.0); }
  if (thing.w == 0.0 && S.houseCount > 0.0) { thing = home(x, y); }
  if (thing.w == 0.0 && S.otherCount > 0.0) { thing = another(x, y); }
  if (thing.w == 0.0 && S.trees > 0.0 && S.place != SPACE && S.place != MOUNTAIN) { thing = grove(x, y, S.horizon, select(select(0.62, 0.26, S.place == CLIFF), 0.16, S.place == AIR)); }
  let edge = S.horizon - y - shore(x); let wet = y < S.horizon && S.hasSea > 0.0 && edge >= 0.0;
  if (thing.w > 0.0) { c = rgb(thing); }
  else if (y < S.horizon && !wet) { c = ground(x, y) * ((0.75 + 0.25 * ramp(0.0, -0.02, edge)) * shaded(x, y)); }
  else {
    var wave = vec4f(-1.0, 0.0, 0.0, 0.0); var hx = x; var hy = y;
    if (wet) { wave = swell(x, y); hx = x + 0.3 * wave.w; hy = S.horizon + 0.12 + 0.5 * (1.0 - (wave.x + 1.0) / 22.0) + 0.3 * wave.w; }
    c = heaven(hx, hy, wet); if (wet) { c = water(x, y, wave, c); }
    //= hills
    if (S.hills > 0.0 && !wet) {
      for (var k = 2; k >= 0; k--) {
        let top = ridge(x, k); if (y > top) { continue; }
        let white = S.snow > 0.0 || (S.hills > 0.65 && y > top - 0.05 - 0.22 * (S.hills - 0.5) * noise(x * 9.0, f32(k)));
        var rock = select(select(vec3f(0.22, 0.30, 0.36), vec3f(0.13, 0.30, 0.17), k == 2), vec3f(0.86, 0.90, 0.98), white); if (S.sand > 0.0 && S.snow == 0.0) { rock = vec3f(1.02, 0.68, 0.32); } rock = rock * (0.80 + 0.45 * cloudy(x * 14.0 + (top - y) * 5.0, (top - y) * 11.0 + 9.0 * f32(k), 4));
        let slope = clamp(0.5 + 6.0 * (ridge(x + 0.03, k) - top), 0.0, 1.0);
        c = mixed(rock * (DAY * (0.65 + 0.6 * slope)) + rock * WARM * select(0.2, 0.7, k == 2), mixed(rgb(S.low), rgb(S.top), 0.25), 0.58 - 0.24 * f32(k)); break;
      }
    }
  }
  //= lighthouse
  if (S.otherCount > 0.0) { c += beams(x, y); }
  //= .
  //= mist
  if (S.mist > 0.0) {
    let band = exp(-abs(y - S.horizon + 0.05) * between(5.0, 1.2, S.mist)) * (0.35 + 0.9 * cloudy(x * 1.4 + S.time * 0.10, y * 5.0 - S.time * 0.03, 4));
    c = mixed(c, mixed(rgb(S.low), vec3f(0.85, 0.88, 0.92), 0.25 * (1.2 - S.dark)) + WARM * 0.25, band * (0.35 + 0.75 * S.mist) * (1.0 - 0.7 * ABOUT));
  }
  return c;
}

//= from
// What stands close to whoever looks: it tells the places apart.
fn close(px: f32, y: f32, behind: vec3f) -> vec3f {
  if (ABOUT > 0.0) { return behind; } let day = DAY; let warm = WARM; var c = behind; var x = px; if (own(17, 0.0, 1.0) > 0.5 && (S.place == CLIFF || S.place == BEACH)) { x = -px; }
  if (S.place == BEACH) {
    let edge = -0.55 + 0.16 * x + 0.05 * sin(x * 2.0 + 1.0) + 0.05 * sin(S.time * 0.7) * (0.4 + S.sea);
    if (y < edge + 0.05) { c = mixed(c, day * 0.75 + vec3f(0.38, 0.40, 0.42), ramp(0.05, 0.0, y - edge) * ramp(-0.10, 0.0, y - edge - 0.03 * noise(x * 14.0, S.time)) * 0.85); }
    if (y < edge - 0.03) { let sand = land(x, y); c = mixed(c, sand * (day * select(0.85, 1.15, y < edge - 0.16)) * (0.92 + 0.16 * noise(x * 90.0, y * 140.0)) + sand * warm * 1.3, ramp(0.0, 0.05, edge - 0.03 - y)); }
  }
  if (S.place == RIVER) {
    let under = S.horizon - y; let bend = own(11, -0.6, 0.6) * (1.0 - under) + own(12, 0.10, 0.45) * sin(under * own(13, 2.0, 6.0)) * under;
    let bank = 0.08 + own(14, 0.5, 1.1) * pow(clamp(under, 0.0, 1.0), 0.8) + 0.07 * sin(under * 7.0 + select(3.0, 1.0, x > 0.0)) + 0.03 * noise(under * 30.0, select(8.0, 3.0, x > 0.0));
    if (under > 0.0 && abs(x - bend) > bank) { c = land(x * 2.0, under * 3.0) * (day * ((0.60 + 0.45 * ramp(0.0, 0.12, abs(x - bend) - bank)) * shaded(x, y))) + land(x, under) * warm; }
  }
  if (S.place == LAKE) { // reeds
    for (var k = 0; k < 2; k++) {
      let cell = x * select(11.0, 17.0, k == 1) + 5.0 * f32(k) + own(10, 0.0, 90.0); let i = i32(floor(cell)); if (dice(i, k + 31) > ramp(0.15, 1.3, abs(x)) * 1.1) { continue; }
      let up = (y + 1.0) / (0.30 + 0.45 * dice(i, k + 11)); let at = abs(part(cell) - 0.5 - 0.25 * sin(S.time * 0.8 + f32(i)) * up * up); let head = up > 0.72 && up < 0.94 && at < 0.17;
      if (up < 1.0 && (at < 0.07 || head)) { c = select(select(vec3f(0.22, 0.36, 0.14), vec3f(0.55, 0.56, 0.50), S.snow > 0.0), vec3f(0.40, 0.24, 0.13), head) * (day * 0.9) + warm * 0.1; }
    }
  }
  if (S.place == CLIFF) {
    let edge = -1.15 + own(15, 0.9, 1.7) * ramp(own(16, 0.1, 0.6), 1.4, -x) + 0.16 * cloudy(x * 5.0, 3.0 + own(10, 0.0, 90.0), 5);
    if (x < -0.05 && y < edge) { c = mixed(vec3f(0.30, 0.26, 0.25) * (0.55 + 0.8 * cloudy(x * 6.0, y * 3.0, 6)), select(vec3f(0.25, 0.42, 0.18), vec3f(0.9, 0.94, 1.0), S.snow > 0.0), ramp(0.06, 0.01, edge - y)) * day + warm * 0.12; }
  }
  if (S.place == BOAT) {
    let bow = -0.56 - 0.26 * x * x;
    if (y < bow) { c = vec3f(0.46, 0.29, 0.17) * (day * (0.75 + 0.35 * ramp(0.05, 0.12, part((x / (0.3 + bow - y)) * 0.55))) * (0.85 + 0.3 * noise(x * 6.0 / (0.3 + bow - y), y * 40.0))) + warm * 0.15; }
    if (abs(y - bow) < 0.022) { c = vec3f(0.85, 0.80, 0.70) * (day * 1.05); }
    if (abs(x) < 0.012 && y > bow && y < bow + 0.34) { c = vec3f(0.75, 0.70, 0.62) * day; }
  }
  if (S.place == AIR && y < S.horizon) { // clouds below: each has a lit side, and its shadow lies on the land
    let far = 0.75 / (0.16 + S.horizon - y); let u = x * far * 1.5 + S.time * 0.05 + own(36, 0.0, 90.0); let v = far * 3.4 + own(37, 0.0, 90.0); let cover = 0.60 - 0.14 * S.clouds; let fade = ramp(0.0, 0.10, S.horizon - y);
    c = c * (1.0 - 0.45 * fade * ramp(cover, cover + 0.10, cloudy(u + 0.10, v + 0.42, 4)));
    let body = cloudy(u, v, 6); let lit = clamp(0.5 + 5.0 * (body - cloudy(u - 0.10, v - 0.16, 5)) + 1.6 * (body - cover), 0.0, 1.0);
    c = mixed(c, mixed(mixed(rgb(S.top), rgb(S.low), 0.7) * 0.72, mixed(rgb(S.low), vec3f(1.0, 1.0, 1.0), 0.65 * (1.0 - S.dark)), lit), fade * ramp(cover, cover + 0.07, body) * 0.96);
  }
  if ((S.place == HILL && S.sand == 0.0) || S.place == MOUNTAIN) {
    let cell = x * 26.0; let i = floor(cell); let h = 0.08 + own(18, 0.08, 0.45) * dice(i32(i), i32(S.number)); let lean = 0.35 * sin(S.time * 0.9 + i * 0.4) * (y + 1.0);
    if (y < h - 1.0 && abs(part(cell + lean * 3.0) - 0.5) < 0.42 * (1.0 - (y + 1.0) / h)) { c = select(vec3f(0.16, 0.34, 0.12), vec3f(0.55, 0.60, 0.62), S.snow > 0.0) * (day * 1.1) + warm * 0.12; }
  }
  if (S.place == FOREST) {
    for (var k = 0; k < 8; k++) {
      let trunk = S.trunks[k]; let w = trunk.y * (1.0 + 0.5 * ramp(-0.6, -1.0, y)) + 0.012 * noise(y * 9.0, trunk.x * 7.0); let off = x - trunk.x - trunk.z * y; if (abs(off) >= w) { continue; }
      let side = select(-off, off, trunk.x < S.middle) / w; c = vec3f(0.20, 0.14, 0.11) * (day * (0.40 + 0.65 * cloudy(x * 40.0, y * 4.0, 3))) + warm * vec3f(0.5, 0.4, 0.3) * (0.35 + 0.35 * side);
      if (S.snow > 0.0 && side < -0.65) { c = vec3f(0.85, 0.9, 0.98) * day; }
    }
  }
  if (S.place == VALLEY) {
    let steep = select(own(8, 0.9, 2.2), own(7, 0.9, 2.2), x < S.middle); let wall = -1.05 + steep * pow(clamp(abs(x - S.middle) - S.wide, 0.0, 2.6), own(9, 0.6, 1.3)) + 0.30 * (cloudy(x * 3.5 + 8.0, 2.0 + own(10, 0.0, 90.0), 6) - 0.5); let deep = wall - y;
    if (deep > 0.0) { c = mixed(select(vec3f(0.24, 0.25, 0.27), vec3f(0.88, 0.92, 1.0), S.snow > 0.0 && deep < 0.25 + 0.1 * noise(x * 20.0, 4.0)), vec3f(0.13, 0.22, 0.13), ramp(0.2, 0.9, deep)) * (day * (0.45 + 0.95 * cloudy(x * 6.0, y * 6.0, 6))) + warm * 0.14; }
  }
  if (S.place == ROOF) {
    let cell = x * own(1, 1.5, 3.4) + 40.0; let i = i32(floor(cell)); let number = i32(S.number); let k = select(1.0, 0.62, S.about > 0.0); let h = (1.0 + own(2, -0.75, -0.50) + own(3, 0.20, 0.50) * dice(i, number)) * k - 1.0; let across = part(cell);
    let top = h + select(0.0, k * own(4, 0.08, 0.30) * (1.0 - abs(across - 0.5) * 2.0), dice(i, number + 5) > own(5, 0.1, 0.8)) + select(0.0, 0.12, dice(i, number + 6) > 0.6 && abs(across - 0.75) < 0.07);
    if (y < top) {
      c = select(vec3f(0.20, 0.17, 0.22) + vec3f(0.12, 0.05, 0.03) * dice(i, 9), vec3f(0.88, 0.92, 1.0), y > h - 0.02 && S.snow > 0.0) * (day * (0.8 + 0.2 * noise(cell * 60.0, y * 60.0))); let wx = part(across * 3.0); let wy = part((h - y) * 7.0);
      if (y < h - 0.05 && wx > 0.28 && wx < 0.72 && wy > 0.25 && wy < 0.75 && dice(i * 7 + i32(across * 3.0), number + i32((h - y) * 7.0)) > own(6, 0.4, 0.75)) { c = select(rgb(S.top) * 0.6, vec3f(1.0, 0.76, 0.38), S.dark > 0.3); }
    }
    // The square in front of the houses, where a fire stands.
    if (S.fireCount > 0.0) { if (y < -0.62 + 0.05 * x * x) { c = select(vec3f(0.30, 0.27, 0.27) * (0.85 + 0.3 * noise(x * 9.0, y * 22.0)), land(x * 2.0, y), S.snow > 0.0) * day + vec3f(0.55, 0.48, 0.44) * warm; } }
  }
  if (S.fireCount > 0.0) { c = burn(px, y, c); }
  //= flowers
  if (S.flowers > 0.0 && S.place != SPACE && (S.hasSea == 0.0 || S.place == BEACH || S.place == CLIFF)) {
    for (var row = 0; row < 6; row++) { // the near ones; behind them ground() goes on with their colour alone
      let size = 0.21 * pow(0.74, f32(row)); let gap = size * between(2.6, 0.80, S.flowers); let i = i32(floor(x / gap + f32(row) * 3.3)); if (dice(i, row + 60) > 0.35 + 0.65 * S.flowers) { continue; }
      let one = dice(i, row + 70); let foot = (f32(i) + 0.3 + 0.4 * dice(i, row + 71) - f32(row) * 3.3) * gap; let head = -0.86 + 0.52 * (1.0 - pow(0.70, f32(row))) + 1.3 * size * dice(i, row + 50); let sway = 0.25 * size * sin(S.time * 1.1 + f32(i) + x) + size * 0.7 * (one - 0.5);
      let dy = y - head; let dx = x - foot - sway; let turn = 0.42 + 0.58 * dice(i, row + 72); let lean = 0.9 * (dice(i, row + 73) - 0.5); let across = (dx + dy * lean) / size; let upward = (dy - dx * lean) / (size * turn); let big = 0.75 + 0.5 * dice(i, row + 74); let d = length(vec2f(across, upward)) / big;
      let many = 5.0 + floor(4.0 * dice(i, row + 75)); let a = atan2(upward, across) + 6.0 * one; let edge = 0.36 + 0.13 * cos(a * many) + 0.03 * noise(a * 4.0, one * 30.0); let light = mixed(day, vec3f(1.0, 1.0, 1.0), 0.35 * (1.0 - 0.6 * S.dark)); let haze = 0.07 * f32(row);
      if (d < 0.13) { c = mixed(mixed(vec3f(0.95, 0.74, 0.18), vec3f(0.35, 0.18, 0.08), dice(i, row + 76)) * (light * (0.8 + 0.5 * noise(across * 40.0, upward * 40.0))), rgb(S.low), haze); break; }
      if (d < edge) { let petal = bloom(dice(i, row + 77)); c = mixed(petal * (light * (0.55 + 1.2 * d + 0.15 * cos(a * many * 3.0) + 0.25 * upward)) + petal * warm * 0.8, rgb(S.low), haze); break; }
      if (dy < 0.0) { let down = clamp(-dy / (size * 2.4), 0.0, 1.0); let stem = x - foot - sway * (1.0 - down) * (1.0 - down); let leafy = 0.5 * size * exp(-pow((down - 0.55 - 0.2 * one) * 7.0, 2.0)) * select(0.0, 1.0, stem * (one - 0.5) > 0.0); if (abs(stem) < size * 0.045 + leafy * 0.5 && down < 1.0) { c = mixed(vec3f(0.15, 0.40, 0.14) * (day * (0.8 + 0.5 * one)), rgb(S.low), haze); break; } }
    }
  }
  return c;
}

//= .
fn falling(x: f32, y: f32, behind: vec3f) -> vec3f {
  let day = DAY; var c = behind;
  //= rain
  if (S.rain > 0.0) {
    for (var k = 0; k < 3; k++) {
      let gx = (x + y * 0.16) * (9.0 + 6.0 * f32(k)); let i = i32(floor(gx)); let gy = y * (1.1 + 0.4 * f32(k)) + S.time * (2.6 + 0.5 * f32(k)) + dice(i, k) * 9.0;
      if (dice(i, i32(floor(gy)) * 3 + k) < 0.10 + 0.45 * S.rain && part(gy) < 0.28) { c += (day * 0.6 + vec3f(0.16, 0.18, 0.22)) * ((0.42 - 0.10 * f32(k)) * ramp(0.06, 0.02, abs(part(gx) - 0.5))); }
    }
  }
  //= snow
  if (S.snow > 0.0) {
    for (var k = 0; k < 4; k++) {
      let s = 3.2 + 2.4 * f32(k); let gx = x * s + 0.5 * sin(S.time * 0.5 + f32(k) * 2.0 + y * 2.0) + f32(k) * 7.0; let gy = y * s + S.time * (1.15 + 0.25 * f32(k)); let i = i32(floor(gx)); let j = i32(floor(gy));
      if (dice(i + 90 * k, j) > 0.06 + 0.34 * S.snow) { continue; }
      let d = length(vec2f(part(gx) - 0.25 - 0.5 * dice(i, j + k), part(gy) - 0.25 - 0.5 * dice(j, i + k))); let r = 0.06 + 0.05 * dice(i + 3, j);
      c = mixed(c, vec3f(0.80, 0.84, 0.92) * (0.45 + 0.6 * (1.0 - 0.6 * S.dark)) + WARM * 0.5, ramp(r, r * 0.35, d) * (0.80 - 0.12 * f32(k)));
    }
  }
  return c;
}

//= from
fn seen(px: f32, py: f32) -> vec3f {
  var x = px; var y = py;
  if (S.place == WINDOW) { // the wall around it, its cross and its sill
    let whole = S.about > 0.0; let inside = max(abs(x) - max(own(22, 0.95, 1.42), select(0.0, 1.30, whole)), abs(y - 0.06) - 0.82); let post = select(select(abs(abs(x) - 0.42), abs(x), own(23, 0.0, 1.0) > 0.5), 9.0, whole); let bar = min(post, abs(y - max(own(24, -0.1, 0.5), select(-1.0, 0.45, whole))));
    if (inside > 0.07) { return (vec3f(0.34, 0.21, 0.13) * (0.6 + 0.5 * (1.0 - S.dark)) + rgb(S.low) * 0.05) * ((0.80 + 0.12 * ramp(0.02, 0.05, part(y * 3.2)) + 0.10 * noise(x * 5.0, y * 90.0)) * select(1.0, 1.5, y < -0.83)); }
    if (inside > 0.0 || bar < 0.030) { return vec3f(0.80, 0.72, 0.62) * ((0.45 + 0.35 * (1.0 - S.dark)) * (0.85 + 0.15 * ramp(0.030, 0.015, bar))) + rgb(S.low) * 0.14; }
  }
  //= drops
  var shine = 0.0;
  if (S.drops > 0.0) {
    for (var k = 0; k < 3; k++) { // drops that stand on the glass, and some that run down it, each a lens
      let runs = k == 2; let s = select(select(13.0, 7.0, k == 0), 4.5, runs); let gx = x * s + f32(k) * 5.0; let i = i32(floor(gx)); let gy = select(y * s, y * 1.5 + S.time * (0.15 + 0.25 * dice(i, 8)) + 5.0 * dice(i, 2), runs); let j = i32(floor(gy));
      if (dice(i + 40 * k, j) > 0.15 + 0.65 * S.drops) { continue; }
      let dx = part(gx) - 0.3 - 0.4 * dice(i, j); let dy = (part(gy) - 0.3 - 0.4 * dice(j, i)) * select(1.0, 3.0, runs); let r = 0.13 + 0.17 * dice(i + 1, j + k);
      if (runs && abs(dx) < 0.05 && dy > 0.0 && dy < 1.7) { x += dx * 1.5; break; }
      let d = length(vec2f(dx, dy)) / r; if (d < 1.0) { x -= dx / s * 9.0 * d; y -= dy / s * 9.0 * d; shine = 0.10 + 0.7 * ramp(0.45, 0.1, length(vec2f(dx / r + 0.35, dy / r - 0.4))) - 0.25 * ramp(0.75, 1.0, d); break; }
    }
  }
  //= .
  x = clamp(x, -1.9, 1.9); y = clamp(y, -1.2, 1.2); DAY = daylight();
  return falling(x, y, close(x, y, scene(x, y))) + vec3f(1.0, 1.0, 1.0) * (shine * (0.35 + 0.5 * (1.0 - S.dark)));
}
// One curve for all: strong light bends towards white and does not break off, and the dark keeps a blue floor.
fn curve(v: f32, floor: f32) -> f32 { let bent = select(max(v, 0.0), 0.7 + 0.3 * (1.0 - exp(-(v - 0.7) / 0.3)), v >= 0.7); return clamp(floor + (1.0 - floor) * pow(bent, 0.80), 0.0, 1.0); }
fn shown(c: vec3f) -> vec3f { return vec3f(curve(c.x, 0.03), curve(c.y, 0.035), curve(c.z, 0.07)); }
