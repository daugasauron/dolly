instance uniform vec4 flaps = vec4(0.0); // the ray's wings: phase, how much

// Where a beat of the wings has each part of them.
float beat(float x, float z) {
	float out_ = abs(x);
	return flaps.y * sin(flaps.x - out_ * 0.22 - z * 0.05) * pow(out_ / 12.0, 1.7) * 4.2;
}
