// A creature: one skin, walked by its shape. main.gd finds its pairs of legs, its belly, where its head and its tail begin; each point knows
// by its place what it belongs to, so what is pulled out of the clay walks along. One without legs hops, or crawls if it is long. `stride` counts steps, `gait` how
// much it walks.
shader_type spatial;
render_mode ambient_light_disabled, specular_schlick_ggx;
#include "res://light.gdshaderinc"
#include "res://scales.gdshaderinc"

uniform float stride = 0.0;
uniform float gait = 0.0;
uniform float thin = 0.0; // Long legs lift their knees high; short ones paddle, and the body rolls over them.
uniform float turning = 0.0;
uniform float heavy = 0.0; // The head's weight: it hangs, and dips at each step.
uniform float nod = 0.0;
uniform float sweep = 0.0; // Its tail, thrown to one side.
uniform int pairs = 2;
uniform float worm = 0.0; // Without legs: 0 hops, 1 crawls.
uniform vec2 legs[4]; // Each pair, front to back: where it stands along the body, and how deep its feet are.
uniform vec2 body = vec2(0.05, -0.34); // The hips' height and the belly's.
uniform vec2 head_from = vec2(0.30, 0.75);
uniform vec2 tail_from = vec2(-0.7, -2.1);
uniform vec2 lifts[4]; // How much higher the ground is under each foot, left and right, than under the body.
uniform vec2 gaze = vec2(0.0); // Where it looks: round, and up.
uniform float neck = 0.0; // How far round the neck has followed the head.
uniform vec3 own = vec3(0.2, 1.0, 0.8); // What shines on every one by night, along its back and its spikes.
uniform vec2 share = vec2(0.3, 0.07);
uniform sampler2D speckle : filter_linear_mipmap, repeat_enable;
uniform vec3 lid = vec3(0.3);
uniform float blink = 0.0;
uniform float ball = 0.1; // An eye's radius.
uniform float drinks = 0.0; // Head and shoulders down to the water.
uniform float lies = 0.0; // Its legs folded under it.
uniform float shakes = 0.0; // The water off, from the head to the tail.
uniform sampler2D places : filter_nearest; // The clay as it lies in the card's own memory (clay.gd), 512 points in a row,
uniform sampler2D normals : filter_nearest; // and how much of each point's hide has grown anew,
uniform sampler2D tints : filter_nearest;
uniform int count = 0; // Its points. What comes after them are its eyes.
uniform float alive = 0.0; // 0 stands as it was shaped, 1 moves.
varying float grown;
varying vec3 rest;
varying vec3 worn;
varying vec4 paint;

void bend(inout vec3 p, inout vec3 n, vec3 about, float angle, float share_of) {
	float c = cos(angle * share_of), s = sin(angle * share_of);
	mat3 turn = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
	p = about + turn * (p - about);
	n = turn * n;
}

void sway(inout vec3 p, inout vec3 n, vec3 about, float angle, float share_of) {
	float c = cos(angle * share_of), s = sin(angle * share_of);
	mat3 turn = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
	p = about + turn * (p - about);
	n = turn * n;
}

// A leg's swing, and its lift: two thirds of a step on the ground, one through the air.
vec2 step_of(float phase) {
	phase = fract(phase);
	return phase < 0.66 ? vec2(1.0 - phase / 0.33, 0.0) : vec2(-cos((phase - 0.66) / 0.34 * PI), sin((phase - 0.66) / 0.34 * PI));
}

vec4 held(sampler2D of, int which) {
	return texelFetch(of, ivec2(which % 512, which / 512), 0);
}

