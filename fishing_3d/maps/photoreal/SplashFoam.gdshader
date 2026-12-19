shader_type spatial;
// renderer: forward_plus
// Photoreal tier: the foam a splash leaves on the surface (Splash.gd). A disc
// of white water that spreads into a ring, breaks into patches and fades.
// The quad is one unit across; Splash.gd scales it with the splash's force.
// It draws after the water (WaterReal uses render_priority -1), and rides the
// sea swell exactly as WaterReal lifts the water, so a crest never hides it.

render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform float age = 0.0; // 0 at the splash, 1 when it is gone.
uniform float seed = 0.0;
uniform float swell = 0.0; // The place's swell, as WaterReal's.

// WaterReal's swell, copied so the foam sits on the same surface.
float wh(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wh(i), wh(i + vec2(1.0, 0.0)), f.x),
		mix(wh(i + vec2(0.0, 1.0)), wh(i + 1.0), f.x), f.y);
}

float swell_shape(vec2 p, float t) {
	float m = 0.65 + 0.7 * wn(p * 0.013 + vec2(t * 0.02, 0.0));
	return (sin(dot(p, vec2(0.11, 0.19)) - t * 0.9) * 0.5
		+ sin(dot(p, vec2(-0.23, 0.07)) - t * 1.3) * 0.3
		+ sin(dot(p, vec2(0.05, -0.29)) - t * 1.7 + 2.0 * wn(p * 0.031)) * 0.2) * m;
}

void vertex() {
	if (swell > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// The quad is scaled uniformly, so a world lift is VERTEX.y / scale.
		VERTEX.y += swell * swell_shape(wp.xz, TIME) / length(MODEL_MATRIX[1].xyz);
	}
}

float h2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21) + seed);
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0; // 0 centre, 1 the quad's edge.
	// The disc spreads quickly, then slows; its middle clears first.
	float front = 0.35 + 0.6 * (1.0 - pow(1.0 - age, 2.2));
	float ring = smoothstep(front - 0.42, front - 0.08, r) * (1.0 - smoothstep(front - 0.05, front, r));
	float fill = (1.0 - smoothstep(0.0, front * 0.8, r)) * (1.0 - smoothstep(0.0, 0.35, age));
	// Breaking into patches as it ages.
	float patches = vn(p * 14.0 + seed) * 0.6 + vn(p * 31.0 - seed) * 0.4;
	float keep = smoothstep(0.2 + 0.55 * age, 0.45 + 0.5 * age, patches);
	float foam = max(ring, fill) * keep * (1.0 - smoothstep(0.55, 1.0, age));
	ALBEDO = vec3(0.86, 0.89, 0.88);
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	ALPHA = foam * 0.85;
}
