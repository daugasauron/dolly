// Everything made in Blender: its paint and its shade are in its corners' colours (bake.py), a light's own share in their alpha.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
#include "air.gdshaderinc"

instance uniform vec4 glow = vec4(0.0); // a light a thing gives off all over: a colour and how much
instance uniform float stone = 0.0; // how much of it looks like a boulder: all of a sleeper's face until it wakes
instance uniform vec4 veins = vec4(0.0); // lines of light on a giant: how much of it, by how far from which place (its own)
instance uniform float firs = 0.0; // 1 for the shell: its firs duck between the eye and the walker
varying vec3 place;
varying vec3 up;
varying vec3 own;
#include "light.gdshaderinc"
#include "beat.gdshaderinc"

void vertex() {
	own = VERTEX;
	if (flaps.y > 0.0) {
		float up_here = beat(VERTEX.x, VERTEX.z);
		vec2 slope = vec2(beat(VERTEX.x + 0.3, VERTEX.z) - up_here, beat(VERTEX.x, VERTEX.z + 0.3) - up_here) / 0.3;
		VERTEX.y += up_here;
		NORMAL = normalize(NORMAL - vec3(slope.x, 0.0, slope.y) * NORMAL.y);
	}
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (firs > 0.0 && !IN_SHADOW_PASS) {
		float inside = max(1.0 - VERTEX.x * VERTEX.x / 73.96 - VERTEX.z * VERTEX.z / 108.16, 0.0); // tortoise.gd's SHELL
		float shell = 6.6 * pow(inside, 0.43);
		bool fir = distance(VERTEX.xz, vec2(-1.3, 3.9)) > 0.7 && (COLOR.g > COLOR.r || (inside > 0.2 && VERTEX.y > shell + 1.5)); // the brown is a trunk only up there; there stands the birdhouse
		vec2 to_eye = CAMERA_POSITION_WORLD.xz - walker.xz;
		float along = clamp(dot(place.xz - walker.xz, to_eye) / max(dot(to_eye, to_eye), 0.01), 0.0, 1.0);
		float beside = distance(place.xz, walker.xz + to_eye * along);
		VERTEX.y -= fir ? max(VERTEX.y - shell - 0.9, 0.0) * 0.92 * smoothstep(4.0, 2.4, beside) : 0.0;
		place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	if (stone > 0.0 && paint.g > paint.r * 0.8) { // not the flowers
		float patch_of = soft(place.xz * 1.3 + place.y * 0.9);
		vec3 rock = mix(vec3(0.105, 0.115, 0.13), vec3(0.24, 0.235, 0.215), soft(place.xz * 2.6 + place.y * 1.7)) * mix(0.55, 1.15, smoothstep(-0.5, 0.8, up.y));
		rock = mix(rock, vec3(0.10, 0.16, 0.05), smoothstep(0.55, 0.75, patch_of) * smoothstep(0.1, 0.7, up.y));
		paint = mix(paint, rock, smoothstep(0.0, 0.35, stone * 1.35 - patch_of));
	}
	float stars = 0.0;
	if (flaps.y > 0.0) {
		// The ray's own skin: night blue, a meadow on its back, and along its wings rows of stars that light up as a beat goes through them.
		bool blue = paint.b > paint.r * 2.5;
		if (blue) {
			paint = mix(vec3(0.012, 0.030, 0.080), vec3(0.030, 0.105, 0.190), soft(own.xz * 0.55 + 3.0));
			float grown = length((own.xz - vec2(0.0, 0.2)) / vec2(4.6, 4.0)) + (soft(own.xz * 1.1 + 7.0) - 0.5) * 0.5 + (soft(own.xz * 4.0) - 0.5) * 0.25;
			vec3 green = mix(vec3(0.055, 0.130, 0.030), vec3(0.200, 0.270, 0.060), soft(own.xz * 2.4 + 5.0));
			paint = mix(green * mix(0.7, 1.15, soft(own.xz * 9.0)), paint, max(smoothstep(0.86, 0.98, grown), smoothstep(0.25, 0.1, own.y)));
		}
		float s = abs(own.x) / 12.0, front = 5.2 - 7.2 * pow(s, 1.5), deep = front + 5.0 - 5.2 * pow(s, 0.8) + 2.2 * s * s * s;
		for (int n = 0; n < 3; n++) {
			vec2 p = vec2(fract(abs(own.x) * 0.85 + float(n) * 0.37) - 0.5, (own.z - front + deep * (0.16 + 0.23 * float(n))) * 0.85);
			stars += smoothstep(0.20, 0.09, length(p)) * smoothstep(0.17, 0.3, s) * smoothstep(1.0, 0.85, s) * (0.45 + 0.55 * sin(s * 7.0 - flaps.x + float(n)));
		}
		stars = max(stars, 0.0);
	}
	ALBEDO = paint;
	EMISSION = paint * (shade_light(normalize(up)) + near_light(place)) + paint * COLOR.a * mix(1.1, 2.6, smoothstep(0.1, 0.8, hour)) + glow.rgb * glow.a * (0.35 + 0.65 * pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0));
	EMISSION += vec3(0.30, 0.85, 1.0) * stars * mix(0.5, 1.8, smoothstep(0.1, 0.8, hour));
	if (veins.w > 0.0) {
		// Cracks between uneven cells, lit from the place outward.
		vec2 p = own.xz * 0.62 + own.y * 0.31, cell = floor(p);
		float first = 9.0, second = 9.0;
		for (int k = 0; k < 9; k++) {
			vec2 c = cell + vec2(float(k % 3) - 1.0, float(k / 3) - 1.0);
			float d = distance(p, c + vec2(grain(c), grain(c + 31.0)));
			second = d < first ? first : min(second, d);
			first = min(first, d);
		}
		float line = smoothstep(0.055, 0.012, second - first), far = distance(own, veins.xyz);
		float lit = smoothstep(veins.w, veins.w - 1.6, far) * (0.65 + 0.35 * sin(far * 1.3 - now * 3.2));
		EMISSION += vec3(1.0, 0.42, 0.10) * line * lit * 2.3 + vec3(1.0, 0.8, 0.5) * smoothstep(1.4, 0.0, abs(far - veins.w)) * clamp(glow.a * 4.0, 0.0, 1.0) * 0.25;
	}
	FOG = haze(place, CAMERA_POSITION_WORLD);
}
