struct World {
  clip: mat4x4f, sun_clip: mat4x4f,
  eye: vec4f,   // w: the time
  right: vec4f, // w: half the picture's width at a metre's distance
  up: vec4f,    // w: half its height
  back: vec4f,
  sun: vec4f,   // w: the shadow map's side in texels
  view: vec4f,  // width, height, seconds passed, how far between the last two states
  grid: vec4f,  // the air's corner, a cell's side
  cells: vec4f, // cells along x, y, z; puffs
  above: vec4f, // the map from above: half its side, its height, its texels; the stones
  chips: vec4f, // the first new chip, how many, how many a puff; steps through the air
  held: vec4f,  // the stone in the hand and 1, or 0; how far it resists; where to it is drawn
}
@group(0) @binding(0) var<storage, read> world: World;

fn hash(n: u32) -> f32 {
  var x = n * 747796405u + 2891336453u;
  x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u;
  return f32((x >> 22u) ^ x) / 4294967295.0;
}
