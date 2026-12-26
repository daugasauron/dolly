// The flood: still water, clear at its edge and dark where it is deep, with the abbey in it: what a ray bent off its face meets on the
// screen, and the sky where it meets nothing.
shader_type spatial;
render_mode specular_schlick_ggx, depth_draw_always;
#include "res://light.gdshaderinc"

uniform sampler2D ripple : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform int steps = 40;
uniform vec4 waders[4]; // Who walks in it: where, and how strongly.
uniform vec4 lamps[4]; // Who shines by night: where, and how strongly;
uniform vec4 colours[4]; // in what colour.
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 waves(vec2 at) {
	return texture(ripple, at / 7.0 + vec2(TIME * 0.004, TIME * 0.003)).rg + 0.8 * texture(ripple, at / 2.9 - vec2(TIME * 0.007, -TIME * 0.005)).rg - 0.9;
}

void fragment() {
	float far = -VERTEX.z;
	vec2 slope = waves(place.xz) * 0.05 / (1.0 + far * 0.08);
	for (int i = 0; i < 4; i++) {
		if (waders[i].z > 0.0) {
			vec2 from = place.xz - waders[i].xy;
			float ring = length(from);
			slope += from / max(ring, 0.05) * sin(ring * 15.0 - TIME * 9.0) * exp(-ring * 0.9) * smoothstep(0.1, 0.5, ring) * 0.16 * waders[i].z;
		}
	}
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 normal = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	NORMAL = normal;
	float a = PROJECTION_MATRIX[2][2], b = PROJECTION_MATRIX[3][2];
	// Through it.
	vec2 bent = SCREEN_UV + n.xz * 0.6 / (1.0 + far * 0.3);
	float behind = -b / (textureLod(depth, bent, 0.0).r + a);
	if (behind > VERTEX.z) {
		bent = SCREEN_UV;
		behind = -b / (textureLod(depth, bent, 0.0).r + a);
	}
	float deep = max(0.0, VERTEX.z - behind);
	vec3 through = exp(-deep * vec3(4.2, 2.6, 3.6));
	float edge = smoothstep(0.0, 0.05, deep);
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), 5.0);
	// Off it.
	vec3 ray = reflect(-VIEW, normal);
	float t = 0.12, last = 0.0, met = 0.0;
	vec2 uv = SCREEN_UV;
	// Four pixels beside each other start their rays apart and share what they meet: else a thin or distant edge breaks up into dots.
	vec2 side = mod(floor(FRAGCOORD.xy), 2.0);
	float jitter = side.x * 0.5 + side.y * 0.25;
	t *= 1.0 + jitter * 0.3;
	for (int i = 0; i < steps; i++) {
		vec3 p = VERTEX + ray * t;
		vec4 clip = PROJECTION_MATRIX * vec4(p, 1.0);
		uv = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w <= 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;
		}
		float scene = -b / (textureLod(depth, uv, 0.0).r + a);
		if (p.z < scene && scene - p.z < (t - last) * 1.5 + 0.25) {
			float low = last, high = t;
			for (int k = 0; k < 5; k++) {
				float mid = (low + high) * 0.5;
				p = VERTEX + ray * mid;
				clip = PROJECTION_MATRIX * vec4(p, 1.0);
				uv = clip.xy / clip.w * 0.5 + 0.5;
				if (p.z < -b / (textureLod(depth, uv, 0.0).r + a)) {
					high = mid;
				} else {
					low = mid;
				}
			}
			vec2 rim = smoothstep(vec2(0.0), vec2(0.08), uv) * smoothstep(vec2(0.0), vec2(0.08), 1.0 - uv);
			met = rim.x * rim.y;
			break;
		}
		last = t;
		t = t * 1.13 + 0.03;
	}
	// Off the screen: a wall of the church where the ray would meet one under its broken top, else the sky.
	vec3 way = (INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz;
	vec2 wall = (vec2(way.x > 0.0 ? 5.5 : -5.5, way.z > 0.0 ? 0.0 : -44.0) - place.xz) / way.xz;
	float walled = smoothstep(9.5, 7.0, way.y * min(wall.x > 0.0 ? wall.x : 1e3, wall.y > 0.0 ? wall.y : 1e3));
	vec3 stone = vec3(0.10, 0.09, 0.07) * (0.35 * sky_light + 0.12 * sun_light);
	vec4 off = vec4(mix(stone, textureLod(screen, uv, 0.0).rgb, met), 1.0) * max(met, walled);
	off += dFdxFine(off) * (0.5 - side.x);
	off += dFdyFine(off) * (0.5 - side.y);
	// It fades where the water does, at its edge.
	RADIANCE = vec4(off.rgb / max(off.a, 1e-4) * edge, mix(1.0, off.a, edge));
	EMISSION = textureLod(screen, bent, 0.0).rgb * through * (1.0 - fresnel * edge);
	// What shines over it lies on it: a pool of its colour, broken by the waves.
	for (int i = 0; i < 4; i++) {
		vec2 from = place.xz - lamps[i].xy;
		float near = lamps[i].z * exp(-dot(from, from) * 0.22);
		EMISSION += colours[i].rgb * near * edge * (0.05 + 0.5 * pow(clamp(0.5 + 9.0 * dot(slope, normalize(from + 0.001)), 0.0, 1.0), 4.0));
	}
	ALBEDO = vec3(0.012, 0.017, 0.008) * (1.0 - through.g);
	ROUGHNESS = 0.03;
	SPECULAR = 0.5 * edge;
}

// The sun on it, soft: a disc at its full strength is a white hole in the picture.
void light() {
	float off = 1.0 - max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (0.05 * exp(-off * 7000.0) + 0.012 * exp(-off * 600.0)) * step(0.0, dot(NORMAL, LIGHT));
}
