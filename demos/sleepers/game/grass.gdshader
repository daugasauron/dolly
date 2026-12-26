// Grass about the walker: each instance has a place in a square that repeats, and stands where that square comes to lie about the eye.
// It bends in the wind and before the walker, and turns to flowers where the bloom has passed.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_disabled, shadows_disabled;
#include "air.gdshaderinc"
#include "path.gdshaderinc"
global uniform sampler2D heights : filter_linear, repeat_disable; // the ground's height (r) and how much grass stands on it (g)
varying float steps;
global uniform vec4 bloom;
uniform vec4 field; // the heights' corner and their size
uniform float reach = 30.0;
uniform float flowers = 0.0;
varying vec3 place;
varying vec4 tint;
varying float tall;

void vertex() {
	vec2 own = INSTANCE_CUSTOM.xy * reach * 2.0;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec2 ahead = eye.xz - INV_VIEW_MATRIX[2].xz * reach * 0.72;
	vec2 root = own + floor((ahead - own) / (reach * 2.0) + 0.5) * reach * 2.0;
	vec4 ground = textureLod(heights, (root - field.xy) / field.zw, 0.0);
	float far = distance(root, ahead);
	// Its blades hang over the path's edge, the lower the further.
	float beside = smoothstep(0.85, 1.75, to_path(root) + (INSTANCE_CUSTOM.z - 0.5) * 0.5);
	float grown = beside * smoothstep(0.24, 0.42, ground.g + (INSTANCE_CUSTOM.z - 0.5) * 0.5) * smoothstep(reach, reach * 0.72, far);
	float woken = smoothstep(0.0, 6.0, bloom.w - distance(root, bloom.xz) - INSTANCE_CUSTOM.z * 5.0);
	float turn = INSTANCE_CUSTOM.w * TAU;
	tall = UV.y;
	if (flowers > 0.5) {
		// Some patches flower already; all of the meadow where it is awake.
		float patch_of = soft(root * 0.13 + 3.0);
		grown *= max(woken * (1.0 + 0.6 * sin(woken * PI)) * step(0.40, patch_of), 0.85 * step(0.66, patch_of));
	} else {
		grown *= (0.40 + 0.68 * soft(root * 0.23) + 0.2 * woken) * mix(0.62, 1.0, smoothstep(0.4, 0.9, ground.g));
	}
	vec3 blade = VERTEX * vec3(1.0, grown, 1.0) * mix(0.35, 1.0, clamp(grown * 3.0, 0.0, 1.0));
	blade.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * blade.xz;
	float gust = soft(root * 0.11 - vec2(now * 0.9, now * 0.35));
	vec2 lean = vec2(0.42, 0.22) * (gust * 1.6 - 0.25) + 0.05 * vec2(sin(now * 3.1 + own.x * 9.0), cos(now * 2.7 + own.y * 9.0));
	vec2 away = root - walker.xz;
	lean += normalize(away + 1e-4) * smoothstep(1.5, 0.25, length(away)) * smoothstep(1.2, 0.0, walker.y - ground.r) * 1.5;
	// What was trodden down gets up again.
	float since = since_step(root);
	steps = exp(-since * 0.45);
	grown *= 1.0 - 0.62 * exp(-since * 0.30);
	blade.y = VERTEX.y * grown;
	blade.xz += lean * VERTEX.y * grown * tall;
	blade.y -= dot(lean, lean) * 0.35 * VERTEX.y * grown * tall;
	place = vec3(root.x, ground.r - 0.03, root.y) + blade;
	float light = soft(root * 0.09 * 1.0);
	vec3 low = mix(vec3(0.055, 0.17, 0.055), vec3(0.10, 0.32, 0.07), woken * 0.7);
	vec3 high = mix(mix(vec3(0.24, 0.42, 0.085), vec3(0.62, 0.56, 0.16), smoothstep(0.35, 0.8, light + (INSTANCE_CUSTOM.z - 0.5) * 0.5)), vec3(0.42, 0.66, 0.13), woken * 0.65);
	tint = vec4(mix(low, high, tall * tall * 0.75 + tall * 0.25), 1.0);
	if (flowers > 0.5) {
		vec3 petal = INSTANCE_CUSTOM.z < 0.35 ? vec3(0.98, 0.80, 0.86) : INSTANCE_CUSTOM.z < 0.62 ? vec3(0.95, 0.30, 0.24) : INSTANCE_CUSTOM.z < 0.82 ? vec3(0.98, 0.78, 0.18) : vec3(0.52, 0.42, 0.90);
		tint = vec4(mix(low * 1.4, COLOR.r > 0.5 ? vec3(0.95, 0.62, 0.12) : petal, COLOR.g), 1.0 + COLOR.g);
	}
	VERTEX = grown < 0.22 ? vec3(0.0, -99.0, 0.0) : place;
	NORMAL = normalize(vec3(lean.x * 0.8, 1.0, lean.y * 0.8));
	MODELVIEW_MATRIX = VIEW_MATRIX;
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

void fragment() {
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * shade_light(vec3(0.0, 1.0, 0.0)) * mix(0.45, 1.0, tall) * tint.a + tint.rgb * near_light(place) * (0.4 + 0.6 * tall);
	float night = smoothstep(0.55, 0.9, hour);
	EMISSION += vec3(0.12, 0.75, 0.62) * steps * night * tall * 0.9;
	EMISSION += tint.rgb * max(tint.a - 1.3, 0.0) * night * 0.5; // flowers keep some of the day
	FOG = haze(place, CAMERA_POSITION_WORLD);
}

void light() {
	// A blade lets the low sun through when it stands before it.
	float through = pow(max(dot(-VIEW, LIGHT), 0.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * open_sky(place.xz) * (0.55 + 1.5 * through * tall) / PI * mix(0.35, 1.0, tall);
}
