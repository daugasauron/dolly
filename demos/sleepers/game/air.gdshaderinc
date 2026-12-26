// The evening, which every shader of the game shares: the sun's way, the sky's colours by the hour (0 gold, 0.5 red, 1 blue night),
// the light a surface gets from them, and the haze between it and the eye.
global uniform vec3 sun_way;
global uniform float hour;
global uniform vec4 walker; // where, and how bright what follows it is
global uniform float now; // seconds, which Godot's own TIME begins anew every hour
global uniform vec4 tail; // the lights further back: where, and how bright
global uniform sampler2D trod : filter_linear, repeat_enable; // when somebody last went there; it repeats each 64 m (main.gd)
global uniform float mist; // how thick the valley's fog lies
global uniform vec4 beam; // the lighthouse's: a way (xz), its height, how bright
const vec3 LAMP = vec3(47.0, 26.1, -165.0);
const vec2 VALLEY = vec2(-112.0, -62.0); // land.gd's

// Whole numbers all the way: a sine's rounding differs from one cell to the next, and the seams show.
float grain(vec2 p) {
	uint h = uint(int(p.x) + 40000) * 2654435769u ^ uint(int(p.y) + 40000) * 2246822507u;
	h = (h ^ (h >> 15u)) * 738934893u;
	return float((h ^ (h >> 12u)) & 16777215u) / 16777216.0;
}

float soft(vec2 p) {
	vec2 cell = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(cell), grain(cell + vec2(1, 0)), f.x), mix(grain(cell + vec2(0, 1)), grain(cell + vec2(1, 1)), f.x), f.y);
}

float cloudy(vec2 p) {
	return soft(p) * 0.55 + soft(p * 2.03 + 7.1) * 0.28 + soft(p * 4.1 + 3.7) * 0.17;
}

vec3 of_hour(vec3 gold, vec3 red, vec3 night) {
	return hour < 0.5 ? mix(gold, red, hour * 2.0) : mix(red, night, hour * 2.0 - 1.0);
}

vec3 sun_light() {
	return of_hour(vec3(1.0, 0.74, 0.46) * 2.9, vec3(1.0, 0.36, 0.22) * 1.9, vec3(0.36, 0.55, 1.0) * 0.5);
}

// The sky toward a way, without its sun, clouds and stars: what haze and water take their colour from.
vec3 sky_toward(vec3 way) {
	float up = clamp(way.y, 0.0, 1.0);
	float near = pow(max(dot(normalize(vec3(way.x, 0.0, way.z) + 1e-5), normalize(vec3(sun_way.x, 0.0, sun_way.z))), 0.0), 3.0);
	vec3 low = mix(of_hour(vec3(1.05, 0.56, 0.33), vec3(0.62, 0.27, 0.32), vec3(0.075, 0.13, 0.27)), of_hour(vec3(1.55, 0.80, 0.26), vec3(1.25, 0.36, 0.14), vec3(0.13, 0.21, 0.38)), near);
	vec3 middle = of_hour(vec3(0.47, 0.56, 0.58), vec3(0.40, 0.24, 0.42), vec3(0.032, 0.066, 0.17));
	vec3 high = of_hour(vec3(0.07, 0.27, 0.50), vec3(0.11, 0.12, 0.30), vec3(0.010, 0.022, 0.075));
	vec3 sky = mix(low, middle, smoothstep(0.0, 0.20, up));
	return mix(sky, high, smoothstep(0.08, 0.60, up));
}

// The light on a surface that is not the sun's own: the sky's from above, the ground's from below.
vec3 shade_light(vec3 normal) {
	vec3 above = of_hour(vec3(0.20, 0.36, 0.78), vec3(0.34, 0.26, 0.46), vec3(0.045, 0.085, 0.24));
	vec3 below = of_hour(vec3(0.24, 0.20, 0.24), vec3(0.22, 0.13, 0.14), vec3(0.012, 0.025, 0.07));
	return mix(below, above, normal.y * 0.5 + 0.5);
}

// What the lights that follow the walker give the things about it.
vec3 near_light(vec3 place) {
	vec3 off = place - walker.xyz - vec3(0.0, 0.8, 0.0);
	vec3 back = place - tail.xyz;
	return vec3(1.0, 0.66, 0.30) * mix(0.22, 1.0, smoothstep(0.1, 0.75, hour)) * 0.62 * (walker.w / (1.0 + dot(off, off) * 0.16) * smoothstep(17.0, 5.0, length(off))
		+ tail.w / (1.0 + dot(back, back) * 0.30) * smoothstep(12.0, 4.0, length(back)));
}

