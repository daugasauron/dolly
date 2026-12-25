diagnostic(off, derivative_uniformity);
// The city's picture (rise.c): boxes drawn many at a time, their windows and floors made here, by night and by day.
struct Frame {
  view: mat4x4f, mirrored: mat4x4f, sun_view: mat4x4f,
  eye: vec4f,     // and the time
  sun: vec4f,     // where the sun or the moon stands, and how strong
  light: vec4f,   // its colour, and how much night it is
  size: vec4f,    // the picture's width and height
  chosen: vec4f,  // the house one is in (its number plus one), the highest, how much is built, the number a hand is on
  right: vec4f, up: vec4f, forward: vec4f, // the eye's; forward's w is the lens
  over: vec4f,                             // the middle of all land and half its side
  lands: array<vec4f, 2>,                  // each island's middle and half sides
}
struct House {
  at: vec4f,      // middle x, z, half width, half depth
  up: vec4f,      // foot, height, the height it had, a number of its own
  how: vec4f,     // kind (0 a source, 1 a header, 2 the program), state (0 a lot, 1 waits, 2 built now, 3 stands, 4 failed), heat, dim
}
struct Line { a: vec4f, b: vec4f, ink: vec4f } // a's w is its width, b's w how high it arches, ink's w where its bright end is
struct Spark { at: vec4f, ink: vec4f }         // at's w its size
struct Road { a: vec4f, b: vec4f }             // a: x, z from; x, z to. b: half its width, lanes, how lit, 0
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var<storage, read> houses: array<House>;
@group(0) @binding(2) var<storage, read> lines: array<Line>;
@group(0) @binding(3) var<storage, read> sparks: array<Spark>;
@group(0) @binding(4) var<storage, read> roads: array<Road>;
@group(1) @binding(0) var shade: texture_depth_2d;
@group(1) @binding(1) var compares: sampler_comparison;
@group(1) @binding(2) var ground_light: texture_2d<f32>;
@group(1) @binding(3) var smooth_: sampler;
@group(2) @binding(0) var mirror: texture_2d<f32>;

// ---- houses: a lot, a foot, a shaft, a crown and a mast, each a box ----
struct Wall {
  @builtin(position) place: vec4f,
  @location(0) p: vec3f, @location(1) @interpolate(flat) n: vec3f, @location(2) @interpolate(flat) house: u32,
  @location(3) on: vec2f, @location(4) @interpolate(flat) part: u32, @location(5) @interpolate(flat) span: vec2f,
}
const SHADER = 1.0; // what a house's function is written in: 0 is C
const PROGRAM = 2.0;
const WAITS = 1.0; // how a house stands
const BUILT_NOW = 2.0;
const BURNS = 4.0;
const GARDEN = 5.0;
// What a wall is there: its own colour, the light it gives, and how much it mirrors.
struct Look { own: vec3f, shines: vec3f, smooth_: f32 }

struct Solid { low: vec3f, high: vec3f }

const clays = array<vec3f, 8>(vec3f(0.44, 0.17, 0.10), vec3f(0.42, 0.33, 0.21), vec3f(0.17, 0.23, 0.32), vec3f(0.50, 0.31, 0.12), vec3f(0.40, 0.37, 0.33), vec3f(0.24, 0.13, 0.10), vec3f(0.22, 0.31, 0.25), vec3f(0.52, 0.28, 0.22));

// ---- the ground: the island with its quay, the streets, the water ----
struct Flat { @builtin(position) place: vec4f, @location(0) p: vec3f, @location(1) on: vec2f, @location(2) @interpolate(flat) i: u32 }

// ---- light in the air: what is read flies in arches, cranes are thin lines, fire and smoke are points ----
struct Glow { @builtin(position) place: vec4f, @location(0) on: vec2f, @location(1) ink: vec4f, @location(2) more: vec2f }

// ---- the streets' light, from above: what shines there, and in alpha how built up it is ----
struct Pool { @builtin(position) place: vec4f, @location(0) on: vec2f, @location(1) @interpolate(flat) ink: vec4f }

struct Whole { @builtin(position) place: vec4f, @location(0) uv: vec2f }

@group(0) @binding(0) var from_: texture_2d<f32>;
@group(0) @binding(1) var soft_: sampler;
@group(0) @binding(2) var second: texture_2d<f32>;
@group(0) @binding(3) var<uniform> after: vec4f; // width, height, seconds, the number a hand is on
@group(0) @binding(4) var<storage, read_write> pixels: array<u32>;

