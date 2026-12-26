// What a ray off still water meets outside the picture: through the coarse field alone, and there the world as the probes know it.
// Nobody sees it but in a mirror that ripples. How far it went, or less than nothing.
fn hollow_at(p: vec3f) -> f32 { return textureSampleLevel(hollow, smoothly, (p - frame.low.xyz) / (frame.volume.xyz * frame.volume.w), 0.0).r * frame.volume.w * 4.0; }
fn struck(p: vec3f, way: vec3f, soft: f32, leaves: f32) -> vec4f {
  var far = min(0.30 / max(leaves, 0.02), 4.0);
  for (var s = 0; s < 56; s++) {
    let q = p + way * far;
    if (any(q < frame.low.xyz) || any(q > frame.low.xyz + frame.volume.xyz * frame.volume.w)) { return vec4f(sky(way, frame.sun.xyz), -1.0); }
    let room_ = hollow_at(q); if (room_ > 0.06 + 0.002 * far) { far += max(room_ * 0.85, 0.06 + 0.012 * far); continue; }
    let h = vec2f(1, -1); let e = 0.12; let n = normalize(h.xyy * hollow_at(q + h.xyy * e) + h.yyx * hollow_at(q + h.yyx * e) + h.yxy * hollow_at(q + h.yxy * e) + h.xxx * hollow_at(q + h.xxx * e) + vec3f(0, 1e-6, 0));
    let c = coarse(q, n); return vec4f(c[0] * around(q + n * frame.low.w * 0.55, n) + c[1], far);
  }
  let q = p + way * far; return vec4f(around(q, -way) * 0.4, far); // along a wall for all its steps
}
