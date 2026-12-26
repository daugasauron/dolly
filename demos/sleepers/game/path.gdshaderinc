// The path as land.gd has it, reckoned at each point: the ground's corners are a metre apart, too coarse for its edge.
uniform vec4 path_parts[5]; // from (xy) and to (zw)

float uneven(vec2 p) {
	return 0.45 * sin(p.x * 0.105 + 1.9 * sin(p.y * 0.061 + 2.0)) + 0.33 * sin(p.y * 0.173 + 1.6 * sin(p.x * 0.117 + 5.0)) + 0.22 * sin((p.x - p.y) * 0.29 + 1.3 * sin((p.x + p.y) * 0.21));
}

float to_path(vec2 p) {
	float nearest = 999.0;
	for (int k = 0; k < 5; k++) {
		vec4 part = path_parts[k];
		vec2 a = p - part.xy;
		vec2 b = part.zw - part.xy;
		nearest = min(nearest, length(a - b * clamp(dot(a, b) / dot(b, b), 0.0, 1.0)));
	}
	return nearest + uneven(p * 6.0) * 0.9;
}