void vertex() {
	bool eye = VERTEX_ID >= count;
	// An eye turns as one piece, as the skin at its middle does.
	vec3 at = held(places, eye ? count - 1 - int(UV2.x) : VERTEX_ID).xyz;
	vec4 way = held(normals, min(VERTEX_ID, count - 1));
	vec3 p = eye ? at + NORMAL * ball : at, n = eye ? NORMAL : way.xyz;
	vec3 still = p, faces = n;
	rest = p;
	worn = n;
	grown = eye ? 0.0 : way.w;
	paint = eye ? vec4(0.75, 0.42, 0.05, 1.0) : held(tints, VERTEX_ID);
	float side = step(0.0, at.x);
	float hang = smoothstep(body.x + 0.07, body.y, at.y) * smoothstep(0.10, 0.36, abs(at.x)), all = 0.0, before = 1.0;
	for (int i = 0; i < pairs; i++) {
		// The body belongs to the pair it is nearest to; between two it goes over from one to the other, or a long flank tears.
		float behind = i + 1 < pairs ? smoothstep(0.25, 0.75, (at.z - legs[i + 1].x) / (legs[i].x - legs[i + 1].x)) : 1.0;
		float leg = hang * min(before, behind);
		before = 1.0 - behind;
		float knee = mix(body.x, legs[i].y, 0.37);
		vec2 swing = step_of(stride + side * 0.5 + float(i) * (pairs > 2 ? 0.5 : -0.25));
		bend(p, n, vec3(0.0, knee, legs[i].x - 0.14), swing.y * mix(0.7, 1.15, thin) * gait, leg * smoothstep(knee + 0.09, knee - 0.09, at.y));
		bend(p, n, vec3(0.0, body.x, legs[i].x - 0.05), -swing.x * mix(0.38, 0.36, thin) * gait, leg);
		p.y += mix(lifts[i].x, lifts[i].y, side) * clamp((body.x - at.y) / (body.x - legs[i].y), 0.0, 1.0) * leg;
		all += leg;
	}
	float high = smoothstep(body.y + 0.2, body.y + 0.65, at.y);
	float head = smoothstep(head_from.x, head_from.y, at.z) * high, tail = smoothstep(tail_from.x, tail_from.y, at.z);
	vec3 nape = vec3(0.0, body.x + 0.3, head_from.x);
	bend(p, n, nape, mix(0.04, 0.13, heavy) * sin(stride * TAU * 2.0 + mix(0.6, -0.9, heavy)) * gait + 0.24 * heavy * (1.0 - drinks) + nod + 0.02 * sin(TIME * 0.9) - gaze.y * (1.0 - drinks) + 0.75 * drinks + 0.12 * lies, head);
	sway(p, n, nape - vec3(0.0, 0.0, 0.2), neck, smoothstep(head_from.x - 0.18, head_from.y + 0.1, at.z) * high);
	sway(p, n, nape, gaze.x - neck, head);
	sway(p, n, nape, turning * 0.5 + 0.10 * sin(TIME * 0.37) * (1.0 - gait), head);
	sway(p, n, vec3(0.0, 0.0, tail_from.x), sweep - turning * 0.7 + 0.24 * sin(stride * TAU - tail * 1.8) * (0.25 + gait) + 0.12 * sin(TIME * 0.8 - tail * 2.0), tail);
	float trunk = 1.0 - min(all, 1.0);
	p.y += (0.022 * sin(stride * TAU * 2.0) * gait + 0.008 * sin(TIME * 1.6)) * trunk;
	p.x *= 1.0 + 0.02 * sin(TIME * 1.6) * trunk;
	// Standing, its weight goes from one side to the other now and then.
	p.x += (mix(0.045, 0.01, thin) * sin(stride * TAU) * gait + 0.03 * smoothstep(-0.4, 0.4, sin(TIME * 0.45)) * (1.0 - gait)) * trunk;
	float wrung = 0.32 * shakes * sin(TIME * 27.0 - at.z * 2.2) * trunk;
	p.xy = vec2(0.0, body.x) + mat2(vec2(cos(wrung), sin(wrung)), vec2(-sin(wrung), cos(wrung))) * (p.xy - vec2(0.0, body.x));
	n.xy = mat2(vec2(cos(wrung), sin(wrung)), vec2(-sin(wrung), cos(wrung))) * n.xy;
	if (pairs > 0) {
		// What is under the belly folds, what is over it comes down by as much.
		float low = legs[0].y, down = max(0.86 * lies, 0.5 * drinks * smoothstep(legs[pairs - 1].x, legs[0].x, at.z));
		p.y -= clamp(at.y - low, 0.0, max(0.0, body.y - low)) * down;
		p.x += sign(at.x) * 0.16 * down * all;
	}
	if (pairs == 1) {
		// On two legs, or two and something it drags, it rocks to and fro.
		bend(p, n, vec3(0.0, legs[0].y, legs[0].x), 0.06 * sin(stride * TAU * 2.0) * gait, 1.0);
	}
	if (pairs == 0) {
		// A crawl: waves run back along it, sideways and up.
		float wave = stride * TAU - at.z * 3.2, crawls = worm * (0.12 + gait);
		p.x += 0.14 * sin(wave) * crawls;
		p.y += 0.12 * max(0.0, sin(wave * 2.0)) * crawls;
		// A hop: pressed flat before it, drawn long in the air.
		float t = fract(stride), air = max(0.0, sin((t - 0.3) / 0.7 * PI)) * step(0.3, t);
		float tall = 1.0 + (0.22 * air - 0.30 * sin(min(t / 0.3, 1.0) * PI)) * gait * (1.0 - worm) + 0.015 * sin(TIME * 1.6);
		p.y = legs[0].y + (p.y - legs[0].y) * tall + air * 0.45 * gait * (1.0 - worm);
		p.xz /= sqrt(tall);
	}
	VERTEX = mix(still, p, alive);
	NORMAL = normalize(mix(faces, n, alive));
}

