// The sky of the hour: a haze towards the sun, slow broken cloud, and a wood in mist all round.
shader_type sky;

uniform vec3 top : source_color;
uniform vec3 low : source_color;
uniform float bright = 1.0;
global uniform float night;
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	float near = max(0.0, dot(d, LIGHT0_DIRECTION));
	vec3 dusk = mix(low, vec3(0.030, 0.050, 0.100), night);
	vec3 c = mix(dusk, mix(top, vec3(0.004, 0.008, 0.026), night), pow(up, 0.55));
	// Stars: one in some of the cells of a cube round us, each at its own place and brightness.
	vec3 cube = d / max(abs(d.x), max(abs(d.y), abs(d.z))) * 42.0, cell = floor(cube);
	vec3 chance = fract(sin(vec3(dot(cell, vec3(12.99, 78.23, 37.72)), dot(cell, vec3(39.35, 11.14, 83.16)), dot(cell, vec3(73.16, 52.24, 9.15)))) * 43758.5);
	c += night * step(0.86, chance.x) * pow(chance.y, 3.0) * 5.0 * smoothstep(0.2, 0.0, length(cube - cell - 0.25 - 0.5 * chance));
	vec2 at = d.xz / (up + 0.18);
	float thick = texture(cloud, at * 0.16 + TIME * 0.0006).r * 0.65 + texture(cloud, at * 0.47 - TIME * 0.0009).r * 0.35;
	float over = smoothstep(0.47, 0.72, thick) * smoothstep(0.02, 0.25, up);
	vec3 lit = mix(vec3(0.62, 0.68, 0.78) * mix(1.0, 0.03, night), LIGHT0_COLOR * mix(1.0, 0.10, night) * 1.35, smoothstep(0.75, 0.45, thick) * (0.45 + 0.55 * near));
	c = mix(c, lit, over * 0.85);
	c += LIGHT0_COLOR * (0.28 * pow(near, 12.0) + 0.9 * pow(near, 220.0)) * mix(1.0, 0.16, night);
	c = mix(c, vec3(1.7, 1.8, 2.0) * (0.75 + 0.5 * texture(cloud, d.xy * 14.0).r), night * smoothstep(0.99955, 0.99965, near) * (1.0 - 0.8 * over));
	float round = atan(d.x, d.z);
	for (int i = 0; i < 3; i++) {
		float f = float(i);
		float ridge = 0.13 - f * 0.035 + 0.10 * texture(cloud, vec2(round * (0.32 + f * 0.13), f * 0.31)).r + 0.05 * texture(cloud, vec2(round * 3.1, f * 0.17 + 0.5)).r - 0.075;
		vec3 wood = mix(vec3(0.05, 0.08, 0.04) * mix(1.0, 0.08, night), dusk * 0.9 + LIGHT0_COLOR * 0.18 * mix(1.0, 0.1, night) * pow(near, 6.0), 0.72 - f * 0.2);
		c = mix(c, wood, smoothstep(0.004, -0.004, d.y - ridge));
	}
	COLOR = c * bright;
}
