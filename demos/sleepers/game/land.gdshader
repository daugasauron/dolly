// The island's ground: grass, the path, sand, rock where it is steep. The corners' colours say how much grass (g) and wood's floor (b).
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
#include "air.gdshaderinc"
#include "path.gdshaderinc"
global uniform vec4 bloom; // where flowers have opened: a place, how far from it, how much
varying vec3 place;
#include "light.gdshaderinc"

void vertex() {
	place = VERTEX;
}

void fragment() {
	vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float broad = cloudy(place.xz * 0.09), fine = soft(place.xz * 1.7), small = soft(place.xz * 7.0);
	vec3 grass = mix(vec3(0.085, 0.23, 0.075), vec3(0.30, 0.42, 0.085), smoothstep(0.25, 0.75, broad + (fine - 0.5) * 0.25));
	float woken = smoothstep(0.0, 9.0, bloom.w - distance(place.xz, bloom.xz));
	grass = mix(grass, mix(vec3(0.15, 0.40, 0.09), vec3(0.45, 0.52, 0.10), broad), woken * 0.75);
	vec3 path = mix(vec3(0.44, 0.25, 0.14), vec3(0.62, 0.40, 0.24), fine * 0.7 + small * 0.3);
	vec3 sand = mix(vec3(0.72, 0.52, 0.33), vec3(0.88, 0.70, 0.48), soft(place.xz * 0.6) * 0.6 + small * 0.25);
	vec3 rock = mix(vec3(0.26, 0.25, 0.30), vec3(0.50, 0.44, 0.42), soft(vec2(place.x + place.z, place.y * 3.0) * 0.8) * 0.7 + fine * 0.3);
	vec3 floor_of_wood = mix(vec3(0.13, 0.14, 0.07), vec3(0.27, 0.20, 0.10), fine);
	vec3 paint = mix(sand, grass, smoothstep(0.30, 0.62, COLOR.g + (small - 0.5) * 0.25));
	paint = mix(paint, floor_of_wood, COLOR.b);
	paint = mix(paint, path, smoothstep(1.62, 1.28, to_path(place.xz) + (fine - 0.5) * 0.3 + (small - 0.5) * 0.25));
	paint = mix(paint, rock, smoothstep(0.80, 0.66, up.y + (fine - 0.5) * 0.08));
	paint *= mix(0.45, 1.0, smoothstep(-0.25, 0.55, place.y)); // wet by the water
	ALBEDO = paint;
	EMISSION = paint * (shade_light(up) + near_light(place));
	// Light plays on what lies under shallow water.
	float under = smoothstep(0.25, -0.2, place.y) * smoothstep(-4.0, -0.4, place.y);
	if (under > 0.0) {
		float a = soft(place.xz * 1.1 + now * vec2(0.5, 0.3)), b = soft(place.xz * 1.1 - now * vec2(0.35, 0.5) + 9.0);
		EMISSION += sun_light() * pow(1.0 - abs(a - b), 14.0) * under * 0.16 * open_sky(place.xz);
	}
	// At night a step shines for a while.
	EMISSION += vec3(0.10, 0.55, 0.50) * exp(-since_step(place.xz) * 0.45) * smoothstep(0.55, 0.9, hour) * 0.7;
	FOG = haze(place, CAMERA_POSITION_WORLD);
}
