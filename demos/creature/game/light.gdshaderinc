// The day's light that bounces: what Cycles baked for the whole sky (one share) and for the sun at each of its seven places, at each
// point of the abbey. `hour` is the sun's place among them, so the bounce moves as the sun does.
global uniform float hour;
global uniform vec3 sun_light;
global uniform vec3 sky_light;
global uniform vec3 stone_tint;
global uniform float night;

// The net of light that waves draw under them: folds of a few turned sines, bright where they meet.
float caustic(vec2 at) {
	vec2 p = mod(at * 2.6, TAU) - 250.0, i = p;
	float bright = 1.0;
	for (int n = 0; n < 4; n++) {
		float t = TIME * 0.45 * (1.0 - 3.5 / float(n + 1));
		i = p + vec2(cos(t - i.x) + sin(t + i.y), sin(t - i.y) + cos(t + i.x));
		bright += 1.0 / length(vec2(p.x / (sin(i.x + t) / 0.005), p.y / (cos(i.y + t) / 0.005)));
	}
	return min(pow(abs(1.17 - pow(bright / 4.0, 1.4)), 8.0), 3.0);
}

vec2 baked(vec4 a, vec4 b) {
	float suns[7] = float[7](a.y, a.z, a.w, b.x, b.y, b.z, b.w);
	float at = clamp(hour, 0.0, 5.999);
	int low = int(at);
	float bounce = mix(suns[low] * suns[low], suns[low + 1] * suns[low + 1], fract(at));
	return vec2(a.x * a.x, bounce);
}
