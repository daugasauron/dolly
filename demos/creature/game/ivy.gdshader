// What grows on the stone and lies about on it, in one shader, because each one that is new to the card stops the picture while it is compiled.
shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, specular_schlick_ggx;
#include "res://light.gdshaderinc"

uniform int kind = 0; // 0 ivy, dark, waxy, light in its veins; 1 a fallen leaf, yellow to brown; 2 a tuft of moss; 3 a photographed stone.
uniform vec4 waders[4]; // As the water's.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : filter_linear_mipmap_anisotropic;
uniform vec2 share = vec2(0.3, 0.07); // A stone's light from the sky and from the sun's bounce, told by hand.
varying flat vec4 light_a;

void vertex() {
	light_a = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	if (kind == 0) {
		VERTEX.z += 0.012 * sin(TIME * 1.3 + root.x * 3.0 + root.y * 2.0 + VERTEX.y * 20.0);
	}
	// None hangs before the eye.
	if (kind == 0) {
		VERTEX *= smoothstep(0.8, 1.6, distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	}
	// Afloat, a leaf rides the rings and is pushed aside.
	if (kind == 1 && abs(root.y) < 0.04) {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, by = vec3(0.0);
		for (int i = 0; i < 4; i++) {
			vec2 from = root.xz - waders[i].xy;
			float ring = length(at.xz - waders[i].xy);
			by.y += 0.02 * waders[i].z * cos(ring * 15.0 - TIME * 9.0) * exp(-ring * 0.9);
			by.xz += from / max(length(from), 0.05) * 0.22 * waders[i].z * exp(-length(from) * 1.5);
		}
		VERTEX += transpose(mat3(MODEL_MATRIX)) * by / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	}
}

void fragment() {
	vec3 photo = texture(colour, UV).rgb, a = texture(arm, UV).rgb, bump = texture(bumps, UV).xyz;
	vec2 at = vec2(abs(UV.x - 0.5), UV.y - 0.1);
	float vein = min(1.0, smoothstep(0.03, 0.0, at.x) + smoothstep(0.035, 0.0, abs(at.x * 0.75 - at.y)) + smoothstep(0.03, 0.0, abs(at.x * 0.5 + at.y)));
	vec2 light = light_a.xy;
	vec3 c;
	if (kind == 0) {
		c = mix(mix(vec3(0.035, 0.085, 0.02), vec3(0.11, 0.17, 0.04), light_a.w - 0.5), vec3(0.16, 0.2, 0.09), vein * 0.55);
		BACKLIGHT = c * vec3(0.9, 1.3, 0.3);
	} else if (kind == 1) {
		c = mix(mix(vec3(0.30, 0.17, 0.03), vec3(0.16, 0.055, 0.018), smoothstep(0.2, 0.6, light_a.w)), vec3(0.07, 0.045, 0.025), smoothstep(0.6, 0.9, light_a.w)) * (1.0 + 0.5 * vein);
		BACKLIGHT = c * vec3(0.9, 1.3, 0.3);
	} else if (kind == 2) {
		c = mix(vec3(0.03, 0.05, 0.01), vec3(0.17, 0.21, 0.035), UV.y) * light_a.w;
		BACKLIGHT = c;
	} else {
		c = photo;
		light = share * a.r * (0.6 + 0.4 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
		BACKLIGHT = vec3(0.0);
	}
	ALBEDO = c;
	if (kind == 3) { // Only what was photographed has tangents.
		vec2 b = bump.xy * 2.0 - 1.0;
		NORMAL = normalize(TANGENT * b.x + BINORMAL * b.y + NORMAL * sqrt(max(0.0, 1.0 - dot(b, b))));
	}
	ROUGHNESS = kind == 3 ? a.g : kind == 2 ? 0.9 : 0.42;
	SPECULAR = kind == 3 ? 0.5 : kind == 2 ? 0.1 : 0.4;
	EMISSION = c * (light.x * sky_light + light.y * sun_light * stone_tint * 1.6);
}
