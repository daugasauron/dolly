// The sea: the sky in it, the sun's road on it, foam where it meets the land.
shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "air.gdshaderinc"
global uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 field;
global uniform vec4 wader; // the giant in the water, and how wide it is
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place.y += 0.10 * sin(place.x * 0.21 + now * 0.9) + 0.08 * sin(place.z * 0.27 - now * 0.7);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(place, 1.0)).xyz;
}

float swell(vec2 p) {
	return soft(p + vec2(now * 0.35, now * 0.12)) + 0.5 * soft(p * 2.3 - vec2(now * 0.4, now * 0.55));
}

void fragment() {
	vec3 way = place - CAMERA_POSITION_WORLD;
	float far = length(way);
	way /= far;
	vec2 p = place.xz * 0.55;
	float still = clamp(far / 90.0, 0.0, 1.0), e = 0.35 + still;
	float h = swell(p);
	vec2 slope = vec2(swell(p + vec2(e, 0.0)) - h, swell(p + vec2(0.0, e)) - h) / e * mix(0.42, 0.16, still);
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 back = reflect(way, normal);
	back.y = abs(back.y);
	float mirror = 0.03 + 0.97 * pow(1.0 - max(dot(-way, normal), 0.0), 5.0);
	vec2 at = (place.xz - field.xy) / field.zw;
	float bed = all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0))) ? texture(heights, at).r : -7.0;
	float deep = max(place.y - bed, 0.0);
	vec3 water = mix(of_hour(vec3(0.20, 0.44, 0.40), vec3(0.20, 0.22, 0.30), vec3(0.03, 0.10, 0.16)), of_hour(vec3(0.035, 0.13, 0.19), vec3(0.05, 0.06, 0.14), vec3(0.008, 0.02, 0.055)), smoothstep(0.0, 3.6, deep));
	vec3 seen = mix(water, sky_toward(back), mirror * 0.92);
	// The sun's road: many small mirrors, each lit for a moment.
	float road = pow(max(dot(back, normalize(sun_way)), 0.0), mix(420.0, 160.0, still));
	seen += sun_light() * road * mix(2.2, 0.9, still);
	float glitter = step(0.965, grain(floor(place.xz * 5.0) + floor(now * 5.0) * 3.7)) * pow(max(dot(back, normalize(sun_way)), 0.0), 26.0) * (1.0 - still);
	seen += sun_light() * glitter * 1.4;
	float lap = sin(deep * 5.2 - now * 1.25 + soft(place.xz * 0.7) * 5.0) * 0.5 + 0.5;
	float foam = smoothstep(0.62, 0.95, lap) * smoothstep(1.35, 0.1, deep) + smoothstep(0.2, 0.02, deep);
	// Rings about who swims, and about the giant as it wades.
	float near = distance(place.xz, walker.xz), swims = smoothstep(0.35, -0.1, walker.y);
	foam += smoothstep(0.55, 1.0, sin(near * 5.0 - now * 7.0)) * exp(-near * 0.55) * swims * 0.8;
	float rim = distance(place.xz, wader.xz) - wader.w;
	foam += wader.y * (smoothstep(0.5, 1.0, sin(rim * 1.7 - now * 2.6)) * exp(-max(rim, 0.0) * 0.16) * step(0.0, rim) * 0.7 + smoothstep(1.4, 0.0, abs(rim)) * 0.8);
	foam *= 0.55 + 0.6 * soft(place.xz * 3.1 + now * 0.2);
	seen = mix(seen, sun_light() * 0.24 + shade_light(vec3(0.0, 1.0, 0.0)) * 0.9, clamp(foam, 0.0, 1.0) * 0.85);
	seen += water * near_light(place) * 1.5;
	// Whatever moves in it at night shines.
	{
		float sparks = 0.45 + 1.6 * step(0.86, grain(floor(place.xz * 9.0) + floor(now * 3.0)));
		seen += vec3(0.06, 0.62, 0.78) * smoothstep(0.55, 0.9, hour) * (exp(-since_step(place.xz) * 0.5) * sparks + clamp(foam, 0.0, 1.0) * 0.35);
	}
	vec4 far_air = haze(place, CAMERA_POSITION_WORLD);
	ALBEDO = seen;
	FOG = vec4(far_air.rgb, far_air.a);
}
