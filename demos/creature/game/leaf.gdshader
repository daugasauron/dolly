// Leaves: cut out by their maps, lit through from behind, moved by a slow wind; what bounced where they stand comes with each one.
shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, specular_schlick_ggx;
#include "res://light.gdshaderinc"

uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : filter_linear_mipmap;
uniform float tall = 0.4;
varying flat vec4 light_a;

void vertex() {
	light_a = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	float up = clamp(VERTEX.y / tall, 0.0, 1.0);
	VERTEX.xz += up * up * tall * 0.07 * vec2(sin(TIME * 1.1 + root.x * 1.7 + VERTEX.x * 6.0), cos(TIME * 0.9 + root.z * 1.9 + VERTEX.z * 5.0));
	VERTEX *= smoothstep(0.9, 2.2, distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)); // None stands before the eye.
}

void fragment() {
	vec4 c = texture(colour, UV);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALBEDO = c.rgb * light_a.w;
	NORMAL_MAP = texture(bumps, UV).xyz;
	ROUGHNESS = texture(arm, UV).g;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * vec3(0.55, 0.7, 0.2);
	EMISSION = c.rgb * light_a.w * (light_a.x * sky_light + light_a.y * sun_light * stone_tint * 1.6) * 0.9;
}
