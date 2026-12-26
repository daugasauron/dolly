// The grass on a giant's back: tufts that go where it goes, lean in the wind of its way and before the walker's feet.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_disabled, shadows_disabled;
#include "air.gdshaderinc"
#include "beat.gdshaderinc"
varying vec3 place;
varying vec3 tint;
varying float tall;

void vertex() {
	tall = UV.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	root.y += beat(INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z);
	vec3 blade = mat3(MODEL_MATRIX) * VERTEX;
	float gust = soft(root.xz * 0.35 - vec2(now * 1.6, now * 0.7));
	vec2 lean = vec2(0.40, 0.22) * (gust * 1.8 - 0.4) + 0.06 * vec2(sin(now * 4.1 + root.x * 9.0), cos(now * 3.7 + root.z * 9.0));
	vec3 away = root - walker.xyz;
	lean += normalize(away.xz + 1e-4) * smoothstep(1.5, 0.3, length(away)) * 1.6;
	blade.xz += lean * VERTEX.y * tall;
	blade.y -= dot(lean, lean) * 0.3 * VERTEX.y * tall;
	place = root + blade;
	float dry = soft(root.xz * 0.2 + INSTANCE_CUSTOM.x * 0.4);
	tint = mix(vec3(0.045, 0.14, 0.045), mix(vec3(0.20, 0.38, 0.08), vec3(0.50, 0.48, 0.13), smoothstep(0.4, 0.8, dry)), tall * tall * 0.75 + tall * 0.25);
	VERTEX = place;
	NORMAL = normalize(vec3(lean.x * 0.8, 1.0, lean.y * 0.8));
	MODELVIEW_MATRIX = VIEW_MATRIX;
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

void fragment() {
	ALBEDO = tint;
	EMISSION = tint * shade_light(vec3(0.0, 1.0, 0.0)) * mix(0.45, 1.0, tall) + tint * near_light(place) * (0.4 + 0.6 * tall);
	FOG = haze(place, CAMERA_POSITION_WORLD);
}

void light() {
	float through = pow(max(dot(-VIEW, LIGHT), 0.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * open_sky(place.xz) * (0.55 + 1.5 * through * tall) / PI * mix(0.35, 1.0, tall);
}
