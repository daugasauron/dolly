// What a ray meets in the world itself, not only in the picture: through the coarse field while there is room, then by the field
// as it was written, and there the surface as the eye would see it, in the light that lies round it. How far it went, or less than nothing.
fn hollow_at(p: vec3f) -> f32 { return textureSampleLevel(hollow, smoothly, (p - frame.low.xyz) / (frame.volume.xyz * frame.volume.w), 0.0).r * frame.volume.w * 4.0; }
// Over its first stretch, within a hand of the face it leaves, it sees nothing: what stands there is in the picture.
// A ray off something rough is smeared anyway: the coarse field leads it to what it meets, and only the last two steps are exact.
// The field is asked at one place, on the way as for the face's slope: at seven places the compiler read the whole street seven times and took ten seconds.
fn struck(p: vec3f, way: vec3f, soft: f32, leaves: f32) -> vec4f {
  let smeared = soft > 0.02; let top = frame.low.y + frame.volume.y * frame.volume.w; let h = vec2f(1, -1);
  var far = min(0.30 / max(leaves, 0.02), 6.0); var close = 0; var side = -1; /* which of four points round the hit is asked, or none yet */ var e = 0.0;
  var hit = vec3f(0); var n = vec3f(0);
  for (var s = 0; s < 84; s++) {
    var q = p + way * far; var to = vec3f(0);
    if (side >= 0) { to = select(select(select(h.xxx, h.yxy, side == 2), h.yyx, side == 1), h.xyy, side == 0); q = hit + to * e; }
    else if (!smeared || close == 0) {
      if (q.y > top || any(q.xz < frame.low.xz) || any(q.xz > frame.low.xz + frame.volume.xz * frame.volume.w)) { return vec4f(sky(way, frame.sun.xyz), -1.0); }
      let room_ = hollow_at(q);
      if (room_ > 0.27) { far += max(room_ - 0.20, 0.10); continue; }
      if (smeared && room_ > 0.07 + 0.003 * far) { far += max(room_ * 0.8, 0.05); continue; }
    }
    let raw = field(q); let d = raw / STEEP;
    if (side >= 0) { n += to * raw; side++; if (side == 4) { n = normalize(n + vec3f(0, 1e-6, 0)); break; } continue; }
    close++;
    if (smeared) {
      far += clamp(d, -0.1, 0.3); if (close < 2) { continue; }
      hit = p + way * far; let c = 0.10; n = normalize(h.xyy * hollow_at(hit + h.xyy * c) + h.yyx * hollow_at(hit + h.yyx * c) + h.yxy * hollow_at(hit + h.yxy * c) + h.xxx * hollow_at(hit + h.xxx * c) + vec3f(0, 1e-6, 0));
      break;
    }
    if (close > 16) { break; }
    if (d < 0.002 + 0.0025 * far) { hit = q; e = 0.006 + 0.0012 * far; side = 0; continue; }
    far += max(d, 0.012 + 0.006 * far);
    if (far > 120.0) { break; }
  }
  if (any(n != vec3f(0))) {
    let kept = stain; let m = matter(hit, n, kind(hit, n), 0.6, way, 40.0, max(far * (frame.jitter.z + soft), 0.004)); stain = kept;
    return vec4f(m.base * around(hit + n * frame.low.w * 0.55, n) + m.glow, far);
  }
  if (way.y > 0.3) { return vec4f(sky(way, frame.sun.xyz), -1.0); } return vec4f(around(p + way * min(far, 20.0), -way) * 0.5, min(far, 120.0)); // it lost itself among wires
}
