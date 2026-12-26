// What a hand does with the world, asked of the world's own field. Which point one points at and how the rock lies there; how each number of the source,
// a little less or a little more, would move the rock there and at four places about it; and what one of them must be for the rock to be somewhere else.
// The field is asked at one place.
struct Ask { eye: vec4f, way: vec4f, what: u32, which: u32, low: f32, high: f32, rest: array<vec4f, 4>, k: array<vec4f, 1024> }
@group(0) @binding(0) var<uniform> ask: Ask;
@group(0) @binding(1) var<storage, read_write> told: array<f32>;
var<private> other: u32 = 0xffffffffu;
var<private> by: f32 = 0.0;
fn held(n: u32) -> f32 { return ask.k[n >> 2u][n & 3u] + select(0.0, by, n == other); }
fn step_of(n: u32) -> f32 { return array<f32, 6>(-0.20, -0.04, -0.004, 0.004, 0.04, 0.20)[n]; }

@compute @workgroup_size(64) fn feel(@builtin(global_invocation_id) id: vec3u) {
  let n = id.x; var p = ask.eye.xyz; let points = ask.what == 0u; var last = !points;
  if (points && n > 3u) { return; }
  if (ask.what == 1u) { // WHICH numbers there are, at five places: one of them and how it is changed
    let each = ask.which * 6u; let place = n / each; if (place > 4u) { return; } if (place > 0u) { p = ask.rest[place - 1u].xyz; }
    let m = n % each; other = m / 6u; by = ask.k[other >> 2u][other & 3u] * step_of(m % 6u);
  }
  if (ask.what == 2u) { // 256 values of number WHICH, first where the rock is to be and then where one stands
    if (n > 511u) { return; } if (n > 255u) { p = ask.way.xyz; }
    other = ask.which; by = mix(ask.low, ask.high, f32(n % 256u) / 255.0) - ask.k[other >> 2u][other & 3u];
  }
  var far = 0.1; var met = -1.0;
  for (var s = 0u; s < 700u; s++) {
    if (!last) { p = ask.eye.xyz + ask.way.xyz * far; }
    let d = field(p);
    if (last) { met = d; break; }
    if (d < 0.004) { if (n == 0u) { met = far; break; } p += 0.05 * vec3f(vec3u(n) == vec3u(1, 2, 3)); last = true; continue; }
    far += max(d / STEEP, 0.003 + 0.0006 * far); if (far > ask.way.w) { break; }
  }
  told[n] = met;
}