void fragment() {
	float fine = texture(speckle, rest.zy * 1.7).r;
	vec3 c = pow(paint.rgb, vec3(2.2)) * (0.85 + 0.3 * fine);
	// Creases dark and edges light, as the sculptor shows them: how fast the skin turns from one pixel to the next, where a pixel is finer than a scale.
	vec3 right = dFdx(rest), above = dFdy(rest);
	float wide = dot(right, right) + dot(above, above);
	float bent = clamp((dot(right, dFdx(worn)) + dot(above, dFdy(worn))) / max(wide, 1e-8) / 25.0, -1.0, 1.0) * smoothstep(0.03, 0.012, sqrt(wide));
	bent *= 1.0 - grown;
	float shade;
	vec4 fresh = scales_at(rest, normalize(worn), shade);
	c *= mix(1.0, (0.78 + 0.5 * shade) * (1.0 - 0.65 * fresh.w), grown);
	NORMAL = tilted(NORMAL, fresh.xyz * 1.8 * grown, right, above, dFdx(VERTEX), dFdy(VERTEX));
	c *= bent < 0.0 ? 1.0 + 0.75 * bent : 1.0 + 0.5 * bent;
	bool eye = UV.x > -1.5, lidded = false;
	float spark = 0.0;
	if (eye) {
		// A round pupil in an iris that is darker at its rim; the window's light on it; a lid that hangs a little and falls when it blinks.
		c = pow(paint.rgb, vec3(2.2)) * mix(1.3, 0.35, smoothstep(0.93, 0.74, UV.x)) * step(UV.x, 0.925);
		spark = smoothstep(0.975, 0.985, dot(normalize(NORMAL), normalize(vec3(-0.35, 0.5, 0.75))));
		// Its edge is an arch over the look's middle, dark where it meets the eye.
		float edge = UV.y - mix(0.55 - 0.9 * (1.0 - UV.x), -1.1, blink);
		lidded = edge > 0.0 || UV.y < -0.8;
		if (lidded) {
			c = pow(lid, vec3(2.2)) * mix(0.25, 0.9, smoothstep(0.0, 0.10, abs(edge)));
			spark = 0.0;
		}
	}
	// By night a strong colour shines by itself, and so do eyes.
	float most = max(paint.r, max(paint.g, paint.b)), strong = (most - min(paint.r, min(paint.g, paint.b))) / max(most, 0.02);
	vec3 shine = night * (eye ? 0.9 * c * float(!lidded) : pow(paint.rgb / max(most, 0.02), vec3(2.2)) * smoothstep(0.55, 0.66, strong) * 0.4 * (0.65 + 0.35 * sin(TIME * 1.3 + rest.z * 2.0)) * (0.5 + fine));
	if (!eye) {
		float ridge = smoothstep(0.075, 0.02, abs(rest.x)) * smoothstep(body.x + 0.1, body.x + 0.35, rest.y);
		shine += night * own * own * ridge * (0.9 + 0.5 * sin(TIME * 1.1 - rest.z * 2.5));
	}
	float wet = smoothstep(0.35, 0.05, (MODEL_MATRIX * vec4(rest, 1.0)).y);
	ALBEDO = c * mix(1.0, 0.6, wet);
	ROUGHNESS = mix(mix(0.62, 0.3, wet), 0.04, !lidded ? paint.a : 0.0);
	SPECULAR = 0.45;
	float up = 0.55 + 0.45 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	EMISSION = ALBEDO * up * (share.x * sky_light + share.y * sun_light * stone_tint * 1.6 + 0.22 * sky_light * max(0.0, dot(NORMAL, VIEW))) + spark * (0.5 * sky_light + 0.1 * sun_light) + shine;
}
