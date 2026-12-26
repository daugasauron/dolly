// The sky on a ball about the eye: its colours by the hour, the sun, long clouds lit from below, and stars.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
varying vec3 way;

void vertex() {
	way = VERTEX;
}

void fragment() {
	vec3 to = normalize(way), sun = normalize(sun_way);
	vec3 sky = sky_toward(to);
	float near = max(dot(to, sun), 0.0);
	float up = max(to.y, 0.0);
	vec2 over = to.xz / (up + 0.13);
	float thin = cloudy(over * vec2(0.55, 1.5) + vec2(now * 0.006, 4.0));
	float cloud = smoothstep(0.47, 0.78, thin) * smoothstep(0.015, 0.16, up);
	float under = cloudy(over * vec2(0.55, 1.5) + vec2(now * 0.006, 4.0) + normalize(sun.xz) * 0.16);
	vec3 lit = of_hour(vec3(1.35, 0.86, 0.52), vec3(1.25, 0.40, 0.28), vec3(0.09, 0.13, 0.26));
	vec3 dark = of_hour(vec3(0.62, 0.45, 0.50), vec3(0.34, 0.19, 0.33), vec3(0.03, 0.05, 0.12));
	sky = mix(sky, mix(dark, lit, clamp(0.45 + (thin - under) * 3.5 + pow(near, 6.0) * 0.6, 0.0, 1.0)), cloud * 0.86);
	float day = 1.0 - smoothstep(0.55, 0.95, hour);
	sky += sun_light() * (smoothstep(0.9994, 0.9997, near) * 5.0 + pow(near, 220.0) * 0.55 + pow(near, 14.0) * 0.12) * mix(0.35, 1.0, day);
	vec2 cell = to.xz / (1.0 + to.y) * 90.0;
	float star = step(0.985, grain(floor(cell))) * smoothstep(0.42, 0.0, length(fract(cell) - 0.5)) * (0.55 + 0.45 * sin(now * 2.0 + grain(floor(cell) + 5.0) * 40.0));
	sky += vec3(0.85, 0.92, 1.0) * star * smoothstep(0.6, 1.0, hour) * (1.0 - cloud) * smoothstep(0.02, 0.2, up);
	// The Milky Way, and lights that wave over the north.
	float night = smoothstep(0.62, 1.0, hour) * (1.0 - cloud);
	if (night > 0.0) {
		float band = abs(dot(to, normalize(vec3(0.55, 0.25, 0.80))));
		sky += vec3(0.10, 0.11, 0.17) * smoothstep(0.30, 0.0, band) * (0.35 + soft(cell * 0.09) * soft(cell * 0.23 + 4.0) * 2.4) * night * smoothstep(0.0, 0.25, up);
		vec2 p = to.xz / (up + 0.25);
		float wave = p.y + 1.5 + 0.8 * soft(vec2(p.x * 0.9 + now * 0.03, now * 0.05)) + 0.25 * soft(vec2(p.x * 3.0 - now * 0.06, 3.0));
		float veil = smoothstep(0.0, 0.10, wave) * exp(-max(wave, 0.0) * 2.4) * (0.45 + 0.75 * soft(vec2(p.x * 9.0 + now * 0.25, now * 0.1)));
		sky += mix(vec3(0.08, 0.85, 0.48), vec3(0.45, 0.20, 0.85), clamp(wave * 1.3, 0.0, 1.0)) * veil * night * smoothstep(0.03, 0.22, up) * 0.75;
	}
	vec4 lamp = haze(CAMERA_POSITION_WORLD + to * 400.0, CAMERA_POSITION_WORLD);
	sky = mix(sky, lamp.rgb, beam.w > 0.0 ? clamp((lamp.a - 0.6) * 2.5, 0.0, 1.0) : 0.0);
	sky = mix(sky, of_hour(vec3(0.85, 0.66, 0.55), vec3(0.52, 0.34, 0.42), vec3(0.085, 0.16, 0.27)), fog_of_valley(CAMERA_POSITION_WORLD + to * 60.0, CAMERA_POSITION_WORLD));
	ALBEDO = sky;
}
