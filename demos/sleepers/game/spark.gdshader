// A small light: a hot middle and a soft round of light, always toward the eye. One that rests is seen from far off.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
varying vec4 own;
varying float far;

void vertex() {
	own = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	far = -seen.z;
	float size = mix(1.1, 1.25, smoothstep(0.3, 0.9, hour)) * (0.8 + 0.2 * own.x);
	size = max(size, far * mix(0.020, 0.045, own.y));
	// It draws out the way it flies, which its first column says.
	vec2 flies = (mat3(VIEW_MATRIX) * MODEL_MATRIX[0].xyz).xy;
	float fast = min(length(flies), 12.0);
	vec2 way = flies / max(length(flies), 0.001), square = VERTEX.xy * size;
	square += way * dot(square, way) * fast * 0.11 - way * fast * 0.03;
	VERTEX = seen.xyz + vec3(square, 0.12);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	vec3 warm = mix(vec3(1.0, 0.58, 0.20), vec3(1.0, 0.82, 0.42), own.z);
	float middle = smoothstep(0.13, 0.04, d);
	float round_ = pow(max(1.0 - d, 0.0), 2.6);
	// A resting one twinkles with four thin rays.
	vec2 p = abs(UV - 0.5) * 2.0;
	float rays = own.y * (exp(-p.x * 30.0) + exp(-p.y * 30.0)) * max(1.0 - d, 0.0) * 0.5;
	ALBEDO = (vec3(1.0, 0.80, 0.45) * middle * 2.0 + warm * vec3(1.0, 0.75, 0.6) * (round_ * 0.62 + rays)) * own.x * smoothstep(260.0, 60.0, far) * smoothstep(0.6, 3.0, far);
}
