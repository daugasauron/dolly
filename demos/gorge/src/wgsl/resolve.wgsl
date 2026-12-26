// Many frames make one: the last picture where this pixel was, held within what is around it now, and this frame's samples.
@group(0) @binding(0) var<uniform> frame: Frame;
@group(0) @binding(1) var now: texture_2d<f32>;
@group(0) @binding(2) var depth: texture_depth_2d;
@group(0) @binding(3) var before: texture_2d<f32>;
@group(0) @binding(4) var smoothly: sampler;
@group(0) @binding(5) var result: texture_storage_2d<rgba16float, write>;
fn tame(c: vec3f) -> vec3f { return c / (1.0 + max(c.r, max(c.g, c.b))); }
fn wild(c: vec3f) -> vec3f { return c / max(1.0 - max(c.r, max(c.g, c.b)), 1e-3); }
fn split(c: vec3f) -> vec3f { return vec3f(dot(c, vec3f(0.25, 0.5, 0.25)), dot(c, vec3f(0.5, 0, -0.5)), dot(c, vec3f(-0.25, 0.5, -0.25))); }
fn joined(c: vec3f) -> vec3f { return vec3f(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }
@compute @workgroup_size(8, 8) fn resolve(@builtin(global_invocation_id) id: vec3u) {
  let shown = frame.size.zw;
  if (any(vec2f(id.xy) >= shown)) { return; }
  let uv = (vec2f(id.xy) + 0.5) / shown;
  let at = uv * frame.size.xy + vec2f(frame.jitter.x, frame.jitter.y); // where this pixel's middle fell in the shaken frame
  let middle = vec2i(floor(at));
  let edge = vec2i(frame.size.xy) - 1;
  var sum = vec3f(0); var weight = 0.0; var mean = vec3f(0); var square = vec3f(0); var near = 0.0; var best = 0.0;
  let sharp = frame.size.z / frame.size.x;
  for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
    let p = clamp(middle + vec2i(x, y), vec2i(0), edge);
    let c = split(tame(textureLoad(now, p, 0).rgb));
    let off = (vec2f(p) + 0.5 - at) * mix(1.0, sharp, 0.6);
    let w = exp(-2.4 * dot(off, off));
    sum += c * w; weight += w; best = max(best, w); mean += c; square += c * c;
    near = max(near, textureLoad(depth, p, 0));
  } }
  mean /= 9.0;
  let spread = sqrt(max(square / 9.0 - mean * mean, vec3f(0)));
  let mine = sum / max(weight, 1e-4);
  let p = frame.back * vec4f((at / frame.size.xy) * vec2f(2, -2) + vec2f(-1, 1), max(near, 1e-6), 1);
  let q = frame.previous * vec4f(p.xyz / p.w, 1);
  let was = q.xy / q.w * vec2f(0.5, -0.5) + 0.5;
  var out = mine;
  var count = 1.0;
  if (frame.sun.w > 0.5 && all(was > vec2f(0)) && all(was < vec2f(1))) {
    // Catmull and Rom's curve through sixteen texels in five samples keeps it sharp.
    let s = was * shown; let c = floor(s - 0.5) + 0.5; let f = s - c;
    let w0 = f * (-0.5 + f * (1.0 - 0.5 * f)); let w1 = 1.0 + f * f * (-2.5 + 1.5 * f); let w2 = f * (0.5 + f * (2.0 - 1.5 * f)); let w3 = f * f * (-0.5 + 0.5 * f);
    let w = w1 + w2; let a = (c - 1.0) / shown; let b = (c + w2 / w) / shown; let d = (c + 2.0) / shown;
    var old = textureSampleLevel(before, smoothly, b, 0.0) * w.x * w.y;
    old += textureSampleLevel(before, smoothly, vec2f(b.x, a.y), 0.0) * w.x * w0.y + textureSampleLevel(before, smoothly, vec2f(a.x, b.y), 0.0) * w0.x * w.y;
    old += textureSampleLevel(before, smoothly, vec2f(d.x, b.y), 0.0) * w3.x * w.y + textureSampleLevel(before, smoothly, vec2f(b.x, d.y), 0.0) * w.x * w3.y;
    old /= w.x * w.y + w.x * w0.y + w0.x * w.y + w3.x * w.y + w.x * w3.y;
    var past = split(tame(max(old.rgb, vec3f(0))));
    let moved = length((was - uv) * shown);
    let slack = spread * mix(1.75, 1.1, clamp(moved * 0.2, 0.0, 1.0)) + 0.004;
    let away = (past - mean) / slack; let most = max(abs(away.x), max(abs(away.y), abs(away.z)));
    if (most > 1.0) { past = mean + (past - mean) / most; }
    let share = clamp(0.09 * best * mix(1.0, 1.6, clamp(moved * 0.1, 0.0, 1.0)), 0.015, 1.0);
    out = mix(past, mine, max(share, 0.6 * frame.state.w)); // rock that has just moved was not here before
  }
  textureStore(result, id.xy, vec4f(max(wild(joined(out)), vec3f(0)), 1));
}
