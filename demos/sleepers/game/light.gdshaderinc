// The sun on something: soft past its edge, and through what is thin.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.12, 0.62, facing) * ATTENUATION * open_sky(place.xz);
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0) * smoothstep(-0.55, 0.35, facing) * ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * (lit + rim * 0.55) / PI;
}
