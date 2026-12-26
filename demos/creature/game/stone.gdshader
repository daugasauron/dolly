// The abbey's stone: blocks on what stands, tiles on what lies, moss where it is damp, wet near the water. The maps are laid from the
// three sides; `tall` lifts the moss out of the joints first.
shader_type spatial;
render_mode ambient_light_disabled, specular_schlick_ggx;
#include "res://light.gdshaderinc"

uniform sampler2D block_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D speckle : filter_linear_mipmap, repeat_enable;
uniform float mossy = 1.0;

uniform float swell = 0.035;
const int MOST = 64;
uniform vec4 treads[MOST]; // Where feet stood: the place, and which way the foot pointed.
uniform vec4 pressed[MOST]; // Which picture of `soles` it left, how fresh it is, half its breadth.
uniform sampler2D soles : filter_linear, repeat_disable;
uniform float rows = 1.0;

varying vec3 place;
varying vec3 facing;
varying vec4 light_a;
varying vec4 light_b;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	light_a = CUSTOM0;
	light_b = CUSTOM1;
	// Moss is thick: what looks up under open sky swells by it, unevenly.
	float cushion = textureLod(speckle, place.xz / 0.9, 2.0).r;
	VERTEX += NORMAL * smoothstep(0.35, 0.85, facing.y) * smoothstep(0.0, 0.25, place.y) * smoothstep(0.03, 0.15, light_a.x * light_a.x) * smoothstep(0.3, 0.7, cushion) * swell * 2.0;
}

