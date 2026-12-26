// The bell's bronze. It swings as its tones do, drawn larger and slower: CUSTOM0 and CUSTOM1 say how far each of eight moves the skin here.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 low = vec4(0.0);
uniform vec4 high = vec4(0.0);
uniform sampler2D speckle : filter_linear_mipmap, repeat_enable;
varying vec3 rest;
varying vec3 still;

void vertex() {
	rest = VERTEX;
	still = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * (dot(CUSTOM0, low) + dot(CUSTOM1, high));
}

void fragment() {
	vec3 now = normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), before = normalize(cross(dFdx(still), dFdy(still)));
	NORMAL = normalize(NORMAL + now - before);
	float worn = texture(speckle, rest.xy * 0.9).r * 0.6 + texture(speckle, rest.zy * 2.3 + 0.4).r * 0.4;
	ALBEDO = mix(vec3(0.42, 0.23, 0.085), vec3(0.62, 0.38, 0.17), worn);
	METALLIC = 1.0;
	ROUGHNESS = mix(0.38, 0.22, worn);
}
