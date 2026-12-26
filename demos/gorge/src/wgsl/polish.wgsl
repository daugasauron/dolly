// What rough and wet things mirror: a ray a pixel is grain, so each takes its neighbours' rays that would have been as likely its own,
// and keeps what it had a frame ago. There is a ray to a cell of CELL by CELL pixels, each frame from another of them.
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var plain: texture_2d<f32>;    // the picture without its mirrors
@group(0) @binding(2) var rays: texture_2d<f32>;     // what each cell's ray met, and how far off
@group(0) @binding(3) var share: texture_2d<f32>;    // how much of it one sees, and how rough it is there
@group(0) @binding(4) var depth: texture_depth_2d;
@group(0) @binding(5) var surface: texture_2d<f32>;
@group(0) @binding(6) var before: texture_2d<f32>;
@group(0) @binding(7) var smoothly: sampler;
@group(0) @binding(8) var kept: texture_storage_2d<rgba16float, write>;
@group(0) @binding(9) var result: texture_storage_2d<rgba16float, write>;
fn tamed(c: vec3f) -> vec3f { return c / (1.0 + max(c.r, max(c.g, c.b)) * 0.25); }
fn untamed(c: vec3f) -> vec3f { return c / max(1.0 - max(c.r, max(c.g, c.b)) * 0.25, 1e-3); }
@compute @workgroup_size(8, 8) fn polish(@builtin(global_invocation_id) id: vec3u) {
  if (any(vec2f(id.xy) >= frame.size.xy)) { return; }
  let base = textureLoad(plain, id.xy, 0).rgb; let much = textureLoad(share, id.xy, 0);
  if (max(much.r, max(much.g, much.b)) <= 0.0) { textureStore(result, id.xy, vec4f(base, 1)); textureStore(kept, id.xy, vec4f(0)); return; }
  let z = textureLoad(depth, id.xy, 0); let far = 0.05 / max(z, 1e-6); let look = textureLoad(surface, id.xy, 0);
  let cell = vec2i(id.xy) / CELL; let within = cell_turn(u32(frame.sun.w)); let cells = vec2i(frame.size.xy) / CELL;
  let mine = textureLoad(rays, cell, 0);
  // How many pixels wide the roughness smears what is so far off.
  let from_ = select(abs(mine.w), 12.0, mine.w < -5.0); let rough = much.a * much.a;
  let wide = min(0.9 * rough * from_ / (from_ + far) / max(frame.jitter.z * 0.5 * frame.size.w / frame.size.y, 1e-5), 26.0);
  var sum = vec3f(0); var whole_ = 1e-4; var square = vec3f(0); let blur = wide > 0.6;
  let turn = 6.2831853 * fract(52.9829189 * fract(dot(vec2f(id.xy) + 5.588238 * f32(u32(frame.sun.w) % 64u), vec2f(0.06711056, 0.00583715))));
  for (var i = -5; i < select(0, 12, blur); i++) {
    var c = cell; 
    if (i >= 0) { let r = sqrt((f32(i) + 0.7) / 12.0) * max(wide, 2.0); let a = f32(i) * 2.399963 + turn; c = vec2i(vec2f(id.xy) + 0.5 + vec2f(cos(a), sin(a)) * r) / CELL; }
    else if (i > -5) { if (CELL == 1) { continue; } let k = i + 4; c += vec2i(select(0, (k & 1) * 2 - 1, k < 2), select(0, (k & 1) * 2 - 1, k >= 2)); }
    if (any(c < vec2i(0)) || any(c >= cells)) { continue; }
    let other = textureLoad(rays, c, 0); if (other.w < -5.0) { continue; }
    let q = c * CELL + within; let there = textureLoad(share, q, 0);
    let off = distance(vec2f(q), vec2f(id.xy)); let near = 0.05 / max(textureLoad(depth, q, 0), 1e-6); let face = textureLoad(surface, q, 0).xy;
    let away = abs(near - far) / (far * 0.04 + 0.05 + 0.0003 * off * far); let turned = distance(face, look.xy);
    let w = exp(-away * away * 0.5 - turned * 40.0 - abs(there.a - much.a) * 12.0 - select(off * off * 0.35 / (1.0 + wide * wide), 0.0, i >= 0));
    let got = tamed(other.rgb); sum += got * w; square += got * got * w; whole_ += w;
  }
  var now = sum / whole_; let spread = sqrt(max(square / whole_ - now * now, vec3f(0)));
  let p = frame.back * vec4f((vec2f(id.xy) + 0.5) / frame.size.xy * vec2f(2, -2) + vec2f(-1, 1), z, 1); let q = frame.previous * vec4f(p.xyz / p.w, 1);
  let was = q.xy / q.w * vec2f(0.5, -0.5) + 0.5;
  if (frame.sun.w > 0.5 && all(was > vec2f(0)) && all(was < vec2f(1)) && blur) {
    let old = textureSampleLevel(before, smoothly, was, 0.0); let seemed = 0.05 / max(q.z / q.w, 1e-6);
    if (old.a > 0.0 && abs(old.a - seemed) < 0.06 * seemed + 0.05) { let give = spread * 1.5 + 0.01 + 0.5 * f32(whole_ < 0.5); now = mix(now, clamp(tamed(old.rgb), now - give, now + give), 0.90 * smoothstep(0.6, 3.0, wide)); }
  }
  let shown = untamed(max(now, vec3f(0)));
  textureStore(kept, id.xy, vec4f(shown, far)); textureStore(result, id.xy, vec4f(base + shown * much.rgb, 1));
}