// A map of normals laid on a side, as a tilt to add to the surface's own (whiteout).
vec3 tilt(vec3 map) {
	vec2 xy = map.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec2 sx = vec2(place.z * sign(n.x), -place.y) / 2.6, sz = vec2(-place.x * sign(n.z), -place.y) / 2.6, sy = place.xz / 3.0;
	vec3 colour = vec3(0.0), arm = vec3(0.0), bent = vec3(0.0);
	if (w.x > 0.02) {
		vec3 t = tilt(texture(block_normal, sx).xyz);
		colour += w.x * texture(block_colour, sx).rgb;
		arm += w.x * texture(block_arm, sx).rgb;
		bent += w.x * vec3(n.x, n.y + t.y, n.z + t.x * sign(n.x));
	}
	if (w.z > 0.02) {
		vec3 t = tilt(texture(block_normal, sz).xyz);
		colour += w.z * texture(block_colour, sz).rgb;
		arm += w.z * texture(block_arm, sz).rgb;
		bent += w.z * vec3(n.x - t.x * sign(n.z), n.y + t.y, n.z);
	}
	if (w.y > 0.02) {
		vec3 t = tilt(texture(tile_normal, sy).xyz);
		colour += w.y * texture(tile_colour, sy).rgb;
		arm += w.y * texture(tile_arm, sy).rgb;
		bent += w.y * vec3(n.x + t.x, n.y, n.z - t.y);
	}
	// Streaks under ledges, and stains as wide as a wall, so that no repeat shows.
	float wide = texture(speckle, vec2(place.x + place.z, place.y * 0.35) / 11.0).r;
	float fine = texture(speckle, vec2(place.x - place.z, place.y) / 2.3).r;
	colour = mix(colour, vec3(dot(colour, vec3(0.3, 0.5, 0.2))), 0.4);
	colour *= mix(vec3(0.55, 0.56, 0.54), vec3(1.16, 1.12, 1.04), smoothstep(0.3, 0.7, wide));
	vec2 got = baked(light_a, light_b);
	// Moss: on what faces up, low down, and where the sky reaches but not too much.
	float damp = smoothstep(0.1, 0.8, n.y) * 0.95 + smoothstep(3.2, 0.0, place.y) * 0.42 + (wide - 0.5) * 1.1 + (fine - 0.5) * 0.9 - 0.15;
	damp *= smoothstep(0.02, 0.16, got.x) * mossy * smoothstep(-0.05, 0.03, place.y);
	float moss = smoothstep(0.42, 0.62, damp + (0.5 - arm.r) * 0.5);
	vec2 mu = (w.y > 0.5 ? place.xz : vec2(place.x + place.z, -place.y)) / 1.4;
	// Footprints: `print` is how deep it is pressed here, `lean` how the ground slopes at the edge.
	float print = 0.0;
	vec2 lean = vec2(0.0);
	if (n.y > 0.4 && place.y < 0.8) {
		for (int i = 0; i < MOST; i++) {
			vec2 off = place.xz - treads[i].xy, way = treads[i].zw;
			if (pressed[i].y > 0.0 && dot(off, off) < pressed[i].z * pressed[i].z * 2.0) {
				vec2 own = vec2(off.x * way.y - off.y * way.x, off.x * way.x + off.y * way.y) / pressed[i].z * 0.5 + 0.5;
				if (own == clamp(own, 0.03, 0.97)) {
					vec2 cell = vec2(mod(pressed[i].x, 8.0), floor(pressed[i].x / 8.0)), size = vec2(8.0, rows);
					float deep = textureLod(soles, (cell + own) / size, 0.0).r * pressed[i].y;
					float right = textureLod(soles, (cell + own + vec2(0.03, 0.0)) / size, 0.0).r * pressed[i].y;
					float ahead = textureLod(soles, (cell + own + vec2(0.0, 0.03)) / size, 0.0).r * pressed[i].y;
					vec2 fall = vec2(right - deep, ahead - deep);
					lean += vec2(fall.x * way.y + fall.y * way.x, fall.y * way.y - fall.x * way.x);
					print = max(print, deep);
				}
			}
		}
	}
	vec3 mt = tilt(texture(moss_normal, mu).xyz);
	vec3 green = texture(moss_colour, mu).rgb;
	green *= mix(vec3(0.55, 0.62, 0.6), vec3(1.15, 1.05, 0.85), smoothstep(0.35, 0.65, fine));
	colour = mix(colour, green, moss);
	bent = mix(normalize(bent), normalize(n + vec3(mt.x, 0.0, -mt.y) * 1.3), moss);
	float rough = mix(arm.g, 0.95, moss);
	// Wet: dark and glossy for a hand's breadth over the water, and in the hollows of the floor.
	float wet = smoothstep(0.34, 0.02, place.y + (fine - 0.5) * 0.3) * (1.0 - moss * 0.6);
	wet = max(wet, print * 0.85 * (1.0 - moss * 0.5));
	colour *= mix(1.0, 0.45, wet) * (1.0 - 0.45 * print * moss);
	rough = mix(rough, 0.3, wet);
	// Under water: silt in all that is level, brown and soft, and the sun drawn into a net by the waves; a dimmer net goes over the walls.
	float under = smoothstep(0.02, -0.04, place.y);
	float silt = under * smoothstep(0.3, 0.8, n.y) * smoothstep(0.25, 0.6, wide * 0.6 + fine * 0.6 - place.y * 0.5);
	colour = mix(colour, vec3(0.105, 0.082, 0.05) * (0.7 + 0.6 * fine), silt * 0.9);
	bent = mix(bent, n, silt * 0.8);
	rough = mix(rough, 0.9, under);
	// The silt pressed down is darker and smooth, and stands up pale round the foot.
	float ridge = smoothstep(0.04, 0.22, print) * smoothstep(0.6, 0.3, print), sunk = smoothstep(0.4, 0.85, print) * under;
	colour = mix(colour, vec3(0.02, 0.016, 0.01), sunk * 0.93);
	colour = mix(colour, vec3(0.3, 0.245, 0.16), ridge * under * 0.7);
	rough = mix(rough, 0.28, sunk);
	bent = normalize(bent + vec3(lean.x, 0.0, lean.y) * max(max(silt, moss), 0.3) * 5.0);
	float net = caustic(place.y > 0.0 ? vec2(place.x + place.z, place.y * 1.6 + place.x * 0.3) * 0.6 : place.xz + n.xz);
	ALBEDO = colour * mix(1.0, 0.25 + net * 1.6, smoothstep(0.0, -0.12, place.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bent), 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	// Light by bounces, folded by the maps' own hollows; the sky from above counts more on what looks up.
	float hollow = mix(arm.r, 1.0, moss * 0.6);
	float up = 0.72 + 0.28 * normalize(bent).y;
	EMISSION = colour * hollow * (got.x * sky_light * up + got.y * sun_light * stone_tint * 1.6);
	EMISSION += colour * got.y * sun_light * net * net * 0.9 * smoothstep(4.5, 0.3, place.y) * (1.0 - under);
	AO = hollow;
	AO_LIGHT_AFFECT = 0.35;
}
