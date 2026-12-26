// The hide that grows where clay was drawn out: scales in the clay's own space, so they keep their size however far it was drawn.
uniform sampler2D scales : filter_linear_mipmap_anisotropic, repeat_enable;

// How high it rises along each axis, and how deep in a crease; `shade` is each scale's own.
vec4 scales_at(vec3 p, vec3 n, out float shade) {
	vec3 share_of = pow(abs(n), vec3(5.0));
	share_of /= share_of.x + share_of.y + share_of.z;
	vec4 x = texture(scales, p.zy * 1.8), y = texture(scales, p.xz * 1.8 + 0.37), z = texture(scales, p.xy * 1.8 + 0.71);
	shade = dot(share_of, vec3(x.a, y.a, z.a));
	vec2 a = x.rg - 0.5, b = y.rg - 0.5, c = z.rg - 0.5;
	return vec4(vec3(0.0, a.y, a.x) * share_of.x + vec3(b.x, 0.0, b.y) * share_of.y + vec3(c.x, c.y, 0.0) * share_of.z, dot(share_of, vec3(x.b, y.b, z.b)));
}

// `normal` tilted by a slope that is given in the clay's space (Mikkelsen, Bump Mapping Unparametrized Surfaces on the GPU).
vec3 tilted(vec3 normal, vec3 slope, vec3 rest_right, vec3 rest_above, vec3 right, vec3 above) {
	vec3 a = cross(above, normal), b = cross(normal, right);
	float size = dot(right, a);
	return normalize(abs(size) * normal - sign(size) * (dot(slope, rest_right) * a + dot(slope, rest_above) * b));
}
