// What one sees while the card's driver compiles the rest, in a world that brings a picture of itself.
@vertex fn whole(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { return vec4f(f32(i & 1u) * 4.0 - 1.0, f32(i >> 1u) * 4.0 - 1.0, 0, 1); }
@group(0) @binding(0) var drawn: texture_2d<f32>; @group(0) @binding(1) var smoothly: sampler;
// One of the world itself, taken from where one begins; it fills what is shown.
@fragment fn taken(@builtin(position) at: vec4f) -> @location(0) vec4f {
  let size = vec2f(textureDimensions(drawn)); let k = max(SHOWN.x / size.x, SHOWN.y / size.y);
  return vec4f(textureSampleLevel(drawn, smoothly, ((at.xy - SHOWN * 0.5) / k + size * 0.5) / size, 0.0).rgb, 1);
}
