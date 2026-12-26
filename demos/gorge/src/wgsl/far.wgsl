// Where there is no picture to draw, a world's fine grain is flat and its clock stands still.
fn grain_on(p: vec3f, scale: vec3f, wide: f32) -> vec4f { return vec4f(0); }
fn lettered(at: vec2f, wide: f32) -> f32 { return -4.0; }
fn sunward() -> vec3f { return vec3f(0, 1, 0); }
fn now() -> f32 { return 0.0; }
var<private> burnt: f32 = 0.0; // the light is gathered with what the lanterns have done
fn burning() -> f32 { return burnt; }
var<private> dawned: f32 = 0.0; // and with how far the night is over
fn morning() -> f32 { return dawned; }
fn viewer() -> vec3f { return vec3f(0, 2, 60); }