// How long ago somebody went there.
float since_step(vec2 p) {
	return distance(p, walker.xz) < 30.0 ? now - textureLod(trod, p / 64.0, 0.0).r : 99.0;
}

// Clouds that go over the land.
float open_sky(vec2 p) {
	return mix(1.0, 0.42, smoothstep(0.50, 0.72, soft(p * 0.021 + vec2(now * 0.022, now * 0.008)) * 0.75 + soft(p * 0.06 + now * 0.03) * 0.25) * (1.0 - 0.7 * smoothstep(0.5, 0.9, hour)));
}

// The fog that fills the valley to its brim, between the eye and a place: it draws back from the walker's lights.
float fog_of_valley(vec3 place, vec3 eye) {
	vec3 way = place - eye;
	// The part of the way that is over the valley.
	vec2 off = eye.xz - VALLEY;
	float a = max(dot(way.xz, way.xz), 0.001), b = dot(off, way.xz), c = dot(off, off) - 784.0;
	float inside = b * b - a * c;
	if (inside <= 0.0 || mist <= 0.0) {
		return 0.0;
	}
	float from = max((-b - sqrt(inside)) / a, 0.0), to = min((-b + sqrt(inside)) / a, 1.0);
	if (to <= from) {
		return 0.0;
	}
	float thick = 0.0;
	for (int k = 0; k < 5; k++) {
		vec3 p = eye + way * mix(from, to, (float(k) + 0.5) / 5.0);
		float top = 5.0 + 1.6 * soft(p.xz * 0.16 + vec2(now * 0.12, now * 0.05));
		float opened = smoothstep(1.5, 5.0 + 6.0 * walker.w, distance(p, walker.xyz));
		thick += smoothstep(top + 0.8, top - 2.2, p.y) * smoothstep(28.0, 21.0, distance(p.xz, VALLEY)) * opened;
	}
	return 1.0 - exp(-thick / 5.0 * (to - from) * sqrt(dot(way, way)) * 0.30 * mist);
}

vec4 haze(vec3 place, vec3 eye) {
	vec3 way = place - eye;
	float far = length(way);
	way /= max(far, 0.001);
	float thick = 1.0 - exp(-max(far - 12.0, 0.0) * 0.0030 * mix(1.35, 0.7, clamp(place.y / 26.0, 0.0, 1.0)));
	// Cool where the sun isn't, so that what lies one behind the other steps back into blue.
	vec3 air = mix(sky_toward(vec3(way.x, max(way.y, 0.0) * 0.5 + 0.04, way.z)), of_hour(vec3(0.42, 0.58, 0.80), vec3(0.42, 0.28, 0.46), vec3(0.05, 0.10, 0.24)), 0.55 * smoothstep(200.0, 30.0, far));
	thick = clamp(thick, 0.0, 0.94);
	float fog = fog_of_valley(place, eye);
	vec3 white = of_hour(vec3(0.85, 0.66, 0.55), vec3(0.52, 0.34, 0.42), vec3(0.085, 0.16, 0.27)) + vec3(0.5, 0.30, 0.13) * walker.w * smoothstep(0.1, 0.75, hour) * smoothstep(16.0, 3.0, distance(place, walker.xyz));
	air = mix(air, white, fog);
	thick = 1.0 - (1.0 - thick) * (1.0 - fog);
	// The lighthouse's beam, as the air shows it: how near the way passes to it.
	if (beam.w > 0.0) {
		vec3 along = normalize(vec3(beam.x, 0.0, beam.y)), from_lamp = LAMP + vec3(0.0, beam.z, 0.0);
		vec3 across = cross(way * far, along);
		float gap = abs(dot(from_lamp - eye, across)) / max(length(across), 0.001);
		vec3 off = from_lamp - eye;
		float d = dot(way, along), e = 1.0 - d * d;
		float on_way = (dot(off, way) - d * dot(off, along)) / max(e, 0.002);
		float on_beam = dot(way * on_way - off, along);
		float shines = exp(-gap * gap / (1.0 + on_beam * on_beam * 0.0009)) * step(0.0, on_beam) * step(0.0, on_way) * step(on_way, far) * smoothstep(420.0, 0.0, on_beam) * beam.w;
		air = mix(air, vec3(2.4, 1.9, 1.1), clamp(shines / max(thick + shines, 0.001), 0.0, 1.0));
		thick = clamp(thick + shines * 0.7, 0.0, 1.0);
	}
	return vec4(air, thick);
}
